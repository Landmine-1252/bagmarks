-- Item rules. A rule matches one item ID, text in an item's name, a kind of
-- crafting material, or an item quality. It can mark new copies, choose where
-- marked Mail goes, or both.
--
-- Account rules apply to every character. A character rule applies only to
-- the character that saved it. Both kinds share one priority list, like
-- firewall rules: the first enabled rule that matches an item and sets a
-- field decides it. The mark and the recipient are decided separately.
--
-- Each rule saves its place as order (1 is first). A new rule goes above the
-- first broader rule: item-ID rules before name rules, name rules before
-- material rules, material rules before quality rules, longer name text
-- before shorter, one kind of material before all materials, and a narrower
-- quality before a broader one. The player can then move it. off pauses a
-- rule without removing it.
local _, A = ...
local Rules = { maxText = 50 }
A.Rules = Rules

-- Saved rules by kind: ids[itemID], names[lowercase text], categories[key]
-- and qualities[value].
Rules.buckets = { id = "ids", name = "names", category = "categories", quality = "qualities" }
Rules.qualities = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact", "Heirloom" }
Rules.qualityColors = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }

-- Crafting material categories, by Trade Goods subclass in Forever's item
-- data (build 1.60.1.70959), as the auction house groups them. Obsolete and
-- unlisted subclasses count as other trade goods. "materials" matches every
-- Trade Goods item. icon is a texture file ID from the same build.
Rules.categories = {
    { key = "materials", label = "All crafting materials", icon = "Interface\\Icons\\INV_Misc_Bag_10" },
    { key = "cloth", label = "Cloth", subclasses = { 5 }, icon = 132889 },
    { key = "cooking", label = "Cooking", subclasses = { 8 }, icon = 133970 },
    { key = "elemental", label = "Elemental", subclasses = { 10 }, icon = 135805 },
    { key = "enchanting", label = "Enchanting", subclasses = { 12 }, icon = 132858 },
    { key = "parts", label = "Engineering parts", subclasses = { 1, 2, 3 }, icon = 133024 },
    { key = "herbs", label = "Herbs", subclasses = { 9 }, icon = 133939 },
    { key = "leather", label = "Leather and hides", subclasses = { 6 }, icon = 134252 },
    { key = "metal", label = "Ore, bars and stone", subclasses = { 7 }, icon = 134566 },
    { key = "other", label = "Other trade goods", subclasses = { 0, 11 }, icon = 134106 },
}
local categoryInfo, categoryOfSubclass = {}, {}
for _, category in ipairs(Rules.categories) do
    categoryInfo[category.key] = category
    for _, subclass in ipairs(category.subclasses or {}) do categoryOfSubclass[subclass] = category.key end
end

function Rules:Category(key)
    return type(key) == "string" and categoryInfo[key] or nil
end

-- The item's material category key, false when it is not a crafting
-- material, or nil while its class is unknown.
function Rules:ItemCategory(itemID)
    if not self:ValidID(itemID) or not C_Item or type(C_Item.GetItemInfoInstant) ~= "function" then return end
    local ok, _, _, _, _, _, class, subclass = pcall(C_Item.GetItemInfoInstant, itemID)
    if not ok or not A.Safe(class) or type(class) ~= "number" then return end
    local classes = Enum and Enum.ItemClass or {}
    if class ~= (classes.Tradegoods or 7) then return false end
    if not A.Safe(subclass) or type(subclass) ~= "number" then return end
    return categoryOfSubclass[subclass] or "other"
end

-- Whether a category key matches an item's category (see ItemCategory).
local function categoryMatches(key, actual)
    if actual == nil then return nil end
    return actual ~= false and (key == "materials" or key == actual)
end

function Rules:CategoryMatches(key, itemID)
    return self:Category(key) ~= nil and categoryMatches(key, self:ItemCategory(itemID)) == true
end

-- A quality rule's value is its level, then "+" for that quality or better,
-- then "g" for weapons and armor only: "4+g" is Epic or better gear.
function Rules:ParseQuality(value)
    if type(value) ~= "string" then return end
    local level, better, gear = value:match("^(%d)(%+?)(g?)$")
    level = tonumber(level)
    if level and self.qualities[level] then return level, better == "+", gear == "g" end
end

function Rules:QualityValue(level, better, gear)
    return level .. (better and "+" or "") .. (gear and "g" or "")
end

-- Narrower conditions outrank broader ones: gear only, then an exact
-- quality, then the higher quality.
local function qualityWeight(value)
    local level, better, gear = Rules:ParseQuality(value)
    return (gear and 100 or 0) + (better and 0 or 50) + level
