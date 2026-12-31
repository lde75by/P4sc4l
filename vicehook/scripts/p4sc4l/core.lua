-- Original company-wide assignment rules; no direct game writes.
local M = {}
M.categories = {"Bank", "Payday"}
local supported = {Bank=true, Payday=true}
local function whole(v) return type(v)=="number" and v%1==0 end

-- The game trace showed differing high words for the same uint location ID.
function M.hash_key(value)
    if type(value)=="string" then
        local hex=value:gsub("^0[xX]","")
        if #hex~=8 or not hex:match("^%x+$") then return nil end
        value=tonumber(hex,16)
    end
    if not whole(value) or math.type(value)~="integer" then return nil end
    local low=value & 0xFFFFFFFF
    return low~=0 and string.format("%08X",low) or nil
end

function M.validate(c)
    assert(type(c)=="table","Missing configuration")
    assert(whole(c.fee) and c.fee>0,"Invalid flat fee")
    for _,pair in ipairs({
        {"minPreparationGameMinutes","maxPreparationGameMinutes"},
        {"minDelayRealSeconds","maxDelayRealSeconds"}
    }) do
        local a,b=c[pair[1]],c[pair[2]]
        assert(whole(a) and whole(b) and a>0 and b>=a,"Invalid "..pair[1])
    end
    assert(c.minDelayRealSeconds>=120 and c.maxDelayRealSeconds<=300,"Delay must be 120–300 seconds")
    assert(whole(c.minPreparationRealSeconds) and c.minPreparationRealSeconds>=60,"Minimum preparation: 60 gameplay seconds")
    assert(whole(c.cooldownGameMinutes) and c.cooldownGameMinutes>=300,"Minimum cooldown: 300")
    assert(whole(c.previewBalance) and c.previewBalance>=0,"Invalid preview balance")
    assert(c.unlockMode=="Immediate" or c.unlockMode=="Mission","Invalid unlock mode")
    assert(type(c.dialogueLanguage)=="string" and c.dialogueLanguage:match("^[%w%-]+$"),"Invalid language")
    assert(type(c.companies)=="table" and #c.companies>0,"Missing company catalogue")
    local ids,hashes={},{}
    for _,co in ipairs(c.companies) do
        assert(type(co.id)=="string" and co.id:match("^[%w%-]+$") and not ids[co.id],"Duplicate or invalid company")
        assert(type(co.name)=="string" and #co.name>0 and #co.name<=50 and supported[co.category],"Invalid company")
        assert(type(co.nativeLocationHashes)=="table","Missing location hash list")
        ids[co.id]=true
        for _,raw in ipairs(co.nativeLocationHashes) do
            local key=M.hash_key(raw)
            assert(key and not hashes[key],"Invalid or duplicate native location hash")
            hashes[key]=true
        end
    end
    for old,id in pairs(c.legacyCompanies or {}) do
        assert(type(old)=="string" and ids[id],"Invalid legacy migration")
    end
end

function M.new(c,saved,persist,rng)
    M.validate(c)
    local self={config=c,s=saved or {phase="available",balance=c.previewBalance},quote=nil}
    rng=rng or math.random
    local byId,byHash={},{}
    for _,co in ipairs(c.companies) do
        byId[co.id]=co
        for _,h in ipairs(co.nativeLocationHashes) do byHash[M.hash_key(h)]=co.id end
    end
    local states={available=true,preparing=true,armed=true,effect=true,cooldown=true}
    assert(states[self.s.phase] and whole(self.s.balance) and self.s.balance>=0,"Invalid preview save")
    if self.s.phase~="available" then
        assert(type(self.s.remaining)=="number" and self.s.remaining>=0,"Invalid timer")
    end
    local migrated=false
    if self.s.phase=="preparing" or self.s.phase=="armed" or self.s.phase=="effect" then
        -- Preserve the existing payment and clocks. Unknown historical targets
        -- remain explicitly legacy previews, never mapped to a real native.
        if self.s.company==nil and type(self.s.location)=="string" then
            self.s.company=(c.legacyCompanies or {})[self.s.location] or ("legacy:"..self.s.location)
            self.s.location=nil
            migrated=true
        end
        assert(type(self.s.company)=="string" and whole(self.s.delay) and self.s.delay>0,"Invalid saved assignment")
    end
    if self.s.phase=="preparing" then
        self.s.inbox=nil;self.s.unread=nil;self.s.cardPending=nil
        if type(self.s.preparationRealRemaining)~="number" or self.s.preparationRealRemaining<0 or self.s.preparationRealRemaining~=self.s.preparationRealRemaining then
            self.s.preparationRealRemaining=c.minPreparationRealSeconds
        end
    end
    function self:save() persist(self.s) end
    if migrated then self:save() end
    function self:companies(category)
        local result={}
        for _,co in ipairs(c.companies) do
            if not category or co.category==category then result[#result+1]=co end
        end
        return result
    end
    function self:company(id) return byId[id] end
    function self:company_for_hash(hash)
        local key=M.hash_key(hash)
        return key and byHash[key] or nil
    end
    function self:offer(id)
        self.quote=nil
        if self.s.phase~="available" then return nil,"busy" end
        if not byId[id] then return nil,"unsupported" end
        self.quote={company=id,fee=c.fee}
        return self.quote
    end
    function self:accept()
        local q=self.quote;self.quote=nil
        if not q or self.s.phase~="available" or self.s.balance<q.fee then return false end
        self.s={phase="preparing",balance=self.s.balance-q.fee,company=q.company,
            remaining=rng(c.minPreparationGameMinutes,c.maxPreparationGameMinutes),
            delay=rng(c.minDelayRealSeconds,c.maxDelayRealSeconds),
            preparationRealRemaining=c.minPreparationRealSeconds}
        self:save()
        return true
    end
    function self:decline() self.quote=nil end

    -- Shared fixed window. First matching alarm starts it; subsequent branches
    -- get only the remaining time. No branch or duplicate call extends it.
    -- Do not call from an after-the-fact observer: only a preview or a future
    -- pre-execution native adapter that can actually defer the game's alarm.
    function self:request_company_delay(id)
        local s=self.s
        if s.company~=id or (s.phase~="armed" and s.phase~="effect") then return nil,false end
        if s.phase=="armed" then
            s.phase="effect";s.remaining=s.delay;self:save()
            return s.remaining,true
        end
        if s.remaining>0 then return s.remaining,false end
        return nil,false
    end
    function self:request_native_delay(hash)
        local company=self:company_for_hash(hash)
        if not company then return nil,false end
        return self:request_company_delay(company)
    end
    function self:preview_alarm(id) return self:request_company_delay(id) end
    function self:advance(gameMinutes,realSeconds)
        assert(gameMinutes>=0 and realSeconds>=0,"Clock cannot go backwards")
        local s=self.s
        if s.phase=="preparing" then
            s.remaining=math.max(0,s.remaining-gameMinutes)
            s.preparationRealRemaining=math.max(0,s.preparationRealRemaining-realSeconds)
            if s.remaining==0 and s.preparationRealRemaining==0 then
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
