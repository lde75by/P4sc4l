-- ViceHook 0.33+ API; tested against an offline mock, not yet in GTA VI.
-- Preview uses a private fake balance and explicit synthetic alarm events only.
local Core=require("core")
local function json(name)
    local data,why=vh.json.decode(assert(vh.read_file(name),"Missing "..name))
    return assert(data,why)
end
local config=json("settings.json")
Core.validate(config)
local dialog=json("dialogue."..config.dialogueLanguage..".json")
local STORAGE="p4sc4l_preview_v1"
local service=Core.new(config,vh.store.get(STORAGE,nil),function(s) vh.store.set(STORAGE,s) end)
local APP=vh.joaat("p4sc4l_preview")
local ICON=0x7F76BAFA77B67264 -- Documented generic phone placeholder.
local attached=false
local alert, callback, markers, layer=nil,nil,{},nil
local lastEpoch,lastReal,lastSave
local activeLayer=false
local function unlocked()
    return config.unlockMode=="Immediate" or vh.store.get("mission_unlocked",false)==true
end
local function note(text) vh.notify("[P4sc4l preview] "..text) end
local function clearMarkers()
    for _,id in ipairs(markers) do vh.marker_remove(id) end
    markers={}
end
local function showMarkers(locations)
    clearMarkers()
    -- Actual map markers only for coordinates explicitly provided by a tester.
    for _,loc in ipairs(locations) do
        if loc.x and loc.y and loc.z then
            local marker=vh.marker_add({x=loc.x,y=loc.y,z=loc.z},"objective")
            if marker then markers[#markers+1]=marker; vh.marker_name(marker,loc.name) end
        end
    end
end
local function ask(body,buttons,fn)
    if alert then vh.alert.close(alert) end
    alert,callback=nil,nil
    local id,why=vh.alert.open("P4sc4l — PREVIEW",body,buttons)
    if not id then note("Could not open dialogue: "..tostring(why)); clearMarkers(); return end
    alert,callback=id,fn
end
local home
local function locationPage(category,locations,index)
    local loc=locations[index]
    if not loc then clearMarkers(); note("No configured preview locations."); return end
    ask("Demo location: "..loc.name.."\nSelect this marker in the preview list. Native map selection is pending.",
        {"Select","Next","Back"},function(slot)
        if slot==1 then
            clearMarkers()
            local q=service:offer(category,loc.id)
            if not q then return note("Assignment unavailable.") end
            local body=dialog.quote:gsub("{fee}",tostring(q.fee)):gsub("{currency}","SIMULATED BuckMe")
            ask(body.."\nNo actual GTA money will be charged.",{"Accept (preview)","Decline"},function(choice)
                if choice==1 then
                    if service:accept() then note(dialog.accepted) else note(dialog.insufficientFunds) end
                else service:decline(); note(dialog.declined) end
            end)
        elseif slot==2 then locationPage(category,locations,index%#locations+1)
        else clearMarkers(); home() end
    end)
end
local function categories()
    ask(dialog.greeting,{"Banks","Paydays","High-end jewelers","Back"},function(slot)
        if slot==4 then return home() end
        local category=Core.categories[slot]
        if not category then return end
        local locations=service:locations(category)
        showMarkers(locations)
        locationPage(category,locations,1)
    end)
end
home=function()
    if not unlocked() then return note("Contact locked.") end
    local s=service.s
    if s.phase=="available" then
        ask("Integration preview. No actual payments or alarm effects.\nDemo balance: "..s.balance,
            {"Call","Text","Inbox","Back"},function(slot)
                if slot==1 or slot==2 then categories()
                elseif slot==3 then ask(s.inbox and dialog.ready or "No messages.",{"Back"},home) end
            end)
    elseif s.phase=="armed" then
        ask("Preview assignment ready. Trigger a synthetic alarm to test the lifecycle. No game alarm will change.",
            {"Test alarm","Inbox","Back"},function(slot)
                if slot==1 then
                    if service:preview_alarm(s.location) then note("Synthetic effect started.") end
                elseif slot==2 then ask(dialog.ready,{"Back"},home) end
            end)
    else
        local message=s.phase=="cooldown" and dialog.cooldown or dialog.busy
        ask(message.."\nPreview only: "..s.phase,{"Inbox","Back"},function(slot)
            if slot==1 then ask(s.inbox and dialog.ready or "No messages.",{"Back"},home) end
        end)
    end
end
local function attach()
    if attached or not unlocked() then return end
    if not vh.phone_app_add(APP,ICON) then return end
    attached=true
    vh.phone.selected_app()
    layer=vh.layer_begin()
    vh.draw.rect(0.20,0.84,0.60,0.07,0x151A23F0)
    vh.draw.text("P4sc4l Preview",0.5,0.855,0.027,0xFFFFFFFF,1)
    vh.layer_end()
    vh.log("P4sc4l: phone preview registered.")
end
vh.on("phone_select",function(_,event)
    if attached and event.focused==APP and event.item==0xE15DE0A1 then home() end
end)
-- F9 fallback is independent of ViceMenu and lets players test an unavailable phone tile.
vh.hotkey("F9",home)
vh.on_frame(function()
    if alert then
        local slot=vh.alert.poll(alert)
        if slot==nil then
            alert,callback=nil,nil; clearMarkers()
        elseif slot>0 then
            local fn=callback
            vh.alert.close(alert); alert,callback=nil,nil
            if fn then fn(slot) end
        end
    end
    if attached and layer then
        local focused=vh.phone.is_open() and vh.phone.selected_app()==APP and not alert
        if focused and not activeLayer then activeLayer=vh.phone.show(layer)==true
        elseif not focused and activeLayer then vh.phone.hide(); activeLayer=false end
    end
end)
-- The documented in-game epoch is distinct from the pause-aware millisecond clock.
-- Sample at 1 Hz; do not credit time across reloads or backwards clock changes.
vh.every(1000,function()
    attach()
    local epoch=vh.native("CLOCK::VI_GET_CLOCK_EPOCH_SECONDS")
    local real=vh.game_time()
    if type(epoch)~="number" or type(real)~="number" then lastEpoch,lastReal=nil,nil; return end
    local dm=lastEpoch and math.max(0,(epoch-lastEpoch)/60) or 0
    local ds=lastReal and math.max(0,(real-lastReal)/1000) or 0
    -- Drop implausible jumps caused by load or changing the clock with other mods.
    if dm>120 then dm=0 end
    if ds>10 then ds=0 end
    lastEpoch,lastReal=epoch,real
    local event=service:advance(dm,ds)
    if event=="ready" then
        local card=vh.phone.text("P4sc4l",dialog.ready,{seconds=10})
        if not card then note(dialog.ready) end
    elseif event=="effect_finished" then note("Synthetic effect finished. Standard game alarms were never changed.") end
    if not lastSave or real-lastSave>=10000 or real<lastSave then
        if service.s.phase~="available" then service:save() end
        lastSave=real
    end
end)
vh.on_unload(function()
    service:save()
    clearMarkers()
    if alert then vh.alert.close(alert) end
    if activeLayer then vh.phone.hide() end
    if layer then vh.layer_free(layer) end
    if attached then vh.phone_app_remove(APP) end
end)
vh.log("P4sc4l v0.2.0: PREVIEW ONLY; F9 or phone app. No native debit or alarm hook.")
