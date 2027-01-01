-- Independent game dispatch-order evidence; an empty set is not proof of suppression.
local M={}
local CREATE=0xCCDFF9A55E50E9F7
local FILL=0x81699B9B6375D40C
local SIZE=0x539FE756AA0D1C8A
local DESTROY=0xEFAB646D8ED43960
function M.count(vh,ped)
    local ok,h=pcall(vh.native,CREATE,true)
    if not ok or type(h)~="number" or h<0 or h>0x7fffffff then return nil end
    local read,n=pcall(function()
        vh.native(FILL,ped,h)
        return vh.native(SIZE,h)
    end)
    local freed=pcall(vh.native,DESTROY,h)
    if read and freed and type(n)=="number" and n%1==0 and n>=0 and n<=110 then return n end
end
return M
