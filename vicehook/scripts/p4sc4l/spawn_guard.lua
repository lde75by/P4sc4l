-- Optional early, local dispatch spawn restriction using a game-owned handle.
-- No global wanted changes, no entity deletion, no guessed memory writes.
local M={}
local PLAYER=0x6471F11FF69D8A77
local SITE=0x916768C5DC5526AD
local WANTED=0xF6740262543ACD06
local COORDS=0x6C660BB25792A0F9
local ADD=0x55DF89ED587EA8DF
local REMOVE=0x797223A4B608AE09
local function int(v)
    if type(v)~="number" or not math.tointeger(v) then return end
    local x=math.tointeger(v)&0xffffffff
    return x>=0x80000000 and x-0x100000000 or x
end
function M.new(vh,service,config)
    local self={}
    local function call(id,...)
        local ok,v=pcall(vh.native,id,...)
        if ok then return v,true end
        return nil,false
    end
    function self:clear(reason)
        if self.handle==nil then return true end
        local _,ok=call(REMOVE,self.handle)
        if not ok then vh.log("P4sc4l spawn guard: release failed; retry pending");return false end
        vh.log("P4sc4l spawn guard: removed owned handle "..self.handle.." ("..reason..")")
        self.handle,self.site,self.pendingSince=nil,nil,nil
        return true
    end
    function self:poll(state,ready,mission)
        local phase=service.s.phase
        if not ready or mission or config.nativeLocalSpawnGuard~=true or (phase~="armed" and phase~="effect") then self:clear("inactive");return end
        if not state or state.loading or state.switching or state.dead or state.cutscene or state.not_ready or state.faded_out then
            self:clear("session state");return
        end
        if state.paused or state.menu or state.map or state.phone or state.pause_menu or state.fading then return end
        local now=vh.ticks()
        if self.next and now<self.next then return end
        self.next=now+350
        if phase=="effect" then return end -- never move a live restriction
        local ped=call(PLAYER);if not ped then return end
        local site=int(call(SITE,ped,true));local wanted=int(call(WANTED,ped))
        if self.handle~=nil and self.site==site and wanted and wanted>0 then
            -- Keep a pre-registered area briefly while the incident/event
            -- resolves; never create a new block after wanted stars arrive.
            self.pendingSince=self.pendingSince or now
            if now-self.pendingSince<8000 then return end
        end
        self.pendingSince=nil
        if not site or site==0 or wanted~=0 then self:clear("not a clean robbery site");return end
        if self.handle~=nil and self.site==site then return end
        if not self:clear("site changed") then return end
        if self.failureSite==site then return end
        local pos=call(COORDS,ped,false)
        if type(pos)~="table" or type(pos.x)~="number" or type(pos.y)~="number" or type(pos.z)~="number" or pos.x~=pos.x or pos.y~=pos.y or pos.z~=pos.z or math.abs(pos.x)>100000 or math.abs(pos.y)>100000 or math.abs(pos.z)>100000 then return end
        local handle=int(call(ADD,pos,250.0))
        if not handle or handle<0 or handle>65535 then
            self.failureSite=site;vh.log("P4sc4l spawn guard: game refused local spawn restriction");return
        end
        self.handle,self.site=handle,site
        vh.log(string.format("P4sc4l spawn guard: local restriction registered before incident, site=%08X handle=%d (not dispatch confirmation)",site&0xffffffff,handle))
    end
    function self:matches(site)
        return self.handle~=nil and self.site~=nil and (not site or (self.site&0xffffffff)==tonumber(site,16))
    end
    return self
end
return M
