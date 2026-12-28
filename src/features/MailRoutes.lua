local _, A = ...
local Routes = {}
A.MailRoutes = Routes

-- Untranslated Comprehension scrolls in Forever's item data (1.60.1.70959).
-- Ordinary stat scrolls share the consumable subclass, so match exact IDs.
local mageScrolls = {
    [211780] = true, [211784] = true, [211785] = true, [211786] = true, [211787] = true,
    [211853] = true, [211854] = true, [211855] = true,
    [213543] = true, [213544] = true, [213545] = true, [213546] = true, [213547] = true,
    [281015] = true, [281016] = true, [281017] = true, [281018] = true,
}

Routes.materials = {
    { key = "cloth", label = "Cloth", subclass = 5, icon = "INV_Fabric_Linen_01" },
    { key = "cooking", label = "Cooking", subclass = 8, icon = "INV_Misc_Food_15",
        tip = "Meat, fish, eggs and other ingredients used for meals and drinks. Cooking recipes also use this recipient unless you set a recipe destination." },
    { key = "herbs", label = "Herbs", subclass = 9, icon = "INV_Misc_Herb_10" },
    { key = "leather", label = "Leather and hides", subclass = 6, icon = "INV_Misc_LeatherScrap_03" },
    { key = "metal", label = "Ore, bars and stone", subclass = 7, icon = "INV_Ore_Copper_01" },
}

-- Recipe subclasses and teaching items in Forever 1.60.1.70959. The listed
-- item IDs teach a different profession from their subclass, or are filed as Books.
Routes.professions = {
    { key = "recipeAlchemy", label = "Alchemy", subclass = 6, material = "herbs", icon = "Trade_Alchemy" },
    { key = "recipeBlacksmithing", label = "Blacksmithing", subclass = 4, material = "metal", icon = "Trade_BlackSmithing",
        items = { 275598, 275599, 275600, 275601, 275602, 275603 } },
    { key = "recipeCooking", label = "Cooking", subclass = 5, material = "cooking", icon = "INV_Misc_Food_15" },
    { key = "recipeEnchanting", label = "Enchanting", subclass = 8, icon = "Trade_Engraving" },
    { key = "recipeEngineering", label = "Engineering", subclass = 3, icon = "Trade_Engineering" },
    { key = "recipeFirstAid", label = "First Aid", subclass = 7, icon = "Spell_Holy_SealOfSacrifice" },
    { key = "recipeFishing", label = "Fishing", subclass = 9, icon = "Trade_Fishing" },
    { key = "recipeHerbalism", label = "Herbalism", material = "herbs", icon = "Trade_Herbalism", items = { 273106, 273120 } },
    { key = "recipeLeatherworking", label = "Leatherworking", subclass = 1, material = "leather", icon = "Trade_LeatherWorking",
        items = { 275586, 275587 } },
    { key = "recipeMining", label = "Mining", material = "metal", icon = "Trade_Mining", items = { 273097, 273122 } },
    { key = "recipeSkinning", label = "Skinning", material = "leather", icon = "INV_Misc_Pelt_Wolf_01", items = { 273098, 273109 } },
    { key = "recipeTailoring", label = "Tailoring", subclass = 2, material = "cloth", icon = "Trade_Tailoring" },
}

