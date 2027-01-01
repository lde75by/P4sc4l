-- Offline game incident adapter. NativeDB 1.0.2.1: unnamed IDs can return raw cells.
local M={}
local Orders=require("dispatch_orders")
local PLAYER=0x6471F11FF69D8A77
local WANTED=0xF6740262543ACD06
local INCIDENT=0xC6083B9EAAA46238
local SEEN=0x6FD10A05F266475D
local DISPATCH=0x37C62CA51CFFFBFF
local DISPATCH_COPS=0x7042B9CCAD69C9EC
local VALID=0x2BEDDB95C60D4E45
local WITNESSES=0xD7790B74961E7E88
local PURSUERS=0x6CD3654A4EA32D06
-- 0/current law is preferred. The second key is observed in game scripts
-- for wanted aftermath. Alternate lookup is read-only and independently validated.
local KEYS={0,298468673,1}
local function int32(x)
    if type(x)~="number" or not math.tointeger(x) then return nil end
    local low=math.tointeger(x)&0xffffffff
    return low>=0x80000000 and low-0x100000000 or low
end
local function flag(x)
    if type(x)=="boolean" then return x end
    if x==0 then return false elseif x==1 then return true end
    return nil
end
M.int32=int32;M.flag=flag
function M.new(vh,service,config,onChange,spawnGuard)
    local self={clean=false,held=nil,failed=false,mission=false,last=nil,blocked=nil,logTimes={},lastProbe=0,policeActive=false}
    local function log(s)
        local now=vh.ticks();local last=self.logTimes[s]
        if not last or now-last>=5000 then vh.log("P4sc4l dispatch: "..s);self.logTimes[s]=now end
    end
    local function call(id,...)
        local ok,value=pcall(vh.native,id,...)
        if not ok then log("native error "..string.format("%X",id)..": "..tostring(value)) end
        return ok,value
    end
    local function current(detailed)
        local ok,ped=call(PLAYER);if not ok or not ped then return end
        local ok2,raw=call(WANTED,ped);local stars=ok2 and int32(raw)
        if not stars or stars<0 or stars>6 then log("wanted getter unreadable: "..tostring(raw));return end
        local now=vh.ticks()
        local wide=stars>0 or detailed or not self.nextWide or now>=self.nextWide
        if wide then self.nextWide=now+1000 end
        local keys=self.held and {self.heldKey} or (wide and KEYS or {0})
        local detail={};local readable=false
        for _,key in ipairs(keys) do
            local ok3,value=call(INCIDENT,ped,key,false)
            local id=ok3 and int32(value)
            if id~=nil and id~=false then readable=true end
            if id and id>=0 then
                local validOk,rawValid=call(VALID,id,false)
                local valid=validOk and flag(rawValid)
                detail[#detail+1]=tostring(key)..":"..tostring(id).."/valid="..tostring(rawValid)
                if valid==true then
                    if detailed or id~=self.last then log("incident lookup key="..key.." id="..id.." wanted="..stars.." valid="..tostring(rawValid)) end
                    return id,stars,ped,key
                end
            else detail[#detail+1]=tostring(key)..":"..tostring(value) end
        end
        if stars>0 and (detailed or vh.ticks()-self.lastProbe>=1000) then
            self.lastProbe=vh.ticks();log("wanted="..stars.." no validated incident; raw "..table.concat(detail,","))
        end
        if not readable then return end
        return -1,stars,ped
    end
    function self:restore(reason)
        if not self.held then return true end
        local id=self.held
        local now,stars=current(false)
        if now==nil then log("restore pending: current incident unreadable");return false end
        if now==id then
            local ok=call(DISPATCH,id,true)
            if self.copsHeld then ok=call(DISPATCH_COPS,id,true) and ok end
            if not ok then return false end
            log("dispatch restore requested for incident "..id.." ("..reason..")")
        else log("incident ended/changed; no stale write ("..reason..")") end
        self.held=nil;self.heldKey=nil;self.copsHeld=nil;self.pendingUntil=nil;self.policeActive=false;return true
    end
    local function finish(reason)
        if service.s.phase=="effect" and (service.s.source=="incident" or service.s.source=="local-block" or self.held) then
            service:advance(0,service.s.remaining);log("dispatch window ended: "..reason);onChange("finished")
        end
    end
    local function consume(reason)
        if service.s.phase=="armed" then
            service:request_dispatch_delay("remote-report")
        end
        if service.s.phase=="effect" then
            service:advance(0,service.s.remaining)
            log("protection ended: "..reason);onChange("finished")
        end
        if spawnGuard then spawnGuard:clear(reason) end
    end
    local function unavailable(state)
        if not state then return "missing state" end
        for _,k in ipairs({"loading","faded_out","fading","switching","dead","cutscene","not_ready","paused","pause_menu","map","menu"}) do if state[k] then return k end end
    end
    function self:reset(reason)
        finish(reason);self.pendingRestore=reason;self.clean=false;self.last=nil;self.blocked=nil
    end
    function self:poll(state,urgent)
        local phase=service.s.phase
        if not self.held and not self.pendingRestore and phase~="armed" and phase~="effect" then return end
        local blocked=unavailable(state)
        if blocked then
            if urgent then log("wanted event during blocked state: "..blocked) end
            if blocked~=self.lastBlocked then log("state suspended: "..blocked.."; held="..tostring(self.held));self.lastBlocked=blocked end
            if state and (state.dead or state.switching) then self:reset(blocked) end
            return
        end
        if self.lastBlocked then log("state resumed: "..self.lastBlocked);self.lastBlocked=nil end
        if self.pendingRestore then if not self:restore(self.pendingRestore) then return end;self.pendingRestore=nil end
        if config.nativeDispatchIncident~=true or self.mission or self.failed or (phase~="armed" and phase~="effect") then
            if self.held then finish("inactive or unavailable") end
            self:restore("inactive");self.clean=false;self.last=nil;return
        end
        local id,stars,ped,key=current(urgent)
        if id==nil then if self.held then finish("incident unreadable");self.pendingRestore="incident unreadable" end;return end
        local tick=vh.ticks()
        if id>=0 and (id~=self.last or not self.witnessTick or tick-self.witnessTick>=1000) then
            self.witnessTick=tick
            local ok,witness=call(WITNESSES,ped);local w=ok and flag(witness)
            if w~=self.lastWitness then log("civilian witnesses active="..tostring(w));self.lastWitness=w end
        end
        if id~=self.last or stars~=self.lastStars then log("wanted="..stars.." incident="..id);self.last=id;self.lastStars=stars end
        if self.held and self.held~=id then finish("incident changed");self:restore("incident changed");self.clean=false;return end
        if id<0 and stars==0 then self.clean=true;self.blocked=nil;self.lastWitness=nil;self.policeActive=false;return end
        -- A real pursuer count is the engine's own signal, not a guessed arrival time.
        if config.nativePursuerCheck==true and (stars>0 or id>=0) and (not self.pursuerTick or urgent or tick-self.pursuerTick>=500) then
            self.pursuerTick=tick;local pok,praw=call(PURSUERS,ped);local n=pok and int32(praw)
            if n and n>=0 and n<=255 then
                if n~=self.lastPursuers then log("law pursuers="..n);self.lastPursuers=n end
                if n>0 then self.policeActive=true;consume("law pursuers already active");self:restore("law pursuers already active");if id>=0 then self.blocked=id end;return end
            else log("law pursuer count unavailable: "..tostring(praw)) end
        end
        -- Orders can exist while pursuer count is still zero. Check the actual
        -- dispatched-ped itemset, independently of stars or setter success.
        if config.nativeDispatchOrders==true and id>=0 and (not self.orderTick or urgent or tick-self.orderTick>=1000) then
            self.orderTick=tick
            local count=Orders.count(vh,ped)
            if count~=self.lastOrders or not self.ordersSeen then
                self.ordersSeen=true;self.lastOrders=count;log("game dispatch orders="..tostring(count))
            end
            if count and count>0 then
                self.policeActive=true;self.blocked=id
                consume("game already assigned police");self:restore("game already assigned police");return
            end
        end
        if id<0 or (not self.clean and not self.held) or self.blocked==id then return end
        local ok,rawSeen=call(SEEN,id,false);local seen=ok and flag(rawSeen)
        if not ok or flag(rawSeen)==nil then
            log("sighting state unreadable: "..tostring(rawSeen));if self.held then finish("sighting state unavailable");self:restore("sighting state unavailable") end;return
        end
        if seen then
            if self.held or service.s.phase=="effect" then consume("direct police sighting") end;self:restore("direct police sighting");self.blocked=id;self.clean=false;self.policeActive=true
            log("direct sighting; dispatch untouched for incident "..id);return
        end
        if self.held then
            if self.pendingUntil and tick>=self.pendingUntil and service.s.phase=="armed" then
                self.pendingUntil=nil;consume("no native interception acknowledged");self:restore("unconfirmed interception")
            end
            return
        end
        -- The wanted event can run during an interaction, so do not insist on
        -- the free-roam flag. Explicit blocked states and mission checks above still apply.
        if not call(DISPATCH,id,false) then self.failed=true;return end
        self.held=id;self.heldKey=key
        if config.nativeCopDispatch==true then self.copsHeld=call(DISPATCH_COPS,id,false) end
        log("experimental dispatch delay requested for incident "..id.."; cops gate="..tostring(self.copsHeld==true).."; stars remain")
        if service.s.phase=="armed" and spawnGuard and spawnGuard:matches() then
            -- A registered spawn restriction is not proof of delayed dispatch.
            -- Run its bounded lifetime internally, with no countdown until a
            -- real robbery report is held by the native detour.
            service:request_dispatch_delay("remote-report")
            service.s.nativeWindow=false;service.s.source="local-block";service:save()
            onChange("started")
        elseif service.s.phase=="effect" then
            -- Never overwrite confirmed native robbery interception evidence.
            onChange("updated")
        elseif service.s.phase=="armed" then
            -- No actual protection was confirmed; do not sell a false timer.
            self.pendingUntil=tick+8000
            log("waiting for real alarm interception; no countdown")
        end
    end
    vh.on("mission_started",function() self.mission=true;self:reset("mission started") end)
    vh.on("mission_ended",function() self.mission=false;self.clean=false end)
    vh.on("player_died",function() self:reset("player died") end)
    vh.on("player_spawned",function() self:reset("player spawned") end)
    return self
end
return M
