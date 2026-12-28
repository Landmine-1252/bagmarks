-- Each character owns its GUID marks and default recipient. Item rules are
-- shared by the account (see Rules.lua). observed records the last inventory
-- snapshot; review blocks automation for a stack that may have taken units
-- from another stack until the player reapplies a mark.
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

-- Baselines are keyed by a resumed mark, all or one material, or a rule key.
local function validBaseline(source)
    if source == "materials" or source == "routeProfessions" or source == "supplyStock" or A.states[source] then return true end
    return type(source) == "string" and (source:find("^material:%a+$") or source:find("^[ac]:id:%d+$") or source:find("^[ac]:name:.")
        or source:find("^[ac]:quality:%d%+?g?$") or A.Rules:Category(source:match("^[ac]:category:(%a+)$"))) ~= nil
end

-- Saved rules: ids[itemID], names[lowercase text], categories[key] (see
-- Rules.categories) and qualities[value] (see Rules:ParseQuality), each with
-- an optional mark and mail address, its priority (order) and off.
-- Malformed entries are dropped.
local function readRules(saved)
    local rules = { ids = {}, names = {}, categories = {}, qualities = {} }
    local function entry(rule)
        if type(rule) ~= "table" then return end
        local to = recipientName(rule.to)
        local result = { mark = A.states[rule.mark] and rule.mark or nil, to = to ~= "" and to or nil,
            order = finite(rule.order) and rule.order > 0 and rule.order or nil, off = rule.off == true or nil }
        if result.mark or result.to then return result end
    end
    for id, rule in pairs(tableOrEmpty(saved.ids)) do
        if validItemID(id) then rules.ids[id] = entry(rule) end
    end
    for _, rule in pairs(tableOrEmpty(saved.names)) do
        local text, key = A.Rules:Normalize(type(rule) == "table" and rule.text)
        local result = text and not rules.names[key] and entry(rule)
        if result then
            result.text = text
            rules.names[key] = result
        end
    end
    for key, rule in pairs(tableOrEmpty(saved.categories)) do
        if A.Rules:Category(key) then rules.categories[key] = entry(rule) end
    end
    for value, rule in pairs(tableOrEmpty(saved.qualities)) do
        if A.Rules:ParseQuality(value) then rules.qualities[value] = entry(rule) end
    end
    return rules
end

-- Account settings and rules from a save or a backup, with every invalid
-- or missing value replaced by its default.
local function readAccount(account)
    local db = { schema = A.schema }
    for key, default in pairs(A.defaults) do
        local value = account[key]
        -- A saved false is a choice, not a missing value. Do not use "or default".
        if type(value) == type(default) then db[key] = value else db[key] = default end
    end
    -- Corrupt preferences must never authorize a sale.
    if account.autoSellJunk ~= nil and type(account.autoSellJunk) ~= "boolean" then db.autoSellJunk = false end
    db.features = {}
    local features = tableOrEmpty(account.features)
    for _, state in ipairs(A.markOrder) do db.features[state] = features[state] ~= false end
    if not A.Themes[db.theme] then db.theme = A.defaults.theme end
    if not A.iconSizeLabels[db.iconSize] then db.iconSize = A.defaults.iconSize end
    if not A.iconPositionLabels[db.iconPosition] then db.iconPosition = A.defaults.iconPosition end
    if not A.Interaction.modifierLabels[db.modifier] then db.modifier = A.defaults.modifier end
    if not A.Interaction.buttonLabels[db.mouseButton] then db.mouseButton = A.defaults.mouseButton end
    if not A.Interaction.actionLabels[db.markingAction] then db.markingAction = A.defaults.markingAction end
    db.angle = finite(db.angle) and db.angle % 360 or A.defaults.angle
    for key, maximum in pairs({ protectQuality = 5, protectGold = 99999, protectBuyback = 1440 }) do
        local value = db[key]
        if not finite(value) or value < 0 or value > maximum or value % 1 ~= 0 then db[key] = A.defaults[key] end
    end
    A.Stock:ReadSettings(db, account)
    db.mailRoutes, db.knownCharacters, db.characterRules = {}, {}, {}
    for address, seen in pairs(tableOrEmpty(account.knownCharacters)) do
        if seen == true and type(address) == "string" and recipientName(address) == address
            and (address:find(" ", 1, true) or address:find("-", 1, true)) then
            db.knownCharacters[address] = true
        end
    end
    local routes = tableOrEmpty(account.mailRoutes)
    for key in pairs(A.MailRoutes.labels) do
        local name = recipientName(routes[key])
        if name ~= "" then db.mailRoutes[key] = name end
    end
    db.rules = readRules(tableOrEmpty(account.rules))
    -- Character rules live in the account save, keyed by player GUID, so every
    -- character can check where another one would forward its mail.
    for guid, saved in pairs(tableOrEmpty(account.characterRules)) do
        if type(guid) == "string" and guid:find("^Player%-") and type(saved) == "table" then
            local rules = readRules(saved)
            local owner = recipientName(saved.owner)
            rules.owner = owner ~= "" and owner or nil
            if not A.Rules:IsEmpty(rules) then db.characterRules[guid] = rules end
        end
    end
    A.Rules:Renumber(db)
    return db
end

-- Materials whose new stacks this character marks for Mail, by material
-- key. A save from before per-material choices had one switch for all.
local function readMaterialMarks(character)
    local marks, saved = {}, character.materialMarks
    for _, material in ipairs(A.MailRoutes.materials) do
        if type(saved) == "table" then marks[material.key] = saved[material.key] == true or nil
        elseif character.autoMarkMaterials == true then marks[material.key] = true end
    end
    return marks
end

