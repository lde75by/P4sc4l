-- Read-only native integration. A positive observation is too late to defer
-- the call, so it must not consume the assignment or start the window.
local Core=require("core")
local M={}
function M.new(native,log)
    local self={company=nil,index=0,seen={},failed={}}
    function self:poll(company)
        if not company then self.company=nil;return end
        if self.company~=company.id then
            self.company=company.id;self.index=0;self.seen={};self.failed={}
        end
        local hashes=company.nativeLocationHashes
        if #hashes==0 then return end
        -- At most one read per timer tick regardless of branch count.
        self.index=self.index%#hashes+1
        local key=Core.hash_key(hashes[self.index])
        if self.failed[key] then return end
        local ok,value,why=pcall(native,"STREAMING::VI_IS_ROBBERY_LOCATION_ALARM_ACTIVE",tonumber(key,16))
        if not ok or (value~=true and value~=false and value~=0 and value~=1) then
            self.failed[key]=true
            log("P4sc4l: native alarm probe unavailable for "..company.name.." / "..key..": "..tostring(ok and (why or value) or value))
            return
        end
        local active=value==true or value==1
        if self.seen[key]~=active then
            log("P4sc4l: native alarm observed "..company.name.." / "..key.." active="..tostring(active).."; observation only, no delay applied.")
            self.seen[key]=active
        end
    end
    return self
end
return M