end

-- The item's quality, or nil while its data is loading.
function Rules:ItemQuality(itemID, link)
    if not self:ValidID(itemID) or not C_Item then return end
    local info = A.Safe(link) and type(link) == "string" and link:find("|Hitem:", 1, true) and link or itemID
    if type(C_Item.GetItemQualityByID) == "function" then
        local ok, quality = pcall(C_Item.GetItemQualityByID, info)
        if ok and A.Safe(quality) and type(quality) == "number" then return quality end
    end
    if type(C_Item.GetItemInfo) == "function" then
        local ok, _, _, quality = pcall(C_Item.GetItemInfo, info)
        if ok and A.Safe(quality) and type(quality) == "number" then return quality end
    end
end

-- Whether the item is a weapon or armor, including jewelry and cloaks.
function Rules:IsGear(itemID)
    if not self:ValidID(itemID) or not C_Item or type(C_Item.GetItemInfoInstant) ~= "function" then return end
    local ok, _, _, _, _, _, class = pcall(C_Item.GetItemInfoInstant, itemID)
    if not ok or not A.Safe(class) or type(class) ~= "number" then return end
    local classes = Enum and Enum.ItemClass or {}
    return class == (classes.Weapon or 2) or class == (classes.Armor or 4)
end

-- Whether a quality value matches: true, false, or nil while item data loads.
-- quality and gear are functions that look the item's data up once.
local function qualityMatches(value, quality, gear)
    local level, better, gearOnly = Rules:ParseQuality(value)
    if not level then return false end
    local actual = quality()
    if actual == nil then return nil end
    if actual ~= level and not (better and actual > level) then return false end
    if not gearOnly then return true end
    return gear()
end

local function itemFacts(itemID, link)
    local quality, gear, category
    if not Rules:ValidID(itemID) then
        -- Without an item ID, such as a name checked for a mail loop, no
        -- quality or material rule applies.
        return function() return -1 end, function() return false end, function() return false end
    end
    return function()
        if quality == nil then quality = Rules:ItemQuality(itemID, link) or false end
        return quality or nil
    end, function()
        if gear == nil then
            gear = Rules:IsGear(itemID)
            if gear == nil then return nil end
        end
        return gear
    end, function()
        if category == nil then category = Rules:ItemCategory(itemID) end
        return category
    end
end

function Rules:QualityMatches(value, itemID, link)
    return qualityMatches(value, itemFacts(itemID, link))
end

-- Rule keys start with their scope: "a:" for account, "c:" for this character.
local scopes = { a = "account", c = "character" }
local prefixes = { account = "a", character = "c" }

-- Compiled name patterns and their specificity, by lowercase rule text.
local patterns, weights = {}, {}

function Rules:ValidID(value)
    return type(value) == "number" and value == value and value > 0 and value <= 2147483647 and value % 1 == 0
end

-- Character rules are keyed by player GUID, which is known before the
-- character's name finishes loading.
function Rules:PlayerGUID()
    local guid = UnitGUID and UnitGUID("player")
    if A.Safe(guid) and type(guid) == "string" and guid:find("^Player%-") then return guid end
end

-- The rule table for a scope. A character table is created only on request.
function Rules:Table(scope, create)
    if scope ~= "character" then return A.db.rules end
    local guid = self:PlayerGUID()
    if not guid then return end
    local rules = A.db.characterRules[guid]
    if not rules and create then
        rules = { ids = {}, names = {}, categories = {}, qualities = {}, owner = A.MailRoutes:PlayerAddress() }
        A.db.characterRules[guid] = rules
    end
    return rules
end

-- Record this character's name with its rules, so other characters can
-- recognize it as a mail recipient.
function Rules:RememberOwner(address)
    local rules = address and self:Table("character")
    if rules then rules.owner = address end
end

-- The GUID whose character rules belong to a mail address, if any.
function Rules:OwnerGUID(address)
    for guid, rules in pairs(A.db.characterRules) do
        if rules.owner and A.MailRoutes:SameRecipient(rules.owner, address) then return guid end
    end
end

-- Clean name text for a rule. Returns the display text and its
-- case-insensitive key, or nothing for text that cannot match safely.
function Rules:Normalize(text)
    if type(text) ~= "string" or not A.Safe(text) then return end
    text = text:gsub("[%c|]", ""):match("^%s*(.-)%s*$")
    if text == "" or #text > self.maxText or not text:find("[^%*%s]") then return end
    return text, text:lower()
end

