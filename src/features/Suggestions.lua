-- A short, per-character history of items the player marked by hand.
-- Only confirmed sales and sent letters count. A suggestion has no effect
-- on inventory or routing until the player saves a normal item rule.
local _, A = ...
local Suggestions = { limit = 100 }
A.Suggestions = Suggestions

function Suggestions:Read(saved)
    local history, seen = {}, {}
    if type(saved) ~= "table" then return history end
    for _, row in ipairs(saved) do
        if type(row) == "table" and A.Rules:ValidID(row.itemID) and not seen[row.itemID] then
            local mail = row.state == "mail" and type(row.to) == "string" and #row.to <= 100
                and row.to ~= "" and not row.to:find("[%c|]")
            if row.state == "junk" or mail then
                history[#history + 1] = { itemID = row.itemID, state = row.state, to = mail and row.to or nil,
                    oneOff = mail and row.oneOff == true or nil, repeated = row.repeated == true or nil }
                seen[row.itemID] = true
                if #history == self.limit then break end
            end
        end
    end
    return history
end

local function find(id)
    for index, row in ipairs(A.char.suggestions) do
        if row.itemID == id then return row, index end
    end
end

function Suggestions:Dismiss(id)
    if A.readOnly then return end
    local row, index = find(id)
    if row then
        table.remove(A.char.suggestions, index)
        A.Settings:RulesChanged()
    end
end

-- Recheck on display and on selection. A new rule, a changed destination
-- or a disabled feature may have made the suggestion obsolete.
local function available(row, link)
    if not row or not row.repeated or not A.char.suggestRules or not A.db.rememberItemTypes
        or not A.IsEnabled() or not A.IsFeatureEnabled(row.state) or not A.Rules:PlayerGUID() then return false end
    local id = row.itemID
    local own = A.Rules:Get("c:id:" .. id)
    local shared = A.db.rules.ids[id]
    if (own and (own.mark or own.off)) or (shared and (shared.mark or shared.off)) then return false end
    local rule, _, pending = A.Rules:Find(id, link, "mark")
    if rule or pending then return false end
    if A.Store:MarksMaterials() then
        local automatic, craft = A.MailRoutes:ShouldMarkMaterial(id, link)
        if automatic ~= false or craft then return false end
    end
    if row.state == "mail" then
        if not A.MailRoutes:OneTimeRecipient(row.to) then return false end
        local to, _, _, unassigned = A.MailRoutes:Resolve(id, "mail", link)
        if row.oneOff then
            return unassigned == true and not A.MailRoutes:LoopPath(id, link, nil, row.to)
        end
        return A.MailRoutes:SameRecipient(to, row.to) and not A.MailRoutes:LoopPath(id, link, nil, to)
    end
    return true
end

function Suggestions:ForItem(id, link)
    local row = find(id)
    if available(row, link) then return row end
end

function Suggestions:List()
    local list = {}
    for _, row in ipairs(A.char.suggestions) do
        if available(row) then list[#list + 1] = row end
    end
    return list
end

-- Multiple stacks of the same item in one batch are one decision. A
-- different action or recipient starts a new pair of observations.
function Suggestions:Record(batch, entry, recipient)
    if not A.char.suggestRules or not A.db.rememberItemTypes or not A.IsEnabled() then return end
    local id, state = entry.itemID, entry.state
    local saved = A.char.marks[entry.guid]
    if not saved or not saved.manual or saved.state ~= state or saved.itemID ~= id
        or not A.IsFeatureEnabled(state) or (state ~= "junk" and state ~= "mail") then return end
    batch.suggestionIDs = batch.suggestionIDs or {}
    if batch.suggestionIDs[id] then return end
    batch.suggestionIDs[id] = true
    local to = state == "mail" and A.MailRoutes:OneTimeRecipient(recipient) or nil
    local old, index = find(id)
    if old then table.remove(A.char.suggestions, index) end
    local repeated = old and old.state == state and (state == "junk" or A.MailRoutes:SameRecipient(to, old.to))
    if state == "junk" or to then
        local row = { itemID = id, state = state, to = to, oneOff = entry.oneOff, repeated = repeated or nil }
        table.insert(A.char.suggestions, 1, row)
        if #A.char.suggestions > self.limit then table.remove(A.char.suggestions) end
        if repeated and not old.repeated and available(row, entry.link) then batch.newSuggestions = true end
    end
    A.Settings:RulesChanged()
end

function Suggestions:Notify(batch)
    if batch.newSuggestions then
        A.Print("New item rule suggestions for this character. Review them with /bm suggestions.")
    end
end