-- Crafting professions this character had when last read, by skill line ID.
local function readProfessions(character)
    local known = {}
    for skill, value in pairs(tableOrEmpty(character.professions)) do
        if A.MailRoutes.crafts[skill] and value == true then known[skill] = true end
    end
    return known
end

function Store:ReadAccount(account)
    return readAccount(tableOrEmpty(account))
end

-- Saves from earlier schemas are not imported: an upgrade starts fresh.
-- A save from a newer version is left untouched and BagMarks stays inactive.
local function current(saved)
    return type(saved) == "table" and finite(saved.schema) and saved.schema == A.schema and saved or nil
end

function Store:Initialize()
    self.pendingRuleIDs, self.incompleteInventory, self.inventoryDirty = nil, nil, nil
    self.incompleteCarried = nil
    self.lockedGUIDs, self.loopAlerts, self.movingIDs = {}, {}, nil
    local function newer(saved) return type(saved) == "table" and finite(saved.schema) and saved.schema > A.schema end
    A.readOnly = newer(BagMarksDB) or newer(BagMarksCharDB)
    -- An earlier version's save is cleared, and the player is told once.
    self.freshStart = not A.readOnly and ((type(BagMarksDB) == "table" and not current(BagMarksDB))
        or (type(BagMarksCharDB) == "table" and not current(BagMarksCharDB)))
    -- A character without a current save has no record of its inventory.
    local firstLogin = not current(BagMarksCharDB)
    local account, character = current(BagMarksDB) or {}, current(BagMarksCharDB) or {}
    local db = readAccount(account)
    db.roster = A.Stock:ReadRoster(account.roster)
    local char = { schema = A.schema, recipient = recipientName(character.recipient), materialMarks = readMaterialMarks(character),
        professions = readProfessions(character), marks = {}, observed = {}, review = {}, ruleBaselines = {}, pendingSplits = {} }
    char.suggestRules = character.suggestRules ~= false
    char.suggestions = A.Suggestions:Read(char.suggestRules and character.suggestions)
    char.routeProfessions = character.routeProfessions == true
    char.supplyStock = character.supplyStock == true
    A.Insights:Read(char, character)
    for id, pending in pairs(tableOrEmpty(character.pendingSplits)) do
        if validItemID(id) and pending == true then char.pendingSplits[id] = true end
    end
    for source, bags in pairs(tableOrEmpty(character.ruleBaselines)) do
        if validBaseline(source) then
            if bags == true and not source:find(":", 1, true) then char.ruleBaselines[source] = true
            elseif type(bags) == "table" then
                local pending = {}
                for bag, value in pairs(bags) do
                    if finite(bag) and value == true then pending[bag] = true end
                end
                if next(pending) then char.ruleBaselines[source] = pending end
            end
        end
    end
    for guid, record in pairs(tableOrEmpty(character.marks)) do
        if validGUID(guid) and type(record) == "table" and A.states[record.state] then
            char.marks[guid] = { state = record.state, itemID = finite(record.itemID) and record.itemID or nil,
                manual = record.manual == true or nil }
            if record.state == "mail" and not A.Stock:ReadAssignment(record, char.marks[guid]) then
                char.marks[guid], char.review[guid] = nil, true
            end
            if record.state == "locked" then self.lockedGUIDs[guid] = true end
        end
    end
    for guid, item in pairs(tableOrEmpty(character.observed)) do
        if validGUID(guid) and type(item) == "table" and finite(item.itemID)
            and finite(item.count) and item.count > 0 and finite(item.bag) then
            char.observed[guid] = { itemID = item.itemID, count = item.count, bag = item.bag,
                pendingRule = item.pendingRule == true or nil }
        end
    end
    for guid, value in pairs(tableOrEmpty(character.review)) do
        if validGUID(guid) and value == true then char.review[guid] = true end
    end
    A.db, A.char = db, char
    if A.readOnly then return end
    BagMarksDB, BagMarksCharDB = db, char
    -- Existing stacks are not new pickups, so rules wait for them to be
    -- recorded, as they do when a rule is created or resumed.
    if firstLogin then
        for _, state in ipairs(A.markOrder) do char.ruleBaselines[state] = true end
    end
end

function Store:SetRecipient(value)
    if A.readOnly then return end
    A.char.recipient = recipientName(value)
    A.Settings:RulesChanged()
end

-- The saved rule for a match ({ id = n }, { text = s }, { category = k } or
-- { quality = v }) in a scope
-- ("account" by default, or "character"), created on request.
local placeRule
local function ruleFor(match, scope, create)
    local rule = placeRule(match, scope, create)
    if create and rule and not rule.order then A.Rules:Place(A.Rules:KeyFor(match, scope)) end
    return rule
end

function placeRule(match, scope, create)
    local rules = A.Rules:Table(scope, create)
    if not rules then return end
    if match.id ~= nil then
        if not validItemID(match.id) then return end
        local rule = rules.ids[match.id]
        if not rule and create then rule = {}; rules.ids[match.id] = rule end
        return rule
    end
    if match.category ~= nil then
        if not A.Rules:Category(match.category) then return end
        local rule = rules.categories[match.category]
        if not rule and create then rule = {}; rules.categories[match.category] = rule end
        return rule
    end
    if match.quality ~= nil then
        if not A.Rules:ParseQuality(match.quality) then return end
        local rule = rules.qualities[match.quality]
        if not rule and create then rule = {}; rules.qualities[match.quality] = rule end
        return rule
    end
    local text, key = A.Rules:Normalize(match.text)
    if not key then return end
    local rule = rules.names[key]
    if not rule and create then rule = { text = text }; rules.names[key] = rule end
    return rule
end

local loading = "Your character information is still loading. Try again in a moment."

