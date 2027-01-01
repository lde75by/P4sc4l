-- Event bus adapter to optional P4sc4lAlarm.asi. Native messages are only
-- accepted for this run's token and the current dispatch assignment.
local M={}
function M.new(vh,service,config,onChange)
    local self={ready=false,incidentReady=false,spawnReady=false,token=nil,sent=false,sequence=0,helloTick=0,armedAck=false}
    local function emit(message)
        if type(vh.emit)=="function" then
            local ok=vh.emit("p4sc4l:dispatch:v8:control",message)
            if ok==false and not self.sendFailed then vh.log("P4sc4l bridge: event send failed");self.sendFailed=true end
        end
    end
    function self:clear()
        local token=self.sent and self.token
        self.sent=false;self.token=nil;self.armedAck=false
        if token then emit(token.."|D") end
    end
    function self:probe()
        if type(vh.emit)=="function" then vh.emit("p4sc4l:dispatch:v8:hello",true) end
    end
    function self:sync()
        local s=service.s
        if (config.nativeAlarmHook~=true and config.nativeDispatchIncident~=true) or type(vh.emit)~="function" or
           (s.phase~="armed" and not(s.phase=="effect" and (s.nativeWindow or s.source=="local-block"))) then self:clear();return end
        if not self.token then
            self.sequence=self.sequence+1
            self.token=string.format("%d-%d-%d",math.floor(vh.ticks()),self.sequence,math.random(100000,999999))
            vh.emit("p4sc4l:dispatch:v8:hello",true)
            vh.log("P4sc4l bridge: arming token "..self.token)
        end
        self.sent=true
        if s.phase=="armed" then
            if config.nativeAlarmHook==true then emit(self.token.."|A|"..s.delay) end
        else
            -- Keep the robbery gate armed even when the incident route started first.
            if config.nativeAlarmHook==true then emit(self.token.."|A|"..s.delay) end
            emit(self.token.."|E")
        end
        -- A plugin reload or a late load can change availability.
        self.helloTick=self.helloTick+1
        if self.helloTick%5==0 then vh.emit("p4sc4l:dispatch:v8:hello",true) end
    end
    vh.on("p4sc4l:dispatch:v8:ready",function(_,v)
        local ready=v==true
        if ready~=self.ready or not self.helloSeen then vh.log("P4sc4l bridge: native ready="..tostring(ready));self.helloSeen=true end
        self.ready=ready
    end)
    vh.on("p4sc4l:dispatch:v8:incident-ready",function(_,v)
        self.incidentReady=v==true; if not self.incidentSeen then vh.log("P4sc4l bridge: incident API present="..tostring(self.incidentReady));self.incidentSeen=true end
    end)
    vh.on("p4sc4l:dispatch:v8:spawn-ready",function(_,v) self.spawnReady=v==true end)
    vh.on("p4sc4l:dispatch:v8:armed",function(_,v)
        if type(v)=="table" and v.token==self.token and not self.armedAck then self.armedAck=true;vh.log("P4sc4l bridge: native arm acknowledged") end
    end)
    vh.on("p4sc4l:dispatch:v8:started",function(_,v)
        if config.nativeAlarmHook~=true or type(v)~="table" or v.token~=self.token or not self.sent then return end
        if service.s.phase=="effect" and service.s.nativeWindow then emit(self.token.."|E");return end
        if service.s.phase=="effect" and service.s.source=="local-block" and v.kind=="robbery-report" then
            if not service.s.alarmBypassed then service.s.nativeWindow=true;service.s.source="robbery";service:save();onChange("updated") end
            emit(self.token.."|E");return
        end
        if service.s.phase~="armed" then self:clear();return end
        if v.kind~="robbery-report" then return end
        local _,started=service:request_dispatch_delay("remote-report")
        if not started then self:clear();return end
        service.s.nativeWindow=true;service.s.source="robbery";service:save()
        emit(self.token.."|E");onChange("started")
    end)
    vh.on("p4sc4l:dispatch:v8:finished",function(_,v)
        if type(v)~="table" or v.token~=self.token then return end
        vh.log("P4sc4l bridge: native gate released: "..tostring(v.reason))
        if service.s.phase=="effect" and (service.s.nativeWindow or service.s.source=="local-block") then
            service:advance(0,service.s.remaining)
            onChange("finished")
        end
        self:clear()
    end)
    return self
end
return M
