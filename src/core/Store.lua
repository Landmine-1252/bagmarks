-- Each character owns its GUID marks, learned item types and default recipient.
-- observed records the last inventory snapshot; review blocks automation for
-- a stack whose contents may have changed until the player reapplies a mark.
local _, A = ...
local Store = {}
A.Store = Store

local function tableOrEmpty(value) return type(value) == "table" and value or {} end
local function validGUID(value) return type(value) == "string" and value:match("^Item%-") end
local function finite(value) return type(value) == "number" and value == value and math.abs(value) < math.huge end
local function validItemID(value) return finite(value) and value > 0 and value <= 2147483647 and value % 1 == 0 end
local function recipientName(value)
    if type(value) ~= "string" then return "" end
    return value:gsub("[%c|]", ""):sub(1, 100):match("^%s*(.-)%s*$")
end

function Store:Initialize()
    self.pendingMaterialIDs, self.incompleteInventory, self.inventoryDirty = nil, nil, nil
    self.lockedGUIDs = {}
    local account, character = tableOrEmpty(BagMarksDB), tableOrEmpty(BagMarksCharDB)
    -- Never downgrade unknown future data. Leave the SavedVariables intact for the newer addon.
    A.readOnly = (finite(account.schema) and account.schema > A.schema)
        or (finite(character.schema) and character.schema > A.schema)
    local db = { schema = A.schema }
    for key, default in pairs(A.defaults) do
        local value = account[key]
        -- A saved false is a choice, not a missing value. Do not use "or default".
        if type(value) == type(default) then db[key] = value else db[key] = default end
    end
    db.features = {}
    local features = tableOrEmpty(account.features)
    for _, state in ipairs(A.markOrder) do db.features[state] = features[state] ~= false end
    if not A.Themes[db.theme] then db.theme = A.defaults.theme end
    if not A.iconSizeLabels[db.iconSize] then db.iconSize = A.defaults.iconSize end
    -- Schema 1 already has the single modifier; new input/mail preferences get safe defaults.
    if not A.Interaction.modifierLabels[db.modifier] then db.modifier = A.defaults.modifier end
    if not A.Interaction.buttonLabels[db.mouseButton] then db.mouseButton = A.defaults.mouseButton end
    if not A.Interaction.actionLabels[db.markingAction] then db.markingAction = A.defaults.markingAction end
    db.angle = finite(db.angle) and db.angle % 360 or A.defaults.angle
    -- The old shared address has no recorded sender. Keep it available for explicit import.
    db.mailRoutes, db.itemRecipients, db.knownCharacters = {}, {}, {}
    local legacy = tableOrEmpty(account.legacyRosterNames)
    local repaired = {}
    for old, name in pairs(legacy) do
        if type(old) == "string" and recipientName(name) ~= "" and A.MailRoutes:LegacyRosterName(old) == name then
            repaired[old] = name
        end
    end
    for address, seen in pairs(tableOrEmpty(account.knownCharacters)) do
        if seen == true and type(address) == "string" and recipientName(address) == address then
            local fullName
            if not finite(account.schema) or account.schema < 8 then fullName = A.MailRoutes:LegacyRosterName(address) end
            if fullName then repaired[address] = fullName end
            if address:find(" ", 1, true) or address:find("-", 1, true) then db.knownCharacters[fullName or address] = true end
        end
    end
    -- Other senders' per-character saves are opened on their next login.
    if next(repaired) then db.legacyRosterNames = repaired end
    local function addressOf(value)
        local name = recipientName(value)
        return repaired[name] or name
    end
    local previousRecipient = addressOf(account.previousRecipient or account.recipient)
    if previousRecipient ~= "" then db.previousRecipient = previousRecipient end
    local routes = tableOrEmpty(account.mailRoutes)
    for key in pairs(A.MailRoutes.labels) do
        local name = addressOf(routes[key])
        if name ~= "" then db.mailRoutes[key] = name end
    end
    for id, address in pairs(tableOrEmpty(account.itemRecipients)) do
        local name = addressOf(address)
        if validItemID(id) and name ~= "" then db.itemRecipients[id] = name end
    end
    local char = { schema = A.schema, recipient = addressOf(character.recipient), autoMarkMaterials = character.autoMarkMaterials == true,
        marks = {}, observed = {}, review = {}, itemRules = {}, ruleBaselines = {} }
    for source, bags in pairs(tableOrEmpty(character.ruleBaselines)) do
        if source == "materials" or source == "junk" or A.IsMailMark(source) or validItemID(source) then
            if bags == true and not validItemID(source) then char.ruleBaselines[source] = true
            elseif type(bags) == "table" then
                local pending = {}
                for bag, value in pairs(bags) do
                    if finite(bag) and value == true then pending[bag] = true end
                end
                if next(pending) then char.ruleBaselines[source] = pending end
            end
        end
    end
    for id, state in pairs(tableOrEmpty(character.itemRules)) do
        if validItemID(id) and (A.IsMailMark(state) or state == "junk") then char.itemRules[id] = state end
    end
    for guid, record in pairs(tableOrEmpty(character.marks)) do
        -- Schema 0 stored GUID -> state. This migration never introduces an item-ID fallback.
        if type(record) == "string" then record = { state = record } end
        if validGUID(guid) and type(record) == "table" and A.states[record.state] then
            char.marks[guid] = { state = record.state, itemID = finite(record.itemID) and record.itemID or nil }
            if record.state == "locked" then self.lockedGUIDs[guid] = true end
        end
    end
    for guid, item in pairs(tableOrEmpty(character.observed)) do
        if validGUID(guid) and type(item) == "table" and finite(item.itemID)
            and finite(item.count) and item.count > 0 and finite(item.bag) then
            char.observed[guid] = { itemID = item.itemID, count = item.count, bag = item.bag,
                pendingMaterial = item.pendingMaterial == true or nil }
        end
    end
    for guid, value in pairs(tableOrEmpty(character.review)) do
        if validGUID(guid) and value == true then char.review[guid] = true end
    end
    A.db, A.char = db, char
    if not A.readOnly then BagMarksDB, BagMarksCharDB = db, char end
