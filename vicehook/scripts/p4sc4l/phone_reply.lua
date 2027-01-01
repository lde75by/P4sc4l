-- ViceHook native incoming card with a mod-owned, in-phone reply layer.
-- No native Contacts/WhatUp record is inserted. Only the exact card ID
-- opens a reply session, and a reply is accepted at most once.
local _ENV={type=type,pcall=pcall,tostring=tostring}
local M={}
function M.new(vh,accept,decline)
    local self={}
    function self:clear(cancel)
        local id,layer=self.id,self.layer
        self.id,self.layer,self.opened,self.pending,self.release=nil,nil,nil,nil,nil
        if id and vh.hud and type(vh.hud.clear)=="function" then pcall(vh.hud.clear,id,"card") end
        if layer then vh.layer_free(layer) end
        if cancel then decline() end
    end
    function self:request(text,layer)
        if self.pending or self.id then return false end
        self.pending=text;self.layer=layer;return true
    end
    function self:poll(state)
        if self.id and not self.opened and vh.ticks()-self.sentAt>=30000 then self:clear(true);return end
        if self.pending and state and state.free and not state.phone and not state.loading and not state.menu and not state.map and not state.paused then
            local ok,id=pcall(vh.phone.text,"P4sc4l",self.pending,{seconds=30,layer=self.layer})
            if ok and type(id)=="number" and id>0 then
                self.id=id;self.pending=nil;self.sentAt=vh.ticks()
                vh.log("P4sc4l: reply card queued id="..id)
            else
                self:clear(true);vh.notify("P4sc4l: reply card unavailable; retry request or use app mode.")
            end
        end
    end
    function self:openedCard(v)
        if type(v)~="table" or not self.id or v.id~=self.id or self.opened then return false end
        self.opened=true;self.release=true;self.openedAt=vh.ticks();return true
    end
    function self:frame()
        if not self.opened then return end
        if not vh.phone.is_open() then
            -- Phone state may lag the card event by a render frame.
            if vh.ticks()-self.openedAt>1000 then self:clear(true) end
            return
        end
        local pad=vh.pad() or {}
        local yes=vh.key_down("ENTER") or pad.a
        local no=vh.key_down("BACK") or pad.b
        vh.block_input("ENTER");vh.block_input("BACK");vh.block_pad("a","b")
        if self.release then if not yes and not no then self.release=false end;return end
        if yes and not no then self:clear(false);accept()
        elseif no and not yes then self:clear(true) end
    end
    return self
end
return M
