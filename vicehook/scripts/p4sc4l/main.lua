-- ViceHook citywide dispatch phone integration with optional experimental native ASI.
local Core=require("core")
local Countdown=require("countdown")
local NativeBridge=require("native_bridge")
local Incident=require("dispatch_incident")
local Payment=require("payment")
local AlarmNotice=require("alarm_notice")
local PhoneReply=require("phone_reply")
local SpawnGuard=require("spawn_guard")
local PhoneApp=require("phone_app")
local PhoneChat=require("phone_chat")
local function json(name)
    local data,why=vh.json.decode(assert(vh.read_file(name),"Missing "..name))
    return assert(data,why)
end
local config=json("settings.json")
local cardOnly=config.phoneMode=="native-card"
local payment=Payment.new(vh)
Core.validate(config)
local dialog=json("dialogue."..config.dialogueLanguage..".json")
local alarmNotice=AlarmNotice.new(vh,config)
local onAlarmState
vh.on("p4sc4l:dispatch:v8:alarm-notice",function(_,v) alarmNotice(v);if onAlarmState then onAlarmState(v) end end)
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
local cardId,statusCardPending,statusCardAttempt
local phoneProbePending=false
local incident
local spawnGuard
local badgeReady=false
local app
local lastEpoch,lastReal,lastSave,lastCardAttempt
local lastClockAllowed=false
local function clockAllowed(state)
    return state and not (state.loading or state.faded_out or state.fading or state.map or state.paused or state.pause_menu or state.cutscene or state.switching or state.dead or state.not_ready or state.menu)
end
local countdown=Countdown.new(vh)
local hudAllowed=false
local stateCache=nil
local function refreshCountdown()
    local s=service.s
    countdown:update(config.showAlarmCountdown~=false and hudAllowed and s.phase=="effect" and s.nativeWindow and s.remaining or nil,"ALARM REPORT HELD")
end
local function unlocked()
    return config.unlockMode=="Immediate" or vh.store.get("mission_unlocked",false)==true
end
-- UI receives only the phone/render/input capabilities, not vh.native,
-- vh.emit, persistence, the service object or the gameplay configuration.
local phoneApi={
    joaat=vh.joaat,readIconMarker=function()return vh.read_file("home-icon.installed")end,
    texture=vh.texture,ticks=vh.ticks,log=vh.log,game_state=vh.game_state,
    phone_app_add=vh.phone_app_add,phone_app_remove=vh.phone_app_remove,
    phone_app_badge=vh.phone_app_badge,phone_app_shown=vh.phone_app_shown,
    phone={is_open=vh.phone.is_open,state=vh.phone.state,show=vh.phone.show,hide=vh.phone.hide},
    layer_begin=vh.layer_begin,layer_end=vh.layer_end,layer_free=vh.layer_free,
    draw={rect=vh.draw.rect,text=vh.draw.text,image=vh.draw.image},
    pad=vh.pad,key_down=vh.key_down,block_input=vh.block_input,block_pad=vh.block_pad
}
-- Dedicated UI store: no access to the assignment store from the chat module.
local CHAT_STORAGE="p4sc4l_chat_v1"
local chat=PhoneChat.new({
    load=function()return vh.store.get(CHAT_STORAGE,nil)end,
    save=function(data)vh.store.set(CHAT_STORAGE,data)end,
    timestamp=function()
        -- Local wall-clock HH:MM where exposed by the Lua sandbox.
        if os and type(os.date)=="function" then
            local ok,value=pcall(os.date,"%H:%M")
            if ok and type(value)=="string" then return value end
        end
        -- Do not call game natives merely to timestamp a message.
        return string.format("%02d:%02d",math.floor(vh.ticks()/3600000)%24,math.floor(vh.ticks()/60000)%60)
    end
})
local CONTACT="p4sc4l"
local home,thread,refreshPhone
local function syncReady()
    if service.s.inbox then chat:ready(CONTACT,dialog.ready) end
end
app=PhoneApp.new(phoneApi,{cardOnly=cardOnly,nativeHomeIcon=config.nativeHomeIcon,realPayment=config.experimentalBuckMeDebit==true},{
    unlocked=unlocked,clockAllowed=clockAllowed,home=function()home()end,
    decline=function()service:decline()end,
    onOpen=function()hudAllowed=false;refreshCountdown()end
})
-- Phone failures are isolated from the frozen alarm/dispatch callbacks.
local uiFailed=false
local function phoneCall(fn,...)
    if uiFailed then return end
    local ok,result=pcall(fn,app,...)
    if not ok then
        uiFailed=true;vh.log("P4sc4l phone UI disabled for this session: "..tostring(result))
        pcall(app.unload,app)
        app.chosen=false
    end
    if ok then return result end