end

function Store:SetRecipient(value)
    if A.readOnly then return end
    A.char.recipient = recipientName(value)
    A.Settings:RulesChanged()
end

function Store:SetMailRoute(key, value)
    if A.readOnly then return end
    local wasAvailable = A.Mail:Available()
    local routes = A.db.mailRoutes
    if type(key) == "number" then
        if not validItemID(key) then return end
        routes = A.db.itemRecipients
    elseif not A.MailRoutes.labels[key] then
        return
    end
    local name = recipientName(value)
    if name == "" then
        routes[key] = nil
    elseif not A.MailRoutes:MatchesToField(name, routes[key]) then
        local address = A.MailRoutes:Qualify(name)
        if not address then
            A.Print("Your character information is still loading. Try saving the recipient again in a moment.")
            return false
        end
        routes[key] = address
    end
    if key == "disenchanter" and wasAvailable ~= A.Mail:Available() then
        if A.Mail:Available() then A.Mail:InstallHooks(); A.Operations:CreateButtons()
        else A.Mail:Pause() end
    end
    A.Settings:RulesChanged()
    return true
end

function Store:Get(guid)
    local record = guid and A.char.marks[guid]
    return record and A.IsFeatureEnabled(record.state) and record.state or nil
end

function Store:HasAutomaticMarks()
    return (A.char.autoMarkMaterials and A.IsFeatureEnabled("mail"))
        or (A.db.rememberItemTypes and next(A.char.itemRules) ~= nil)
end

function Store:BaselineRules(option)
    -- Snapshot only the rules being resumed. Other features still process
    -- pickups awaiting a bag update or an item-data response.
    local baselines = A.char.ruleBaselines
    if A.db.rememberItemTypes then
        for _, state in pairs(A.char.itemRules) do
            if A.IsFeatureEnabled(state) and (not option or option == state or option == "rememberItemTypes") then
                baselines[state] = true
            end
        end
    end
    if A.char.autoMarkMaterials and A.IsFeatureEnabled("mail") and (not option or option == "materials" or option == "mail") then
        baselines.materials = true
    end
    self:RefreshInventory()
end

function Store:SetAutoMarkMaterials(enabled)
    if A.readOnly or type(enabled) ~= "boolean" or A.char.autoMarkMaterials == enabled then return end
    A.char.autoMarkMaterials = enabled
    if enabled then self:BaselineRules("materials") end
    A.Refresh()
end

function Store:NeedsItemData(id)
    if not self.pendingMaterialIDs then return false end
    if id == nil then return next(self.pendingMaterialIDs) ~= nil end
    return self.pendingMaterialIDs[id] == true
end

local function baselineBags(scope, previous)
    local bags = {}
    for _, old in pairs(previous) do
        if A.API:IsCarriedBag(old.bag) then bags[old.bag] = true end
    end
    for _, bag in ipairs(A.API:BagIDs(false)) do
        if scope[bag] ~= nil then bags[bag] = true
        else
            local equipped = A.API:HasCarriedBag(bag)
            if equipped ~= nil then bags[bag] = equipped or nil end
        end
    end
    return bags
