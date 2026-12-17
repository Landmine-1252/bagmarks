-- Stock goals live with the account. The roster records only complete bag
-- scans. Never make an offline character look empty because a bag was loading.
local _, A = ...
local Stock = { max = 99999, freshFor = 7 * 86400 }
A.Stock = Stock

local function map(value) return type(value) == "table" and value or {} end
local function player(value) return type(value) == "string" and #value <= 100 and value:match("^Player%-[%w%-]+$") end
local function quantity(n, limit)
    return type(n) == "number" and n > 0 and n <= limit and n % 1 == 0
end

local function counts(value, limit)
    local result, complete = {}, type(value) == "table"
    for id, n in pairs(map(value)) do
        if A.Rules:ValidID(id) and quantity(n, limit) then result[id] = n
        else complete = false end
    end
    return result, complete
end

function Stock:ReadSettings(db, saved)
    db.targets, db.crafters = {}, {}
    for guid, items in pairs(map(saved.targets)) do
        if player(guid) then
            local valid = counts(items, self.max)
            if next(valid) then db.targets[guid] = valid end
        end
    end
    for skill, guid in pairs(map(saved.crafters)) do
        if A.MailRoutes.crafts[skill] and player(guid) then db.crafters[skill] = guid end
    end
end

function Stock:ReadRoster(saved)
    local roster = {}
    for guid, row in pairs(map(saved)) do
        if player(guid) and type(row) == "table" and type(row.address) == "string"
            and #row.address <= 100 and row.address ~= "" and not row.address:find("[%c|]") then
            local crafts = {}
            for skill, known in pairs(map(row.crafts)) do
                if known == true and A.MailRoutes.crafts[skill] then crafts[skill] = true end
            end
            -- Salvage readable quantities, but do not interpret missing or
            -- malformed quantities as a real shortage on another character.
            local bags, validBags = counts(row.counts, 2147483647)
            local incoming, validIncoming = counts(row.incoming, 2147483647)
            roster[guid] = { address = row.address, crafts = crafts, counts = bags, incoming = incoming,
                seen = validBags and validIncoming and quantity(row.seen, 9999999999) and row.seen or nil }
        end
    end
    return roster
end

-- Losing a saved route must never turn it into ordinary Mail to the default
-- recipient. An invalid reservation needs a new decision on that stack.
function Stock:ReadAssignment(record, mark)
    if record.smart == nil and record.supply == nil and record.limit == nil then return true end
    if not A.Rules:ValidID(record.itemID) then return false end
    if record.smart ~= nil then
        if (record.smart ~= "stock" and record.smart ~= "craft") or record.supply ~= nil or record.limit ~= nil then
            return false
        end
        mark.smart = record.smart
    else
        if not player(record.supply) or not quantity(record.limit, self.max) then return false end
        mark.supply, mark.limit = record.supply, record.limit
    end
    return true
end

function Stock:Remember()
    local guid = A.Rules:PlayerGUID()
    if not guid or not A.IsEnabled() then return end
    local address = A.MailRoutes:PlayerAddress()
    if not address then return end
    local row = A.db.roster[guid] or { counts = {}, incoming = {} }
    row.address, row.crafts = address, A.char.professions
    A.db.roster[guid] = row
    return row
end

