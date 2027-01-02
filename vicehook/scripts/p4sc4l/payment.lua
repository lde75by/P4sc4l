-- Separate async payment transport. Native payment never controls dispatch.
local M={}
function M.new(vh)
    local self={ready=false,seq=0}
    local prefix="p4sc4l:payment:v1:"
    vh.on(prefix.."ready",function(_,v) self.ready=v==true end)
    vh.on(prefix.."result",function(_,v)
        local p=self.pending
        if p and not p.result and type(v)=="table" and v.token==p.token then p.result=v end
    end)
    function self:probe() pcall(vh.emit,prefix.."hello",true) end
    function self:charge(amount)
        if not self.ready or self.pending or amount~=10000 then
            return false,"BuckMe payment extension unavailable. No charge.",false
        end
        self.seq=self.seq+1
        local now=vh.ticks()
        local token=("%d-%d"):format(math.floor(now),self.seq)
        self.pending={token=token,fee=amount,started=now}
        -- Core has already persisted the intent. Even an ambiguous emit must
        -- not be retried; its native callback may have received the request.
        pcall(vh.emit,prefix.."request",token.."|"..amount)
        return false,"Payment submitted. Waiting for BuckMe confirmation.",true
    end
    function self:poll()
        local p=self.pending
        if not p then return end
        local v=p.result
        local now=vh.ticks()
        if not v and now>=p.started and now-p.started<12000 then return end
        self.pending=nil
        if v and v.status=="verified" and type(v.before)=="number" and type(v.after)=="number"
            and v.before-v.after==p.fee and v.after>=1 and type(v.receipt)=="number" then
            return "verified","BuckMe verified.",p.fee
        end
        if v and v.status=="rejected" then return "rejected","BuckMe refused the payment. No charge.",p.fee end
        self.ready=false
        return "uncertain","Payment uncertain. Check your BuckMe balance. Do not retry.",p.fee
    end
    return self
end
return M