-- A character without rules keeps no entry in the account save.
local function tidy(scope)
    local rules = scope == "character" and A.Rules:Table(scope)
    if rules and A.Rules:IsEmpty(rules) then
        A.db.characterRules[A.Rules:PlayerGUID()] = nil
    end
end

-- Remove a rule with no actions left.
local function dropEmptyRule(match, scope)
    local rules = A.Rules:Table(scope)
    local rule = ruleFor(match, scope)
    if not rule or rule.mark or rule.to then return end
    if match.id ~= nil then rules.ids[match.id] = nil
    elseif match.category ~= nil then rules.categories[match.category] = nil
    elseif match.quality ~= nil then rules.qualities[match.quality] = nil
    else rules.names[select(2, A.Rules:Normalize(match.text))] = nil end
    tidy(scope)
end

-- Set or clear where marked Mail matching this rule goes.
function Store:SetRuleRecipient(match, value, scope)
    if A.readOnly or not A.Rules:KeyFor(match, scope) then return end
    local name = recipientName(value)
    local rule = ruleFor(match, scope)
    if name == "" then
        if rule then rule.to = nil; dropEmptyRule(match, scope) end
    elseif not (rule and A.MailRoutes:MatchesToField(name, rule.to)) then
        local address = A.MailRoutes:RuleRecipient(name)
        rule = address and ruleFor(match, scope, true)
        if not rule then
            A.Print(loading)
            return false
        end
        rule.to = address
    end
    A.Settings:RulesChanged()
    return true
end

-- Move a rule between the account and this character, keeping its actions.
function Store:MoveRule(key, scope)
    local rule, kind, value, from = A.Rules:Get(key)
    if A.readOnly or not rule then return false end
    if from == scope then return true end
    local target = A.Rules:Table(scope, true)
    if not target then return false, loading end
    local bucket = A.Rules.buckets[kind]
    if target[bucket][value] then
        local what = kind == "id" and ("item " .. value) or kind == "name" and ('"' .. rule.text .. '"')
            or kind == "category" and A.Rules:Describe(key):lower() or A.Rules:DescribeQuality(value):lower()
        return false, (scope == "account" and "An account rule" or "A rule for this character")
            .. " already matches " .. what .. ". Edit or remove it first."
    end
    target[bucket][value] = rule
    A.Rules:Table(from)[bucket][value] = nil
    tidy(from)
    local moved = A.Rules:KeyFor(A.Rules:MatchOf(kind, value, rule), scope)
    A.char.ruleBaselines[moved], A.char.ruleBaselines[key] = A.char.ruleBaselines[key], nil
    A.Settings:RulesChanged()
    return true, moved
end

function Store:SetMailRoute(key, value)
    if A.readOnly then return end
    if type(key) == "number" then return self:SetRuleRecipient({ id = key }, value) end
    local wasAvailable = A.Mail:Available()
    local routes = A.db.mailRoutes
    if not A.MailRoutes.labels[key] then return end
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
    if wasAvailable ~= A.Mail:Available() then
        if A.Mail:Available() then A.Mail:InstallHooks()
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
    return self:MarksMaterials() or (A.db.rememberItemTypes and A.Rules:HasMarks())
end

function Store:BaselineRules(option)
    -- Snapshot only the rules being resumed. Other features still process
    -- pickups awaiting a bag update or an item-data response.
    local baselines = A.char.ruleBaselines
    if A.db.rememberItemTypes then
        A.Rules:Each(function(_, rule)
            local state = rule.mark
            if state and A.IsFeatureEnabled(state) and (not option or option == state or option == "rememberItemTypes") then
                baselines[state] = true
            end
        end)
    end
    if self:MarksMaterials() then
        if not option or option == "materials" or option == "mail" then baselines.materials = true
        elseif option == "routeProfessions" or option == "supplyStock" or option:find("^material:") then
            baselines[option] = true
        end
    end
    if next(baselines) and A.IsEnabled() and A.InCombat() then
        -- Record readable stacks at opt-in. Later combat loot is a new
        -- acquisition when normal inventory updates resume.
        self.inventoryDirty = true
        self:Reconcile(A.API:Scan(false, true))
    else
        self:RefreshInventory()
    end
end

-- Whether this character marks new stacks of any material for Mail.
function Store:MarksMaterials()
    return A.IsFeatureEnabled("mail") and (next(A.char.materialMarks) ~= nil or A.char.routeProfessions or A.char.supplyStock)
end

function Store:MarksMaterial(key)
    return A.char.materialMarks[key] == true
end

-- Turn Mail marking on or off for new stacks of one material, such as cloth.
function Store:SetMaterialMark(key, enabled)
    if A.readOnly or type(enabled) ~= "boolean" or not A.MailRoutes.labels[key] or self:MarksMaterial(key) == enabled then return end
    A.char.materialMarks[key] = enabled or nil
    -- Other materials can still have fresh loot awaiting a bag update.
    if enabled then self:BaselineRules("material:" .. key) end
    A.Refresh()
end

-- Turn Mail marking on or off for every material.
function Store:SetAutoMarkMaterials(enabled)
    for _, material in ipairs(A.MailRoutes.materials) do self:SetMaterialMark(material.key, enabled) end
end

function Store:NeedsItemData(id)
    if not self.pendingRuleIDs then return false end
    if id == nil then return next(self.pendingRuleIDs) ~= nil end
    return self.pendingRuleIDs[id] == true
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

