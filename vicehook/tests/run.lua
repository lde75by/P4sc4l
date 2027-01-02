package.path="vicehook/scripts/p4sc4l/?.lua;"..package.path
local Core=require("core")
local Countdown=require("countdown")
local c={fee=10000,minPreparationRealSeconds=60,maxPreparationRealSeconds=120,
    minDelayRealSeconds=120,maxDelayRealSeconds=300,cooldownGameMinutes=300,
    nativeAlarmHook=true,nativeDispatchIncident=true,showAlarmCountdown=true,
    unlockMode="Immediate",dialogueLanguage="en",previewBalance=50000}
local d={quote="the usual fee would apply. thats 10k no matter the outcome of whatever you are planning to do. clear ?",replyYes="yes, go ahead",replyNo="hold on. have to rethink this",accepted="Accepted",ready="I hacked the comms network. it should take some time until they figure it out",busy="Busy",cooldown="Cooldown"}
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function new(rng,s) return Core.new(c,s,function() end,rng) end
local function buy(f) eq(f:offer().fee,10000); assert(f:accept()) end
local tests={}
tests["Shared dispatch window, separate clocks, direct sightings and cooldown"]=function()
    local f=new(math.min);buy(f);eq(f.s.balance,40000);assert(not f:offer())
    f:advance(999,59);eq(f.s.phase,"preparing");eq(f:advance(0,1),"ready")
    f:advance(999,999);eq(f.s.phase,"armed")
    assert(not f:request_dispatch_delay("direct-officer"));assert(not f:request_dispatch_delay("unknown"))
    local delay,started=f:request_dispatch_delay("remote-report");eq(delay,120);assert(started)
    f:advance(1000,50);delay,started=f:request_dispatch_delay("remote-report");eq(delay,70);eq(started,false)
    assert(not f:request_dispatch_delay("direct-officer"));eq(f:advance(0,70),"effect_finished")
    assert(not f:request_dispatch_delay("remote-report"));f:advance(299,999);eq(f.s.phase,"cooldown")
    eq(f:advance(1,0),"available");buy(f)
end
tests["Decline, funds, upper ranges and validated cooldown"]=function()
    local f=new(math.max);f:offer();f:decline();assert(not f:accept());eq(f.s.balance,50000)
    f.s.balance=9999;f:offer();assert(not f:accept());eq(f.s.balance,9999)
    f.s.balance=50000;buy(f);eq(f.s.delay,300);eq(f.s.remaining,120)
    local bad={};for k,v in pairs(c) do bad[k]=v end;bad.cooldownGameMinutes=299;assert(not pcall(Core.validate,bad))
end
tests["Paid migration and no active company-window escalation"]=function()
    local f=new(math.min,{phase="preparing",balance=32123,remaining=10,delay=120,company="lombank",preparationRealRemaining=30})
    eq(f.s.scope,"dispatch");eq(f.s.company,nil);eq(f.s.balance,32123);eq(f.s.remaining,60)
    f:advance(10,59);eq(f.s.phase,"preparing");eq(f:advance(0,1),"ready")
    local old=new(math.min,{phase="effect",balance=32123,remaining=87,delay=120,company="lombank"})
    eq(old.s.phase,"cooldown");eq(old.s.remaining,300);eq(old.s.balance,32123)
    local reload=new(math.min,f.s);eq(reload.s.phase,"armed");assert(reload:preview_alarm())
