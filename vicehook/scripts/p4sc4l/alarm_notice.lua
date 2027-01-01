-- Notify from the actual native report disposition, never from a simulated
-- service phase or from wanted stars. Site type is only known for observed IDs.
local M={}
function M.new(vh,config)
    local banks={}
    for _,site in ipairs(config.bankAlarmSites or {"175C7655"}) do banks[site:upper()]=true end
    local recent={}
    return function(v)
        if type(v)~="table" or type(v.site)~="string" or not v.site:match("^%x%x%x%x%x%x%x%x$") or v.site=="00000000" or type(v.intercepted)~="boolean" then return end
        local state=vh.game_state()
        if not state or state.phone or state.loading or state.menu or state.map or state.paused or state.pause_menu or state.cutscene or state.switching or state.dead or state.not_ready or state.faded_out or state.fading then return end
        local site=v.site:upper()
        local message=(banks[site] and "Bank" or "Robbery").." alarm raised"..(v.intercepted and ", but intercepted" or "")
        local key=site..tostring(v.intercepted)
        local now=vh.ticks();if recent[key] and now-recent[key]<15000 then return end
        recent[key]=now
        vh.notify(message)
        vh.log("P4sc4l alarm notification: "..message.." (site "..site..")")
    end
end
return M
