-- ViceHook citywide dispatch phone integration with optional experimental native ASI.
local Core=require("core")
local Countdown=require("countdown")
local NativeBridge=require("native_bridge")
local Incident=require("dispatch_incident")
local Payment=require("payment")
local function json(name)
    local data,why=vh.json.decode(assert(vh.read_file(name),"Missing "..name))
    return assert(data,why)
end
local config=json("settings.json")
local cardOnly=config.phoneMode=="native-card"
local payment=Payment.new(vh)
Core.validate(config)
local dialog=json("dialogue."..config.dialogueLanguage..".json")
local STORAGE="p4sc4l_preview_v1"
local service=Core.new(config,vh.store.get(STORAGE,nil),function(s) vh.store.set(STORAGE,s) end)
-- One-time migration: an armed assignment from v0.2 gets its native card retried.
if service.s.phase=="armed" and service.s.inbox and service.s.unread==nil then
    service.s.unread=true; service.s.cardPending=true; service:save()
end
-- Native call arguments cannot be restored across a process restart/reload.
-- End any persisted live window conservatively, never re-arm it from a save.
if service.s.phase=="effect" then
    service:advance(0,service.s.remaining)
end
local APP=vh.joaat("p4sc4l_preview")
-- Native tile pictures are name64 keys, not overlay texture handles.
-- Enable the private key only after installing the optional vicerpf home-icon package.
local DEFAULT_ICON=0x7F76BAFA77B67264
local CUSTOM_ICON=0x66D55E93E992F9EB
-- Keep the installation marker outside the shipped settings so ordinary
-- updates cannot silently switch an installed home tile back to stock.
local installed=false
if config.nativeHomeIcon=="auto" then
    local ok,marker=pcall(vh.read_file,"home-icon.installed")
    installed=ok and type(marker)=="string" and marker:match("^66d55e93e992f9eb%s*$")~=nil
end
local ICON=(config.nativeHomeIcon==true or installed) and CUSTOM_ICON or DEFAULT_ICON
local logo
if not cardOnly and type(vh.texture)=="function" then
    local ok,id=pcall(vh.texture,"logo.png")
    if ok and type(id)=="number" and id>=0 then logo=id end
end
if logo==nil and not cardOnly then vh.log("P4sc4l: logo.png unavailable; using text-only header.") end
local attached,chosen=false,false
local cardId,statusCardPending,statusCardAttempt
local phoneProbePending=false
local incident
local observerReady,badgeReady,screenTracking=false,false,false
local titleLayer,contentLayer,visible=nil,nil,nil
local page,rows,cursor,body="home",{},1,""
local lastEpoch,lastReal,lastSave,lastCardAttempt
local lastClockAllowed=false
local function clockAllowed(state)
    return state and not (state.loading or state.faded_out or state.fading or state.map or state.paused or state.pause_menu or state.cutscene or state.switching or state.dead or state.not_ready or state.menu)
end
local padWas={}
local waitRelease=false
local dirty=true
local countdown=Countdown.new(vh)
local hudAllowed=false
local stateCache=nil
local function refreshCountdown()
    local s=service.s
    countdown:update(config.showAlarmCountdown~=false and hudAllowed and s.phase=="effect" and s.nativeWindow and s.remaining or nil,s.source=="incident" and "DISPATCH HOLD" or (incident and incident.policeActive and "POLICE ACTIVE | ALARM HOLD" or "ALARM HOLD ONLY"))
end
local function unlocked()
    return config.unlockMode=="Immediate" or vh.store.get("mission_unlocked",false)==true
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
-- Keep the previous displayed layer alive until its replacement is accepted.
local function showLayer(layer)
    if not layer or visible==layer then return end
    if vh.phone.show(layer)==true then
        local previous=visible
        visible=layer
        if previous and previous~=titleLayer and previous~=contentLayer then vh.layer_free(previous) end
    end
