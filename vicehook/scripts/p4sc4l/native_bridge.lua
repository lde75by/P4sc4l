-- Event bus adapter to optional P4sc4lAlarm.asi. Native messages are only
-- accepted for this run's token and the current mapped assignment.
local M={}
local Core=require("core")
function M.new(vh,service,config,onChange)
    local self={ready=false,token=nil,sent=false,sequence=0,helloTick=0}
    local function emit(message)
        if type(vh.emit)=="function" then vh.emit("p4sc4l:hook:control",message) end
    end
    function self:clear()
        if self.sent and self.token then emit(self.token.."|D") end
        self.sent=false;self.token=nil
    end
    function self:sync()
        local s=service.s
        local co=service:company(s.company)
        if config.nativeAlarmHook~=true or type(vh.emit)~="function" or
           not co or #co.nativeLocationHashes==0 or #co.nativeLocationHashes>32 or
           (s.phase~="armed" and not(s.phase=="effect" and s.nativeWindow)) then self:clear();return end
        if not self.token then
            self.sequence=self.sequence+1
            self.token=string.format("%d-%d-%d",math.floor(vh.ticks()),self.sequence,math.random(100000,999999))
            vh.emit("p4sc4l:hook:hello",true)
        end
        self.sent=true
        if s.phase=="armed" then
            local hashes={};for _,h in ipairs(co.nativeLocationHashes) do hashes[#hashes+1]=Core.hash_key(h) end
            emit(self.token.."|A|"..s.delay.."|"..table.concat(hashes,"|"))
        else emit(self.token.."|E") end
        -- A plugin reload or a late load can change availability.
        self.helloTick=self.helloTick+1
        if self.helloTick%5==0 then vh.emit("p4sc4l:hook:hello",true) end
    end
    vh.on("p4sc4l:hook:ready",function(_,v) self.ready=v==true end)
    vh.on("p4sc4l:hook:started",function(_,v)
        if config.nativeAlarmHook~=true or type(v)~="table" or v.token~=self.token or not self.sent then return end
        if service.s.phase=="effect" and service.s.nativeWindow then emit(self.token.."|E");return end
        if service.s.phase~="armed" then self:clear();return end
        local _,started=service:request_native_delay(v.hash)
        if not started then self:clear();return end
        service.s.nativeWindow=true;service:save()
        emit(self.token.."|E");onChange("started")
    end)
    vh.on("p4sc4l:hook:finished",function(_,v)
        if type(v)~="table" or v.token~=self.token then return end
        if service.s.phase=="effect" and service.s.nativeWindow then
            service:advance(0,service.s.remaining)
            onChange("finished")
        end
        self:clear()
    end)
    return self
end
return M