end

-- Remembered marks apply to future acquisitions. Snapshot the matching stacks
-- before changing the rule, including when the editor is used during combat.
function Store:SetTypeRule(itemID, state)
    if A.readOnly or not validItemID(itemID) or (state and (not A.IsFeatureEnabled(state) or state == "locked")) then return end
    if A.char.itemRules[itemID] == state then return end
    A.char.ruleBaselines[itemID] = nil
    if state and A.db.rememberItemTypes then
        local items, scope = self:RefreshInventory()
        if not items then
            -- A deliberate edit is allowed when background scans are paused.
            items, scope = A.API:Scan(false, true)
        end
        for guid, copy in pairs(items) do
            if copy.itemID == itemID then
                A.char.observed[guid] = { itemID = itemID, count = copy.count, bag = copy.bag }
            end
        end
        local pending = baselineBags(scope, A.char.observed)
        for bag in pairs(pending) do if scope[bag] then pending[bag] = nil end end
        -- This rule alone waits for existing contents in an unreadable bag.
        if next(pending) then A.char.ruleBaselines[itemID] = pending end
    end
    A.char.itemRules[itemID] = state
    if A.Settings then A.Settings:RulesChanged() end
end

local function markStack(item, state)
    A.char.marks[item.guid] = state and { state = state, itemID = item.itemID } or nil
    Store.lockedGUIDs[item.guid] = state == "locked" or nil
    A.char.review[item.guid] = nil
    A.char.observed[item.guid] = { itemID = item.itemID, count = item.count, bag = item.bag }
end

function Store:Set(item, state)
    if not A.IsEnabled() or not item or (state and not A.IsFeatureEnabled(state)) then return false end
    -- Clearing an apparently unmarked copy must not erase a paused feature's saved mark.
    if not state and A.char.marks[item.guid] and not self:Get(item.guid) then return false end
    markStack(item, state)
    self:RefreshInventory()
    A.Refresh()
    return true
end

local function selectionBlock(item, state)
    if state and not A.IsFeatureEnabled(state) then return "Feature off" end
    if state == "locked" then return "Locked" end
    if A.char.review[item.guid] then return "Needs review" end
    if item.busy and not A.Protection.held[item.guid] then return "Busy" end
    local job = A.Operations.job
    if job and job.pending and job.pending.guid == item.guid then return "Busy" end
end

function Store:CaptureStack(item)
    local saved = A.char.marks[item.guid]
    local state = saved and saved.state
    return { guid = item.guid, itemID = item.itemID, count = item.count, link = item.link,
        bag = item.bag, slot = item.slot, state = state, blocked = selectionBlock(item, state) }
end

function Store:SetStacks(selected, state)
    if not A.IsEnabled() or (state and not A.IsFeatureEnabled(state)) then
        return false, "That mark is unavailable. Check your BagMarks settings."
    end
    if #selected == 0 then return false, "Choose at least one stack." end
    -- Reconcile acquisitions and review flags before validating the entire
    -- selection. A moved GUID is fine. A new occupant or a changed count is not.
    local items = A.InCombat() and A.API:Scan(true, true) or self:RefreshInventory()
    for _, row in ipairs(selected) do
        local item = items[row.guid]
        local saved = A.char.marks[row.guid]
        local current = saved and saved.state
        if row.blocked or not item or not A.API:SameStackGroup(row, item) or not A.API:SameStackGroup(selected[1], item)
            or item.count ~= row.count or current ~= row.state or selectionBlock(item, current) then
            A.Refresh()
            return false, "A selected stack changed. Review the stacks and choose again."
        end
    end
    for _, row in ipairs(selected) do
        markStack(items[row.guid], state)
    end
    A.Refresh()
    return true
end

local function acquisitionRule(itemID, state, materialDecisions)
    local exact = A.char.itemRules[itemID]
    if exact then
        if A.db.rememberItemTypes and A.IsFeatureEnabled(exact) then return exact end
        return -- A saved exact choice takes priority even while its feature is paused.
    end
    if not materialDecisions or (state and state ~= "mail") then return end
    local match = materialDecisions[itemID]
    if match == nil then
        match = A.MailRoutes:ShouldMarkMaterial(itemID)
        if match == nil then match = "pending" end
        materialDecisions[itemID] = match
    end
    return match == true and "mail" or nil, match == "pending"
end

