-- Experimental in-game incident-level dispatch adapter. Uses only documented
-- ViceHook native IDs for the player's own newly created wanted incident.
-- It does not erase stars, change police AI or alter other incidents.
local M={}
local PLAYER=0x6471F11FF69D8A77
local WANTED=0xF6740262543ACD06
local INCIDENT=0xC6083B9EAAA46238
local SEEN=0x6FD10A05F266475D
local DISPATCH=0x37C62CA51CFFFBFF
local VALID=0x2BEDDB95C60D4E45
local WITNESSES=0xD7790B74961E7E88
function M.new(vh,service,config,onChange)
    local self={clean=false,held=nil,failed=false,mission=false,last=nil,blocked=nil,logTimes={}}
    local function log(s)
        local now=vh.ticks();local last=self.logTimes[s]
        if not last or now-last>=5000 then vh.log("P4sc4l dispatch: "..s);self.logTimes[s]=now end
    end
    local function call(id,...)
        local ok,value=pcall(vh.native,id,...)
        if not ok then log("native error: "..tostring(value));self.failed=true end
        return ok,value
    end
    local function current()
        local ok,ped=call(PLAYER);if not ok or not ped then return end
        local ok2,stars=call(WANTED,ped);if not ok2 or type(stars)~="number" then return end
        -- A valid incident can exist before its stars are visible. Never
        -- treat an unvalidated or stale ID as a new player incident.
        local ok3,id=call(INCIDENT,ped,0,false)
        if not ok3 or type(id)~="number" or id%1~=0 then return end
        if id<=0 then return -1,stars,ped end
        local validOk,valid=call(VALID,id,false)
        if not validOk or type(valid)~="boolean" then return end
        if not valid then return -1,stars,ped end
        return id,stars,ped
    end
    function self:restore(reason)
        if not self.held then return true end
        local id=self.held
        -- An incident ID may be recycled. Only touch it if the current player
        -- still owns the same active incident. Ended incidents need no restore.
        local now,stars=current()
        if now==nil then log("restore pending: current incident unreadable");return false end
        if now==id then
            if not call(DISPATCH,id,true) then return false end
            log("dispatch restore requested for incident "..id.." ("..reason..")")
        else log("incident ended/changed; no stale write ("..reason..")") end
        self.held=nil;return true
    end
    local function finish(reason)
        if service.s.phase=="effect" and (service.s.nativeWindow or self.held) then
            service:advance(0,service.s.remaining)
            log("dispatch window ended: "..reason)
            onChange("finished")
        end
    end
    local function unavailable(state)
        if not state then return "missing state" end
        local flags={}
        for _,k in ipairs({"loading","faded_out","fading","switching","dead","cutscene","not_ready","paused","pause_menu","map","menu"}) do
            if state[k] then flags[#flags+1]=k end
        end
        return #flags>0 and table.concat(flags,",") or nil
    end
    function self:reset(reason)
        finish(reason)
        self.pendingRestore=reason;self.clean=false;self.last=nil;self.blocked=nil
    end
    function self:poll(state)
        local phase=service.s.phase
        local blocked=unavailable(state)
        if blocked then
            if blocked~=self.lastBlocked then
                log("state suspended: "..blocked.."; held="..tostring(self.held))
                self.lastBlocked=blocked
            end
            if state and (state.dead or state.switching) then self:reset(blocked) end
            return -- inventory/menu/fade are not evidence of dispatch restoration
        end
        if self.lastBlocked then log("state resumed: "..self.lastBlocked);self.lastBlocked=nil end
        if self.pendingRestore then
            if not self:restore(self.pendingRestore) then return end
            self.pendingRestore=nil
        end
        if config.nativeDispatchIncident~=true or self.mission or self.failed or (phase~="armed" and phase~="effect") then
            if self.held or self.mission or self.failed then finish("inactive or unavailable") end
            self:restore("inactive");self.clean=false;self.last=nil;return
        end
        local id,stars,ped=current()
        if id==nil then
            if self.held then finish("incident unreadable");self.pendingRestore="incident unreadable" end
            return
        end
        -- A civilian witness is a remote-report signal, not a police sighting.
        -- Sample only on transitions / at most once per second; diagnostic only.
        local tick=vh.ticks()
        if id>0 and (id~=self.last or not self.witnessTick or tick-self.witnessTick>=1000) then
            self.witnessTick=tick
            local ok,witness=pcall(vh.native,WITNESSES,ped)
            if ok and type(witness)=="boolean" and witness~=self.lastWitness then
                log("civilian witnesses active="..tostring(witness));self.lastWitness=witness
            end
        end
        if id~=self.last then log("wanted="..stars.." incident="..id);self.last=id end
        if self.held and self.held~=id then finish("incident changed");self:restore("incident changed");self.clean=false;return end
        if id<0 and stars==0 then self.clean=true;self.blocked=nil;self.lastWitness=nil;return end
        if id<0 or (not self.clean and not self.held) or self.blocked==id then return end
        local ok,seen=call(SEEN,id,false)
        if not ok or type(seen)~="boolean" then
            if self.held then finish("sighting state unavailable");self:restore("sighting state unavailable") end
            return
        end
        if seen then
            finish("direct police sighting");self:restore("direct police sighting");self.blocked=id;self.clean=false
            log("direct sighting; dispatch untouched for incident "..id);return
        end
        if self.held then return end
        if state.free~=true then return end
        if not call(DISPATCH,id,false) then return end
        self.held=id;log("experimental dispatch delay requested for incident "..id.."; stars remain")
        local _,started=service:request_dispatch_delay("remote-report")
        if started then
            service.s.nativeWindow=true;service.s.source="incident";service:save();onChange("started")
        end
    end
    vh.on("mission_started",function() self.mission=true;self:reset("mission started") end)
    vh.on("mission_ended",function() self.mission=false;self.clean=false end)
    vh.on("player_died",function() self:reset("player died") end)
    vh.on("player_spawned",function() self:reset("player spawned") end)
    return self
end
return M
