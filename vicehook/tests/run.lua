package.path="vicehook/scripts/p4sc4l/?.lua;"..package.path
local Core=require("core")
local c={fee=10000,minPreparationGameMinutes=30,maxPreparationGameMinutes=60,
    minDelayRealSeconds=120,maxDelayRealSeconds=300,cooldownGameMinutes=300,
    minPreparationRealSeconds=60,targetRadius=40,
    unlockMode="Immediate",dialogueLanguage="en",previewBalance=50000,
    locations={{id="one",name="Demo bank",category="Bank",x=10,y=20},{id="two",name="Demo jeweler",category="HighEndJeweler",x=200,y=200},{id="three",name="Demo payday",category="Payday",x=400,y=400}}}
local d={greeting="Where?",quote="{fee} via {currency}",accepted="Accepted",ready="I hacked the comms network. it should take some time until they figure it out",busy="Busy",cooldown="Cooldown",insufficientFunds="Insufficient",declined="Declined",unsupportedTarget="seriously ? don´t waste your time. I sure won´t waste mine. thats not worth the hassle"}
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function new(rng,s) return Core.new(c,s,function() end,rng) end
local function buy(f) assert(f:offer("Bank","one")); assert(f:accept()) end
local tests={}
tests["ranges and category filtering"]=function()
    local f=new(function(a,b)return b end)
    eq(#f:locations("Bank"),1); eq(f:offer("Bank","two"),nil)
    eq(f:offer("Bank","one").fee,10000); assert(f:accept())
    eq(f.s.delay,300); eq(f.s.remaining,60)
end
tests["decline and insufficient funds"]=function()
    local f=new(math.min)
    assert(f:offer("Bank","one")); f:decline(); assert(not f:accept()); eq(f.s.balance,50000)
    f.s.balance=9999; assert(f:offer("Bank","one")); assert(not f:accept()); eq(f.s.balance,9999)
end
tests["single-use and two separate clocks"]=function()
    local f=new(math.min); buy(f)
    eq(f.s.balance,40000); assert(not f:offer("Bank","one")); f:decline()
    f:advance(29,1000); eq(f.s.phase,"preparing")
    eq(f:advance(1,0),"ready"); eq(f.s.phase,"armed")
    f:advance(999,999); eq(f.s.phase,"armed")
    assert(not f:preview_alarm("two")); assert(f:preview_alarm("one")); assert(not f:preview_alarm("one"))
    f:advance(1000,119); eq(f.s.phase,"effect")
    eq(f:advance(0,1),"effect_finished"); eq(f.s.phase,"cooldown")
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
    local keys,point={},nil
    local badCoords=false
    local logs={}
    local badge=false
    local drawn={}
    local imageCount=0
    local calls={phone=0,clock=0,real=0,gameState=0,pad=0,show=0}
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
        marker_add=function()return 4 end,marker_name=function()end,marker_remove=function()end,
        layer_begin=function()layer=layer+1;drawn={};return layer end,layer_end=function()end,layer_free=function(id)assert(not freed[id], "double layer free");freed[id]=true end,
        texture=function(name) eq(name,"logo.png"); if hasLogo then return 0 end end,
        draw={rect=function()end,text=function(text)drawn[#drawn+1]=text end,
            image=function(id,x,y,w,h) eq(id,0); assert(math.abs(w-2*h)<0.00001); imageCount=imageCount+1 end},
        pad=function()count("pad");return {} end,key_down=function(k)return keys[k] or false end,
        block_input=function()end,block_pad=function()end,
        game_state=function()count("gameState");return {free=not phoneOpen and not mapOpen,map=mapOpen} end,
        on=function(name,fn)events[name]=fn end,on_frame=function(fn)frame=fn end,
        on_unload=function(fn)unload=fn end,
        every=function(ms,fn)if ms==1000 then timer=fn elseif ms==150 then poll=fn else error("Unexpected timer") end end,native=function(name)
            if name=="CLOCK::VI_GET_CLOCK_EPOCH_SECONDS" then count("clock");return epoch
            elseif name=="HUD::IS_WAYPOINT_ACTIVE" then return point~=nil
            elseif name=="MAP::_GET_WAYPOINT_COORDS" then if badCoords then error("test failure") end; return point end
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
    if scenario=="stale" then point={x=1,y=2} end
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
    press("ENTER") -- select on map
    phoneOpen=false; frame(); mapOpen=true
    -- Some runtimes run no Lua frames while the pause map is open.
    if scenario~="noMapFrames" then frame() end
    if scenario~="stale" then point={x=10,y=20} end
    if scenario=="readFailure" then badCoords=true end
    if scenario=="noWaypoint" then point=nil end
    if scenario=="jeweler" then point={x=200,y=200} end
    if scenario=="unknownTarget" then point={x=1000,y=1000} end
    mapOpen=false; frame(); open()
    if scenario=="jeweler" or scenario=="unknownTarget" then
        assert(table.concat(drawn," "):find(d.unsupportedTarget,1,true))
        assert(not table.concat(drawn," "):find("Accept preview",1,true))
        press("ENTER") -- rejected waypoint does not charge or start a cooldown.
        eq(stored,nil)
        point={x=10,y=20}; press("ENTER")
    end
    if scenario=="stale" or scenario=="readFailure" or scenario=="noWaypoint" then
        local expected=({stale="point 1.00, 2.00",readFailure="error",noWaypoint="none"})[scenario]
        assert(logs[#logs]:find("waypoint check: "..expected,1,true))
        press("ENTER") -- retry must not spend any funds
        eq(stored,nil)
        badCoords=false; point={x=10,y=20}
        press("ENTER") -- successful retry reaches quote
    end
    assert(table.concat(drawn," "):find("10,000 via BuckMe",1,true))
    press("ENTER") -- accept preview quote after returning from map
    eq(stored.balance,40000)
    eq(stored.phase,"preparing")
    eq(stored.inbox,nil); eq(stored.cardPending,nil)
    -- First tick establishes a fresh baseline; a large game-clock jump must not
    -- deliver early. The actual elapsed game-time minimum is separate.
    epoch=3600; real=1000; timer(); eq(stored.phase,"preparing")
    epoch=7200; real=2000; timer(); eq(stored.phase,"preparing"); eq(stored.inbox,nil)
    for i=1,59 do real=real+1000;timer() end
    eq(stored.phase,"armed")
    eq(card,nil); assert(badge) -- phone open: queue card, do not request it prematurely
    phoneOpen=false; frame(); real=real+1000; timer(); eq(card,d.ready)
    assert(not stored.cardPending)
    open(); press("ENTER"); eq(stored.phase,"effect")
    for i=1,301 do real=real+1000;timer() end
    eq(stored.phase,"cooldown")
    unload(); assert(not registered)
    if hasLogo then assert(imageCount>0) else eq(imageCount,0) end
    if scenario=="performance" then
        for id=1,layer do assert(freed[id],"unfreed layer "..id) end
    end
    c.nativeHomeIcon=nil
end
tests["ViceHook mock phone screen, map, logo and native card"]=function() phoneTest(false,true) end
tests["Custom native home tile key"]=function() phoneTest(true,true) end
tests["Missing logo keeps app usable"]=function() phoneTest(false,false) end
tests["Waypoint detected without map frames"]=function() phoneTest(false,true,"noMapFrames") end
tests["Unchanged waypoint is rejected"]=function() phoneTest(false,true,"stale") end
tests["Native coordinate failure can be retried"]=function() phoneTest(false,true,"readFailure") end
tests["No waypoint is rejected and retry works"]=function() phoneTest(false,true,"noWaypoint") end
tests["Flat fee and eligibility for bank and payday only"]=function()
    for _,rng in ipairs({math.min,math.max}) do
        local f=new(rng)
        eq(#f:locations(),2);eq(#f:locations("HighEndJeweler"),0)
        eq(f:offer("Payday","three").fee,10000)
        local invalid,why=f:offer("HighEndJeweler","two")
        eq(invalid,nil);eq(why,"unsupported");assert(not f:accept());eq(f.s.balance,50000)
        eq(f:offer("Bank","one").fee,10000);f:decline()
        eq(f:target(11,20).id,"one");eq(f:target(420,400).id,"three")
        invalid,why=f:target(210,205);eq(invalid,nil);eq(why,"unsupported")
        invalid,why=f:target(1000,1000);eq(invalid,nil);eq(why,"unknown")
    end
end
tests["Jeweler waypoint shows refusal, then allows a bank quote"]=function() phoneTest(false,true,"jeweler") end
tests["Unknown waypoint shows refusal without payment"]=function() phoneTest(false,true,"unknownTarget") end
tests["New job clears old completion and waits on both clocks"]=function()
    local f=new(math.min,{phase="available",balance=50000,inbox=true,unread=true,cardPending=true})
    buy(f);eq(f.s.inbox,nil);eq(f.s.unread,nil);eq(f.s.cardPending,nil)
    f:advance(60,0);eq(f.s.phase,"preparing");eq(f.s.inbox,nil)
    f:advance(0,59);eq(f.s.phase,"preparing")
    eq(f:advance(0,1),"ready");assert(f.s.inbox)
    local legacy=new(math.min,{phase="preparing",balance=20000,location="one",remaining=1,delay=120,inbox=true,unread=true,cardPending=true})
    eq(legacy.s.inbox,nil);eq(legacy.s.cardPending,nil)
    eq(legacy:advance(1,0),nil);eq(legacy.s.phase,"preparing")
end
tests["Native icon survives settings replacement"]=function() phoneTest(true,true,"installedIcon") end
tests["Idle frames avoid game API calls and failed shows are throttled"]=function() phoneTest(false,true,"performance") end
local count=0
for name,fn in pairs(tests) do fn(); count=count+1; print("PASS "..name) end
print(count.."/"..count.." tests passed")
