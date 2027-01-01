-- Cached HUD layer: record only when the displayed second changes.
local M={}
function M.format(seconds)
    local n=math.max(0,math.ceil(seconds or 0))
    return string.format("%02d:%02d",n//60,n%60)
end
function M.new(vh)
    local self={layer=nil,key=nil}
    function self:clear()
        if self.layer then vh.layer_free(self.layer) end
        self.layer=nil;self.key=nil
    end
    function self:update(seconds,label)
        if not seconds or seconds<=0 then self:clear();return end
        local time=M.format(seconds)
        local key=time..tostring(label)
        if self.key==key then return end
        local layer=vh.layer_begin(self.layer)
        if not layer then return end
        self.layer=layer;self.key=key
        vh.draw.rect(0.405,0.048,0.19,0.092,0x141C25E8)
        vh.draw.rect(0.405,0.048,0.19,0.004,seconds<=30 and 0xF5A753FF or 0x58CFACFF)
        vh.draw.text("P4sc4l | "..(type(label)=="string" and label or "ALARM IN"),0.5,0.059,0.019,0xD4E1E9FF,1)
        vh.draw.text(time,0.5,0.086,0.045,seconds<=30 and 0xF5A753FF or 0xF5F7FAFF,1)
        vh.layer_end()
    end
    function self:draw() if self.layer then vh.draw.layer(self.layer) end end
    return self
end
return M