local function compile(key)
    local pattern = patterns[key]
    if not pattern then
        -- Match literal pieces in order. A Lua pattern with many wildcards
        -- can spend a long time backtracking on a name that doesn't match.
        pattern = {}
        for part in key:gmatch("[^*]+") do pattern[#pattern + 1] = part end
        patterns[key] = pattern
        weights[key] = #(key:gsub("%*", ""))
    end
    return pattern, weights[key]
end

local function matchesName(key, lower)
    local start = 1
    for _, part in ipairs(compile(key)) do
        local _, last = lower:find(part, start, true)
        if not last then return false end
        start = last + 1
    end
    return true
end

function Rules:TextMatches(key, name)
    return type(name) == "string" and matchesName(key, name:lower())
end

-- A bag link carries the full display name, including random-suffix variants
-- that the base item ID lacks. Fall back to the cached name for the ID.
function Rules:ItemName(itemID, link)
    if A.Safe(link) and type(link) == "string" then
        local name = link:match("|h%[(.-)%]|h")
        if name and name ~= "" then return name end
    end
    if not self:ValidID(itemID) or not C_Item or type(C_Item.GetItemNameByID) ~= "function" then return end
    local ok, name = pcall(C_Item.GetItemNameByID, itemID)
    if ok and A.Safe(name) and type(name) == "string" and name ~= "" then return name end
end

function Rules:KeyFor(match, scope)
    if type(match) ~= "table" then return end
    local prefix = prefixes[scope or "account"]
    if not prefix then return end
    if match.id ~= nil then return self:ValidID(match.id) and (prefix .. ":id:" .. match.id) or nil end
    if match.category ~= nil then return self:Category(match.category) and (prefix .. ":category:" .. match.category) or nil end
    if match.quality ~= nil then return self:ParseQuality(match.quality) and (prefix .. ":quality:" .. match.quality) or nil end
    local _, key = self:Normalize(match.text)
    return key and (prefix .. ":name:" .. key)
end

-- Return a saved rule with its kind ("id", "name", "category" or "quality"),
-- its item ID, text key, category key or quality value, and its scope. The kind, value and scope are
-- returned even when no rule is saved under the key.
function Rules:Get(key)
    if type(key) ~= "string" then return end
    local prefix, kind, value = key:match("^([ac]):(%a+):(.+)$")
    local scope = scopes[prefix]
    if kind == "id" then value = tonumber(value)
    elseif kind == "quality" and not self:ParseQuality(value) then value = nil
    elseif kind == "category" and not self:Category(value) then value = nil end
    if not scope or not value or not self.buckets[kind] then return end
    local rules = self:Table(scope)
    return rules and rules[self.buckets[kind]][value], kind, value, scope
end

-- The match ({ id = n }, { text = s }, { category = k } or { quality = v })
-- for a rule's condition.
function Rules:MatchOf(kind, value, rule)
    if kind == "id" then return { id = value } end
    if kind == "category" then return { category = value } end
    if kind == "quality" then return { quality = value } end
    return { text = rule and rule.text or value }
end

function Rules:IDMark(id, scope)
    local rules = self:Table(scope)
    local rule = rules and rules.ids[id]
    return rule and not rule.off and rule.mark
end

function Rules:IDRecipient(id, scope)
    local rules = self:Table(scope)
    local rule = rules and rules.ids[id]
    return rule and rule.to
end

-- Visit the account's rules and this character's: fn(key, rule, kind, value, scope).
function Rules:Each(fn)
    for _, scope in ipairs({ "account", "character" }) do
        local rules, prefix = self:Table(scope), prefixes[scope]
        if rules then
            for id, rule in pairs(rules.ids) do fn(prefix .. ":id:" .. id, rule, "id", id, scope) end
            for text, rule in pairs(rules.names) do fn(prefix .. ":name:" .. text, rule, "name", text, scope) end
            for key, rule in pairs(rules.categories) do fn(prefix .. ":category:" .. key, rule, "category", key, scope) end
            for value, rule in pairs(rules.qualities) do fn(prefix .. ":quality:" .. value, rule, "quality", value, scope) end
        end
    end
end

local function any(field)
    -- Until the player's GUID loads, this character may have rules of its own.
    if not Rules:PlayerGUID() and next(A.db.characterRules) then return true end
    local found = false
    Rules:Each(function(_, rule) found = found or (rule[field] ~= nil and not rule.off) end)
    return found
end

-- Whether a rule table holds no rules.
function Rules:IsEmpty(rules)
    for _, bucket in pairs(self.buckets) do
        if next(rules[bucket]) then return false end
    end
    return true
end

function Rules:HasMarks() return any("mark") end
function Rules:HasRecipients() return any("to") end

-- Rule counts by scope and kind: counts.account.id, counts.character.quality.
function Rules:Counts()
    local counts = { account = { id = 0, name = 0, category = 0, quality = 0 },
        character = { id = 0, name = 0, category = 0, quality = 0 } }
    self:Each(function(_, _, kind, _, scope) counts[scope][kind] = counts[scope][kind] + 1 end)
    return counts
end

-- Whether a stack satisfies the rule's own condition, ignoring other rules.
function Rules:Matches(key, itemID, link)
    local _, kind, value = self:Get(key)
    if kind == "id" then return itemID == value end
    if kind == "name" then return self:TextMatches(value, self:ItemName(itemID, link)) end
    if kind == "category" then return self:CategoryMatches(value, itemID) end
    if kind == "quality" then return self:QualityMatches(value, itemID, link) == true end
    return false
end

-- Specificity: whether rule entry a is narrower than b. Equal entries,
-- such as two item rules, are neither.
local kindRank = { id = 0, name = 1, category = 2, quality = 3 }
local function narrower(a, b)
    if a.kind ~= b.kind then return kindRank[a.kind] < kindRank[b.kind] end
    if a.kind == "name" then return select(2, compile(a.value)) > select(2, compile(b.value)) end
    if a.kind == "category" then return a.value ~= "materials" and b.value == "materials" end
    if a.kind == "quality" then return qualityWeight(a.value) > qualityWeight(b.value) end
    return false
end

-- Rule entries { rule, kind, value, scope, guid, key } from one rule table.
local function addEntries(list, rules, scope, guid, itemID, field)
    local prefix = prefixes[scope]
    for kind, bucket in pairs(Rules.buckets) do
        local function add(value, rule)
            if rule and (not field or (rule[field] and not rule.off)) then
                list[#list + 1] = { rule = rule, kind = kind, value = value, scope = scope, guid = guid,
                    key = prefix .. ":" .. kind .. ":" .. value }
            end
        end
        if kind == "id" and itemID then
            add(itemID, rules.ids[itemID])
        else
            for value, rule in pairs(rules[bucket]) do add(value, rule) end
        end
    end
end

-- Saved order first. Rules without one, from a save before priorities,
-- follow the old precedence: character rules first, then the narrower.
local function before(a, b)
    local x, y = a.rule.order, b.rule.order
    if x and y then
        if x ~= y then return x < y end
    elseif x or y then
        return x ~= nil
    end
    if a.scope ~= b.scope then return a.scope == "character" end
    if narrower(a, b) then return true end
    if narrower(b, a) then return false end
    if a.kind ~= b.kind then return a.kind < b.kind end
    if (a.guid or "") ~= (b.guid or "") then return (a.guid or "") < (b.guid or "") end
    return tostring(a.value) < tostring(b.value)
end

local function validOrder(value)
    return type(value) == "number" and value == value and value > 0 and value < math.huge
end

-- Every saved rule of an account (db.rules and db.characterRules) in order.
local function allEntries(db)
    local list = {}
    addEntries(list, db.rules, "account")
    for guid, rules in pairs(db.characterRules) do addEntries(list, rules, "character", guid) end
    for _, entry in ipairs(list) do
        if not validOrder(entry.rule.order) then entry.rule.order = nil end
    end
    table.sort(list, before)
    return list
end

-- Number an account's rules 1, 2, 3... in their current order.
function Rules:Renumber(db)
    for i, entry in ipairs(allEntries(db or A.db)) do entry.rule.order = i end
end

-- The rules that apply to a character, in priority order: account rules and
-- that character's own. guid nil means this character, false account rules only.
function Rules:Ordered(guid, itemID, field)
    if guid == nil then guid = self:PlayerGUID() end
    local list = {}
    addEntries(list, A.db.rules, "account", nil, itemID, field)
    local personal = guid and A.db.characterRules[guid]
    if personal then addEntries(list, personal, "character", guid, itemID, field) end
    if #list > 1 then table.sort(list, before) end
    return list
end

-- A rule's place in this character's list, from 1, and the list's length.
function Rules:Position(key)
    local list = self:Ordered()
    for i, entry in ipairs(list) do
        if entry.key == key then return i, #list end
    end
end

-- Place a new rule above the first broader rule, then renumber.
function Rules:Place(key)
    local rule, kind, value, scope = self:Get(key)
    if not rule then return end
    rule.order = nil
    local new = { rule = rule, kind = kind, value = value, scope = scope }
    local others, target = {}, nil
    for _, entry in ipairs(allEntries(A.db)) do
        if entry.rule ~= rule then others[#others + 1] = entry end
    end
    for _, entry in ipairs(others) do
        -- Among equals, a character rule goes before an account rule.
        if narrower(new, entry) or (not narrower(entry, new) and scope == "character" and entry.scope == "account") then
            target = entry
            break
        end
    end
    local last = others[#others]
    rule.order = target and (target.rule.order - .5) or ((last and last.rule.order or 0) + 1)
    self:Renumber()
end

-- Newly approved exact character rules have equal specificity. Place them
-- together where repeated Place calls would insert them, preserving the
-- priority of every existing rule (including recipient-only item rules).
function Rules:PlaceCharacterItems(new)
    if #new == 0 then return end
    local ordered, adding = allEntries(A.db), {}
    for _, rule in ipairs(new) do adding[rule] = true end
    local index, inserted = 0, false
    local function insert()
        for _, rule in ipairs(new) do
            index = index + 1
            rule.order = index
        end
        inserted = true
    end
    for _, entry in ipairs(ordered) do
        if not adding[entry.rule] then
            if not inserted and (entry.scope == "account" or entry.kind ~= "id") then insert() end
            index = index + 1
            entry.rule.order = index
        end
    end
    if not inserted then insert() end
end

-- Swap a rule with its neighbor in this character's list (offset -1 moves
-- it up, 1 down). Returns whether it moved.
function Rules:Move(key, offset)
    local list = self:Ordered()
    for i, entry in ipairs(list) do
        if entry.key == key then
            local other = list[i + offset]
            if not other then return false end
            entry.rule.order, other.rule.order = other.rule.order, entry.rule.order
            self:Renumber()
            return true
        end
    end
    return false
end

-- Find the rule that decides field ("mark" or "to") for this item, and its
-- key: the first enabled rule in priority order that sets the field and
-- matches. The third result is true while missing data could change the
-- answer. guid nil means this character, false means account rules only,
-- and a player GUID checks how another character would treat the item.
function Rules:Find(itemID, link, field, guid)
    local name
    local function nameOf()
        if name == nil then
            name = self:ItemName(itemID, link)
            name = name and name:lower() or false
        end
        return name or nil
    end
    local quality, gear, category = itemFacts(itemID, link)
    local own = guid == nil
    if own then
        guid = self:PlayerGUID()
        -- This character's own rules are unknown until its GUID loads.
        if not guid and next(A.db.characterRules) then return nil, nil, true end
    end
    -- An exact item rule can never match another ID. Look it up directly
    -- before sorting it with the broader conditions that set this field.
    for _, entry in ipairs(self:Ordered(guid or false, itemID, field)) do
        local rule, kind, value = entry.rule, entry.kind, entry.value
        if rule[field] and not rule.off then
            local matches
            if kind == "id" then matches = itemID == value
            elseif kind == "name" then
                local text = nameOf()
                if not text then return nil, nil, true end
                matches = matchesName(value, text)
            elseif kind == "category" then matches = categoryMatches(value, category())
            else matches = qualityMatches(value, quality, gear) end
            if matches == nil then return nil, nil, true end
            if matches then return rule, (own or entry.scope == "account") and entry.key or nil end
        end
    end
end

-- The saved recipient for this item, its rule key, and whether a name rule
-- is still waiting for item data.
-- The address Mail for this item goes to under the first matching rule with
-- a recipient. It is false for a guild bank rule while no guild bank is set;
-- the fourth result tells whether the rule names the guild bank.
function Rules:RecipientFor(itemID, link, guid)
    local rule, key, pending = self:Find(itemID, link, "to", guid)
    if not rule then return nil, key, pending end
    local address, guild = A.MailRoutes:RuleAddress(rule.to)
    return address, key, pending, guild
end

function Rules:DescribeQuality(value)
    local level, better, gear = self:ParseQuality(value)
    if level then return self.qualities[level] .. (better and " or better" or "") .. (gear and " gear" or " items") end
end

function Rules:Describe(key)
    local rule, kind, value = self:Get(key)
    if kind == "name" then return 'Name contains "' .. (rule and rule.text or value) .. '"' end
    if kind == "id" then return "Item " .. value end
    if kind == "category" then return self:Category(value).label end
    if kind == "quality" then return self:DescribeQuality(value) end
end

-- Short source label for mail tooltips and the rule list.
function Rules:Label(key)
    local _, kind, _, scope = self:Get(key)
    local label = kind == "id" and "Item rule" or self:Describe(key)
    return scope == "character" and (label .. ", this character") or label
end
