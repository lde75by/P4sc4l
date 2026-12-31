package.path="vicehook/scripts/p4sc4l/?.lua;"..package.path
local Core=require("core")
local c={minFee=10000,maxFee=15000,minPreparationGameMinutes=30,maxPreparationGameMinutes=60,
    minDelayRealSeconds=120,maxDelayRealSeconds=300,cooldownGameMinutes=300,
    unlockMode="Immediate",dialogueLanguage="en",previewBalance=50000,
    locations={{id="one",name="Demo bank",category="Bank"},{id="two",name="Demo jeweler",category="HighEndJeweler"}}}
local d={greeting="Where?",quote="{fee} via {currency}",accepted="Accepted",ready="I hacked the comms network. it should take some time until they figure it out",busy="Busy",cooldown="Cooldown",insufficientFunds="Insufficient",declined="Declined"}
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function new(rng,s) return Core.new(c,s,function() end,rng) end
local function buy(f) assert(f:offer("Bank","one")); assert(f:accept()) end
local tests={}
tests["ranges and category filtering"]=function()
    local f=new(function(a,b)return b end)
    eq(#f:locations("Bank"),1); eq(f:offer("Bank","two"),nil)
    eq(f:offer("Bank","one").fee,15000); assert(f:accept())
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
    after:advance(20,0); assert(after:preview_alarm("one"))
    eq(after.s.remaining,120); assert(after.s.inbox)
    local bad={}; for k,v in pairs(c) do bad[k]=v end; bad.cooldownGameMinutes=299
    assert(not pcall(Core.validate,bad))
end
tests["ViceHook mock phone lifecycle"]=function()
    local timer,frame,unload,events,hotkey
    local stored,card,alert,selected,registered=nil,nil,nil,0,false
    local epoch,real=0,0
    events={}
    vh={
        json={decode=function(x) if x=="settings.json" then return c else return d end end},
        read_file=function(name)return name end,
        store={get=function(k,default)if k=="p4sc4l_preview_v1" then return stored or default end return default end,
            set=function(_,s)stored=s end},
        joaat=function()return 123 end,log=function()end,notify=function()end,
        phone_app_add=function()registered=true;return true end,phone_app_remove=function()registered=false end,
        phone={selected_app=function()return 123 end,is_open=function()return false end,show=function()return true end,hide=function()end,
            text=function(sender,message)card=message;return 7 end},
        marker_add=function()return 4 end,marker_name=function()end,marker_remove=function()end,
        layer_begin=function()return 1 end,layer_end=function()end,layer_free=function()end,
        draw={rect=function()end,text=function()end},
        alert={open=function(_,body,buttons)alert={body=body,buttons=buttons};return 1 end,
            close=function()alert=nil end,poll=function()local v=selected;selected=0;return v end},
        on=function(name,fn)events[name]=fn end,on_frame=function(fn)frame=fn end,
        on_unload=function(fn)unload=fn end,hotkey=function(_,fn)hotkey=fn end,
        every=function(_,fn)timer=fn end,native=function(name)eq(name,"CLOCK::VI_GET_CLOCK_EPOCH_SECONDS");return epoch end,
        game_time=function()return real end
    }
    dofile("vicehook/scripts/p4sc4l/main.lua")
    timer(); assert(registered)
    events.phone_select(nil,{focused=123,item=0xE15DE0A1}); eq(alert.buttons[1],"Call")
    local function choose(n)selected=n;frame()end
    choose(1); eq(alert.buttons[1],"Banks"); choose(1); choose(1)
    assert(alert.body:find("No actual GTA money",1,true)); choose(1)
    eq(stored.phase,"preparing")
    epoch=3600; real=1000; timer(); eq(stored.phase,"armed"); eq(card,d.ready)
    hotkey(); choose(1); eq(stored.phase,"effect")
    for i=1,301 do real=real+1000; timer() end
    eq(stored.phase,"cooldown")
    unload(); assert(not registered)
end
local count=0
for name,fn in pairs(tests) do fn(); count=count+1; print("PASS "..name) end
print(count.."/"..count.." tests passed")
