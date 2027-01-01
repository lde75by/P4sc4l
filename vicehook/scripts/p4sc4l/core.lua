-- Citywide fictional dispatch assignment rules; no direct game writes.
local M = {}
local function whole(v) return type(v)=="number" and v%1==0 end

function M.validate(c)
    assert(type(c)=="table","Missing configuration")
    assert(whole(c.fee) and c.fee>0,"Invalid flat fee")
    for _,pair in ipairs({
        {"minPreparationRealSeconds","maxPreparationRealSeconds"},
        {"minDelayRealSeconds","maxDelayRealSeconds"}
    }) do
        local a,b=c[pair[1]],c[pair[2]]
        assert(whole(a) and whole(b) and a>0 and b>=a,"Invalid "..pair[1])
    end
    assert(c.minDelayRealSeconds>=120 and c.maxDelayRealSeconds<=300,"Delay must be 120–300 seconds")
    assert(whole(c.minPreparationRealSeconds) and c.minPreparationRealSeconds>=60 and c.maxPreparationRealSeconds<=120,"Minimum preparation: 60 gameplay seconds")
    assert(whole(c.cooldownGameMinutes) and c.cooldownGameMinutes>=300,"Minimum cooldown: 300")
    assert(whole(c.previewBalance) and c.previewBalance>=0,"Invalid preview balance")
    assert(c.unlockMode=="Immediate" or c.unlockMode=="Mission","Invalid unlock mode")
    assert(c.experimentalBuckMeDebit==nil or type(c.experimentalBuckMeDebit)=="boolean","Invalid payment setting")
    assert(c.phoneMode==nil or c.phoneMode=="app" or c.phoneMode=="native-card","Invalid phone mode")
    for _,k in ipairs({"nativePursuerCheck","nativeCopDispatch","nativeLocalSpawnGuard","nativeDispatchOrders"}) do assert(c[k]==nil or type(c[k])=="boolean","Invalid "..k) end
    assert(c.bankAlarmSites==nil or type(c.bankAlarmSites)=="table","Invalid bankAlarmSites")
    for _,site in ipairs(c.bankAlarmSites or {}) do assert(type(site)=="string" and site:match("^%x%x%x%x%x%x%x%x$"),"Invalid bank site") end
    assert(type(c.dialogueLanguage)=="string" and c.dialogueLanguage:match("^[%w%-]+$"),"Invalid language")

end

function M.new(c,saved,persist,rng)
    M.validate(c)
    local self={config=c,s=saved or {phase="available",balance=c.previewBalance},quote=nil}
    rng=rng or math.random
    local states={available=true,preparing=true,armed=true,effect=true,cooldown=true}
    assert(states[self.s.phase] and whole(self.s.balance) and self.s.balance>=0,"Invalid preview save")
    if self.s.phase~="available" then
        assert(type(self.s.remaining)=="number" and self.s.remaining>=0,"Invalid timer")
    end
    local migrated=false
    if self.s.phase=="preparing" or self.s.phase=="armed" or self.s.phase=="effect" then
        -- Carry forward paid previews without charging again. A previously active
        -- company window is ended rather than upgraded into a live citywide window.
        assert(whole(self.s.delay) and self.s.delay>=120 and self.s.delay<=300,"Invalid saved assignment")
        if self.s.scope~="dispatch" then
            self.s.company=nil; self.s.location=nil; self.s.scope="dispatch"
            if self.s.phase=="effect" then
                self.s.phase="cooldown";self.s.remaining=c.cooldownGameMinutes;self.s.nativeWindow=nil
            end
            migrated=true
        end
    end
    if self.s.phase=="preparing" then
        self.s.inbox=nil;self.s.unread=nil;self.s.cardPending=nil
        if self.s.preparationClock~="gameplay-seconds" then
            -- Preserve paid assignment; old remaining game minutes are not seconds.
            self.s.remaining=math.max(c.minPreparationRealSeconds,math.min(c.maxPreparationRealSeconds,self.s.preparationRealRemaining or c.minPreparationRealSeconds))
            self.s.preparationRealRemaining=nil;self.s.preparationClock="gameplay-seconds";migrated=true
        end
    end
    function self:save() persist(self.s) end
    if migrated then self:save() end
    function self:offer()
        self.quote=nil
        if self.s.phase~="available" or self.s.paymentPending then return nil,"busy" end
        self.quote={fee=c.fee}
        return self.quote
    end
    function self:accept(charge)
        local q=self.quote;self.quote=nil
        if not q or self.s.phase~="available" or self.s.paymentPending then return false end
        if not charge and self.s.balance<q.fee then return false end
        if charge then
            -- Persist intent before touching game funds. Never retry an
            -- uncertain debit after a reload; operator reconciliation needed.
            self.s.paymentPending=true;self:save()
            local called,ok,reason,uncertain=pcall(charge,q.fee)
            if not called or not ok then
                if called and not uncertain then self.s.paymentPending=nil;self:save() end
                return false,called and reason or "Payment uncertain. Check your balance."
            end
        end
        self.s={phase="preparing",balance=self.s.balance-(charge and 0 or q.fee),scope="dispatch",
            paymentMode=charge and "real" or "preview",
            remaining=rng(c.minPreparationRealSeconds,c.maxPreparationRealSeconds),
            delay=rng(c.minDelayRealSeconds,c.maxDelayRealSeconds),
            preparationClock="gameplay-seconds"}
        self:save()
        return true
    end
    function self:decline() self.quote=nil end

    -- One citywide window; only eligible player-related fictional dispatch
    -- events may activate it. Direct officer sightings are never delayed here.
    function self:request_dispatch_delay(kind)
        local s=self.s
        if kind~="remote-report" or (s.phase~="armed" and s.phase~="effect") then return nil,false end
        if s.phase=="armed" then
            s.phase="effect";s.remaining=s.delay;self:save()
            return s.remaining,true
        end
        if s.remaining>0 then return s.remaining,false end
        return nil,false
    end
    function self:preview_alarm() return self:request_dispatch_delay("remote-report") end
    function self:advance(gameMinutes,realSeconds)
        assert(gameMinutes>=0 and realSeconds>=0,"Clock cannot go backwards")
        local s=self.s
        if s.phase=="preparing" then
            s.remaining=math.max(0,s.remaining-realSeconds)
            if s.remaining==0 then
                s.phase="armed";s.inbox=true;s.unread=true;s.cardPending=true;self:save();return "ready"
            end
        elseif s.phase=="effect" then
            s.remaining=math.max(0,s.remaining-realSeconds)
            if s.remaining==0 then
                self.s={phase="cooldown",balance=s.balance,remaining=c.cooldownGameMinutes,inbox=s.inbox,unread=s.unread,cardPending=s.cardPending}
                self:save();return "effect_finished"
            end
        elseif s.phase=="cooldown" then
            s.remaining=math.max(0,s.remaining-gameMinutes)
            if s.remaining==0 then
                self.s={phase="available",balance=s.balance,inbox=s.inbox,unread=s.unread,cardPending=s.cardPending}
                self:save();return "available"
            end
        end
        return nil
    end
    return self
end
return M
