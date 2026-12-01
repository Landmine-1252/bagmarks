-- Item rules. A rule matches one item ID or text in an item's name. It can
-- mark new copies, choose where marked Mail goes, or both.
--
-- Account rules apply to every character. A character rule applies only to
-- the character that saved it, and comes before account rules. Within each
-- scope, the most specific rule that sets a field decides it: an item-ID rule
-- outranks any name rule, and longer name text outranks shorter. The mark and
-- the recipient are decided separately.
local _, A = ...
local Rules = { maxText = 50 }
A.Rules = Rules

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
        rules = { ids = {}, names = {}, owner = A.MailRoutes:PlayerAddress() }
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
    local _, key = self:Normalize(match.text)
    return key and (prefix .. ":name:" .. key)
end

-- Return a saved rule with its kind ("id" or "name"), its item ID or text
-- key, and its scope. The kind, value and scope are returned even when no
-- rule is saved under the key.
function Rules:Get(key)
    if type(key) ~= "string" then return end
    local prefix, kind, value = key:match("^([ac]):(%a+):(.+)$")
    local scope = scopes[prefix]
    if kind == "id" then value = tonumber(value) end
    if not scope or not value or (kind ~= "id" and kind ~= "name") then return end
    local rules = self:Table(scope)
    return rules and rules[kind == "id" and "ids" or "names"][value], kind, value, scope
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

-- Account item and name rules, then this character's.
function Rules:Counts()
    local counts = { account = { 0, 0 }, character = { 0, 0 } }
    self:Each(function(_, _, kind, _, scope)
        local index = kind == "id" and 1 or 2
        counts[scope][index] = counts[scope][index] + 1
    end)
    return counts.account[1], counts.account[2], counts.character[1], counts.character[2]
end

-- Whether a stack satisfies the rule's own condition, ignoring other rules.
function Rules:Matches(key, itemID, link)
    local _, kind, value = self:Get(key)
    if kind == "id" then return itemID == value end
    if kind == "name" then return self:TextMatches(value, self:ItemName(itemID, link)) end
    return false
end

-- The most specific rule in one table that sets field, with its kind and
-- value. The fourth result reports a name rule waiting for the item's name.
local function findIn(rules, itemID, field, nameOf)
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
    local own = guid == nil
    if own then
        guid = self:PlayerGUID()
        -- This character's own rules are unknown until its GUID loads.
        if not guid and next(A.db.characterRules) then return nil, nil, true end
    end
    local personal = guid and A.db.characterRules[guid]
    if personal then
        local rule, kind, value, pending = findIn(personal, itemID, field, nameOf)
        if pending then return nil, nil, true end
        if rule then return rule, own and ("c:" .. kind .. ":" .. value) or nil end
    end
    local rule, kind, value, pending = findIn(A.db.rules, itemID, field, nameOf)
    if pending then return nil, nil, true end
    if rule then return rule, "a:" .. kind .. ":" .. value end
end

-- The saved recipient for this item, its rule key, and whether a name rule
-- is still waiting for item data.
function Rules:RecipientFor(itemID, link, guid)
    local rule, key, pending = self:Find(itemID, link, "to", guid)
    return rule and rule.to, key, pending
end

function Rules:Describe(key)
    local rule, kind, value = self:Get(key)
    if kind == "name" then return 'Name contains "' .. (rule and rule.text or value) .. '"' end
    if kind == "id" then return "Item " .. value end
end

-- Short source label for mail tooltips and the rule list.
function Rules:Label(key)
    local _, kind, _, scope = self:Get(key)
    local label = kind == "name" and self:Describe(key) or "Item rule"
    return scope == "character" and (label .. ", this character") or label
end