end
local function updateBadge() phoneCall(app.setBadge,service.s.unread==true) end
local COLORS=PhoneApp.COLORS
local wrap=PhoneApp.wrap
local function record(draw) return PhoneApp.record(phoneApi,draw) end
local function ui(name,text,options,view) app:ui(name,text,options,view) end
local function row(label,fn) return {label=label,action=fn} end
local bridge
local function liveChange(event)
    if event~="updated" then
        lastEpoch,lastReal=nil,event=="started" and vh.ticks() or nil
        lastClockAllowed=event=="started" and clockAllowed(stateCache)==true
    end
    if event=="finished" and bridge then bridge:clear();if spawnGuard then spawnGuard:clear("window finished") end end
    refreshCountdown()
    if app.chosen then phoneCall(function()refreshPhone()end) end
    vh.log("P4sc4l: live window "..event)
end
bridge=NativeBridge.new(vh,service,config,liveChange)
spawnGuard=SpawnGuard.new(vh,service,config)
incident=Incident.new(vh,service,config,liveChange,spawnGuard)
-- A real false->true alarm flag is an independent trigger. If the alarm
-- bypassed our native report detour, do not display a successful hold timer.
onAlarmState=function(v)
    if type(v)~="table" or v.stateOnly~=true or v.intercepted~=false or type(v.site)~="string" then return end
    local s=service.s
    if s.phase~="armed" and s.phase~="effect" then return end
    if spawnGuard:matches(v.site) then
        local _,started=service:request_dispatch_delay("remote-report")
        s.nativeWindow=false;s.source="local-block";s.alarmBypassed=true;service:save()
        vh.log("P4sc4l: actual alarm active via alternate path; local spawn restriction only, no verified countdown")
        liveChange(started and "started" or "updated")
    elseif s.phase=="effect" then
        service:advance(0,s.remaining)
        vh.log("P4sc4l: alarm became active despite native hold; ending countdown")
        liveChange("finished")
    end
end

-- The wanted event is post-change; sample immediately, not a second later.
-- This can only affect further dispatch, not a star already assigned.
vh.on("wanted_changed",function(_,v)
    if service.s.phase~="armed" and service.s.phase~="effect" then return end
    if type(v)=="table" then vh.log("P4sc4l dispatch: wanted event "..tostring(v.was).." -> "..tostring(v.level)) end
    if bridge.incidentReady then stateCache=vh.game_state();incident:poll(stateCache,true) end
end)
-- Both entry points share one quote and one payment transaction.
local function quoteText(q)
    if q.fee==10000 then return dialog.quote end
    return ("the usual fee would apply. thats %d no matter the outcome of whatever you are planning to do. clear ?"):format(q.fee)
end
local function acceptDispatch()
    local realPayment=config.experimentalBuckMeDebit==true
    if realPayment and not (bridge.ready and bridge.incidentReady) then
        service:decline();bridge:probe();return false,"Native service not ready. No BuckMe charged."
    end
    if realPayment and (not payment.ready or incident.mission) then
        service:decline();payment:probe();return false,"BuckMe service not ready for payment. No charge."
    end
    local ok,reason=service:accept(realPayment and function(fee) return payment:charge(fee) end or nil)
    if ok then
        lastEpoch,lastReal=nil,nil;updateBadge()
        vh.log(string.format("P4sc4l: preparation: %.0f gameplay sec.",service.s.remaining))
    end
    return ok,ok and dialog.accepted or reason or "Preview funds exhausted. No actual BuckMe charged."
end
local replyApi={phone={text=vh.phone.text,is_open=vh.phone.is_open},hud=vh.hud and {clear=vh.hud.clear} or nil,
    ticks=vh.ticks,log=vh.log,notify=vh.notify,layer_free=vh.layer_free,pad=vh.pad,key_down=vh.key_down,block_input=vh.block_input,block_pad=vh.block_pad}
