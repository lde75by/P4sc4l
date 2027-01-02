-- Isolated, bounded conversation storage; not the gameplay assignment store.
-- The main adapter supplies only dedicated read/write functions and a timestamp.
local _ENV={type=type,ipairs=ipairs,pairs=pairs,table=table,math=math,tostring=tostring}
local M={}
M.contacts={{id="p4sc4l",name="P4sc4l",initials="P4",avatar="logo.png",service="dispatch"}}
local MAX_MESSAGES=80
function M.new(io)
    local self={}
    function self:load()
        if self.data then return end
        local saved=io.load()
        self.data=type(saved)=="table" and saved.version==1 and type(saved.threads)=="table" and saved or {version=1,threads={}}
    end
    function self:thread(id)
        self:load()
        local t=self.data.threads[id]
        if type(t)~="table" or type(t.messages)~="table" then
            t={messages={}};self.data.threads[id]=t
        end
        return t
    end
    function self:save() io.save(self.data) end
    function self:append(id,who,text)
        if type(text)~="string" or text=="" then return end
        local t=self:thread(id)
        t.messages[#t.messages+1]={from=who,text=text,time=io.timestamp()}
        while #t.messages>MAX_MESSAGES do table.remove(t.messages,1) end
        self:save()
    end
    function self:accepted(id)
        local t=self:thread(id);t.awaitingReady=true;self:save()
    end
    function self:ready(id,text)
        local t=self:thread(id)
        -- Rebuild a missing ready message from the old assignment store.
        -- Reopening/reloading the phone must never duplicate it.
        if not t.awaitingReady and t.readyRecorded then return end
        t.awaitingReady=false;t.readyRecorded=true
        self:append(id,"contact",text)
    end
    function self:messages(id) return self:thread(id).messages end
    function self:preview(id)
        local m=self:messages(id);return m[#m]
    end
    return self
end
return M