-- Crafting professions by skill line ID. A character keeps new stacks of the
-- Trade Goods its own professions use, listed in Reagents.lua.
Routes.crafts = { [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering",
    [165] = "Leatherworking", [197] = "Tailoring" }
local reagentsBySkill = {}
for skill, items in pairs(A.ProfessionReagents) do
    local set = {}
    for _, id in ipairs(items) do set[id] = true end
    reagentsBySkill[skill] = set
end

-- Reagents for Forever meals and drinks filed outside the Cooking trade-goods
-- subclass, including spices, Winter Squid and Whimsyfin. Other configured
-- material recipients take priority for shared ingredients such as herbs.
local otherCookingReagents = {
    [159] = true, [785] = true, [1179] = true, [1205] = true, [1475] = true, [1645] = true, [1708] = true,
    [2447] = true, [2452] = true, [2596] = true, [2678] = true, [2692] = true, [2894] = true, [3357] = true,
    [3713] = true, [3818] = true, [3821] = true, [4402] = true, [4536] = true, [5051] = true, [5637] = true,
    [6522] = true, [8146] = true, [8150] = true, [8766] = true, [8838] = true, [9061] = true, [13465] = true,
    [13755] = true, [13890] = true, [13893] = true, [17194] = true, [17196] = true, [18255] = true,
    [249796] = true, [251524] = true, [252948] = true,
}

Routes.labels = { bank = "Account default", mageScrolls = "Mage scrolls", recipes = "Recipe default", disenchanter = "Disenchanter",
    auctioneer = "Auction alt", bankCharacter = "Bank character", guildBank = "Guild bank" }
-- A rule recipient saved as this token sends to the guild bank character set
-- in Mail, so changing that name updates every such rule. Character names
-- can't contain "@".
Routes.guildToken = "@guildBank"
-- Marks sent only to one specialist recipient, by route key.
Routes.specialists = { disenchant = "disenchanter", auction = "auctioneer", bankAlt = "bankCharacter" }
local unset = { disenchant = "No disenchanter set", auction = "No auction alt set", bankAlt = "No bank character set" }
-- Recipients that don't depend on an item's class. "bank" is the account default.
local classless = { bank = true, mageScrolls = true, guildBank = true }
for _, key in pairs(Routes.specialists) do classless[key] = true end
local materialsBySubclass, recipesBySubclass, recipesByItem = {}, {}, {}
for _, material in ipairs(Routes.materials) do
    Routes.labels[material.key] = material.label
    materialsBySubclass[material.subclass] = material
end
for _, profession in ipairs(Routes.professions) do
    Routes.labels[profession.key] = profession.label .. " recipes"
    if profession.subclass then recipesBySubclass[profession.subclass] = profession end
    if profession.items then
        for _, id in ipairs(profession.items) do recipesByItem[id] = profession end
    end
end

local function realmName()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if A.Safe(realm) and type(realm) == "string" and realm ~= "" then return realm end
end

local function regionalNames()
    return RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()
end

function Routes:Qualify(name)
    if not name or name == "" then return end
    local character, realm = name:match("^([^-]+)%-(.+)$")
    if not realm then character, realm = name, realmName() end
    if realm then return character .. "-" .. realm:gsub("%s+", "") end
    -- A Forever mail address is regionally unique even before the realm loads.
    if regionalNames() then return character end
end

local function regionalPlayerName(getName, unit)
    if type(getName) ~= "function" then return end
    local ok, first, surname = pcall(getName, unit)
    if not ok or not A.Safe(first) or type(first) ~= "string" or first == "" then return end
    -- Some name APIs return both parts together, others return them separately.
    local separator = Constants and Constants.CharacterNameSeparatorConsts
        and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
    if separator and separator ~= "" and separator ~= " " then
        local start, finish = first:find(separator, 1, true)
        if start then first = first:sub(1, start - 1) .. " " .. first:sub(finish + 1) end
    end
    if first:match("^%S+ %S") then return first end
    if not first:find("[%s%-]") and A.Safe(surname) and type(surname) == "string" and surname ~= ""
        and not surname:find("[%d%s%-]") and surname ~= realmName() then
        return first .. " " .. surname
    end
end

local function playerGUID()
    local guid = UnitGUID and UnitGUID("player")
    if A.Safe(guid) and type(guid) == "string" and guid ~= "" then return guid end
end

function Routes:PlayerAddress()
    if regionalNames() then
        local name = regionalPlayerName(UnitNameUnmodified, "player") or regionalPlayerName(UnitName, "player")
            or regionalPlayerName(UnitFullName, "player")
        if not name then
            local guid = playerGUID()
            if guid then
                name = regionalPlayerName(UnitNameFromGUID, guid)
                if not name and self.senderGUID == guid then name = self.senderName end
            end
        end
        return self:Qualify(name)
    end
    local formatName = NameUtil and NameUtil.GetUnmodifiedUnitFullName or GetUnitName or UnitName
    if formatName then
        local ok, name = pcall(formatName, "player", true)
        if ok and A.Safe(name) and type(name) == "string" then return self:Qualify(name) end
    end
end

function Routes:RememberPlayer()
    local address = self:PlayerAddress()
    if not address then return end
    local name = self:DisplayName(address)
    -- The unit name can disappear after login. Only reuse a name confirmed
    -- in this session for the same player GUID.
    self.senderGUID, self.senderName = playerGUID(), name
    if not A.readOnly then
        A.db.knownCharacters[name] = nil
        A.db.knownCharacters[address] = true
        A.Rules:RememberOwner(address)
    end
end

local function namesEqual(left, right)
    if not left or left == "" or not right or right == "" then return false end
    if strcmputf8i then return strcmputf8i(left, right) == 0 end
    return left:lower() == right:lower()
end

function Routes:SameRecipient(left, right)
    if regionalNames() then
        -- Two characters can save the same regional mailbox with different realm suffixes.
        return namesEqual(self:DisplayName(left), self:DisplayName(right))
    end
    return namesEqual(self:Qualify(left), self:Qualify(right))
end

function Routes:DisplayName(address)
    if address == self.guildToken then return self.labels.guildBank end
    -- Forever's first name and surname are both before the server separator.
    return address and address:match("^[^-]*") or ""
end

-- A saved rule recipient as a mail address: the guild bank token becomes the
-- guild bank character's address, or false while none is set. The second
-- result tells whether the rule names the guild bank.
function Routes:RuleAddress(to)
    if to == self.guildToken then return A.db.mailRoutes.guildBank or false, true end
    return to, false
end

-- What a rule recipient typed or chosen in the editor saves: the guild bank
-- token for "Guild bank", otherwise a full character address (nil while the
-- realm loads).
function Routes:RuleRecipient(name)
    if name == self.guildToken or namesEqual(name, self.labels.guildBank) then return self.guildToken end
    return self:Qualify(name)
end

function Routes:MatchesToField(text, address)
    if text and text:find("-", 1, true) then return self:SameRecipient(text, address) end
    return namesEqual(text, self:DisplayName(address))
end

local function isPlayer(name)
    local player = Routes:PlayerAddress()
    if player then return namesEqual(Routes:DisplayName(name), Routes:DisplayName(player)) end
end

-- A one-letter destination must be a complete, readable character name.
-- Only the server can confirm delivery when the player clicks Send.
function Routes:OneTimeRecipient(text)
    if type(text) ~= "string" or text == "" or #text > 100 or text:find("[%c|]") then return end
    local name, realm = text:match("^([^-]+)%-(.+)$")
    name = name or text
    if name:find("[%p%d]") then return end
    -- Normalized server suffixes can include digits, apostrophes, and
    -- non-ASCII letters. Reject markup, repeated separators and punctuation.
    if realm and (realm:find("[^%w'\128-\255%-]") or realm:find("^%-") or realm:find("%-$")
        or realm:find("--", 1, true)) then return end
    if not name:match("^%S+ %S+$") and (regionalNames() or not name:match("^%S+$")) then return end
    local address = self:Qualify(text)
    if address and isPlayer(address) == false then return address end
end

local function deliverable(name, label)
    -- The fourth result allows only genuinely unassigned Mail in a one-time
    -- letter. Unknown data and routes to the sender must remain in the bags.
    if not name then return nil, "No recipient set", nil, true end
    local own = isPlayer(name)
    if own == nil then return nil, "Character unavailable", name end
    if own then return nil, "Keep on this character", name end
    return name, label
end

function Routes:Deliverable(name, label)
    return deliverable(name, label)
end

function Routes:Fallback()
    if A.char.recipient ~= "" then return deliverable(A.char.recipient, "Character override") end
    return deliverable(A.db.mailRoutes.bank, self.labels.bank)
end

function Routes:RecipeDefault(profession)
    local routes = A.db.mailRoutes
    local key = routes.recipes and "recipes" or profession.material
    return routes[key], self.labels[key]
end

local function recipeDestination(profession)
    local recipient = A.db.mailRoutes[profession.key]
    if recipient then return deliverable(recipient, Routes.labels[profession.key]) end
    local inherited, source = Routes:RecipeDefault(profession)
    if inherited then return deliverable(inherited, source) end
    return Routes:Fallback()
end

local function hasClassRoutes(routes)
    for key in pairs(routes) do
        if not classless[key] then return true end
    end
    return false
end

local function itemCategory(itemID)
    local classes = Enum and Enum.ItemClass
    local ok, _, _, _, _, _, class, subclass = pcall(C_Item and C_Item.GetItemInfoInstant, itemID)
    if classes and classes.Tradegoods and classes.Recipe and ok and A.Safe(class) and type(class) == "number"
        and A.Safe(subclass) and type(subclass) == "number" then return class, subclass end
end

local function materialRoute(itemID, class, subclass, routes)
    local material = class == Enum.ItemClass.Tradegoods and materialsBySubclass[subclass]
    if material and routes[material.key] then return material.key end
    if routes.cooking and otherCookingReagents[itemID] then return "cooking" end
end

-- The configured material route, false for none, nil while still loading.
function Routes:MaterialKey(itemID)
    local class, subclass = itemCategory(itemID)
    if not class then return nil end
    return materialRoute(itemID, class, subclass, A.db.mailRoutes) or false
end

-- This character's crafting professions, from the Professions book. A nil
-- index or skill line means the client hasn't loaded them yet, so the saved
-- list stays.
local function readProfessions(ok, ...)
    if not ok then return end
    local known = {}
    for i = 1, select("#", ...) do
        local index = select(i, ...)
        if not A.Safe(index) then return end
        if type(index) == "number" then
            local read, _, _, _, _, _, _, skill = pcall(GetProfessionInfo, index)
            if not read or not A.Safe(skill) or type(skill) ~= "number" then return end
            if Routes.crafts[skill] then known[skill] = true end
        end
    end
    return known
end

function Routes:RememberProfessions()
    if A.readOnly or type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return end
    local known = readProfessions(pcall(GetProfessions))
    if known then A.char.professions = known end
end

-- The name of this character's crafting profession that uses the item, or
-- nil. With two, the first alphabetically.
function Routes:UsedBy(itemID)
    local found
    for skill in pairs(A.char.professions) do
        local label = self.crafts[skill]
        if label and reagentsBySkill[skill] and reagentsBySkill[skill][itemID] and (not found or label < found) then
            found = label
        end
    end
    return found
end

-- A preference for a particular crafter breaks ties. Two different
-- preferred recipients for the same reagent still require an item rule.
function Routes:Crafter(itemID)
    if not A.char.routeProfessions then return end
    local candidates, preferred = {}, {}
    for skill, items in pairs(reagentsBySkill) do
        if items[itemID] then
            local chosen, label = A.db.crafters[skill], self.crafts[skill]
            if chosen then
                local person = A.db.roster[chosen]
                if chosen == A.Rules:PlayerGUID() then return nil, "Preferred crafter is here" end
                if not person or not person.crafts[skill] or not A.Stock:Recipient(chosen) then
                    return nil, "Preferred crafter unavailable"
                end
                if not preferred[chosen] or label < preferred[chosen] then preferred[chosen] = label end
            else
                for guid, row in pairs(A.db.roster) do
                    if row.crafts[skill] and guid ~= A.Rules:PlayerGUID() and (not candidates[guid] or label < candidates[guid]) then
                        candidates[guid] = label
                    end
                end
            end
        end
    end
    local choices = next(preferred) and preferred or candidates
    local guid, craft = next(choices)
    if guid then
        if next(choices, guid) then return nil, "Several crafters use this item" end
        local address = A.Stock:Recipient(guid)
        if not address then return nil, "Crafter unavailable" end
        return address, craft
    end
end

function Routes:SetCrafter(skill, guid)
    if A.readOnly or not self.crafts[skill] then return end
    local row = guid and A.db.roster[guid]
    if guid and (not row or not row.crafts[skill]) then return end
    A.db.crafters[skill] = guid
    A.Settings:RulesChanged()
    A.Refresh()
end

local function suggestedRoute(itemID, source)
    if not source or source == "stock" then
        local to = A.Stock:Destination(itemID)
        if to then return to, "Stock target", "stock" end
        if source then return nil, "No active stock request" end
    end
    local to, craft = Routes:Crafter(itemID)
    if to then return to, craft, "craft" end
    return nil, craft or (source and "No active crafter")
end

-- Explicit category opt-ins outrank this character's stock and profession
-- routing. An unchecked category with a recipient remains manual.
-- Rule recipients still determine where that stack goes, including holding it
-- on this character. A nil decision waits for item data or the sender's name.
-- Without a rule recipient, a material this character's professions use stays
-- unmarked; the second result names that profession.
function Routes:ShouldMarkMaterial(itemID, link)
    local routes = A.db.mailRoutes
    local configured = false
    for _, material in ipairs(self.materials) do
        if routes[material.key] and A.Store:MarksMaterial(material.key) then configured = true; break end
    end
    local smart = A.char.supplyStock or A.char.routeProfessions
    if not configured and not smart then return false end
    local key = false
    if configured or hasClassRoutes(routes) then key = self:MaterialKey(itemID) end
    if key == nil then return nil end
    if key and not A.Store:MarksMaterial(key) then return false end
    local ruleTo, _, pending = A.Rules:RecipientFor(itemID, link)
    if pending then return nil end
    if ruleTo == false then return false end -- A guild bank rule without a guild bank set.
    if not key and (not smart or ruleTo or (A.mailOpen and A.Mail.received)) then return false end
    if not ruleTo and A.db.keepProfessionMaterials then
        local craft = self:UsedBy(itemID)
        if craft then return false, craft end
    end
    if not key then
        if not A.Rules:PlayerGUID() or not self:PlayerAddress() then return nil end
        local to, _, source = suggestedRoute(itemID)
        if not to then return false end
        -- Dedicated recipe and scroll routes can supersede this shortcut.
        local resolved, _, _, _, waiting = self:Resolve(itemID, "mail", link)
        if waiting then return nil end
        if not self:SameRecipient(to, resolved) then return false end
        return true, nil, source
    end
    local own = isPlayer(ruleTo or routes[key])
    if own ~= nil then return not own end
end

-- Whether Mail for this item stays with the current character: true, false,
-- or nil while the item or player's name is unavailable. Shared rules use this so a
-- "Mail to Mage" rule leaves the Mage's own copies unmarked. state is the
-- mark to check, Mail by default.
function Routes:KeepsHere(itemID, link, state)
    local to, _, configured, _, pending = self:Resolve(itemID, state or "mail", link)
    if pending then return nil end
    if to or not configured then return false end
    return isPlayer(configured)
end

-- link adds the item's full display name for name rules. The fifth result
-- distinguishes a pending lookup from an intentionally unassigned item.
function Routes:Resolve(itemID, state, link, guid)
    local routes = A.db.mailRoutes
    local specialist = self.specialists[state]
    if specialist then
        if not routes[specialist] then return nil, unset[state] end
        return deliverable(routes[specialist], self.labels[specialist])
    end
    local mark = guid and A.char.marks[guid]
    local source = mark and mark.smart
    if source == "stock" and not A.char.supplyStock then return nil, "Stock routing paused" end
    if source == "craft" and not A.char.routeProfessions then return nil, "Profession routing paused" end
    if mark and mark.supply then
        local to = A.Stock:Recipient(mark.supply)
        if not to or A.Stock:Target(itemID, mark.supply) == 0 then return nil, "Stock target unavailable" end
        return to, "Stock target"
    end
    local ruleTo, ruleKey, pending, guild = A.Rules:RecipientFor(itemID, link)
    if ruleTo then return deliverable(ruleTo, A.Rules:Label(ruleKey) .. (guild and ", guild bank" or "")) end
    if ruleTo == false then return nil, "No guild bank set" end
    if pending then return nil, "Item name loading", nil, nil, true end
    if mageScrolls[itemID] then
        if routes.mageScrolls then return deliverable(routes.mageScrolls, self.labels.mageScrolls) end
        if source then return suggestedRoute(itemID, source) end
        return self:Fallback()
    end
    local profession = recipesByItem[itemID]
    if profession then return recipeDestination(profession) end
    if hasClassRoutes(routes) then
        local class, subclass = itemCategory(itemID)
        if not class then return nil, "Item category unknown", nil, nil, true end
        if class == Enum.ItemClass.Recipe and recipesBySubclass[subclass] then
            return recipeDestination(recipesBySubclass[subclass])
        end
        local key = materialRoute(itemID, class, subclass, routes)
        if key then return deliverable(routes[key], self.labels[key]) end
    end
    if source or A.char.routeProfessions or A.char.supplyStock then
        local to, label = suggestedRoute(itemID, source)
        if to or label then return to, label end
    end
    return self:Fallback()
end

-- Where a character forwards Mail it receives: only a rule that marks the
-- item Mail and names another recipient sends it on.
local function forwards(itemID, link, address)
    if not A.db.rememberItemTypes or not A.IsFeatureEnabled("mail") then return end
    local guid = A.Rules:OwnerGUID(address) or false
    if isPlayer(address) then guid = nil end
    local rule, _, pending = A.Rules:Find(itemID, link, "mark", guid)
    if pending or not rule or rule.mark ~= "mail" then return end
    local to = A.Rules:RecipientFor(itemID, link, guid)
    if to and not Routes:SameRecipient(to, address) then return to end
end

-- Follow a stack marked Mail to each character it would reach. Without
-- start, the trip begins here with this character's full mail settings;
-- with start, from that character through its rules. Returns the addresses
-- along a loop, ending with the repeated one, or nil.
function Routes:LoopPath(itemID, link, start, firstRecipient)
    local to
    if start then
        to = forwards(itemID, link, start)
    else
        start = self:PlayerAddress()
        to = start and (firstRecipient or self:Resolve(itemID, "mail", link))
    end
    if not to then return end
    local path = { start }
    for _ = 1, 20 do
        for _, seen in ipairs(path) do
            if self:SameRecipient(seen, to) then path[#path + 1] = to; return path end
        end
        path[#path + 1] = to
        to = forwards(itemID, link, to)
        if not to then return end
    end
end

-- A loop starting from this character or from any character with its own
-- rules. Loops need a character rule or this character's settings, since
-- account recipients are the same for everyone.
function Routes:AnyLoop(itemID, link)
    local path = self:LoopPath(itemID, link)
    if path then return path end
    for _, rules in pairs(A.db.characterRules) do
        if rules.owner and not isPlayer(rules.owner) then
            path = self:LoopPath(itemID, link, rules.owner)
            if path then return path end
        end
    end
end

function Routes:Tooltip(itemID, state, link, guid)
    local recipient, reason = self:Resolve(itemID, state, link, guid)
    if self.specialists[state] then
        return A.states[state] .. " (" .. (recipient and ("Mail to " .. self:DisplayName(recipient)) or reason) .. ")"
    end
    if recipient then return "Mail to " .. self:DisplayName(recipient) .. " (" .. reason .. ")" end
    return "Mail (" .. reason .. ")"
end
