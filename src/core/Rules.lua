-- Item rules. A rule matches one item ID, text in an item's name, or an item
-- quality. It can mark new copies, choose where marked Mail goes, or both.
--
-- Account rules apply to every character. A character rule applies only to
-- the character that saved it, and comes before account rules. Within each
-- scope, the most specific rule that sets a field decides it: an item-ID rule
-- outranks any name rule, a name rule outranks any quality rule, and longer
-- name text outranks shorter. The mark and the recipient are decided separately.
local _, A = ...
local Rules = { maxText = 50 }
A.Rules = Rules

-- Saved rules by kind: ids[itemID], names[lowercase text] and qualities[value].
Rules.buckets = { id = "ids", name = "names", quality = "qualities" }
Rules.qualities = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact", "Heirloom" }
Rules.qualityColors = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }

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
    local quality, gear
    if not Rules:ValidID(itemID) then
        -- Without an item ID, such as a name checked for a mail loop, no quality rule applies.
        return function() return -1 end, function() return false end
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
        rules = { ids = {}, names = {}, qualities = {}, owner = A.MailRoutes:PlayerAddress() }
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
        -- Players type plain text. Only * has a meaning: any run of characters.
        pattern = key:gsub("[%^%$%(%)%%%.%[%]%+%-%?]", "%%%0"):gsub("%*+", ".-")
        patterns[key] = pattern
        weights[key] = #(key:gsub("%*", ""))
    end
    return pattern, weights[key]
end

function Rules:TextMatches(key, name)
    return type(name) == "string" and name:lower():find((compile(key))) ~= nil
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
    if match.quality ~= nil then return self:ParseQuality(match.quality) and (prefix .. ":quality:" .. match.quality) or nil end
    local _, key = self:Normalize(match.text)
    return key and (prefix .. ":name:" .. key)
end

-- Return a saved rule with its kind ("id", "name" or "quality"), its item
-- ID, text key or quality value, and its scope. The kind, value and scope are
-- returned even when no rule is saved under the key.
function Rules:Get(key)
    if type(key) ~= "string" then return end
    local prefix, kind, value = key:match("^([ac]):(%a+):(.+)$")
    local scope = scopes[prefix]
    if kind == "id" then value = tonumber(value)
    elseif kind == "quality" and not self:ParseQuality(value) then value = nil end
    if not scope or not value or not self.buckets[kind] then return end
    local rules = self:Table(scope)
    return rules and rules[self.buckets[kind]][value], kind, value, scope
end

-- The match ({ id = n }, { text = s } or { quality = v }) for a rule's condition.
function Rules:MatchOf(kind, value, rule)
    if kind == "id" then return { id = value } end
    if kind == "quality" then return { quality = value } end
    return { text = rule and rule.text or value }
end

function Rules:IDMark(id, scope)
    local rules = self:Table(scope)
    local rule = rules and rules.ids[id]
    return rule and rule.mark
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
            for value, rule in pairs(rules.qualities) do fn(prefix .. ":quality:" .. value, rule, "quality", value, scope) end
        end
    end
end

local function any(field)
    -- Until the player's GUID loads, this character may have rules of its own.
    if not Rules:PlayerGUID() and next(A.db.characterRules) then return true end
    local found = false
    Rules:Each(function(_, rule) found = found or rule[field] ~= nil end)
    return found
end

function Rules:HasMarks() return any("mark") end
function Rules:HasRecipients() return any("to") end

-- Rule counts by scope and kind: counts.account.id, counts.character.quality.
function Rules:Counts()
    local counts = { account = { id = 0, name = 0, quality = 0 }, character = { id = 0, name = 0, quality = 0 } }
    self:Each(function(_, _, kind, _, scope) counts[scope][kind] = counts[scope][kind] + 1 end)
    return counts
end

-- Whether a stack satisfies the rule's own condition, ignoring other rules.
function Rules:Matches(key, itemID, link)
    local _, kind, value = self:Get(key)
    if kind == "id" then return itemID == value end
    if kind == "name" then return self:TextMatches(value, self:ItemName(itemID, link)) end
    if kind == "quality" then return self:QualityMatches(value, itemID, link) == true end
    return false
end

-- The most specific rule in one table that sets field, with its kind and
-- value. The fourth result reports a rule waiting for the item's data.
local function findIn(rules, itemID, field, nameOf, quality, gear)
    local exact = itemID and rules.ids[itemID]
    if exact and exact[field] then return exact, "id", itemID end
    local best, bestKey, bestWeight
    for key, rule in pairs(rules.names) do
        if rule[field] then
            local name = nameOf()
            if not name then return nil, nil, nil, true end
            local pattern, weight = compile(key)
            if (not best or weight > bestWeight or (weight == bestWeight and key < bestKey)) and name:find(pattern) then
                best, bestKey, bestWeight = rule, key, weight
            end
        end
    end
    if best then return best, "name", bestKey end
    for value, rule in pairs(rules.qualities) do
        if rule[field] then
            local matches = qualityMatches(value, quality, gear)
            if matches == nil then return nil, nil, nil, true end
            local weight = qualityWeight(value)
            if matches and (not best or weight > bestWeight) then best, bestKey, bestWeight = rule, value, weight end
        end
    end
    if best then return best, "quality", bestKey end
end

-- Find the rule that decides field ("mark" or "to") for this item, and its
-- key. The third result is true while missing data could change the answer.
-- guid nil means this character, false means account rules only, and a
-- player GUID checks how another character would treat the item.
function Rules:Find(itemID, link, field, guid)
    local name
    local function nameOf()
        if name == nil then
            name = self:ItemName(itemID, link)
            name = name and name:lower() or false
        end
        return name or nil
    end
    local quality, gear = itemFacts(itemID, link)
    local own = guid == nil
    if own then
        guid = self:PlayerGUID()
        -- This character's own rules are unknown until its GUID loads.
        if not guid and next(A.db.characterRules) then return nil, nil, true end
    end
    local personal = guid and A.db.characterRules[guid]
    if personal then
        local rule, kind, value, pending = findIn(personal, itemID, field, nameOf, quality, gear)
        if pending then return nil, nil, true end
        if rule then return rule, own and ("c:" .. kind .. ":" .. value) or nil end
    end
    local rule, kind, value, pending = findIn(A.db.rules, itemID, field, nameOf, quality, gear)
    if pending then return nil, nil, true end
    if rule then return rule, "a:" .. kind .. ":" .. value end
end

-- The saved recipient for this item, its rule key, and whether a name rule
-- is still waiting for item data.
function Rules:RecipientFor(itemID, link, guid)
    local rule, key, pending = self:Find(itemID, link, "to", guid)
    return rule and rule.to, key, pending
end

function Rules:DescribeQuality(value)
    local level, better, gear = self:ParseQuality(value)
    if level then return self.qualities[level] .. (better and " or better" or "") .. (gear and " gear" or " items") end
end

function Rules:Describe(key)
    local rule, kind, value = self:Get(key)
    if kind == "name" then return 'Name contains "' .. (rule and rule.text or value) .. '"' end
    if kind == "id" then return "Item " .. value end
    if kind == "quality" then return self:DescribeQuality(value) end
end

-- Short source label for mail tooltips and the rule list.
function Rules:Label(key)
    local _, kind, _, scope = self:Get(key)
    local label = kind == "id" and "Item rule" or self:Describe(key)
    return scope == "character" and (label .. ", this character") or label
end