end
local function phoneTest(custom,hasLogo,scenario)
    c.nativeHomeIcon=scenario=="installedIcon" and "auto" or custom
    local timer,poll,frame,unload,events
    local stored,card,registered=nil,nil,false
    local chatStored,bankBalance,debits,hidden=nil,98765,0,0
    c.experimentalBuckMeDebit=scenario=="realPayment"
    if scenario=="uiFailure" then stored={phase="armed",balance=40000,delay=120,remaining=0,scope="dispatch"} end
    local cardSeq,cardOptions=0,nil
    local notices={}
    local actions={};c.phoneMode=scenario=="cardOnly" and "native-card" or nil
    local epoch,real,layer=0,0,0
    local phoneOpen,mapOpen,inventoryOpen=false,false,false
    local keys={}
    local wanted,seen,incidentId=0,false,42
    local preStars,valid,witness=false,true,false
    local writes={}
    local logs={}
    local badge=false
    local drawn={}
    local imageCount=0
    local calls={phone=0,clock=0,real=0,gameState=0,pad=0,show=0,alarm=0,hud=0}
    local emitted,recorded={},{}
    local showFails=false
    local freed={}
    local function count(name) calls[name]=calls[name]+1 end
    events={}
    vh={
        json={decode=function(x) if x=="settings.json" then return c else return d end end},
        read_file=function(name) if name=="home-icon.installed" then return scenario=="installedIcon" and "66d55e93e992f9eb" or nil end; return name end,
        store={get=function(k,default)if k=="p4sc4l_preview_v1" then return stored or default elseif k=="p4sc4l_chat_v1" then return chatStored or default end return default end,
            set=function(k,s)if k=="p4sc4l_preview_v1" then stored=s elseif k=="p4sc4l_chat_v1" then chatStored=s else error(k) end end},
        money=function(kind)eq(kind,"checking");return bankBalance end,
        money_add=function()error("Legacy debit must not be used") end,
        page=function()return {action=function(_,name,fn)actions[name]=fn end} end,
        joaat=function()return 123 end,log=function(message)logs[#logs+1]=message end,notify=function(message)notices[#notices+1]=message end,
        hud={clear=function()end},
        phone_app_add=function(_,icon)if scenario=="uiFailure" then error("phone failure") end;eq(icon,custom and 0x66D55E93E992F9EB or 0x7F76BAFA77B67264);registered=true;return true end,phone_app_remove=function()registered=false end,
        phone_app_badge=function(_,value)badge=value end,
        phone={selected_app=function()count("phone");return 123 end,is_open=function()count("phone");return phoneOpen end,
            state=function()count("phone");return {open=phoneOpen,focused_app=123} end,
            show=function()count("show");return not showFails end,hide=function()hidden=hidden+1 end,
            text=function(sender,message,options)card=message;cardOptions=options;cardSeq=cardSeq+1;return cardSeq end},
        layer_begin=function(id)if not id then layer=layer+1;id=layer end;drawn={};recorded[id]=drawn;return id end,layer_end=function()end,layer_free=function(id)assert(not freed[id], "double layer free");freed[id]=true end,
        texture=function(name) eq(name,"logo.png"); if hasLogo then return 0 end end,
        draw={rect=function()end,text=function(text)drawn[#drawn+1]=text end,layer=function(id)assert(not freed[id]);count("hud") end,
            image=function(id,x,y,w,h) eq(id,0); assert(math.abs(w-2*h)<0.00001); imageCount=imageCount+1 end},
        pad=function()count("pad");return {} end,key_down=function(k)return keys[k] or false end,
        block_input=function()end,block_pad=function()end,
        game_state=function()count("gameState");return {free=not phoneOpen and not mapOpen and not inventoryOpen,map=mapOpen,phone=phoneOpen,menu=inventoryOpen} end,
        on=function(name,fn)events[name]=fn end,emit=function(name,value)emitted[#emitted+1]={name,value};return true end,on_frame=function(fn)frame=fn end,
        on_unload=function(fn)unload=fn end,
        every=function(ms,fn)if ms==1000 then timer=fn elseif ms==150 then poll=fn else error("Unexpected timer") end end,native=function(name,hash,a,b)
            if name=="CLOCK::VI_GET_CLOCK_EPOCH_SECONDS" then count("clock");return epoch
            elseif name==0x6471F11FF69D8A77 then return "ped"
            elseif name==0xF6740262543ACD06 then return wanted
            elseif name==0xC6083B9EAAA46238 then eq(hash,"ped");assert(a==0 or a==1 or a==298468673);eq(b,false);return (wanted>0 or preStars) and incidentId or -1
            elseif name==0x2BEDDB95C60D4E45 then eq(hash,incidentId);return valid
            elseif name==0xD7790B74961E7E88 then return witness
            elseif name==0x6FD10A05F266475D then return seen
            elseif name==0x37C62CA51CFFFBFF then eq(hash,incidentId);writes[#writes+1]=a;return end
            error("Unexpected native "..name)
        end,
        game_time=function()count("real");return real end,ticks=function()return real end
    }
    dofile("vicehook/scripts/p4sc4l/main.lua")
    if scenario=="uiFailure" then
        timer();poll();timer();assert(not registered)
        local count=0;for _,e in ipairs(emitted) do if e[1]=="p4sc4l:dispatch:v8:control" and e[2]:find("|A|",1,true) then count=count+1 end end
        assert(count>=2,"native heartbeat lost after UI failure");eq(stored.phase,"armed");unload();c.phoneMode=nil;c.nativeHomeIcon=nil;return
    end
    if scenario=="cardOnly" then
        timer();poll();assert(not registered);eq(calls.phone,0)
        actions["Request dispatch quote"]();timer();eq(card,d.quote);assert(cardOptions.layer);eq(stored,nil)
        events.phone_card(nil,{id=99});frame();eq(stored,nil)
        phoneOpen=true;events.phone_card(nil,{id=cardSeq});frame()
        keys.BACK=true;frame();keys.BACK=false;frame();eq(stored,nil)
        phoneOpen=false;actions["Request dispatch quote"]();timer();eq(card,d.quote)
        phoneOpen=true;events.phone_card(nil,{id=cardSeq});frame()
        keys.ENTER=true;frame();keys.ENTER=false;frame();eq(stored.phase,"preparing");eq(stored.balance,40000)
        events.phone_card(nil,{id=cardSeq});frame();eq(stored.balance,40000)
        phoneOpen=false
        for i=1,121 do real=real+1000;poll();timer() end
        eq(stored.phase,"armed");eq(card,d.ready);assert(stored.unread)
        events.phone_card(nil,{id=99});assert(stored.unread)
        events.phone_card(nil,{id=cardSeq});eq(stored.unread,false)
        unload();c.phoneMode=nil;c.nativeHomeIcon=nil;return
    end
    timer(); assert(registered);poll()
    local notice=events["p4sc4l:dispatch:v8:alarm-notice"]
    notice(nil,{site="175C7655",intercepted=false});eq(notices[#notices],"Bank alarm raised")
    notice(nil,{site="175C7655",intercepted=true});eq(notices[#notices],"Bank alarm raised, but intercepted")
    notice(nil,{site="FFFFFFFF",intercepted=false});eq(notices[#notices],"Robbery alarm raised")
    notice(nil,{site="bad",intercepted=true});eq(#notices,3)
    -- Frame callbacks in free roam must not call phone, clock, game-state or input APIs.
    if scenario=="performance" then
        local baseline=calls.phone
        local gameStateBaseline=calls.gameState
        for i=1,600 do frame() end
        eq(calls.phone,baseline); eq(calls.pad,0); eq(calls.show,0)
        for i=1,10 do timer() end
        eq(calls.clock,0); eq(calls.real,0); eq(calls.gameState,gameStateBaseline)
        phoneOpen=true; poll(); poll(); eq(calls.show,0)
        for i=1,600 do frame() end
        eq(calls.phone,baseline+1); eq(calls.pad,0); eq(calls.show,0)
        phoneOpen=false; poll()
    end
    local function open()
        phoneOpen=true; events.phone_select(nil,{focused=123,item=0xE15DE0A1}); frame()
    end
    local function press(k) keys[k]=true;frame();keys[k]=false;frame() end
    if scenario=="performance" then
        showFails=true
        open()
        local before=calls.show
        for i=1,60 do frame() end
        eq(calls.show,before)
        poll(); eq(calls.show,before+1)
        -- Retry only on the timer; after success there are no repeated shows.
        showFails=false; poll(); eq(calls.show,before+2)
        poll(); eq(calls.show,before+2)
    else open() end
    press("ENTER") -- open conversation
    if scenario=="realPayment" then
        -- A quote cannot debit until both live service readiness events arrive.
        press("ENTER");press("ENTER");eq(debits,0);eq(stored,nil)
        events["p4sc4l:dispatch:v8:ready"](nil,true)
        events["p4sc4l:dispatch:v8:incident-ready"](nil,true)
        events["p4sc4l:payment:v1:ready"](nil,true)
    end
    press("ENTER") -- request central dispatch
    assert(table.concat(drawn," "):find("the usual fee would apply.",1,true))
    assert(table.concat(drawn," "):find("yes, go ahead",1,true))
    press("ENTER") -- accept preview quote after returning from map
    if scenario=="realPayment" then
        eq(stored.phase,"available");assert(stored.paymentPending);eq(bankBalance,98765)
        local request
        for _,e in ipairs(emitted) do if e[1]=="p4sc4l:payment:v1:request" then assert(not request);request=e[2] end end
        assert(request)
        local token=assert(request:match("^(.-)|10000$"))
        bankBalance=88765;debits=1
        events["p4sc4l:payment:v1:result"](nil,{token=token,status="verified",before=98765,after=88765,receipt=9})
        poll()
    end
    eq(stored.balance,scenario=="realPayment" and 50000 or 40000)
    if scenario=="realPayment" then eq(bankBalance,88765);eq(debits,1);eq(stored.paymentMode,"real") end
    eq(stored.phase,"preparing");eq(stored.scope,"dispatch")
    eq(stored.inbox,nil); eq(stored.cardPending,nil)
    -- First tick establishes a fresh baseline; a large game-clock jump must not
    -- deliver early. The actual elapsed game-time minimum is separate.
    epoch=3600; real=1000;poll();timer(); eq(stored.phase,"preparing")
    epoch=7200; real=2000;poll();timer(); eq(stored.phase,"preparing"); eq(stored.inbox,nil)
    for i=1,121 do real=real+1000;poll();timer() end
    eq(stored.phase,"armed")
    eq(calls.alarm,0) -- no branch polling
    eq(calls.hud,0);eq(card,nil); assert(badge) -- phone open: queue card, do not request it prematurely
    phoneOpen=false; frame(); real=real+1000; poll();timer(); eq(card,d.ready)
    assert(not stored.cardPending)
    local history=chatStored.threads.p4sc4l.messages;eq(history[#history].text,d.ready)
    if scenario=="native" then
        local token
        for _,e in ipairs(emitted) do if e[1]=="p4sc4l:dispatch:v8:control" then token=e[2]:match("^([^|]+)|A|") or token end end
        assert(token)
        events["p4sc4l:dispatch:v8:ready"](nil,true)
        events["p4sc4l:dispatch:v8:started"](nil,{token="stale",kind="robbery-report"});eq(stored.phase,"armed")
        events["p4sc4l:dispatch:v8:started"](nil,{token=token,kind="unverified"});eq(stored.phase,"armed")
        events["p4sc4l:dispatch:v8:started"](nil,{token=token,kind="robbery-report"})
        eq(stored.phase,"effect");eq(stored.nativeWindow,true)
        poll();assert(table.concat(drawn," "):find("ALARM REPORT HELD",1,true))
        local before=stored.remaining;frame();assert(calls.hud>0)
        real=real+1000;timer();eq(stored.remaining,before-1)
        events["p4sc4l:dispatch:v8:started"](nil,{token=token,kind="robbery-report"});eq(stored.remaining,before-1)
        for i=1,301 do real=real+1000;poll();timer() end
        eq(stored.phase,"cooldown")
        local found=false;for _,e in ipairs(emitted) do if e[2]==token.."|D" then found=true end end;assert(found)
    elseif scenario=="incident" or scenario=="directSight" or scenario=="preStars" or scenario=="invalid" then
        events["p4sc4l:dispatch:v8:incident-ready"](nil,true);poll()
        -- A directly witnessed incident must be left alone.
        wanted=3;seen=true;poll();eq(stored.phase,"armed");eq(#writes,0)
        wanted=0;poll();seen=false
        if scenario=="preStars" then preStars=true;witness=true else wanted=3 end
        poll();eq(stored.phase,"armed");eq(writes[1],false)
        if scenario=="preStars" then wanted=3;preStars=false end
        poll();frame();eq(calls.hud,0)
        local token
        for _,e in ipairs(emitted) do if e[1]=="p4sc4l:dispatch:v8:control" then token=e[2]:match("^([^|]+)|A|") or token end end
        assert(token)
        events["p4sc4l:dispatch:v8:started"](nil,{token=token,kind="robbery-report"})
        eq(stored.phase,"effect");eq(stored.source,"robbery")
        poll();frame();assert(calls.hud>0)
        local before=stored.remaining;mapOpen=true;poll();frame();local hidden=calls.hud;frame();eq(calls.hud,hidden)
        real=real+1000;timer();eq(stored.remaining,before)
        eq(#writes,1)
        mapOpen=false;inventoryOpen=true;poll();real=real+1000;timer();eq(#writes,1);eq(stored.remaining,before)
        inventoryOpen=false;poll()
        if scenario=="directSight" then
            seen=true;poll();eq(stored.phase,"cooldown");eq(writes[#writes],true)
        elseif scenario=="invalid" then
            valid=false;poll();eq(stored.phase,"cooldown");eq(#writes,1)
        end
        for i=1,301 do real=real+1000;poll();timer() end
        eq(stored.phase,"cooldown");if scenario~="invalid" then eq(writes[#writes],true) end
    else
        open(); assert(not table.concat(drawn," "):find("Test dispatch",1,true));press("ENTER");eq(stored.phase,"armed")
        phoneOpen=false;frame()

    end
    phoneOpen=false;local countBefore=calls.hud;frame();eq(calls.hud,countBefore)
    unload(); assert(not registered)
    c.experimentalBuckMeDebit=nil
    if hasLogo then assert(imageCount>0) else eq(imageCount,0) end
    if scenario=="performance" then
        for id=1,layer do assert(freed[id],"unfreed layer "..id) end
    end
    c.nativeHomeIcon=nil
end
tests["Raw incident cells, alternate law key, dual gates and active police detection"]=function()
    local Incident=require("dispatch_incident")
    eq(Incident.int32(0xffffffff),-1);eq(Incident.flag(0),false);eq(Incident.flag(1),true);eq(Incident.flag(5),nil)
    local stars,rawValid,seen,pursuers,now=0,1,0,0,0
    local writes,logs={},{}
    local svc=new(math.min);svc:offer();assert(svc:accept());svc:advance(0,120)
    local mod=Incident.new({ticks=function()return now end,log=function(s)logs[#logs+1]=s end,on=function()end,
        native=function(id,ped,key,include)
            if id==0x6471F11FF69D8A77 then return "ped"
            elseif id==0xF6740262543ACD06 then return stars
            elseif id==0xC6083B9EAAA46238 then return stars>0 and key==298468673 and 42 or 0xffffffff
            elseif id==0x2BEDDB95C60D4E45 then eq(ped,42);return rawValid
            elseif id==0x6FD10A05F266475D then return seen
            elseif id==0xD7790B74961E7E88 then return 1
            elseif id==0x6CD3654A4EA32D06 then return pursuers
            elseif id==0x37C62CA51CFFFBFF or id==0x7042B9CCAD69C9EC then eq(ped,42);writes[#writes+1]={id,key}
            else error("unexpected native") end
        end},svc,{nativeDispatchIncident=true,nativeCopDispatch=true,nativePursuerCheck=true},function()end)
    mod:poll({free=true});stars=3;now=100;mod:poll({free=false},true)
    eq(mod.held,42);eq(mod.heldKey,298468673);eq(svc.s.phase,"armed");eq(#writes,2);eq(writes[1][2],false);eq(writes[2][2],false)
    pursuers=1;now=700;mod:poll({free=true});eq(svc.s.phase,"cooldown");eq(#writes,4);eq(writes[3][2],true);eq(writes[4][2],true)
end
tests["Real BuckMe phone flow charges once and records ready"]=function() phoneTest(false,true,"realPayment") end
tests["Native-card mode commissions jobs and acknowledges native card without home observer"]=function() phoneTest(false,true,"cardOnly") end
tests["ViceHook mock phone screen, dispatch selection, logo and native card"]=function() phoneTest(false,true) end
tests["Custom native home tile key"]=function() phoneTest(true,true) end
tests["Missing logo keeps app usable"]=function() phoneTest(false,false) end
tests["Native icon survives settings replacement"]=function() phoneTest(true,true,"installedIcon") end
tests["Idle frames avoid game API calls and failed shows are throttled"]=function() phoneTest(false,true,"performance") end
tests["Live bridge starts countdown only on valid matching event and releases at expiry"]=function() phoneTest(false,true,"native") end
tests["Experimental incident dispatch, inventory, shared alarm gate and HUD hiding"]=function() phoneTest(false,true,"incident") end
tests["Direct sighting ends active window immediately"]=function() phoneTest(false,true,"directSight") end
tests["Validated incident can activate before stars"]=function() phoneTest(false,true,"preStars") end
tests["Invalid incident ends timer without stale write"]=function() phoneTest(false,true,"invalid") end
tests["Separate payment transport verifies receipt, rejection, timeout and reload lock"]=function()
    local Payment=require("payment")
    local prefix="p4sc4l:payment:v1:"
    local now,events,writes,token=0,{},0,nil
    local p=Payment.new({on=function(k,f)events[k]=f end,ticks=function()return now end,
        emit=function(k,v)if k==prefix.."request" then writes=writes+1;token=v:match("^(.-)|10000$") end;return true end})
    assert(not p:charge(10000));eq(writes,0)
    events[prefix.."ready"](nil,true)
    local f=new(math.min);f:offer()
    assert(not f:accept(function(amount)return p:charge(amount)end));assert(f.s.paymentPending)
    assert(not f:offer());assert(not new(math.min,f.s):offer());eq(writes,1)
    events[prefix.."result"](nil,{token="stale",status="verified",before=50000,after=40000,receipt=1})
    eq(p:poll(),nil)
    events[prefix.."result"](nil,{token=token,status="verified",before=50000,after=40000,receipt=1})
    eq(p:poll(),"verified");eq(p:poll(),nil)
    p:charge(10000);events[prefix.."result"](nil,{token=token,status="rejected"})
    eq(p:poll(),"rejected")
    p:charge(10000);events[prefix.."result"](nil,{token=token,status="verified",before=50000,after=45000,receipt=1})
    eq(p:poll(),"uncertain");assert(not p.ready)
    events[prefix.."ready"](nil,true);p:charge(10000);now=12001
    eq(p:poll(),"uncertain");eq(writes,4);assert(not p.ready)
end
tests["Countdown mm:ss format and cached layer lifecycle"]=function()
    eq(Countdown.format(300),"05:00");eq(Countdown.format(125.1),"02:06");eq(Countdown.format(59),"00:59");eq(Countdown.format(0),"00:00")
    local begins,frees,draws=0,0,0
    local h=Countdown.new({layer_begin=function(existing)begins=begins+1;return existing or 1 end,
        layer_end=function()end,layer_free=function(id)eq(id,1);frees=frees+1 end,
        draw={rect=function()end,text=function()end,layer=function(id)eq(id,1);draws=draws+1 end}})
    h:draw();eq(draws,0);h:update(120,false);h:draw();eq(draws,1)
    h:update(119.99,false);eq(begins,1);h:update(119,false);eq(begins,2)
    h:update(0,false);h:draw();eq(frees,1);eq(draws,1);h:clear();eq(frees,1)
end
tests["Early scoped spawn guard owns and removes only its handle"]=function()
    local guard=require("spawn_guard")
    local f=new(math.min);buy(f);f:advance(0,120)
    local site,wanted,added,removed,tick=0x147CF385,0,0,0,0
    local game={ticks=function()return tick end,log=function()end,native=function(id,...)
        local args={...}
        if id==0x6471F11FF69D8A77 then return "ped"
        elseif id==0x916768C5DC5526AD then return site
        elseif id==0xF6740262543ACD06 then return wanted
        elseif id==0x6C660BB25792A0F9 then return {x=1,y=2,z=3}
        elseif id==0x55DF89ED587EA8DF then eq(args[2],250.0);added=added+1;return 0
        elseif id==0x797223A4B608AE09 then eq(args[1],0);removed=removed+1
        else error("unexpected native") end
    end}
    local g=guard.new(game,f,{nativeLocalSpawnGuard=true})
    g:poll({free=true},true,false);eq(added,1);assert(g:matches("147CF385"))
    tick=400;g:poll({free=true},true,false);eq(added,1)
    site=0;tick=800;g:poll({free=true},true,false);eq(removed,1)
    site=0x147CF385;wanted=3;tick=1200;g:poll({free=true},true,false);eq(added,1)
    wanted=0;tick=1600;g:poll({free=true},true,false);eq(added,2)
    g:poll({free=true},true,true);eq(removed,2);g:clear("again");eq(removed,2)
end
tests["Dispatch order query frees its temporary itemset on error"]=function()
    local Orders=require("dispatch_orders")
    local destroys,fail=0,false
    local game={native=function(id,...)
        if id==0xCCDFF9A55E50E9F7 then return 42
        elseif id==0x81699B9B6375D40C then if fail then error("failed") end
        elseif id==0x539FE756AA0D1C8A then return 2
        elseif id==0xEFAB646D8ED43960 then destroys=destroys+1
        else error("unexpected") end
    end}
    eq(Orders.count(game,"ped"),2);eq(destroys,1)
    fail=true;eq(Orders.count(game,"ped"),nil);eq(destroys,2)
end
tests["Broken phone registration cannot stop native heartbeats"]=function() phoneTest(false,true,"uiFailure") end
tests["Lazy phone discovery, cached badge, reusable content and no frame-rate focus scan"]=function()
    local App=require("phone_app")
    local shown,open,focus,tick=0,false,123,0
    local reads,tracking,added,badge,alloc,freed,draw,shows=0,0,0,0,0,0,0,0
    local keys={}
    local app
    local api={joaat=function()return 123 end,readIconMarker=function()end,ticks=function()return tick end,log=function()end,
        game_state=function()return {free=not open,phone=open} end,
        phone_app_add=function()added=added+1;return true end,phone_app_remove=function()end,
        phone_app_badge=function()badge=badge+1;return true end,phone_app_shown=function()return shown end,
        phone={is_open=function()tracking=tracking+1;return open end,state=function()reads=reads+1;return {open=open,focused_app=focus}end,
            show=function()shows=shows+1;return true end,hide=function()end},
        layer_begin=function(id)if not id then alloc=alloc+1;id=alloc end;return id end,layer_end=function()draw=draw+1 end,layer_free=function()freed=freed+1 end,
        draw={rect=function()end,text=function()end,image=function()end},pad=function()return {}end,key_down=function(k)return keys[k]end,
        block_input=function()end,block_pad=function()end}
    local function home()app:ui("home","Messages",{{label="Text P4sc4l",action=function()end},{label="Inbox",action=function()end}})end
    app=App.new(api,{},{unlocked=function()return true end,clockAllowed=function()return true end,home=home,onOpen=function()end,decline=function()end})
    app:setBadge(false);app:attach();eq(added,1);eq(badge,1)
    app:setBadge(false);eq(badge,1)
    for i=1,600 do app:poll();app:frame() end
    eq(tracking,0);eq(reads,0);eq(alloc,0)
    shown=1;open=true;app:poll();eq(tracking,1);eq(reads,0)
    app:poll();eq(reads,1);app:poll();eq(alloc,0);eq(shows,0)
    app:select({focused=123,item=0xE15DE0A1,home=true});app:frame();eq(alloc,1);eq(shows,1)
    local before=reads
    for i=1,100 do app:frame() end
    eq(reads,before);eq(alloc,1);eq(shows,1)
    keys.DOWN=true;app:frame();keys.DOWN=false;app:frame();eq(app.cursor,2);eq(alloc,1);eq(shows,1)
    focus=456;app:poll();eq(app.chosen,false)
    app:poll();eq(shows,1);app:unload();eq(freed,1)
end
tests["90–240 new assignments, legacy paid duration and reload"]=function()
    local cfg={};for k,v in pairs(c) do cfg[k]=v end
    cfg.minDelayRealSeconds=90;cfg.maxDelayRealSeconds=240
    for _,rng in ipairs({math.min,math.max}) do
        local f=Core.new(cfg,nil,function()end,rng);buy(f)
        eq(f.s.delay,rng(90,240));f:advance(0,120)
        local restored=Core.new(cfg,f.s,function()end,rng)
        eq(restored:request_dispatch_delay("remote-report"),rng(90,240))
    end
    local old=Core.new(cfg,{phase="armed",scope="dispatch",balance=40000,remaining=0,delay=300},function()end)
    eq(old:request_dispatch_delay("remote-report"),300)
end
tests["Conversation persistence, bounded history, separate contacts and ready dedup"]=function()
    local Chat=require("phone_chat")
    local saved,writes=nil,0
    local io={load=function()return saved end,save=function(v)saved=v;writes=writes+1 end,timestamp=function()return "08:10" end}
    local chat=Chat.new(io)
    eq(writes,0)
    chat:append("p4sc4l","player","Hello");chat:accepted("p4sc4l")
    chat:ready("p4sc4l","Ready");local n=writes
    chat=Chat.new(io);chat:ready("p4sc4l","Ready");eq(writes,n)
    eq(#chat:messages("p4sc4l"),2);eq(chat:preview("p4sc4l").time,"08:10")
    chat:append("other","contact","Separate");eq(#chat:messages("other"),1)
    chat:accepted("p4sc4l");chat:ready("p4sc4l","Ready");eq(#chat:messages("p4sc4l"),3)
    for i=1,100 do chat:append("p4sc4l","player",tostring(i)) end
    eq(#chat:messages("p4sc4l"),80);eq(chat:preview("p4sc4l").text,"100")
end
local count=0
for name,fn in pairs(tests) do fn(); count=count+1; print("PASS "..name) end
print(count.."/"..count.." tests passed")