local reply=PhoneReply.new(replyApi,function()
    local ok,message=acceptDispatch()
    phoneCall(function()
        chat:append(CONTACT,"player",dialog.replyYes)
        chat:append(CONTACT,"contact",message)
        if ok then chat:accepted(CONTACT) end
    end)
    statusCardPending=message
end,function() service:decline() end)
-- Conversation presentation. Core owns all job, debit and dispatch decisions.
local function viewThread(page,status,rows)
    local messages=chat:messages(CONTACT)
    local last=messages[#messages]
    ui(page,status,rows,{kind="thread",name="P4sc4l",messages=messages,
        revision=page.."|"..status.."|"..#messages.."|"..(last and last.text or "")})
end
local function offerDispatch()
    local q=service:offer()
    if not q then return thread() end
    chat:append(CONTACT,"player","I need your services.")
    chat:append(CONTACT,"contact",quoteText(q))
    viewThread("quote",config.experimentalBuckMeDebit==true and "10,000 BuckMe - real debit" or "Preview payment",{
        row(dialog.replyYes,function()
            chat:append(CONTACT,"player",dialog.replyYes)
            local ok,message=acceptDispatch()
            chat:append(CONTACT,"contact",message)
            if ok then chat:accepted(CONTACT) end
            thread()
        end),
        row(dialog.replyNo,function()
            service:decline()
            chat:append(CONTACT,"player",dialog.replyNo)
            chat:append(CONTACT,"contact",dialog.declined or "Fine. Let me know if you change your mind.")
            thread()
        end)
    })
end
thread=function(markRead)
    syncReady()
    local s=service.s
    if markRead and s.unread then
        s.unread=false;service:save();updateBadge()
    end
    local status,rows
    if not unlocked() then status="Contact locked."
    elseif s.paymentPending then status=payment.pending and "Payment processing..." or "Payment unresolved. Check BuckMe."
    elseif s.phase=="available" then
        status=config.experimentalBuckMeDebit==true and "Available | Fee: 10,000 BuckMe" or "Available - preview payment"
        rows={row("Request assignment",offerDispatch)}
    elseif s.phase=="armed" then status="Assignment ready."
    elseif s.phase=="effect" then status="Assignment active."
    elseif s.phase=="cooldown" then status="Unavailable - cooldown."
    else status="Preparing - "..Countdown.format(s.remaining) end
    viewThread("thread",status,rows or {})
end
home=function()
    syncReady()
    local rows={}
    for _,contact in ipairs(PhoneChat.contacts) do
        local last=chat:preview(contact.id)
        -- The contact registry is independent of dispatch. Other registered
        -- contacts get read-only conversations until their own service exists.
        local dispatch=contact.id==CONTACT and contact.service=="dispatch"
        rows[#rows+1]={label=contact.name,avatar=contact.avatar,initials=contact.initials,
            preview=last and last.text or (dispatch and "Request an assignment" or "No messages"),
            time=last and last.time,unread=dispatch and service.s.unread==true,action=function()
                if dispatch then thread(true)
                else ui("other","Messages",{}, {kind="thread",name=contact.name,messages=chat:messages(contact.id),revision=contact.id}) end
            end}
    end
    local last=chat:preview(CONTACT)
    ui("home","Conversations",rows,{kind="list",revision=(last and last.text or "").."|"..tostring(service.s.unread)})
end
refreshPhone=function()
    if app.page=="home" then home()
    elseif app.page=="thread" then
        local previous=app.cursor;thread();app.cursor=math.max(1,math.min(previous,#app.rows))
    end
end
-- Settle only a matched receipt. Reuse the frozen Core acceptance path
-- with an in-memory receipt callback; this callback never charges again.
local function finishPayment(status,message,fee)
    if not service.s.paymentPending or service.s.phase~="available" then
        vh.log("P4sc4l payment: receipt without pending assignment; check balance")
        return
    end
    local ok=false
    if status=="verified" and fee==config.fee then
        service.s.paymentPending=nil
        service:offer()
        ok=service:accept(function(amount) return amount==fee,"Receipt amount mismatch.",true end)
        if ok then
            lastEpoch,lastReal=nil,nil;updateBadge()
            vh.log(string.format("P4sc4l: preparation: %.0f gameplay sec.",service.s.remaining))
            message=dialog.accepted
        else
            service.s.paymentPending=true;service:save()
            message="Payment confirmed but assignment could not start. Do not retry."
        end
    elseif status=="rejected" then
        service.s.paymentPending=nil;service:save()
    end
    vh.log("P4sc4l payment: "..status)
    phoneCall(function()
        chat:append(CONTACT,"contact",message)
        if ok then chat:accepted(CONTACT) end
        if app.chosen then refreshPhone() end
    end)
    if cardOnly then statusCardPending=message end
end
vh.on("phone_select",function(_,event) phoneCall(app.select,event) end)
-- The 150ms mechanical poll is unchanged; phone work follows it.
vh.every(150,function()
    local phase=service.s.phase
    if phase=="effect" or phase=="armed" or phase=="preparing" then
        stateCache=vh.game_state()
        hudAllowed=stateCache and stateCache.free==true and clockAllowed(stateCache) and not app.chosen
        refreshCountdown()
        if phase~="preparing" and (bridge.incidentReady or incident.held) then incident:poll(stateCache) end
        spawnGuard:poll(stateCache,bridge.spawnReady,incident.mission)
    else
        hudAllowed=false;refreshCountdown()
        if incident.held then incident:poll(vh.game_state()) end
        if spawnGuard.handle~=nil then spawnGuard:clear("inactive") end
    end
    phoneCall(app.poll,phase~="effect")
    if payment.pending then
        local status,message,fee=payment:poll()
        if status then finishPayment(status,message,fee) end
    end
end)
vh.on_frame(function()
    -- Only one cached draw call during active windows; otherwise no HUD work.
    if hudAllowed and not app.chosen then countdown:draw() end
    if reply.opened then reply:frame();return end
    if app.chosen then phoneCall(app.frame) end
end)
-- No F9 binding: VODKA Continued uses it for the performance panel.
vh.every(1000,function()
    if not badgeReady then badgeReady=true;updateBadge();bridge:probe();if config.experimentalBuckMeDebit then payment:probe() end end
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
                if event=="ready" then updateBadge(); vh.log("P4sc4l: ready message queued.");phoneCall(function()syncReady()end) end
                if event=="effect_finished" then incident:poll(state);bridge:clear();spawnGuard:clear("expiry") end
                if app.chosen then phoneCall(function()refreshPhone()end) end
            elseif app.chosen and app.page=="thread" and (phase=="preparing" or phase=="effect") then
                -- Refresh presentation only, retaining the selected reply/history position.
                phoneCall(function()refreshPhone()end)
            end
            if not lastSave or real-lastSave>=10000 or real<lastSave then
                if service.s.phase~="available" then service:save() end
                lastSave=real
            end
        else lastEpoch,lastReal=nil,nil end
    else lastEpoch,lastReal=nil,nil;lastClockAllowed=false end
    refreshCountdown()
    if incident.mission then bridge:clear() else bridge:sync() end
    -- Registration cannot skip a gameplay tick or native heartbeat.
    if service.s.phase~="effect" then phoneCall(app.attach) end
    -- A native card is only requested in free roam, not while the phone/pause UI is active.
    -- API success means queued, not guaranteed displayed. Keep inbox and badge as fallbacks.
    -- Explicit native-card status/quote requests wait for free roam, without
    -- polling the full phone heap or showing UI over loading screens.
    if reply.pending or reply.id then reply:poll(vh.game_state()) end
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
    if reply:openedCard(v) then return end
    if type(v)=="table" and cardId and v.id==cardId then
        service.s.unread=false;service:save();updateBadge()
        vh.log("P4sc4l: native text card opened by player")
    end
end)
if cardOnly and type(vh.page)=="function" then
    local menu=vh.page("P4sc4l")
    menu:action("Probe native phone (open phone next)",function() phoneProbePending=true;if cardOnly then vh.phone.is_open() end;vh.notify("P4sc4l: open the phone to read capabilities once") end)
    if cardOnly then
    menu:action("Request dispatch quote",function()
        if not unlocked() then return vh.notify("P4sc4l: contact locked") end
        if reply.id or reply.pending then return vh.notify("P4sc4l: quote already pending") end
        local q=service:offer()
        if not q then return vh.notify("P4sc4l: unavailable right now") end
        local text=quoteText(q)
        local layer=record(function()
            vh.draw.rect(0,0,1,1,COLORS.bg)
            vh.draw.rect(0,0,1,0.12,COLORS.header)
            vh.draw.text("P4sc4l",0.07,0.045,0.05,COLORS.text)
            local y=0.16
            for _,line in ipairs(wrap(text,30)) do
                vh.draw.text(line,0.07,y,0.029,COLORS.text);y=y+0.045
            end
            vh.draw.text(config.experimentalBuckMeDebit==true and "Real BuckMe debit" or "Preview only - no real debit",0.07,y+0.03,0.025,COLORS.muted)
            vh.draw.rect(0.055,0.60,0.89,0.10,COLORS.selected)
            vh.draw.text("A / ENTER: "..dialog.replyYes,0.08,0.635,0.027,COLORS.accent)
            vh.draw.rect(0.055,0.72,0.89,0.13,COLORS.row)
            vh.draw.text("B / BACK:",0.08,0.735,0.025,COLORS.muted)
            vh.draw.text(dialog.replyNo,0.08,0.78,0.027,COLORS.text)
        end)
        reply:request(text,layer)
        vh.notify("P4sc4l: close ViceMenu; open phone when text arrives")
    end)
    menu:action("Cancel pending quote",function() reply:clear(true) end)
    menu:action("Read status",function()
        local s=service.s
        statusCardPending=s.phase..(s.inbox and (" | "..dialog.ready) or "")
        vh.notify("P4sc4l: phone text queued; close ViceMenu")
    end)
    end
end
vh.on_unload(function()
    if cardId and vh.hud and type(vh.hud.clear)=="function" then vh.hud.clear(cardId,"card") end
    reply:clear(true)
    spawnGuard:clear("mod unload");incident:restore("mod unload");bridge:clear();countdown:clear();service:save()
    pcall(app.unload,app)
end)
refreshCountdown()
vh.log("P4sc4l v0.8.9: separate multi-stack BuckMe extension; dispatch engine frozen (protocol v8).")
