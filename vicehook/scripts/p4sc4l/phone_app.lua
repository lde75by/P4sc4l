-- Phone presentation only. The runtime injects a narrow UI API and callbacks.
-- No gameplay natives, bridge events, assignment records or state writes here.
local _ENV={type=type,pcall=pcall,tostring=tostring,ipairs=ipairs,math=math,table=table}
local M={}
M.COLORS={bg=0x141C25FF,header=0x1C3340FF,accent=0x58CFACFF,text=0xF5F7FAFF,muted=0xA6B8C6FF,row=0x22313FFF,selected=0x345E59FF}
local COLORS=M.COLORS
function M.wrap(text,max)
    local out={}
    for line in (text.."\n"):gmatch("(.-)\n") do
        local current=""
        for word in line:gmatch("%S+") do
            if #current+#word+1>max and current~="" then out[#out+1]=current;current=word
            else current=current=="" and word or current.." "..word end
        end
        out[#out+1]=current
    end
    return out
end
function M.record(api,draw)
    local layer=api.layer_begin();draw();api.layer_end();return layer
end
local SELECT=0xE15DE0A1
local NAV_KEYS={"UP","DOWN","ENTER","BACK"}
function M.new(api,options,actions)
    local APP=api.joaat("p4sc4l_preview")
    local installed=false
    if options.nativeHomeIcon=="auto" then
        local ok,marker=pcall(api.readIconMarker)
        installed=ok and type(marker)=="string" and marker:match("^66d55e93e992f9eb%s*$")~=nil
    end
    local custom=options.nativeHomeIcon==true or installed
    local ICON=custom and 0x66D55E93E992F9EB or 0x7F76BAFA77B67264
    local self={attached=false,chosen=false,page="home",rows={},cursor=1,body="",dirty=true,
        screenTracking=false,observerReady=false,badge=nil,padWas={},nextAttach=0}
    local function log(message) api.log("P4sc4l perf: "..message) end
    local function timed(label,fn)
        local started=api.ticks();local result=fn();log(label.." "..(api.ticks()-started).." ms");return result
    end
    local function logo()
        if self.logoAttempted then return self.logo end
        self.logoAttempted=true
        if type(api.texture)=="function" then
            local ok,id=pcall(api.texture,"logo.png")
            if ok and type(id)=="number" and id>=0 then self.logo=id end
        end
        return self.logo
    end
    function self:setBadge(unread)
        self.unread=unread==true
        if self.attached and self.badge~=self.unread then
            local ok=api.phone_app_badge(APP,self.unread)
            if ok~=false then self.badge=self.unread end
        end
    end
    function self:attach()
        if options.cardOnly or self.attached or api.ticks()<self.nextAttach or not actions.unlocked() then return end
        local state=api.game_state()
        if not actions.clockAllowed(state) or not (state.free or state.phone) then return end
        self.nextAttach=api.ticks()+5000
        if not timed("app registration",function()return api.phone_app_add(APP,ICON)end) then return end
        self.attached=true;self:setBadge(self.unread)
    end
    function self:show(layer)
        if layer and self.visible~=layer and api.phone.show(layer)==true then self.visible=layer end
    end
    function self:hide()
        if self.visible then api.phone.hide();self.visible=nil end
    end
    function self:ui(name,text,rows,view)
        local unchanged=self.page==name and self.body==text and self.view and view
            and self.view.kind==view.kind and self.view.revision==view.revision
        if unchanged then return end
        if self.page~=name then self.historyOffset=0 end
        self.page,self.body,self.rows,self.cursor,self.dirty,self.view=name,text,rows,1,true,view
        self.optionsCount=#rows
        if view and view.kind=="thread" and #view.messages>0 then
            -- Paging uses the same controller navigation as dialogue replies.
            self.rows[#self.rows+1]={label="Older messages",action=function()
                self.historyOffset=math.min(#view.messages-1,(self.historyOffset or 0)+1);self.dirty=true
            end}
            self.rows[#self.rows+1]={label="Newer messages",action=function()
                self.historyOffset=math.max(0,(self.historyOffset or 0)-1);self.dirty=true
            end}
        end
    end
    local function text(value,x,y,size,color,align) api.draw.text(value,x,y,size,color,align) end
    function self:render()
        local image=logo()
        local layer=api.layer_begin(self.contentLayer)
        if not layer then return end
        self.contentLayer=layer
        local view=self.view or {}
        api.draw.rect(0,0,1,1,COLORS.bg)
        api.draw.rect(0,0,1,0.12,COLORS.header)
        if image~=nil then api.draw.image(image,0.055,0.022,0.16,0.08) end
        text(view.kind=="thread" and (view.name or "P4sc4l") or "P4sc4l",image~=nil and 0.25 or 0.07,0.035,0.048,COLORS.text)
        if view.kind=="list" then
            text("Conversations",0.07,0.15,0.032,COLORS.muted)
            local y=0.22
            for i=math.max(1,self.cursor-3),#self.rows do
                local row=self.rows[i]
                local active=i==self.cursor
                api.draw.rect(0.055,y,0.89,0.125,active and COLORS.selected or COLORS.row)
                if image~=nil and row.avatar=="logo.png" then api.draw.image(image,0.075,y+0.026,0.16,0.08)
                else text(row.initials or "",0.12,y+0.04,0.035,COLORS.accent) end
                text(row.label,0.27,y+0.018,0.035,COLORS.text)
                local preview=row.preview or ""
                if #preview>31 then preview=preview:sub(1,28).."..." end
                text(preview,0.27,y+0.066,0.024,COLORS.muted)
                if row.unread then api.draw.rect(0.90,y+0.02,0.025,0.025,COLORS.accent) end
                if row.time then text(row.time,0.88,y+0.022,0.018,COLORS.muted,2) end
                y=y+0.145
                if y>0.83 then break end
            end
        else
            text(self.body,0.07,0.145,0.024,COLORS.muted)
            local messages=view.messages or {}
            local last=math.max(0,#messages-(self.historyOffset or 0))
            local bottom=0.625
            -- Draw recent messages bottom-up; the history can be paged without
            -- allocating further render layers or scanning the game UI.
            for i=last,1,-1 do
                local m=messages[i]
                local lines=M.wrap(m.text,32)
                local h=0.037*#lines+0.038
                local y=bottom-h
                if y<0.20 then break end
                local outgoing=m.from=="player";local x=outgoing and 0.19 or 0.055
                api.draw.rect(x,y,0.755,h,outgoing and COLORS.selected or COLORS.row)
                for j,line in ipairs(lines) do text(line,x+0.025,y+0.011+(j-1)*0.037,0.027,COLORS.text) end
                text(m.time or "",x+0.725,bottom-0.025,0.018,COLORS.muted,2)
                bottom=y-0.014
            end
            if last==0 then text("No messages yet.",0.07,0.27,0.03,COLORS.muted) end
            local y=0.65
            for i,row in ipairs(self.rows) do
                local lines=M.wrap(row.label,39);local h=math.max(0.047,0.027*#lines+0.012)
                api.draw.rect(0.055,y,0.89,h,i==self.cursor and COLORS.selected or COLORS.row)
                for j,line in ipairs(lines) do text(line,0.075,y+0.006+(j-1)*0.027,0.025,i==self.cursor and COLORS.accent or COLORS.text) end
                y=y+h+0.007
                if y>0.925 then break end
            end
        end
        text("UP/DOWN  ENTER  BACK",0.5,0.96,0.022,COLORS.muted,1)
        api.layer_end();self.dirty=false
        if self.chosen then self:show(layer) end
    end
    function self:close()
        self.chosen=false;self:hide();actions.decline();self.page="home";self.view=nil;self.historyOffset=0
        self.padWas={};self.waitRelease=false
    end
    function self:select(event)
        if not self.attached or type(event)~="table" then return end
        -- Use the actual selection event; no home observer query per frame.
        if event.focused~=APP then
            if self.chosen then self:close() else self:hide() end
            return
        end
        if event.home==false or event.item~=SELECT or self.chosen or not actions.unlocked() then return end
        self.chosen=true;self.waitRelease=true;self.padWas={}
        actions.onOpen();actions.home()
    end
    function self:poll(allowHeavy)
        if options.cardOnly or not self.attached then return end
        if not self.screenTracking then
            if allowHeavy==false then return end
            -- The cheap tile display counter is available on ViceHook 0.38.1.
            -- Wait for the first actual home screen before the costly scan.
            -- Absent/unsupported counter falls back to one staged initialization.
            if type(api.phone_app_shown)=="function" then
                local n=api.phone_app_shown(APP)
                if type(n)=="number" and n==0 then return end
            end
            local state=api.game_state()
            if not actions.clockAllowed(state) then return end
            timed("phone screen tracking (first use)",api.phone.is_open)
            self.screenTracking=true;return
        end
        if not self.observerReady then
            if allowHeavy==false then return end
            local state=api.game_state()
            if not actions.clockAllowed(state) or not (state.phone or api.phone.is_open()) then return end
            timed("phone observer (first use)",api.phone.state)
            self.observerReady=true;return
        end
        -- No overlay exists when another app or the home grid is active.
        if not self.chosen then return end
        if not api.phone.is_open() then
            if self.chosen then self:close() else self:hide() end
            return
        end
        -- One state read per poll while the phone is open, never in on_frame.
        local state=api.phone.state()
        if not state or not state.open or state.focused_app~=APP then
            if self.chosen then self:close() else self:hide() end
            return
        end
        if self.chosen then
            if self.contentLayer and not self.dirty then self:show(self.contentLayer) end
        else
            -- Never paint a custom home-screen title over native apps.
            self:hide()
        end
    end
    function self:frame()
        if not self.chosen then return end
        -- Cheap cached render visibility protects input after phone close.
        -- The full focus query remains on the 150ms poll.
        if not api.phone.is_open() then self:close();return end
        local pad=api.pad() or {}
        local function held(key,p)return api.key_down(key) or pad[p] end
        local input={up=held("UP","up"),down=held("DOWN","down"),accept=held("ENTER","a"),back=held("BACK","b")}
        for _,key in ipairs(NAV_KEYS) do api.block_input(key) end
        api.block_pad("up","down","a","b")
        if self.waitRelease then
            if not input.accept and not input.back then self.waitRelease=false end
        elseif input.up and not self.padWas.up and #self.rows>0 then self.cursor=(self.cursor-2)%#self.rows+1;self.dirty=true
        elseif input.down and not self.padWas.down and #self.rows>0 then self.cursor=self.cursor%#self.rows+1;self.dirty=true
        elseif input.back and not self.padWas.back then
            if self.page=="home" then self:close() else actions.decline();actions.home() end
        elseif input.accept and not self.padWas.accept then
            local selected=self.rows[self.cursor];if selected then selected.action() end
        end
        self.padWas=input
        if self.chosen and self.dirty then self:render() end
    end
    function self:unload()
        self:hide()
        if self.contentLayer then api.layer_free(self.contentLayer);self.contentLayer=nil end
        if self.attached then api.phone_app_remove(APP);self.attached=false end
        self.chosen=false
    end
    return self
end
return M