end
local function render()
    local nextLayer=record(function()
        vh.draw.rect(0,0,1,1,COLORS.bg)
        vh.draw.rect(0,0,1,0.15,COLORS.header)
        -- Phone screen is 512 x 1024: half as much normalized height
        -- as width keeps the original square mark undistorted.
        if logo~=nil then vh.draw.image(logo,0.055,0.025,0.20,0.10) end
        vh.draw.text("P4sc4l",logo~=nil and 0.29 or 0.07,0.047,0.055,COLORS.text)
        vh.draw.text(config.experimentalBuckMeDebit==true and "LIVE PAY" or "PREVIEW",0.92,0.105,0.023,COLORS.accent,2)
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
    if prev and prev~=visible then vh.layer_free(prev) end
    if chosen then showLayer(nextLayer) end
end
local function ui(name,text,options)
    page,body,rows,cursor,dirty=name,text,options,1,true
end
local function row(label,fn) return {label=label,action=fn} end
local function hide()
    if visible then
        vh.phone.hide()
        if visible~=titleLayer and visible~=contentLayer then vh.layer_free(visible) end
        visible=nil
    end
end
local function close()
    chosen=false; hide(); service:decline(); page="home"
end
local home, inbox
local bridge
local function liveChange(event)
    if event~="updated" then
        lastEpoch,lastReal=nil,event=="started" and vh.ticks() or nil
        lastClockAllowed=event=="started" and clockAllowed(stateCache)==true
    end
    if event=="finished" and bridge then bridge:clear() end
    refreshCountdown()
    if chosen and page=="home" then home() end
    vh.log("P4sc4l: live window "..event)
end
bridge=NativeBridge.new(vh,service,config,liveChange)
incident=Incident.new(vh,service,config,liveChange)
-- The wanted event is post-change; sample immediately, not a second later.
-- This can only affect further dispatch, not a star already assigned.
vh.on("wanted_changed",function(_,v)
    if service.s.phase~="armed" and service.s.phase~="effect" then return end
    if type(v)=="table" then vh.log("P4sc4l dispatch: wanted event "..tostring(v.was).." -> "..tostring(v.level)) end
    if bridge.incidentReady then stateCache=vh.game_state();incident:poll(stateCache,true) end
end)
local function offerDispatch()
    local q=service:offer()
    if not q then return home() end
    local formattedFee=tostring(q.fee):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
    local quote=dialog.quote:gsub("{fee}",formattedFee):gsub("{currency}","BuckMe")
    local realPayment=config.experimentalBuckMeDebit==true
    ui("quote","Central dispatch. "..quote..(realPayment and " Experimental real debit." or " Preview: no real debit."),{
        row(realPayment and "Accept and pay" or "Accept preview",function()
            if realPayment and not (bridge.ready and bridge.incidentReady) then
                service:decline();bridge:probe()
                return ui("result","Native service not ready. No BuckMe charged.",{row("Back",home)})
            end
            local ok,reason=service:accept(realPayment and function(fee) return payment:charge(fee) end or nil)
            if ok then
                lastEpoch,lastReal=nil,nil
                updateBadge()
                vh.log(string.format("P4sc4l: preparation: %.0f gameplay sec.",service.s.remaining))
            end
            ui("result",ok and dialog.accepted or reason or "Preview funds exhausted. No actual BuckMe charged.",{row("Back",home)})
        end),
        row("Decline",function() service:decline(); home() end)
    })
end
local function checking()
    if type(vh.money)=="function" then
        local ok,value,why=pcall(vh.money,"checking")
        if ok and type(value)=="number" and value>=0 then return "$"..tostring(value) end
        vh.log("P4sc4l: checking balance unavailable: "..tostring(ok and why or value))
    end
    return "unavailable"
end
inbox=function()
    service.s.unread=false; service:save(); updateBadge()
    ui("inbox",service.s.inbox and dialog.ready or "No messages.",{row("Back",home)})
end
home=function()
    local s=service.s
    if not unlocked() then return ui("home","Contact locked.",{row("Close",close)}) end
    if s.phase=="available" then
        if s.paymentPending then return ui("home","Payment unresolved. Check your BuckMe balance and reconcile before retrying.",{row("Close",close)}) end
        ui("home","BuckMe checking: "..checking()..(config.experimentalBuckMeDebit==true and ". Experimental real debit enabled." or ". Preview only: no real charge."),{
            row("Disrupt police dispatch",offerDispatch),row("Inbox",inbox),row("Close",close)})
    elseif s.phase=="armed" then
        local native=config.nativeAlarmHook==true and bridge.armedAck
        local info=bridge.incidentReady and "Experimental incident dispatch ready." or native and "Alarm bridge armed." or "Native bridge awaiting acknowledgement."
        ui("home","Dispatch ready. "..info,{row("Inbox",inbox),row("Close",close)})
    elseif s.phase=="effect" then
        ui("home","Dispatch window: "..Countdown.format(s.remaining).." left.",{row("Inbox",inbox),row("Close",close)})
    else
        local message=s.phase=="cooldown" and dialog.cooldown or dialog.busy
        if s.phase=="preparing" then message="Dispatch. "..message.." "..Countdown.format(s.remaining).." left." end
        ui("home",message.." ("..s.phase..")",{row("Inbox",inbox),row("Close",close)})
    end
end
local function attach()
    if cardOnly or attached or not unlocked() then return end
    -- Do not initialize the phone UI in a loading screen or paused menu.
    local state=vh.game_state()
    if not clockAllowed(state) or not (state.free or state.phone) then return end
    local began=vh.ticks()
    if not vh.phone_app_add(APP,ICON) then return end
    attached=true
    if config.experimentalBuckMeDebit==true then bridge:probe() end
    vh.log("P4sc4l perf: app registration "..(vh.ticks()-began).." ms")
end
local function preparePhoneLayer()
    if not attached or titleLayer then return end
    local began=vh.ticks()
    titleLayer=record(function()
        vh.draw.rect(0.20,0.84,0.60,0.07,0x151A23F0)
        if logo~=nil then vh.draw.image(logo,0.24,0.845,0.10,0.05) end
        vh.draw.text("P4sc4l",logo~=nil and 0.55 or 0.5,0.855,0.027,0xFFFFFFFF,1)
    end)
    vh.log("P4sc4l perf: phone title layer "..(vh.ticks()-began).." ms")
    vh.log("P4sc4l: phone screen registered; home icon="..(ICON==CUSTOM_ICON and "custom (archive required)" or "default").."; setting="..tostring(config.nativeHomeIcon).."; marker="..tostring(installed)..".")
end
local function open()
    if not attached or not unlocked() then return end
    hudAllowed=false;refreshCountdown()
    chosen=true; waitRelease=true
    home()
end
vh.on("phone_select",function(_,event)
    if event.focused==APP and event.item==0xE15DE0A1 and not chosen then open() end
end)
local function phoneFocused()
    if not attached then return false end
    local state=vh.phone.state()
    return state and state.open and state.focused_app==APP
end
-- Focus/title updates do not need frame-rate polling. Failed layer shows
-- are also retried here, rather than hammering the renderer every frame.
vh.every(150,function()
    local phase=service.s.phase
    if phase=="effect" or phase=="armed" or phase=="preparing" then
        stateCache=vh.game_state()
        hudAllowed=stateCache and stateCache.free==true and clockAllowed(stateCache) and not chosen
        refreshCountdown()
        if phase~="preparing" and (bridge.incidentReady or incident.held) then incident:poll(stateCache) end
    else
        hudAllowed=false;refreshCountdown()
        if incident.held then incident:poll(vh.game_state()) end
    end
    if cardOnly or not attached then return end
    if not screenTracking then
        local began=vh.ticks()
        vh.phone.is_open() -- lightweight render tracking; game_state.phone needs this first.
        screenTracking=true
        vh.log("P4sc4l perf: phone screen tracking "..(vh.ticks()-began).." ms")
        return
    end
    if not observerReady then
        local state=vh.game_state()
        if not clockAllowed(state) or not state.phone then return end
        local began=vh.ticks()
        vh.phone.state() -- one observer initialization, separated from registration and layer creation
        observerReady=true
        vh.log("P4sc4l perf: phone observer "..(vh.ticks()-began).." ms")
        return
    end
    if not chosen and not vh.phone.is_open() then if visible then hide() end;return end
    if not titleLayer then preparePhoneLayer() end
    if chosen then
        if contentLayer and not dirty and visible~=contentLayer and phoneFocused() then showLayer(contentLayer) end
    elseif phoneFocused() then showLayer(titleLayer)
    else hide() end
end)
local NAV_KEYS={"UP","DOWN","ENTER","BACK"}
vh.on_frame(function()
    -- Only one cached draw call during active windows; otherwise no HUD work.
    if hudAllowed and not chosen then countdown:draw() end
    if not chosen then return end
    if not phoneFocused() then close(); return end
    local pad=vh.pad() or {}
    local function held(key,p) return vh.key_down(key) or pad[p] end
    local input={up=held("UP","up"),down=held("DOWN","down"),accept=held("ENTER","a"),back=held("BACK","b")}
    -- Consume only app navigation keys; leave pause/start and other game controls alone.
    for _,key in ipairs(NAV_KEYS) do vh.block_input(key) end
    vh.block_pad("up","down","a","b")
    if waitRelease then
        if not input.accept and not input.back then waitRelease=false end
    else
        if input.up and not padWas.up then cursor=(cursor-2)%#rows+1; dirty=true
        elseif input.down and not padWas.down then cursor=cursor%#rows+1; dirty=true
        elseif input.back and not padWas.back then
            if page=="home" then close() else service:decline(); home() end
        elseif input.accept and not padWas.accept then
            local selected=rows[cursor]; if selected then selected.action() end
        end
    end
    padWas=input
    if chosen and dirty then render() end
end)
-- No F9 binding: VODKA Continued uses it for the performance panel.
vh.every(1000,function()
    if not attached and not cardOnly then attach();return end
    if not badgeReady then badgeReady=true;updateBadge();bridge:probe() end
    local phase=service.s.phase
    -- Available/armed assignments have no running countdown. Avoid needless
    -- clock calls, save writes, and game-state inspection while waiting.
    if phase=="preparing" or phase=="effect" or phase=="cooldown" then
        local epoch=phase=="cooldown" and vh.native("CLOCK::VI_GET_CLOCK_EPOCH_SECONDS") or 0
        local real=vh.ticks()
        local state=stateCache or (phase~="cooldown" and vh.game_state())
        local allowed=clockAllowed(state)
        if type(epoch)=="number" and type(real)=="number" then
            local dm=lastEpoch and math.max(0,(epoch-lastEpoch)/60) or 0
            local ds=lastReal and lastClockAllowed and allowed and math.max(0,(real-lastReal)/1000) or 0
            if dm>120 then dm=0 end; if ds>2.5 then ds=0 end
            lastClockAllowed=allowed==true
            lastEpoch,lastReal=epoch,real
            local event=service:advance(dm,ds)
            if event then
                if event=="ready" then updateBadge(); vh.log("P4sc4l: ready message queued.") end
                if event=="effect_finished" then incident:poll(state);bridge:clear() end
                if chosen and page=="home" then home() end
            elseif chosen and page=="home" and (phase=="preparing" or phase=="effect") then
                -- Refresh the countdown at one Hz without moving the player's cursor.
                local previous=cursor;home();cursor=math.min(previous,#rows)
            end
            if not lastSave or real-lastSave>=10000 or real<lastSave then
                if service.s.phase~="available" then service:save() end
                lastSave=real
            end
        else lastEpoch,lastReal=nil,nil end
    else lastEpoch,lastReal=nil,nil;lastClockAllowed=false end
    refreshCountdown()
    bridge:sync()
    -- A native card is only requested in free roam, not while the phone/pause UI is active.
    -- API success means queued, not guaranteed displayed. Keep inbox and badge as fallbacks.
    -- Explicit native-card status/quote requests wait for free roam, without
    -- polling the full phone heap or showing UI over loading screens.
    if statusCardPending then
        local now=vh.ticks()
        local state=vh.game_state()
        if clockAllowed(state) and state.free and not state.phone and (not statusCardAttempt or now-statusCardAttempt>=5000) then
            statusCardAttempt=now
            local id=vh.phone.text("P4sc4l",statusCardPending,{seconds=30})
            if id then statusCardPending=nil end
        end
    end
    if phoneProbePending then
        local state=vh.game_state()
        if state and state.phone and clockAllowed(state) then
            phoneProbePending=false
            -- Explicit diagnostic only. Reads can scan the game heap; avoid
            -- any repeated background reads or native store writes.
            for _,name in ipairs({"contacts","threads","reminders"}) do
                local fn=vh.phone[name]
                local began=vh.ticks()
                if type(fn)=="function" then
                    local ok,items=pcall(fn)
                    vh.log("P4sc4l phone probe: "..name.." count="..(ok and type(items)=="table" and #items or "unavailable").." ms="..(vh.ticks()-began))
                end
            end
        end
    end
    if not service.s.cardPending then return end
    local now=vh.ticks()
    if lastCardAttempt and now-lastCardAttempt<5000 then return end
    local state=vh.game_state()
    if state and state.free==true and not state.phone then
        lastCardAttempt=now
        local id,why=vh.phone.text("P4sc4l",dialog.ready,{seconds=30})
        if id then
            service.s.cardPending=false; cardId=id; service:save()
            vh.log("P4sc4l: native text card queued, id="..tostring(id))
        else vh.log("P4sc4l: native card unavailable: "..tostring(why)) end
    end
end)
-- Opening a native card is a verified acknowledgement of our own message.
-- No mutation of the game's Contacts, Reminders or WhatUp store.
vh.on("phone_card",function(_,v)
    if type(v)=="table" and cardId and v.id==cardId then
        service.s.unread=false;service:save();updateBadge()
        vh.log("P4sc4l: native text card opened by player")
    end
end)
if type(vh.page)=="function" then
    local menu=vh.page("P4sc4l")
    local quotePending=false
    menu:action("Probe native phone (open phone next)",function() phoneProbePending=true;if cardOnly then vh.phone.is_open() end;vh.notify("P4sc4l: open the phone to read capabilities once") end)
    if cardOnly then
    menu:action("Request dispatch quote",function()
        if not unlocked() then return vh.notify("P4sc4l: contact locked") end
        local q=service:offer();quotePending=q~=nil
        statusCardPending=q and ("$"..q.fee.." BuckMe. Accept quote in ViceMenu to confirm.") or "Unavailable right now."
        vh.notify("P4sc4l: phone text queued; close ViceMenu")
    end)
    menu:action("Accept quote",function()
        if not quotePending then return vh.notify("P4sc4l: request a quote first") end
        quotePending=false
        if config.experimentalBuckMeDebit==true and not(bridge.ready and bridge.incidentReady) then service:decline();bridge:probe();return vh.notify("Native service not ready; no debit") end
        local ok,reason=service:accept(config.experimentalBuckMeDebit==true and function(fee) return payment:charge(fee) end or nil)
        if ok then lastEpoch,lastReal=nil,nil;vh.log("P4sc4l: native-card assignment accepted") end
        statusCardPending=ok and dialog.accepted or reason or "Insufficient funds."
        vh.notify("P4sc4l: phone text queued; close ViceMenu")
    end)
    menu:action("Decline quote",function() quotePending=false;service:decline() end)
    menu:action("Read status",function()
        local s=service.s
        statusCardPending=s.phase..(s.inbox and (" | "..dialog.ready) or "")
        vh.notify("P4sc4l: phone text queued; close ViceMenu")
    end)
    end
end
vh.on_unload(function()
    if cardId and vh.hud and type(vh.hud.clear)=="function" then vh.hud.clear(cardId,"card") end
    incident:restore("mod unload");bridge:clear();countdown:clear();service:save(); hide()
    if contentLayer then vh.layer_free(contentLayer) end
    if titleLayer then vh.layer_free(titleLayer) end
    if attached then vh.phone_app_remove(APP) end
end)
refreshCountdown()
vh.log("P4sc4l v0.8.4: site-aware alarm interception; experimental incident dispatch and robbery alarm bridge; real debit opt-in only.")