-- Rule marks apply to future acquisitions. Snapshot the matching stacks
-- before changing the rule, including when the editor is used during combat.
-- "Mark now" (ApplyRule) is the separate, explicit way to mark existing stacks.
local function snapshotRule(self, key, items, scope)
    A.char.ruleBaselines[key] = nil
    if A.db.rememberItemTypes then
        if not items then items, scope = self:RefreshInventory() end
        if not items then
            -- A deliberate edit is allowed when background scans are paused.
            items, scope = A.API:Scan(false, true)
        end
        for guid, copy in pairs(items) do
            if A.Rules:Matches(key, copy.itemID, copy.link) then
                A.char.observed[guid] = { itemID = copy.itemID, count = copy.count, bag = copy.bag }
            end
        end
        local pending = baselineBags(scope, A.char.observed)
        for bag in pairs(pending) do if scope[bag] then pending[bag] = nil end end
        -- This rule alone waits for existing contents in an unreadable bag.
        if next(pending) then A.char.ruleBaselines[key] = pending end
    end
end

-- All-or-nothing approval. The review window owns references to the
-- suggestions that the player selected. Never substitute newer observations.
function Store:ApproveSuggestions(selected, owner)
    if not A.CanAct() or not owner or owner ~= A.Rules:PlayerGUID() or not selected or #selected == 0 then return false end
    local items, scope = self:RefreshInventory()
    local seen, added = {}, {}
    for _, row in ipairs(selected) do
        if seen[row.itemID] or A.Suggestions:ForItem(row.itemID) ~= row then return false end
        seen[row.itemID] = true
    end
    for _, row in ipairs(selected) do
        local match = { id = row.itemID }
        snapshotRule(self, A.Rules:KeyFor(match, "character"), items, scope)
        local rule = placeRule(match, "character", true)
        if not rule.order then added[#added + 1] = rule end
        rule.mark = row.state
        if row.oneOff then rule.to = row.to end
        A.Suggestions:Dismiss(row.itemID)
    end
    A.Rules:PlaceCharacterItems(added)
    A.Settings:RulesChanged()
    A.Refresh()
    return true
end

function Store:SetRuleMark(match, state, ruleScope)
    local key = A.Rules:KeyFor(match, ruleScope)
    if A.readOnly or not key or (state and not A.IsFeatureEnabled(state)) then return end
    local rule = ruleFor(match, ruleScope)
    if (rule and rule.mark) == state then return true end
    if state and not A.Rules:Table(ruleScope, true) then A.Print(loading); return false end
    if state then snapshotRule(self, key) else A.char.ruleBaselines[key] = nil end
    ruleFor(match, ruleScope, true).mark = state
    if state and match.id then A.Suggestions:Dismiss(match.id) end
    dropEmptyRule(match, ruleScope)
    if A.Settings then A.Settings:RulesChanged() end
    return true
end

-- Turn a rule off without removing it, or back on. Turning it on treats
-- matching stacks already in the bags as old, as a new rule does.
function Store:SetRuleEnabled(key, enabled)
    local rule = A.Rules:Get(key)
    if A.readOnly or not rule or (not rule.off) == enabled then return false end
    if enabled then
        -- The snapshot reconciles pending loot. Keep the old priorities
        -- in effect until those existing stacks have been observed.
        snapshotRule(self, key)
        rule.off = nil
    else
        rule.off = true
        A.char.ruleBaselines[key] = nil
    end
    A.Settings:RulesChanged()
    A.Refresh()
    return true
end

-- Move a rule up (-1) or down (1) in the priority list.
function Store:MoveRulePriority(key, offset)
    if A.readOnly or not A.Rules:Get(key) or not A.Rules:Move(key, offset) then return false end
    A.Settings:RulesChanged()
    A.Refresh()
    return true
end

function Store:SetTypeRule(itemID, state)
    return self:SetRuleMark({ id = itemID }, state)
end

local function markStack(item, state, manual)
    A.char.marks[item.guid] = state and { state = state, itemID = item.itemID,
        manual = manual and (state == "junk" or state == "mail") or nil } or nil
    Store.lockedGUIDs[item.guid] = state == "locked" or nil
    A.char.review[item.guid] = nil
    A.char.observed[item.guid] = { itemID = item.itemID, count = item.count, bag = item.bag }
end

-- A stack already in the bank has nowhere left to go for a Bank mark.
function Store:CanMark(item, state)
    return state ~= "bank" or A.API:IsCarriedBag(item.bag)
end

function Store:Set(item, state, keep)
    if not A.IsEnabled() or not item or (state and not A.IsFeatureEnabled(state)) or not self:CanMark(item, state) then return false end
    -- Clearing an apparently unmarked copy must not erase a paused feature's saved mark.
    if not state and A.char.marks[item.guid] and not self:Get(item.guid) then return false end
    if keep then
        if not state or self:Get(item.guid) ~= state or not A.char.review[item.guid] then return false end
        A.char.review[item.guid] = nil
        A.char.observed[item.guid] = { itemID = item.itemID, count = item.count, bag = item.bag }
    else markStack(item, state, true) end
    self:RefreshInventory()
    A.Refresh()
    return true
end

local function bagOrder(a, b) return a.bag == b.bag and a.slot < b.slot or a.bag < b.bag end

-- A stack can move while a menu or confirmation is open. Only accept the
-- same contents, still in the same inventory (carried bags or bank tab).
local function unchanged(row, item)
    return item and row.guid == item.guid and row.itemID == item.itemID and row.link == item.link
        and row.count == item.count and (row.bag == item.bag or (A.API:IsCarriedBag(row.bag) and A.API:IsCarriedBag(item.bag)))
end

-- Scanned stacks whose active mark dimmed after a merge, in bag order. state
-- limits them to one mark, and carried to stacks in the bags.
function Store:ChangedStacks(state, carried)
    local list = {}
    for guid, item in pairs(A.inventory or {}) do
        local mark = A.char.review[guid] and self:Get(guid)
        if mark and (not state or mark == state) and (not carried or A.API:IsCarriedBag(item.bag)) then
            list[#list + 1] = self:CaptureStack(item)
        end
    end
    table.sort(list, bagOrder)
    return list
end

-- Accept the merged contents of changed stacks, as reapplying each mark
-- would. Returns how many stacks were kept, or nil during combat.
function Store:KeepChanged(preview)
    if not A.CanAct() then return end
    local items, kept = self:RefreshInventory(), 0
    for _, row in ipairs(preview) do
        if A.char.review[row.guid] and A.char.marks[row.guid] == row.record
            and self:Get(row.guid) == row.state and unchanged(row, items[row.guid]) then
            A.char.review[row.guid] = nil
            kept = kept + 1
        end
    end
    A.Refresh()
    return kept
end

-- Unmarked carried stacks whose mark this rule decides, in bag order. A
-- stack the player marked, or one a more specific rule decides, is excluded.
function Store:RuleCandidates(key)
    local list = {}
    local rule = A.Rules:Get(key)
    if not rule or not rule.mark or not A.IsEnabled() or not A.db.rememberItemTypes
        or not A.IsFeatureEnabled(rule.mark) then return list end
    for guid, item in pairs((A.API:Scan(false, true))) do
        if not A.char.marks[guid] and not A.char.review[guid] and not item.busy then
            local _, decided = A.Rules:Find(item.itemID, item.link, "mark")
            if decided == key and ((rule.mark ~= "mail" and rule.mark ~= "bankAlt")
                or (A.MailRoutes:KeepsHere(item.itemID, item.link, rule.mark) == false
                and (rule.mark ~= "mail" or not A.MailRoutes:LoopPath(item.itemID, item.link)))) then
                list[#list + 1] = item
            end
        end
    end
    table.sort(list, bagOrder)
    return list
end

-- Mark the stacks a rule matches right now, at the player's request.
function Store:ApplyRule(key, mark, preview)
    local rule = A.Rules:Get(key)
    if not rule or rule.mark ~= mark then return 0 end
    local selected, marked = {}, 0
    for _, row in ipairs(preview) do selected[row.guid] = row end
    for _, item in ipairs(self:RuleCandidates(key)) do
        local row = selected[item.guid]
        if row and unchanged(row, item) then
            markStack(item, mark)
            marked = marked + 1
        end
    end
    if marked > 0 then
        self:RefreshInventory()
        A.Refresh()
    end
    return marked
end

-- A stack BagMarks confirmed it sold or mailed has left this character.
-- Dropping its outgoing mark keeps the save from growing without limit, and
-- a returned or bought-back copy starts unmarked. Locked marks stay.
function Store:Forget(guid)
    local saved = guid and A.char.marks[guid]
    if A.readOnly or not saved or saved.state == "locked" then return end
    -- A confirmed departure cannot have supplied units to another stack.
    -- Keep the observation for deposits that are still in the bank.
    if saved.state ~= "bank" then A.char.observed[guid] = nil end
    A.char.marks[guid], A.char.review[guid] = nil, nil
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
        bag = item.bag, slot = item.slot, state = state, record = saved, review = A.char.review[item.guid],
        blocked = selectionBlock(item, state) }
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
            or item.count ~= row.count or saved ~= row.record or current ~= row.state or selectionBlock(item, current) then
            A.Refresh()
            return false, "A selected stack changed. Review the stacks and choose again."
        end
    end
    for _, row in ipairs(selected) do
        if not self:CanMark(items[row.guid], state) then
            return false, "Stacks already in your bank can't be marked Player Bank. Choose stacks in your bags."
        end
    end
    for _, row in ipairs(selected) do
        markStack(items[row.guid], state, true)
    end
    A.Refresh()
    return true
end

-- The mark a newly acquired stack receives, and whether the decision waits
-- for item data or the sender's name. The first matching rule decides; a
-- paused feature or a Mail rule addressed to this character marks nothing.
-- An automatic Mail mark must not start a letter that would come back.
-- Explain once per item each session why the stack stayed unmarked.
local function loops(item)
    local path = A.MailRoutes:LoopPath(item.itemID, item.link)
    if not path then return false end
    if not Store.loopAlerts[item.itemID] then
        Store.loopAlerts[item.itemID] = true
        local names = {}
        for i, address in ipairs(path) do names[i] = A.MailRoutes:DisplayName(address) end
        A.Print((item.link or ("Item " .. item.itemID)) .. " would be mailed in a loop: " .. table.concat(names, " > ")
            .. ". It was left unmarked. Change one of its mail rules in /bm > Item rules.")
    end
    return true
end

local function materialDecision(item, decisions)
    -- Name-based recipients can differ between variants of the same ID.
    local variant = item.link or item.itemID
    if not decisions[variant] then
        local decision, _, source = A.MailRoutes:ShouldMarkMaterial(item.itemID, item.link)
        decisions[variant] = { mark = decision, source = source }
    end
    return decisions[variant]
end

local function acquisitionRule(item, state, materialDecisions)
    if A.db.rememberItemTypes then
        local rule, _, pending = A.Rules:Find(item.itemID, item.link, "mark")
        if pending then return nil, true end
        if rule then
            if not A.IsFeatureEnabled(rule.mark) then return end -- A saved choice outranks materials even while paused.
            -- At the bank, a new stack is most likely one taken out of it.
            if rule.mark == "bank" and A.bankOpen then return end
            -- Items for the bank character have arrived once that character has them.
            if rule.mark == "bankAlt" then
                local here = A.MailRoutes:KeepsHere(item.itemID, item.link, "bankAlt")
                if here ~= false then return nil, here == nil end
            end
            if rule.mark == "mail" then
                -- Without its own recipient, a shared rule follows each
                -- character's mail settings. Leave mail this character
                -- receives alone, so a letter cannot bounce between alts.
                if A.mailOpen and A.Mail.received and not A.Rules:RecipientFor(item.itemID, item.link) then return end
                local here = A.MailRoutes:KeepsHere(item.itemID, item.link)
                if here == nil then return nil, true end
                if here or loops(item) then return end
            end
            return rule.mark
        end
    elseif A.Rules:IDMark(item.itemID) or A.Rules:IDMark(item.itemID, "character") then
        return -- A paused exact choice still outranks material marking.
    end
    if not materialDecisions or (state and state ~= "mail") then return end
    local match = materialDecision(item, materialDecisions)
    if match.mark == true and loops(item) then return end
    return match.mark == true and "mail" or nil, match.mark == nil, match.source
end

-- Whether an active item rule decides the mark for this item's new copies.
-- Its decision stands even when it leaves a stack unmarked.
local function ruleDecides(item)
    if not A.db.rememberItemTypes then return false end
    local rule, _, pending = A.Rules:Find(item.itemID, item.link, "mark")
    return rule ~= nil or pending == true
end

-- An explicit type rule can mark a new carried stack or newly acquired units.
-- A conflicting split/merge still needs review because the client gives no lineage.
-- A marked stack that grows while no other copy shrinks gained units from
-- outside the bags (loot, crafting, a vendor, mail), so it keeps its mark.
-- So does one that took units only from stacks with the same mark, as when a
-- sort combines two Mail stacks.
-- Units that overflow into a new stack join the mark the item's earlier
-- carried stacks all share.
function Store:Reconcile(items, scope)
    if A.readOnly then return end
    local split = A.Operations.job and A.Operations.job.split
    local previous, diminished = A.char.observed, {}
    -- Item IDs whose units left a stack, with the mark all those stacks shared,
    -- or true when one was unmarked, marked differently or needed review.
    -- Units still on the cursor after an earlier scan may land in a marked
    -- stack during this one.
    local moved = {}
    for id, mark in pairs(self.movingIDs or {}) do moved[id] = mark end
    -- Letters can carry a character's own outgoing items back to it.
    local fromInbox = A.mailOpen and A.Mail.received
    local carried = {}
    local baselines = A.char.ruleBaselines
    local materialDecisions = self:MarksMaterials() and {}
    if next(baselines) or self:HasAutomaticMarks() then
        for _, bag in ipairs(A.API:BagIDs(false)) do carried[bag] = true end
    end
    local materialBags = {}
    for source, bags in pairs(baselines) do
        if bags == true then
            baselines[source] = baselineBags(scope, previous)
        end
        if source:find("^material:") then
            for bag in pairs(baselines[source]) do materialBags[bag] = true end
        end
    end
    -- A bag waiting for any baseline may still hold copies that are not new.
    local function settled(bag)
        for _, bags in pairs(baselines) do if bags[bag] then return false end end
        return true
    end
    -- A rule created or resumed while a bag was unreadable must not mark the
    -- copies that bag already held once it loads.
    local function waitsForBaseline(item)
        if not next(baselines) then return false end
        local rule, key, pending = A.Rules:Find(item.itemID, item.link, "mark")
        if pending then return not settled(item.bag) end
        local resumed, created = baselines[rule and rule.mark or "materials"], key and baselines[key]
        if (resumed and resumed[item.bag]) or (created and created[item.bag]) then return true end
        if not rule and materialDecisions then
            local stock = baselines.supplyStock and baselines.supplyStock[item.bag]
            local craft = baselines.routeProfessions and baselines.routeProfessions[item.bag]
            if stock or craft then
                local match = materialDecision(item, materialDecisions)
                if match.mark == nil or (stock and match.source == "stock") or (craft and match.source == "craft") then
                    return true
                end
            end
        end
        if not rule and materialBags[item.bag] then
            local material = A.MailRoutes:MaterialKey(item.itemID)
            if material == nil then return true end
            local bags = material and baselines["material:" .. material]
            return bags and bags[item.bag]
        end
        return false
    end
    -- A new stack overflowed when every earlier carried stack of the item is
    -- full. Return the mark they all share, or nil when there is none, they
    -- differ, one needs review, or the item does not stack.
    local shared = {}
    local function overflowMark(item)
        local key = item.itemID .. ":" .. (item.link or "")
        if shared[key] == nil then
            local size, mark = A.API:MaxStack(item), nil
            if size and size > 1 then
                for guid, copy in pairs(items) do
                    if previous[guid] and copy.itemID == item.itemID and copy.link == item.link and A.API:IsCarriedBag(copy.bag) then
                        local state = self:Get(guid)
                        local saved = A.char.marks[guid]
                        if not state or copy.count < size or A.char.review[guid] or (mark and mark ~= state)
                            or (saved and (saved.smart or saved.supply)) then
                            mark = false
                            break
                        end
                        mark = state
                    end
                end
            end
            shared[key] = mark or false
        end
        return shared[key] or nil
    end
    for guid, old in pairs(previous) do
        -- Paused marks still describe the source of a possible split/merge.
        local saved = A.char.marks[guid]
        local state = saved and saved.state
        local current = items[guid]
        -- A readable stack can shrink even while another slot is loading.
        -- An unseen stack in a partial bag is still a possible split source.
        local left = (current and current.count < old.count) or (not current and scope[old.bag] ~= nil)
        if left then
            -- A one-time supply has its own destination and quantity. A
            -- generic Mail mark cannot vouch for a merge or split from it.
            local routed = saved and (saved.smart or saved.supply)
            local mark, seen = not A.char.review[guid] and not routed and state or true, moved[old.itemID]
            moved[old.itemID] = (seen == nil or seen == mark) and mark or true
        end
        if (state or A.char.review[guid]) and left then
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
        -- A Bank stack has arrived: clear its mark so it can be taken out freely.
        local record = A.char.marks[guid]
        if record and record.state == "bank" and not A.API:IsCarriedBag(item.bag) then
            A.char.marks[guid], A.char.review[guid] = nil, nil
        end
        local old = previous[guid]
        -- After a cancellation, the cursor may have reported only the source
        -- GUID. The new stack can appear in a different slot, even after a
        -- reload. Only AdoptSplit can authorize a child for this operation.
        if A.char.pendingSplits[item.itemID] and not old and not A.char.marks[guid] and A.API:IsCarriedBag(item.bag) then
            A.char.review[guid] = true
        end
        local growing = old and item.count > old.count
        local canLearn = carried[item.bag] and not waitsForBaseline(item)
        local observed = { itemID = item.itemID, count = item.count, bag = item.bag }
        -- A stale bag slot can still show an item the server just mailed.
        local sent = A.Mail.sentGUIDs and A.Mail.sentGUIDs[guid]
        nextObserved[guid] = not sent and observed or nil
        if nextObserved[guid] and (not old or growing or (canLearn and (not carried[old.bag] or old.pendingRule))) then
            local saved = A.char.marks[guid]
            local state, source = saved and saved.state, diminished[item.itemID]
            -- A Bank stack that joined an unmarked stack in the bank has
            -- arrived, the same as one placed in an empty bank slot.
            if source == "bank" and not state and not A.API:IsCarriedBag(item.bag) then source = nil end
            local rule, pending, smart
            if canLearn and not A.char.review[guid] then
                rule, pending, smart = acquisitionRule(item, state, materialDecisions)
            end
            -- A rule cannot vouch for units that came from a different or
            -- unmarked stack, including a split held across two scans. Mail
            -- from the inbox can also have joined an outgoing stack.
            local transfer = moved[item.itemID]
            local intended = state or rule
            local routed = smart or (saved and (saved.smart or saved.supply))
            local conflict = intended and ((transfer and (transfer ~= intended or routed))
                or (growing and fromInbox and A.IsMailMark(intended)))
            if pending and not state and not source and not transfer then
                observed.pendingRule = true
                pendingIDs[item.itemID] = true
            end
            if conflict then
                A.char.review[guid] = true
            elseif rule and (not state or state == rule) and (not source or source == rule) then
                if not state and not A.char.review[guid] then
                    A.char.marks[guid] = { state = rule, itemID = item.itemID, smart = smart }
                    -- Protection reads this index, so a rule's Locked mark guards at once.
                    if rule == "locked" then self.lockedGUIDs[guid] = true end
                end
            elseif source and not (growing and state and transfer == state) then
                A.char.review[guid] = true
            elseif not old and not state and not pending and not A.char.review[guid] and not moved[item.itemID] and A.API:IsCarriedBag(item.bag)
                and settled(item.bag) and not ruleDecides(item) then
                -- Loot or crafting that fills a marked stack spills into a new one.
                -- Mail taken from the inbox and loops never gain an outgoing mark.
                local mark = overflowMark(item)
                if mark and not (fromInbox and A.IsMailMark(mark)) and not (mark == "mail" and loops(item))
                    and not (mark == "bank" and A.bankOpen) then
                    A.char.marks[guid] = { state = mark, itemID = item.itemID }
                    if mark == "locked" then self.lockedGUIDs[guid] = true end
                end
            end
        end
    end
    A.char.observed = nextObserved
    local cursorOK, cursor = pcall(GetCursorInfo)
    self.movingIDs = cursorOK and A.Safe(cursor) and cursor == "item" and next(moved) and moved or nil
    if next(A.char.pendingSplits) and not split and cursorOK and A.Safe(cursor) and not cursor
        and A.API:CompleteBags(scope) then
        A.char.pendingSplits = {}
    end
    local previousPending = self.pendingRuleIDs or {}
    self.pendingRuleIDs = pendingIDs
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
    self.incompleteCarried = not A.API:CompleteBags(scope)
    self.incompleteInventory, self.inventoryDirty = self.incompleteCarried, nil
    for _, readable in pairs(scope) do
        if not readable then self.incompleteInventory = true; break end
    end
    self:Reconcile(items, scope)
    A.inventory = items
    A.Stock:Observe(items)
    return items, scope
end

function Store:Eligible(item, state)
    return item and state and not item.busy and self:Get(item.guid) == state and not A.char.review[item.guid]
end

-- Only a split requested by the current queue can carry a mark across
-- GUIDs. Both halves must be accounted for and the new one must still be
-- the exact untouched child observed at the previously empty destination.
function Store:AdoptSplit(split, parent, child)
    if A.char.marks[split.source] ~= split.record or A.char.review[split.source]
        or not parent or not child or parent.busy or child.busy
        or parent.guid ~= split.source or parent.count ~= split.remain
        or parent.itemID ~= split.id or parent.link ~= split.link
        or child.guid == parent.guid or split.before[child.guid]
        or (split.cursor ~= split.source and child.guid ~= split.cursor)
        or child.bag ~= split.bag or child.slot ~= split.slot or child.count ~= split.amount
        or child.itemID ~= split.id or child.link ~= split.link then return false end
    local existing = A.char.marks[child.guid]
    if existing then return false end
    local saved = {}
    for key, value in pairs(split.record) do saved[key] = value end
    A.char.marks[child.guid], A.char.review[child.guid] = saved, nil
    A.char.pendingSplits[split.id] = nil
    -- A deliberate one-time restock only reserves the requested amount.
    if saved.supply then A.char.marks[parent.guid] = nil end
    for _, item in ipairs({ parent, child }) do
        A.char.observed[item.guid] = { itemID = item.itemID, count = item.count, bag = item.bag }
    end
    return true
end

function Store:ResetSettings()
    if A.readOnly then return end
    for key, value in pairs(A.defaults) do A.db[key] = value end
    A.db.rememberItemTypes = false -- Keep saved rules paused until the player resumes them.
    for _, state in ipairs(A.markOrder) do
        if A.merchantOpen and not A.IsFeatureEnabled(state) then A.Protection:BaselineBuybackMark(state) end
        A.db.features[state] = true
    end
    A.char.recipient, A.char.materialMarks = "", {}
    A.char.suggestRules, A.char.suggestions = true, {}
    A.char.routeProfessions, A.char.supplyStock, A.db.crafters = false, false, {}
    A.char.trackCleanup, A.char.cleanup = true, {}
    A.db.mailRoutes = {}
    -- Rule recipients are cleared. Rule marks stay, paused with the rest.
    A.Rules:Each(function(_, rule, kind, value, scope)
        rule.to = nil
        if not rule.mark then A.Rules:Table(scope)[A.Rules.buckets[kind]][value] = nil end
    end)
    tidy("character")
    A.Settings:RulesChanged()
    A.mode = false
    A.Operations:Cancel()
    A.Mail:Pause()
    self:RefreshInventory()
    A.Bags:InstallHooks()
    A.Mail:InstallHooks()
    A.Operations:InstallJunkGuard()
    A.Refresh()
end

-- A backup's rules for all characters that this account lacks: a list of
-- { kind, value, rule }, then how many it already has a rule for, and how
-- many only choose a recipient. Recipients are never added.
function Store:NewRules(backup)
    local added, existing, recipientOnly = {}, 0, 0
    local rules = backup and backup.account and backup.account.rules
    if not rules then return added, existing, recipientOnly end
    for kind, bucket in pairs(A.Rules.buckets) do
        for value, rule in pairs(rules[bucket]) do
            if A.db.rules[bucket][value] then existing = existing + 1
            elseif not rule.mark then recipientOnly = recipientOnly + 1
            else added[#added + 1] = { kind = kind, value = value, rule = { mark = rule.mark, text = rule.text, off = rule.off } } end
        end
    end
    table.sort(added, function(a, b)
        if a.kind ~= b.kind then return a.kind < b.kind end
        return tostring(a.value) < tostring(b.value)
    end)
    return added, existing, recipientOnly
end

-- Add a backup's new rules for all characters, with their marks only.
-- Settings, recipients and existing rules are unchanged. Returns how many
-- rules were added, or nil when the import is not allowed now.
function Store:AddRules(backup)
    if A.readOnly or A.InCombat() then return end
    local added = self:NewRules(backup)
    for _, entry in ipairs(added) do
        A.db.rules[A.Rules.buckets[entry.kind]][entry.value] = entry.rule
        A.Rules:Place(A.Rules:KeyFor(A.Rules:MatchOf(entry.kind, entry.value, entry.rule)))
    end
    if #added > 0 then
        -- New rules mark only items picked up from now on.
        self:BaselineRules()
        A.Settings:RulesChanged()
        A.Refresh()
    end
    return #added
end

-- Replace the account's settings, item rules and mail recipients with a
-- backup's (see Backup.lua), checked like a save. This character's default
-- recipient and material marking come along only from its own backup. Item
-- marks are kept, and imported rules mark only items picked up afterward.
function Store:Import(backup)
    if A.readOnly or A.InCombat() or type(backup) ~= "table" or type(backup.account) ~= "table" then return false end
    local db = readAccount(backup.account)
    db.roster = A.db.roster
    -- A pre-stock backup cannot explicitly remove a player's reserves.
    if backup.hasTargets == false or not backup.account.targets then db.targets = A.db.targets end
    if backup.hasCrafters == false or not backup.account.crafters then db.crafters = A.db.crafters end
    -- Characters this account has seen stay available as recipients.
    for address in pairs(A.db.knownCharacters) do db.knownCharacters[address] = true end
    for _, state in ipairs(A.markOrder) do
        if A.merchantOpen and db.features[state] and not A.IsFeatureEnabled(state) then A.Protection:BaselineBuybackMark(state) end
    end
    -- BagMarksDB and A.db are the same table. Refill it in place.
    for key in pairs(A.db) do A.db[key] = nil end
    for key, value in pairs(db) do A.db[key] = value end
    local character, guid = tableOrEmpty(backup.character), A.Rules:PlayerGUID()
    if guid and character.guid == guid then
        A.char.recipient = recipientName(character.recipient)
        A.char.materialMarks = readMaterialMarks(character)
        if type(character.suggestRules) == "boolean" then A.char.suggestRules = character.suggestRules end
        for _, key in ipairs({ "routeProfessions", "supplyStock", "trackCleanup" }) do
            if type(character[key]) == "boolean" then A.char[key] = character[key] end
        end
    end
    if not A.char.suggestRules then A.char.suggestions = {} end
    if not A.char.trackCleanup then A.char.cleanup = {} end
    A.mode = false
    A.Operations:Cancel()
    A.Mail:Pause()
    A.MailRoutes:RememberPlayer()
    self:BaselineRules()
    A.Settings:RulesChanged()
    A.Bags:InstallHooks()
    A.Mail:InstallHooks()
    A.Operations:InstallJunkGuard()
    A.Mail:QueueDraftUpdate()
    A.Refresh()
    return true
end
