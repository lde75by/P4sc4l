package.path="vicehook/scripts/p4sc4l/?.lua;"..package.path
local Core=require("core")
local AlarmProbe=require("alarm_probe")
local Countdown=require("countdown")
local c={fee=10000,minPreparationGameMinutes=30,maxPreparationGameMinutes=60,
    minDelayRealSeconds=120,maxDelayRealSeconds=300,cooldownGameMinutes=300,
    minPreparationRealSeconds=60,nativeAlarmDiagnostics=true,nativeAlarmHook=true,showAlarmCountdown=true,
    unlockMode="Immediate",dialogueLanguage="en",previewBalance=50000,
    companies={{id="one",name="Demo bank",category="Bank",nativeLocationHashes={"77F7D5B4","12345678"}},
        {id="two",name="Other bank",category="Bank",nativeLocationHashes={"87654321"}},
        {id="three",name="Demo payday",category="Payday",nativeLocationHashes={}}},
    legacyCompanies={["old-bank"]="one"}}
local d={greeting="Where?",quote="{fee} via {currency}",accepted="Accepted",ready="I hacked the comms network. it should take some time until they figure it out",busy="Busy",cooldown="Cooldown",insufficientFunds="Insufficient",declined="Declined",unsupportedTarget="seriously ? don´t waste your time. I sure won´t waste mine. thats not worth the hassle"}
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function new(rng,s) return Core.new(c,s,function() end,rng) end
local function buy(f) assert(f:offer("one")); assert(f:accept()) end
local tests={}
tests["ranges and category filtering"]=function()
    local f=new(function(a,b)return b end)
    eq(#f:companies("Bank"),2); eq(f:offer("jeweler"),nil)
    eq(f:offer("one").fee,10000); assert(f:accept())
    eq(f.s.delay,300); eq(f.s.remaining,60)
end
tests["decline and insufficient funds"]=function()
    local f=new(math.min)
    assert(f:offer("one")); f:decline(); assert(not f:accept()); eq(f.s.balance,50000)
    f.s.balance=9999; assert(f:offer("one")); assert(not f:accept()); eq(f.s.balance,9999)
end
tests["Shared company window, separate clocks and cooldown"]=function()
    local f=new(math.min); buy(f)
    eq(f.s.balance,40000); assert(not f:offer("one")); f:decline()
    f:advance(29,1000); eq(f.s.phase,"preparing")
    eq(f:advance(1,0),"ready"); eq(f.s.phase,"armed")
    f:advance(999,999); eq(f.s.phase,"armed")
    assert(not f:request_native_delay(0x87654321)); assert(not f:request_native_delay(0xDEADBEEF))
    local delay,started=f:request_native_delay(0x0000000277F7D5B4)
    eq(delay,120);assert(started)
    f:advance(1000,50);eq(f.s.phase,"effect")
    delay,started=f:request_native_delay(0x12345678)
    eq(delay,70);eq(started,false)
    eq(f:request_native_delay(0x0000000177F7D5B4),70)
    assert(not f:request_native_delay(0x87654321))
    f:advance(0,69);eq(f.s.phase,"effect")
    eq(f:advance(0,1),"effect_finished"); eq(f.s.phase,"cooldown");assert(not f:request_native_delay(0x12345678))
    f:advance(299,999); eq(f.s.phase,"cooldown")
    eq(f:advance(1,0),"available"); buy(f)
end
tests["reload and minimum cooldown"]=function()
    local f=new(math.min); buy(f); f:advance(10,0)
    local after=new(math.max,f.s); eq(after.s.remaining,20)
    after:advance(20,60); assert(after:preview_alarm("one"))
    eq(after.s.remaining,120); assert(after.s.inbox)
    local bad={}; for k,v in pairs(c) do bad[k]=v end; bad.cooldownGameMinutes=299
    assert(not pcall(Core.validate,bad))
end
local function phoneTest(custom,hasLogo,scenario)
    c.nativeHomeIcon=scenario=="installedIcon" and "auto" or custom
    local timer,poll,frame,unload,events
    local stored,card,registered=nil,nil,false
    local epoch,real,layer=0,0,0
    local phoneOpen,mapOpen=false,false
    local keys={}
    local alarmActive=false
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
        store={get=function(k,default)if k=="p4sc4l_preview_v1" then return stored or default end return default end,
            set=function(_,s)stored=s end},
        money=function(kind)eq(kind,"checking");return 98765 end,
        joaat=function()return 123 end,log=function(message)logs[#logs+1]=message end,notify=function()end,
        phone_app_add=function(_,icon)eq(icon,custom and 0x66D55E93E992F9EB or 0x7F76BAFA77B67264);registered=true;return true end,phone_app_remove=function()registered=false end,
        phone_app_badge=function(_,value)badge=value end,
        phone={selected_app=function()count("phone");return 123 end,is_open=function()count("phone");return phoneOpen end,
            state=function()count("phone");return {open=phoneOpen,focused_app=123} end,
            show=function()count("show");return not showFails end,hide=function()end,
            text=function(sender,message)card=message;return 7 end},
        layer_begin=function(id)if not id then layer=layer+1;id=layer end;drawn={};recorded[id]=drawn;return id end,layer_end=function()end,layer_free=function(id)assert(not freed[id], "double layer free");freed[id]=true end,
        texture=function(name) eq(name,"logo.png"); if hasLogo then return 0 end end,
        draw={rect=function()end,text=function(text)drawn[#drawn+1]=text end,layer=function(id)assert(not freed[id]);count("hud") end,
            image=function(id,x,y,w,h) eq(id,0); assert(math.abs(w-2*h)<0.00001); imageCount=imageCount+1 end},
        pad=function()count("pad");return {} end,key_down=function(k)return keys[k] or false end,
        block_input=function()end,block_pad=function()end,
        game_state=function()count("gameState");return {free=not phoneOpen and not mapOpen,map=mapOpen} end,
        on=function(name,fn)events[name]=fn end,emit=function(name,value)emitted[#emitted+1]={name,value} end,on_frame=function(fn)frame=fn end,
        on_unload=function(fn)unload=fn end,
        every=function(ms,fn)if ms==1000 then timer=fn elseif ms==150 then poll=fn else error("Unexpected timer") end end,native=function(name,hash)
            if name=="CLOCK::VI_GET_CLOCK_EPOCH_SECONDS" then count("clock");return epoch
            elseif name=="STREAMING::VI_IS_ROBBERY_LOCATION_ALARM_ACTIVE" then
                count("alarm");assert(hash==0x77F7D5B4 or hash==0x12345678);return alarmActive end
            error("Unexpected native "..name)
        end,
        game_time=function()count("real");return real end,ticks=function()return real end
    }
    dofile("vicehook/scripts/p4sc4l/main.lua")
    timer(); assert(registered)
    -- Frame callbacks in free roam must not call phone, clock, game-state or input APIs.
    if scenario=="performance" then
        local baseline=calls.phone
        for i=1,600 do frame() end
        eq(calls.phone,baseline); eq(calls.pad,0); eq(calls.show,0)
        for i=1,10 do timer() end
        eq(calls.clock,0); eq(calls.real,0); eq(calls.gameState,0)
        phoneOpen=true; poll(); eq(calls.show,1)
        for i=1,600 do frame() end
        eq(calls.phone,baseline+1); eq(calls.pad,0); eq(calls.show,1)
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
    press("ENTER") -- select category
    if scenario=="refusal" then
        press("DOWN");press("DOWN");press("ENTER")
        assert(table.concat(drawn," "):find(d.unsupportedTarget,1,true))
        eq(stored,nil);press("ENTER") -- back to category
    end
    if scenario=="payday" then press("DOWN") end
    press("ENTER") -- choose banks or payday list
    press("ENTER") -- choose company
    assert(table.concat(drawn," "):find("all branches",1,true))
    assert(table.concat(drawn," "):find("10,000 via BuckMe",1,true))
    press("ENTER") -- accept preview quote after returning from map
    eq(stored.balance,40000)
    eq(stored.phase,"preparing");eq(stored.company,scenario=="payday" and "three" or "one")
    eq(stored.inbox,nil); eq(stored.cardPending,nil)
    -- First tick establishes a fresh baseline; a large game-clock jump must not
    -- deliver early. The actual elapsed game-time minimum is separate.
    epoch=3600; real=1000; timer(); eq(stored.phase,"preparing")
    epoch=7200; real=2000; timer(); eq(stored.phase,"preparing"); eq(stored.inbox,nil)
    for i=1,59 do real=real+1000;timer() end
    eq(stored.phase,"armed")
    if scenario=="payday" then eq(calls.alarm,0) else
        assert(calls.alarm>0)
        alarmActive=true
        for i=1,2 do real=real+1000;timer() end
        local observed=false
        for _,line in ipairs(logs) do if line:find("active=true; observation only",1,true) then observed=true end end
        assert(observed)
        -- A real observed alarm cannot consume a job before a deferral exists.
        eq(stored.phase,"armed")
    end
    eq(calls.hud,0);eq(card,nil); assert(badge) -- phone open: queue card, do not request it prematurely
    phoneOpen=false; frame(); real=real+1000; timer(); eq(card,d.ready)
    assert(not stored.cardPending)
    if scenario=="native" then
        local token
        for _,e in ipairs(emitted) do if e[1]=="p4sc4l:hook:control" then token=e[2]:match("^([^|]+)|A|") or token end end
        assert(token)
        events["p4sc4l:hook:ready"](nil,true)
        events["p4sc4l:hook:started"](nil,{token="stale",hash="77F7D5B4"});eq(stored.phase,"armed")
        events["p4sc4l:hook:started"](nil,{token=token,hash="77F7D5B4"})
        eq(stored.phase,"effect");eq(stored.nativeWindow,true)
        assert(table.concat(drawn," "):find("ALARM IN",1,true))
        local before=stored.remaining;frame();assert(calls.hud>0)
        real=real+1000;timer();eq(stored.remaining,before-1)
        events["p4sc4l:hook:started"](nil,{token=token,hash="12345678"});eq(stored.remaining,before-1)
        for i=1,301 do real=real+1000;timer() end
        eq(stored.phase,"cooldown")
        local found=false;for _,e in ipairs(emitted) do if e[2]==token.."|D" then found=true end end;assert(found)
    else
        open(); press("ENTER"); eq(stored.phase,"effect")
        press("ENTER") -- back to home; test another branch after time advances
        for i=1,5 do real=real+1000;timer() end
        local remaining=stored.remaining
        press("ENTER");eq(stored.remaining,remaining)
        assert(table.concat(drawn," "):find("Timer was not reset.",1,true))
        for i=1,301 do real=real+1000;timer() end
        eq(stored.phase,"cooldown")
    end
    phoneOpen=false;local countBefore=calls.hud;frame();eq(calls.hud,countBefore)
    unload(); assert(not registered)
    if hasLogo then assert(imageCount>0) else eq(imageCount,0) end
    if scenario=="performance" then
        for id=1,layer do assert(freed[id],"unfreed layer "..id) end
    end
    c.nativeHomeIcon=nil
end
tests["ViceHook mock phone screen, company selection, logo and native card"]=function() phoneTest(false,true) end
tests["Custom native home tile key"]=function() phoneTest(true,true) end
tests["Missing logo keeps app usable"]=function() phoneTest(false,false) end
tests["Unsupported company dialogue without charge"]=function() phoneTest(false,true,"refusal") end
tests["Payday company selection"]=function() phoneTest(false,true,"payday") end
tests["Flat fee and eligibility for bank and payday only"]=function()
    for _,rng in ipairs({math.min,math.max}) do
        local f=new(rng)
        eq(#f:companies(),3);eq(#f:companies("HighEndJeweler"),0)
        eq(f:offer("three").fee,10000)
        local invalid,why=f:offer("jeweler")
        eq(invalid,nil);eq(why,"unsupported");assert(not f:accept());eq(f.s.balance,50000)
        eq(f:offer("one").fee,10000);f:decline()
        eq(f:company_for_hash(0x0000000177F7D5B4),"one")
        eq(f:company_for_hash(0x0000000277F7D5B4),"one")
        eq(f:company_for_hash(0xDEADBEEF),nil)
        eq(f:company_for_hash("12345678"),"one")
    end
end
tests["Native read-only observer disables failing hashes and does not spam"]=function()
    local calls,logs=0,{}
    local probe=AlarmProbe.new(function(_,hash)
        calls=calls+1
        if hash==0x77F7D5B4 then error("unavailable") end
        return false
    end,function(line)logs[#logs+1]=line end)
    for i=1,6 do probe:poll(c.companies[1]) end
    eq(calls,4);eq(#logs,2)
end
tests["Duplicate native hash ownership rejected"]=function()
    local bad={};for k,v in pairs(c) do bad[k]=v end
    bad.companies={{id="a",name="A",category="Bank",nativeLocationHashes={"77F7D5B4"}},
        {id="b",name="B",category="Bank",nativeLocationHashes={"77f7d5b4"}}}
    assert(not pcall(Core.validate,bad))
end
tests["Previously paid preview preserves balance and clocks on company migration"]=function()
    local old={phase="effect",balance=32123,remaining=87,delay=120,location="old-bank"}
    local f=new(math.max,old)
    eq(f.s.company,"one");eq(f.s.balance,32123);eq(f.s.remaining,87);eq(f.s.location,nil)
    eq(f:request_native_delay(0x12345678),87)
    local legacy=new(math.min,{phase="armed",balance=20000,location="old-jeweler",remaining=0,delay=120})
    eq(legacy.s.company,"legacy:old-jeweler")
    assert(not legacy:request_native_delay(0x77F7D5B4))
    eq(legacy:preview_alarm(legacy.s.company),120)
end
tests["New job clears old completion and waits on both clocks"]=function()
    local f=new(math.min,{phase="available",balance=50000,inbox=true,unread=true,cardPending=true})
    buy(f);eq(f.s.inbox,nil);eq(f.s.unread,nil);eq(f.s.cardPending,nil)
    f:advance(60,0);eq(f.s.phase,"preparing");eq(f.s.inbox,nil)
    f:advance(0,59);eq(f.s.phase,"preparing")
    eq(f:advance(0,1),"ready");assert(f.s.inbox)
    local legacy=new(math.min,{phase="preparing",balance=20000,location="old-bank",remaining=1,delay=120,inbox=true,unread=true,cardPending=true})
    eq(legacy.s.inbox,nil);eq(legacy.s.cardPending,nil)
    eq(legacy:advance(1,0),nil);eq(legacy.s.phase,"preparing")
end
tests["Native icon survives settings replacement"]=function() phoneTest(true,true,"installedIcon") end
tests["Idle frames avoid game API calls and failed shows are throttled"]=function() phoneTest(false,true,"performance") end
tests["Live bridge starts countdown only on valid matching event and releases at expiry"]=function() phoneTest(false,true,"native") end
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
local count=0
for name,fn in pairs(tests) do fn(); count=count+1; print("PASS "..name) end
print(count.."/"..count.." tests passed")
