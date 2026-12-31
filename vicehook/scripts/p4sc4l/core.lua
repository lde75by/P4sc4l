-- Original, pure Lua gameplay simulation. Never accesses GTA state or native payments.
local M = {}
M.categories = {"Bank", "Payday"}
local supported = {Bank=true, Payday=true}

local function whole(v) return type(v) == "number" and v % 1 == 0 end
function M.validate(c)
    assert(type(c) == "table", "Missing configuration")
    assert(whole(c.fee) and c.fee>0, "Invalid flat fee")
    for _, pair in ipairs({
        {"minPreparationGameMinutes","maxPreparationGameMinutes"},
        {"minDelayRealSeconds","maxDelayRealSeconds"}
    }) do
        local a,b = c[pair[1]],c[pair[2]]
        assert(whole(a) and whole(b) and a > 0 and b >= a, "Invalid " .. pair[1])
    end
    assert(whole(c.minPreparationRealSeconds) and c.minPreparationRealSeconds>=60, "Minimum preparation: 60 gameplay seconds")
    assert(type(c.targetRadius)=="number" and c.targetRadius>0 and c.targetRadius<=100, "Invalid target radius")
    assert(whole(c.cooldownGameMinutes) and c.cooldownGameMinutes >= 300, "Minimum cooldown: 300")
    assert(whole(c.previewBalance) and c.previewBalance >= 0, "Invalid preview balance")
    assert(c.unlockMode == "Immediate" or c.unlockMode == "Mission", "Invalid unlock mode")
    assert(type(c.dialogueLanguage) == "string" and c.dialogueLanguage:match("^[%w%-]+$"), "Invalid language")
    assert(type(c.locations) == "table", "Missing locations")
    local ids = {}
    local cats = {Bank=true, Payday=true, HighEndJeweler=true}
    for _,loc in ipairs(c.locations) do
        assert(type(loc.id) == "string" and #loc.id > 0 and not ids[loc.id], "Duplicate or invalid location")
        assert(type(loc.name) == "string" and #loc.name > 0 and #loc.name <= 50 and cats[loc.category], "Invalid location")
        if loc.x ~= nil or loc.y ~= nil or loc.z ~= nil then
            for _,v in ipairs(loc.z~=nil and {"x","y","z"} or {"x","y"}) do
                local n = loc[v]
                assert(type(n)=="number" and n==n and math.abs(n)<1000000, "Invalid map coordinate")
            end
        end
        ids[loc.id] = true
    end
end

function M.new(c, saved, persist, rng)
    M.validate(c)
    local self = { config=c, s=saved or {phase="available",balance=c.previewBalance}, quote=nil }
    rng = rng or math.random
    local states = {available=true,preparing=true,armed=true,effect=true,cooldown=true}
    assert(states[self.s.phase] and whole(self.s.balance) and self.s.balance >= 0, "Invalid preview save")
    if self.s.phase ~= "available" then
        assert(type(self.s.remaining)=="number" and self.s.remaining >= 0, "Invalid timer")
    end
    if self.s.phase == "preparing" or self.s.phase == "armed" or self.s.phase == "effect" then
        assert(type(self.s.location)=="string" and whole(self.s.delay) and self.s.delay>0, "Invalid saved assignment")
    end
    -- Old preview saves carried ready flags into new jobs. Migrate once without
    -- changing their fee, remaining game minutes or cooldown.
    if self.s.phase=="preparing" then
        self.s.inbox=nil; self.s.unread=nil; self.s.cardPending=nil
        if type(self.s.preparationRealRemaining)~="number" or self.s.preparationRealRemaining<0 or self.s.preparationRealRemaining~=self.s.preparationRealRemaining then
            self.s.preparationRealRemaining=c.minPreparationRealSeconds
        end
    end
    function self:save() persist(self.s) end
    function self:locations(category)
        local result = {}
        for _,loc in ipairs(c.locations) do
            -- Retain unsupported businesses for map recognition, not offers or markers.
            if supported[loc.category] and (not category or loc.category == category) then result[#result+1] = loc end
        end
        return result
    end
    -- Resolve against the configured fictional game catalogue only. Never
    -- fabricate a category for an unrecognised waypoint.
    function self:target(x,y)
        local best,dist,second
        for _,loc in ipairs(c.locations) do
            if loc.x and loc.y then
                local d=math.sqrt((x-loc.x)^2+(y-loc.y)^2)
                if not dist or d<dist then second=dist; best,dist=loc,d
                elseif not second or d<second then second=d end
            end
        end
        if not best or dist>c.targetRadius then return nil,"unknown" end
        if second and second-dist<5 then return nil,"ambiguous" end
        if not supported[best.category] then return nil,"unsupported" end
        return best
    end
    function self:offer(category, id)
        -- A rejected selection cannot leave an older quote eligible for payment.
        self.quote=nil
        if self.s.phase ~= "available" then return nil end
        if not supported[category] then return nil,"unsupported" end
        for _,loc in ipairs(self:locations(category)) do
            if loc.id == id then
                self.quote = {location=id,fee=c.fee}
                return self.quote
            end
        end
        return nil
    end
    function self:accept()
        local q = self.quote
        self.quote = nil
        if not q or self.s.phase ~= "available" or self.s.balance < q.fee then return false end
        self.s = {phase="preparing", balance=self.s.balance-q.fee, location=q.location,
            remaining=rng(c.minPreparationGameMinutes,c.maxPreparationGameMinutes),
            delay=rng(c.minDelayRealSeconds,c.maxDelayRealSeconds),
            preparationRealRemaining=c.minPreparationRealSeconds}
        self:save()
        return true
    end
    function self:decline() self.quote=nil end
    function self:preview_alarm(id)
        if self.s.phase ~= "armed" or self.s.location ~= id then return false end
        self.s.phase="effect"; self.s.remaining=self.s.delay
        self:save()
        return true
    end
    function self:advance(gameMinutes, realSeconds)
        assert(gameMinutes >= 0 and realSeconds >= 0, "Clock cannot go backwards")
        local s=self.s
        local old=s.phase
        if old=="preparing" then
            s.remaining=math.max(0,s.remaining-gameMinutes)
            s.preparationRealRemaining=math.max(0,s.preparationRealRemaining-realSeconds)
            if s.remaining==0 and s.preparationRealRemaining==0 then s.phase="armed"; s.inbox=true; s.unread=true; s.cardPending=true; self:save(); return "ready" end
        elseif old=="effect" then
            s.remaining=math.max(0,s.remaining-realSeconds)
            if s.remaining==0 then
                self.s={phase="cooldown",balance=s.balance,remaining=c.cooldownGameMinutes,inbox=s.inbox,unread=s.unread,cardPending=s.cardPending}
                self:save(); return "effect_finished"
            end
        elseif old=="cooldown" then
            s.remaining=math.max(0,s.remaining-gameMinutes)
            if s.remaining==0 then
                self.s={phase="available",balance=s.balance,inbox=s.inbox,unread=s.unread,cardPending=s.cardPending}
                self:save(); return "available"
            end
        end
    end
    return self
end
return M
