-- Opt-in game checking-account payment. No fallback to cash, memory edits,
-- or retries after an ambiguous debit. Verify exact balance difference.
local M={}
function M.new(vh)
    local self={}
    function self:charge(amount)
        if type(vh.money)~="function" or type(vh.money_add)~="function" then
            return false,"BuckMe debit unavailable.",false
        end
        local ok,before=pcall(vh.money,"checking")
        if not ok or type(before)~="number" or before<amount+1 then
            return false,"Insufficient or unreadable checking balance.",false
        end
        local writeOk,result=pcall(vh.money_add,"checking",-amount)
        local readOk,after=pcall(vh.money,"checking")
        vh.log("P4sc4l payment: debit result="..tostring(writeOk and result or "error").."; balance delta="..tostring(readOk and type(after)=="number" and before-after or "unknown"))
        if writeOk and result==true and readOk and after==before-amount then
            return true,"BuckMe verified.",false
        end
        if writeOk and result==false and readOk and after==before then
            return false,"BuckMe refused the payment. No charge.",false
        end
        return false,"Payment uncertain. Check your balance before retrying.",true
    end
    return self
end
return M