function Stock:Observe(items)
    local now = A.API:Now()
    if not now or A.Store.incompleteCarried or A.API:CursorBusy() or A.Operations.job then return end
    -- An unsent draft can remove attachments from the bag API temporarily.
    if A.mailOpen and HasSendMailItem and ATTACHMENTS_MAX_SEND then
        for slot = 1, ATTACHMENTS_MAX_SEND do
            local ok, occupied = pcall(HasSendMailItem, slot)
            if not ok or not A.Safe(occupied) or occupied then return end
        end
    end
    local totals = {}
    for guid, item in pairs(items) do
        if A.API:IsCarriedBag(item.bag) and not (A.Mail.sentGUIDs and A.Mail.sentGUIDs[guid]) then
            totals[item.itemID] = (totals[item.itemID] or 0) + item.count
        end
    end
    A.Insights:Observe(totals, now)
    local row = self:Remember()
    if not row then return end
    -- A login, buying materials or looting the same item is not a delivery.
    -- Only reconcile gains after the user took items from the inbox.
    if A.mailOpen and A.Mail.received then
        for id, amount in pairs(row.incoming) do
            local gain = math.max(0, (totals[id] or 0) - (row.counts[id] or 0))
            row.incoming[id] = amount > gain and amount - gain or nil
        end
    end
    row.counts, row.seen = totals, now
end

function Stock:Target(id, guid)
    local goals = A.db.targets[guid or A.Rules:PlayerGUID()]
    return goals and goals[id] or 0
end

function Stock:SetTarget(guid, id, count)
    if not A.CanAct() or not player(guid) or not A.Rules:ValidID(id) or A.Operations.job
        or (count ~= 0 and not quantity(count, self.max)) then return false end
    if not A.db.roster[guid] and guid ~= A.Rules:PlayerGUID() and not A.db.targets[guid] then return false end
    local goals = A.db.targets[guid] or {}
    goals[id] = count > 0 and count or nil
    A.db.targets[guid] = next(goals) and goals or nil
    A.Settings:RulesChanged()
    A.Refresh()
    return true
end

function Stock:Need(guid, id)
    local row, now = A.db.roster[guid], A.API:Now()
    if not row or not now or not row.seen or row.seen > now or now - row.seen > self.freshFor then return end
    return math.max(0, self:Target(id, guid) - (row.counts[id] or 0) - (row.incoming[id] or 0))
end

-- Ambiguous names and self addresses are never automatic destinations.
function Stock:Owner(to)
    local found
    if to then
        for guid, row in pairs(A.db.roster) do
            if A.MailRoutes:SameRecipient(to, row.address) then
                if found then return nil, true end
                found = guid
            end
        end
    end
    return found
end

function Stock:Recipient(guid)
    local row = A.db.roster[guid]
    if row and A.Rules:PlayerGUID() and guid ~= A.Rules:PlayerGUID()
        and self:Owner(row.address) == guid then return A.MailRoutes:OneTimeRecipient(row.address) end
end

-- A sender can choose to fill shortages with new pickups. The largest
-- shortfall is filled first. All stacks in one letter share a recipient.
function Stock:Destination(id)
    if not A.char.supplyStock then return end
    local best, shortage
    for guid, goals in pairs(A.db.targets) do
        if goals[id] then
            local need = self:Need(guid, id)
            local address = need and need > 0 and self:Recipient(guid)
            if address and (not best or need > shortage or (need == shortage and address < best)) then
                best, shortage = address, need
            end
        end
    end
    return best
end

-- All regular Mail to a known stock target respects its upper bound.
-- Existing attachments count toward that letter even before the user sends.
function Stock:Allowance(to, id)
    if not next(A.db.targets) then return end
    local guid, ambiguous = self:Owner(to)
    if ambiguous then return 0, "ambiguous" end
    if not guid or self:Target(id, guid) == 0 then return end
    local need = self:Need(guid, id)
    if not need then return 0, "stale" end
    if A.mailOpen and A.Mail:AddressMatches(to) and HasSendMailItem and ATTACHMENTS_MAX_SEND then
        for slot = 1, ATTACHMENTS_MAX_SEND do
            local ok, occupied = pcall(HasSendMailItem, slot)
            if not ok or not A.Safe(occupied) then return 0, "draft" end
            if occupied then
                local read, _, itemID, _, count = pcall(GetSendMailItem, slot)
                if not read or not A.Safe(itemID) or not A.Safe(count) or not A.Rules:ValidID(itemID)
                    or not quantity(count, 2147483647) then
                    return 0, "draft"
                end
                if itemID == id then need = need - count end
            end
        end
    end
    return math.max(0, need), "stocked"
