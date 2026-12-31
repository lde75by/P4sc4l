-- ViceHook phone-screen integration preview. No native money or alarm mutation.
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
-- One-time migration: an armed assignment from v0.2 gets its native card retried.
if service.s.phase=="armed" and service.s.inbox and service.s.unread==nil then
    service.s.unread=true; service.s.cardPending=true; service:save()
end
local APP=vh.joaat("p4sc4l_preview")
-- Native tile pictures are name64 keys, not overlay texture handles.
-- Enable the private key only after installing the optional vicerpf home-icon package.
local DEFAULT_ICON=0x7F76BAFA77B67264
local CUSTOM_ICON=0x66D55E93E992F9EB
local ICON=config.nativeHomeIcon==true and CUSTOM_ICON or DEFAULT_ICON
local logo
if type(vh.texture)=="function" then
    local ok,id=pcall(vh.texture,"logo.png")
    if ok and type(id)=="number" and id>=0 then logo=id end
end
if logo==nil then vh.log("P4sc4l: logo.png unavailable; using text-only header.") end
local attached,chosen=false,false
local titleLayer,contentLayer,visible=nil,nil,nil
local page,rows,cursor,body="home",{},1,""
local category,waypointStart=nil,nil
local markers={}
local lastEpoch,lastReal,lastSave,lastCardAttempt
local padWas={}
local waitRelease=false
local dirty=true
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
    for _,loc in ipairs(locations) do
        if loc.x and loc.y and loc.z then
            local marker=vh.marker_add({x=loc.x,y=loc.y,z=loc.z},"objective")
            if marker then markers[#markers+1]=marker end
        end
    end
end
local function updateBadge()
    if attached then vh.phone_app_badge(APP,service.s.unread==true) end
end
-- Deliberately distinct phone UI; layers use normalized coordinates on the phone itself.
local COLORS={bg=0x141C25FF,header=0x1C3340FF,accent=0x58CFACFF,text=0xF5F7FAFF,muted=0xA6B8C6FF,row=0x22313FFF,selected=0x345E59FF}
local function wrap(text,max)
    local out={}
    for line in (text.."\n"):gmatch("(.-)\n") do
        local current=""
        for word in line:gmatch("%S+") do
            if #current+#word+1>max and current~="" then out[#out+1]=current; current=word
            else current=current=="" and word or current.." "..word end
        end
        out[#out+1]=current
    end
    return out
end
local function record(draw)
    local layer=vh.layer_begin(); draw(); vh.layer_end(); return layer
end
local function render()
    local nextLayer=record(function()
        vh.draw.rect(0,0,1,1,COLORS.bg)
        vh.draw.rect(0,0,1,0.15,COLORS.header)
        -- Phone screen is 512 x 1024: half as much normalized height
        -- as width keeps the original square mark undistorted.
        if logo~=nil then vh.draw.image(logo,0.055,0.025,0.20,0.10) end
        vh.draw.text("P4sc4l",logo~=nil and 0.29 or 0.07,0.047,0.055,COLORS.text)
        vh.draw.text("PREVIEW",0.92,0.105,0.023,COLORS.accent,2)
        local y=0.185
        for _,line in ipairs(wrap(body,32)) do
            if y>0.48 then break end
            vh.draw.text(line,0.075,y,0.029,COLORS.text)
            y=y+0.043
        end
        y=math.max(y+0.025,0.37)
        for i,row in ipairs(rows) do
            vh.draw.rect(0.055,y,0.89,0.082,i==cursor and COLORS.selected or COLORS.row)
            vh.draw.text(row.label,0.09,y+0.025,0.029,i==cursor and COLORS.accent or COLORS.text)
            y=y+0.095
        end
        vh.draw.text("UP/DOWN  ENTER  BACK",0.5,0.95,0.022,COLORS.muted,1)
    end)
    local prev=contentLayer
    contentLayer=nextLayer
    dirty=false
    if chosen and vh.phone.show(nextLayer)==true then visible=nextLayer end
    if prev and prev~=visible then vh.layer_free(prev) end
end
local function ui(name,text,options)
    page,body,rows,cursor,dirty=name,text,options,1,true
end
local function row(label,fn) return {label=label,action=fn} end
local function hide()
    if visible then vh.phone.hide(); visible=nil end
end
local function close()
    chosen=false; hide()
    if page~="map" then service:decline(); clearMarkers(); page="home" end
end
local home, categories, inbox, chooseLocation
-- The pause-map flag is not a prerequisite: some runtimes do not dispatch
-- Lua frames while the map is open. Compare real waypoint snapshots instead.
local function waypoint()
    local ok,active=pcall(vh.native,"HUD::IS_WAYPOINT_ACTIVE")
    if not ok then return {status="error",detail="IS_WAYPOINT_ACTIVE: "..tostring(active)} end
    if active==false or active==0 then return {status="none"} end
    if active~=true and active~=1 then return {status="error",detail="Unexpected active result: "..tostring(active)} end
    local ok2,pos=pcall(vh.native,"MAP::_GET_WAYPOINT_COORDS")
    if not ok2 then return {status="error",detail="GET_WAYPOINT_COORDS: "..tostring(pos)} end
    local function valid(n) return type(n)=="number" and n==n and math.abs(n)<1000000 end
    if type(pos)~="table" or not valid(pos.x) or not valid(pos.y) then
        local detail=type(pos)=="table" and (" x="..tostring(pos.x).." y="..tostring(pos.y)) or tostring(pos)
        return {status="error",detail="Invalid coordinate result ("..type(pos)..") "..detail}
    end
    return {status="point",x=pos.x,y=pos.y}
end
local function describe(p)
    if p.status=="point" then return string.format("point %.2f, %.2f",p.x,p.y) end
    return p.status..(p.detail and (": "..p.detail) or "")
end
local function same(a,b)
    return a.status=="point" and b.status=="point" and math.abs(a.x-b.x)<1 and math.abs(a.y-b.y)<1
end
local function cancelMap()
    clearMarkers(); category=nil; waypointStart=nil; categories()
end
local function mapPage(message)
    ui("map",message or "Close the phone. Open the map and set a NEW waypoint. Reopen this app.",{
        row("Check waypoint",function() chooseLocation() end),
        row("Cancel",cancelMap)
    })
end
local function startMap(kind)
    category=kind
    waypointStart=waypoint()
    vh.log("P4sc4l: waypoint baseline: "..describe(waypointStart))
    showMarkers(service:locations(category))
    if waypointStart.status=="error" then
        mapPage("Cannot read starting waypoint. Clear it on the map, then cancel and select category again.")
    else mapPage() end
end
chooseLocation=function()
    local point=waypoint()
    vh.log("P4sc4l: waypoint check: "..describe(point))
    if not waypointStart or waypointStart.status=="error" then
        return mapPage("Starting waypoint unknown. Clear it, cancel and select category again.")
    end
    if point.status=="error" then
        return mapPage("Game waypoint read failed. Close the map fully and retry. See ViceHook.log.")
    elseif point.status=="none" then
        return mapPage("Game reports no active waypoint. Set a new waypoint, close the map and retry.")
    elseif same(point,waypointStart) then
        return mapPage("Waypoint unchanged. Set a different waypoint and try again.")
    end
    local candidates=service:locations(category)
    local picked,dist
    for _,loc in ipairs(candidates) do
        if loc.x and loc.y then
            local d=(loc.x-point.x)^2+(loc.y-point.y)^2
            if not dist or d<dist then picked,dist=loc,d end
        end
    end
    if picked and dist>100^2 then
        return ui("map","Waypoint is not near an eligible preview marker. Select a marked location on the map.",{
            row("Check waypoint",chooseLocation),row("Cancel",function() clearMarkers(); category=nil; categories() end)})
    end
    -- Without a verified business catalogue, the explicit preview accepts a waypoint
    -- for a synthetic category only. This never identifies actual businesses.
    if not picked then
        for _,loc in ipairs(candidates) do if not loc.x then picked=loc; break end end
    end
    if not picked then return ui("map","No configured locations in this category.",{row("Back",categories)}) end
    clearMarkers()
    local q=service:offer(category,picked.id)
    if not q then return home() end
    local quote=dialog.quote:gsub("{fee}",tostring(q.fee)):gsub("{currency}","demo BuckMe")
    ui("quote",picked.name.." (preview). "..quote.." No real game debit.",{
        row("Accept preview",function()
            local ok=service:accept()
            ui("result",ok and dialog.accepted or dialog.insufficientFunds,{row("Back",home)})
        end),
        row("Decline",function() service:decline(); home() end)
    })
end
categories=function()
    ui("category",dialog.greeting,{
        row("Banks",function() startMap("Bank") end),
        row("Paydays",function() startMap("Payday") end),
        row("High-end jewelers",function() startMap("HighEndJeweler") end),
        row("Back",home)
    })
end
inbox=function()
    service.s.unread=false; service:save(); updateBadge()
    ui("inbox",service.s.inbox and dialog.ready or "No messages.",{row("Back",home)})
end
home=function()
    clearMarkers(); category=nil
    local s=service.s
    if not unlocked() then return ui("home","Contact locked.",{row("Close",close)}) end
    if s.phase=="available" then
        ui("home","Demo balance: "..s.balance..". No real payment or alarm changes.",{
            row("Call",categories),row("Text",categories),row("Inbox",inbox),row("Close",close)})
    elseif s.phase=="armed" then
        ui("home","Preview assignment ready. Test uses a synthetic alarm only.",{
            row("Test alarm",function()
                if service:preview_alarm(s.location) then ui("result","Synthetic effect active. Real game alarms unchanged.",{row("Back",home)}) end
            end),row("Inbox",inbox),row("Close",close)})
    else
        local message=s.phase=="cooldown" and dialog.cooldown or dialog.busy
        ui("home",message.." ("..s.phase..")",{row("Inbox",inbox),row("Close",close)})
    end
end
local function attach()
    if attached or not unlocked() then return end
    if not vh.phone_app_add(APP,ICON) then return end
    attached=true
    vh.phone.selected_app()
    titleLayer=record(function()
        vh.draw.rect(0.20,0.84,0.60,0.07,0x151A23F0)
        if logo~=nil then vh.draw.image(logo,0.24,0.845,0.10,0.05) end
        vh.draw.text("P4sc4l",logo~=nil and 0.55 or 0.5,0.855,0.027,0xFFFFFFFF,1)
    end)
    updateBadge()
    vh.log("P4sc4l: phone screen registered; home icon="..(ICON==CUSTOM_ICON and "custom (archive required)" or "default")..".")
end
local function open()
    if not attached or not unlocked() then return end
    chosen=true; waitRelease=true
    if page=="map" and category then
        -- Returning from the actual pause map reads the player's waypoint.
        chooseLocation()
    else home() end
end
vh.on("phone_select",function(_,event)
    if event.focused==APP and event.item==0xE15DE0A1 and not chosen then open() end
end)
vh.on_frame(function()
    local focused=attached and vh.phone.is_open() and vh.phone.selected_app()==APP
    if not focused then
        if chosen then close() else hide() end
        return
    end
    if not chosen then
        if visible~=titleLayer and vh.phone.show(titleLayer)==true then visible=titleLayer end
        return
    end
    local pad=vh.pad() or {}
    local function held(key,p) return vh.key_down(key) or pad[p] end
    local input={up=held("UP","up"),down=held("DOWN","down"),accept=held("ENTER","a"),back=held("BACK","b")}
    -- Consume only app navigation keys; leave pause/start and other game controls alone.
    for _,key in ipairs({"UP","DOWN","ENTER","BACK"}) do vh.block_input(key) end
    vh.block_pad("up","down","a","b")
    if waitRelease then
        if not input.accept and not input.back then waitRelease=false end
    else
        if input.up and not padWas.up then cursor=(cursor-2)%#rows+1; dirty=true
        elseif input.down and not padWas.down then cursor=cursor%#rows+1; dirty=true
        elseif input.back and not padWas.back then
            if page=="map" then close() elseif page=="home" then close() else service:decline(); home() end
        elseif input.accept and not padWas.accept then
            local selected=rows[cursor]; if selected then selected.action() end
        end
    end
    padWas=input
    if chosen and dirty then render()
    elseif chosen and visible~=contentLayer and vh.phone.show(contentLayer)==true then visible=contentLayer end
end)
-- No F9 binding: VODKA Continued uses it for the performance panel.
vh.every(1000,function()
    attach()
    local epoch=vh.native("CLOCK::VI_GET_CLOCK_EPOCH_SECONDS")
    local real=vh.game_time()
    if type(epoch)=="number" and type(real)=="number" then
        local dm=lastEpoch and math.max(0,(epoch-lastEpoch)/60) or 0
        local ds=lastReal and math.max(0,(real-lastReal)/1000) or 0
        if dm>120 then dm=0 end; if ds>10 then ds=0 end
        lastEpoch,lastReal=epoch,real
        local event=service:advance(dm,ds)
        if event then
            if event=="ready" then updateBadge(); vh.log("P4sc4l: ready message queued.") end
            if chosen and page=="home" then home() end
        end
        if not lastSave or real-lastSave>=10000 or real<lastSave then
            if service.s.phase~="available" then service:save() end
            lastSave=real
        end
    else lastEpoch,lastReal=nil,nil end
    -- A native card is only requested in free roam, not while the phone/pause UI is active.
    -- API success means queued, not guaranteed displayed. Keep inbox and badge as fallbacks.
    local state=vh.game_state()
    local now=vh.ticks()
    if service.s.cardPending and state and state.free==true and not vh.phone.is_open()
        and (not lastCardAttempt or now-lastCardAttempt>=5000) then
        lastCardAttempt=now
        local id,why=vh.phone.text("P4sc4l",dialog.ready,{seconds=15})
        if id then
            service.s.cardPending=false; service:save()
            vh.log("P4sc4l: native text card queued, id="..tostring(id))
        else vh.log("P4sc4l: native card unavailable: "..tostring(why)) end
    end
end)
vh.on_unload(function()
    service:save(); clearMarkers(); hide()
    if contentLayer then vh.layer_free(contentLayer) end
    if titleLayer then vh.layer_free(titleLayer) end
    if attached then vh.phone_app_remove(APP) end
end)
vh.log("P4sc4l v0.4.1: phone screen preview; native waypoint flow; no real debit or alarm hook.")