-- An explicit type rule can mark a new carried stack or newly acquired units.
-- A conflicting split/merge still needs review because the client gives no lineage.
function Store:Reconcile(items, scope)
    if A.readOnly then return end
    local previous, diminished = A.char.observed, {}
    local carried = {}
    local baselines = A.char.ruleBaselines
    local materialDecisions = A.char.autoMarkMaterials and A.IsFeatureEnabled("mail") and {}
    if next(baselines) or self:HasAutomaticMarks() then
        for _, bag in ipairs(A.API:BagIDs(false)) do carried[bag] = true end
    end
    for source, bags in pairs(baselines) do
        if bags == true then
            baselines[source] = baselineBags(scope, previous)
        end
    end
    for guid, old in pairs(previous) do
        -- Paused marks still describe the source of a possible split/merge.
        local saved = A.char.marks[guid]
        local state = saved and saved.state
        local current = items[guid]
        -- A readable stack can shrink even while another slot is loading.
        -- An unseen marked stack in a partial bag is still a possible split source.
        if (state or A.char.review[guid]) and ((current and current.count < old.count)
            or (not current and scope[old.bag] ~= nil)) then
            local source = diminished[old.itemID]
            -- true records an uncertain or mixed source, even if another source agrees.
            if A.char.review[guid] or (source and source ~= state) then diminished[old.itemID] = true
            else diminished[old.itemID] = state end
        end
    end
    local nextObserved, pendingIDs = {}, {}
    for guid, old in pairs(previous) do
        -- Preserve unseen copies until a complete scan can confirm their absence.
        if not scope[old.bag] then nextObserved[guid] = old end
    end
    for guid, item in pairs(items) do
        local old = previous[guid]
        local growing = old and item.count > old.count
        local baseline = baselines[A.char.itemRules[item.itemID] or "materials"]
        local itemBaseline = baselines[item.itemID]
        local canLearn = carried[item.bag] and not (baseline and baseline[item.bag])
            and not (itemBaseline and itemBaseline[item.bag])
        local observed = { itemID = item.itemID, count = item.count, bag = item.bag }
        nextObserved[guid] = observed
        if not old or growing or (canLearn and (not carried[old.bag] or old.pendingMaterial)) then
            local saved = A.char.marks[guid]
            local state, source = saved and saved.state, diminished[item.itemID]
            local rule, pending
            if canLearn and not A.char.review[guid] then
                rule, pending = acquisitionRule(item.itemID, state, materialDecisions)
            end
            if pending and not state and not source then
                observed.pendingMaterial = true
                pendingIDs[item.itemID] = true
            end
            if rule and (not state or state == rule) and (not source or source == rule) then
                if not state and not A.char.review[guid] then
                    A.char.marks[guid] = { state = rule, itemID = item.itemID }
                end
            elseif source or (growing and state) then
                A.char.review[guid] = true
            end
        end
    end
    A.char.observed = nextObserved
    local previousPending = self.pendingMaterialIDs or {}
    self.pendingMaterialIDs = pendingIDs
    if C_Item and C_Item.RequestLoadItemDataByID then
        for id in pairs(pendingIDs) do
            if not previousPending[id] then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    for source, bags in pairs(baselines) do
        for bag in pairs(bags) do if scope[bag] then bags[bag] = nil end end
        if not next(bags) then baselines[source] = nil end
    end
end

function Store:RefreshInventory()
    if not A.CanAct() then
        if A.InCombat() then self.inventoryDirty = true end
        return
    end
    local items, scope = A.API:Scan(true)
    self.incompleteInventory, self.inventoryDirty = false, nil
    for _, readable in pairs(scope) do
        if not readable then self.incompleteInventory = true; break end
    end
    self:Reconcile(items, scope)
    A.inventory = items
    return items, scope
end

function Store:Eligible(item, state)
    return item and state and not item.busy and self:Get(item.guid) == state and not A.char.review[item.guid]
end

function Store:ResetSettings()
    if A.readOnly then return end
    for key, value in pairs(A.defaults) do A.db[key] = value end
    A.db.rememberItemTypes = false -- Keep saved rules paused until the player resumes them.
    for _, state in ipairs(A.markOrder) do
        if A.merchantOpen and not A.IsFeatureEnabled(state) then A.Protection:BaselineBuybackMark(state) end
        A.db.features[state] = true
    end
    A.char.recipient, A.char.autoMarkMaterials = "", false
    A.db.mailRoutes, A.db.itemRecipients = {}, {}
    A.Settings:RulesChanged()
    A.mode = false
    A.Operations:Cancel()
    A.Mail:Pause()
    self:RefreshInventory()
    A.Bags:InstallHooks()
    A.Mail:InstallHooks()
    A.Operations:CreateButtons()
    A.Refresh()
end