end

function Stock:Sent(to, id, count)
    if not A.Rules:ValidID(id) or not quantity(count, 2147483647) then return end
    local guid = self:Owner(to)
    if not guid or self:Target(id, guid) == 0 then return end
    local incoming = A.db.roster[guid].incoming
    incoming[id] = (incoming[id] or 0) + count
end

function Stock:SetRouting(key, value)
    if A.readOnly or (key ~= "routeProfessions" and key ~= "supplyStock") or type(value) ~= "boolean"
        or A.char[key] == value then return end
    A.char[key] = value
    if value then A.Store:BaselineRules(key) end
    A.Settings:RulesChanged()
    A.Refresh()
end

-- "Supply" on another character's target previews existing, unmarked
-- copies. Only the explicit confirmation reserves those stacks for Mail.
function Stock:SupplyPlan(guid, id, outgoing)
    local to = self:Recipient(guid)
    if not A.CanAct() or not A.IsFeatureEnabled("mail") or not to or A.Operations.job then return end
    local need = self:Allowance(to, id)
    if not need or need < 1 then return end
    local candidates, count = {}, 0
    for _, row in ipairs(outgoing or A.Operations:Plan(A.inventory or {}, nil, A.db.autoSellJunk)) do
        if not row.held and row.itemID == id then
            count = count - row.count
            if row.kind == "mail" and A.MailRoutes:SameRecipient(row.to, to) then need = need - row.count end
        end
    end
    if need < 1 then return end
    for key, item in pairs(A.inventory or {}) do
        if item.itemID == id and A.API:IsCarriedBag(item.bag) and not A.char.review[key] and not item.busy
            and not (A.Mail.sentGUIDs and A.Mail.sentGUIDs[key]) then
            count = count + item.count
            if item.link and not A.char.marks[key] and A.API:HasMailableBinding(item)
                and A.API:Refundable(item) == false and A.API:IsQuest(item) == false then
                local rule, _, pending = A.Rules:RecipientFor(id, item.link)
                if not pending and (rule == nil or A.MailRoutes:SameRecipient(rule, to))
                    and not A.MailRoutes:LoopPath(id, item.link, nil, to) then candidates[#candidates + 1] = item end
            end
        end
    end
    local remaining = math.min(need, count - self:Target(id))
    if remaining <= 0 then return end
    table.sort(candidates, function(a, b)
        if (a.count == remaining) ~= (b.count == remaining) then return a.count == remaining end
        if a.count ~= b.count then return a.count < b.count end
        return a.guid < b.guid
    end)
    local plan = { guid = guid, id = id, address = to, count = 0, items = {}, amounts = {} }
    for _, item in ipairs(candidates) do
        if remaining <= 0 then break end
        local amount = math.min(remaining, item.count)
        if amount < item.count and (A.Store.incompleteCarried or not A.API:SplitSlot("mail")) then break end
        plan.items[#plan.items + 1] = item
        plan.amounts[item.guid] = amount
        plan.count = plan.count + amount
        remaining = remaining - amount
    end
    if plan.count > 0 then return plan end
end

function Stock:Supply(preview)
    if not preview or not A.CanAct() then return false end
    A.Store:RefreshInventory()
    local plan = self:SupplyPlan(preview.guid, preview.id)
    if not plan or plan.address ~= preview.address or plan.count ~= preview.count or #plan.items ~= #preview.items then return false end
    for i, item in ipairs(plan.items) do
        local old = preview.items[i]
        if old.guid ~= item.guid or old.link ~= item.link or old.count ~= item.count then return false end
    end
    for _, item in ipairs(plan.items) do
        A.char.marks[item.guid] = { state = "mail", itemID = item.itemID, supply = plan.guid, limit = plan.amounts[item.guid] }
    end
    A.Refresh()
    return true
end
