-- Crafting material rules: matching Trade Goods by kind, precedence between
-- item, name and quality rules, waiting for item data, the editor, the list,
-- Bank deposits and saved data.
return function(M, A, test, eq)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end
    local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function choose(button, label)
        button:Fire("OnClick")
        for _, choice in ipairs(M.menu.choices) do
            if plain(choice.text) == label then choice.callback(); return end
        end
        error("Missing menu choice " .. label)
    end
    local function rowFor(key)
        for _, row in ipairs(A.Settings.ruleRows) do if row:IsShown() and row.key == key then return row end end
    end
    local function rule(category, state, scope)
        assert(A.Store:SetRuleMark({ category = category }, state, scope))
        return A.Rules:KeyFor({ category = category }, scope)
    end
    -- Trade Goods (class 7) subclasses: 5 cloth, 7 metal and stone, 9 herbs, 11 other.
    local function material(guid, slot, subclass, name, options)
        options = options or {}
        options.itemID = options.itemID or (600 + slot)
        options.class, options.subclass = options.class or 7, subclass
        options.name = name or ("Item " .. slot)
        return M.item(guid, 0, slot, options)
    end
    local function setup()
        M.playerName, M.playerGUID = "Main", "Player-1-Main"
        event("PLAYER_LOGIN"); M.tick(0)
        M.bags[0] = {}; bagsChanged()
    end

    test("Trade Goods subclasses map to material categories", function()
        local function category(class, subclass)
            M.info[900] = { itemID = 900, class = class, subclass = subclass }
            return A.Rules:ItemCategory(900)
        end
        eq(category(7, 9), "herbs"); eq(category(7, 7), "metal"); eq(category(7, 5), "cloth")
        eq(category(7, 6), "leather"); eq(category(7, 8), "cooking"); eq(category(7, 10), "elemental")
        eq(category(7, 12), "enchanting")
        for _, subclass in ipairs({ 1, 2, 3 }) do eq(category(7, subclass), "parts") end
        -- Obsolete and unlisted subclasses are still trade goods.
        for _, subclass in ipairs({ 0, 4, 11, 19 }) do eq(category(7, subclass), "other") end
        eq(category(0, 5), false, "a drink is not a crafting material")
        eq(category(2, 7), false)
        M.info[900].missingClass = true
        eq(A.Rules:ItemCategory(900), nil)
        local instant = C_Item.GetItemInfoInstant
        C_Item.GetItemInfoInstant = function(id) return id, "Type", nil, "", 1, 7, nil end
        eq(A.Rules:ItemCategory(900), nil, "a missing subclass is still loading")
        C_Item.GetItemInfoInstant = instant
        eq(A.Rules:ItemCategory(nil), nil)
    end)

    test("a material rule marks new copies of its kind, and all materials covers the rest", function()
        setup()
        local old = material("Item-OldHerb", 1, 9, "Peacebloom"); bagsChanged()
        rule("herbs", "bank"); rule("materials", "locked")
        eq(A.Store:Get(old.guid), nil, "stacks already in the bags keep their marks")
        local herb = material("Item-Herb", 2, 9, "Silverleaf")
        local ore = material("Item-Ore", 3, 7, "Copper Ore")
        local gem = material("Item-Gem", 4, 11, "Malachite")
        local water = material("Item-Water", 5, 5, "Refreshing Spring Water", { class = 0 })
        bagsChanged()
        eq(A.Store:Get(herb.guid), "bank", "one kind of material outranks all materials")
        eq(A.Store:Get(ore.guid), "locked"); eq(A.Store:Get(gem.guid), "locked")
        eq(A.Store:Get(water.guid), nil, "consumables are not materials")
        A.UI:ItemMenu(M.button(0, 2), A.API:Read(0, 2))
        eq(M.menu.title, "New copies: Player Bank (Herbs)")
    end)

    test("item and name rules beat material rules, which beat quality rules", function()
        setup()
        rule("herbs", "bank")
        assert(A.Store:SetRuleMark({ quality = "1" }, "junk"))
        assert(A.Store:SetRuleMark({ text = "Lotus" }, "locked"))
        assert(A.Store:SetRuleMark({ id = 609 }, "mail"))
        local herb = material("Item-Herb", 1, 9, "Peacebloom", { quality = 1 })
        local lotus = material("Item-Lotus", 2, 9, "Black Lotus", { quality = 1 })
        local exact = material("Item-Exact", 9, 9, "Mageroyal", { quality = 1 })
        local cloth = material("Item-Cloth", 3, 5, "Linen Cloth", { quality = 1 })
        bagsChanged()
        eq(A.Store:Get(herb.guid), "bank", "a material rule outranks a quality rule")
        eq(A.Store:Get(lotus.guid), "locked", "a name rule outranks a material rule")
        eq(A.Store:Get(exact.guid), "mail", "an item rule outranks everything")
        eq(A.Store:Get(cloth.guid), "junk", "other materials still follow the quality rule")
        -- A broad rule moved to the top of the list decides first.
        local broad = rule("materials", "auction", "character")
        while A.Store:MoveRulePriority(broad, -1) do end
        local later = material("Item-Later", 4, 9, "Earthroot"); bagsChanged()
        eq(A.Store:Get(later.guid), "auction")
    end)

    test("a material rule waits for the item's class before deciding", function()
        setup()
        rule("metal", "locked")
        local ore = material("Item-Ore", 1, 7, "Tin Ore", { missingClass = true })
        bagsChanged()
        eq(A.Store:Get(ore.guid), nil); eq(A.Store:NeedsItemData(ore.itemID), true)
        ore.missingClass = nil
        event("ITEM_DATA_LOAD_RESULT", ore.itemID, true); M.tick(0)
        eq(A.Store:Get(ore.guid), "locked")
    end)

    test("Herbs to Bank marks gathered herbs, deposits them and leaves withdrawn herbs alone", function()
        setup()
        rule("herbs", "bank")
        local herb = material("Item-Herb", 1, 9, "Peacebloom"); bagsChanged()
        eq(A.Store:Get(herb.guid), "bank")
        BankFrame:Show(); event("BANKFRAME_OPENED"); M.tick(1)
        eq(M.deposited[1], "Item-Herb"); eq(A.char.marks[herb.guid], nil)
        -- A herb taken out of the bank is not marked to go straight back.
        local withdrawn = material("Item-Withdrawn", 2, 9, "Silverleaf"); bagsChanged()
        eq(A.Store:Get(withdrawn.guid), nil)
        BankFrame:Hide(); event("BANKFRAME_CLOSED"); bagsChanged()
        local picked = material("Item-Picked", 3, 9, "Earthroot"); bagsChanged()
        eq(A.Store:Get(picked.guid), "bank")
    end)

    test("the editor creates, lists, moves and removes material rules", function()
        setup()
        local s = A.Settings
        local herb = material("Item-Herb", 1, 9, "Peacebloom")
        material("Item-Ore", 2, 7, "Copper Ore"); bagsChanged()
        s:OpenItemRoutes()
        s.addRule:Fire("OnClick")
        choose(s.ruleMatch, "Crafting material")
        eq(s.ruleItem:IsShown(), false); eq(s.ruleCategory:IsShown(), true); eq(s.ruleQuality:IsShown(), false)
        eq(s.ruleCategory:GetText(), "All crafting materials")
        eq(s.ruleName:GetText(), "In your bags: Copper Ore, Peacebloom")
        choose(s.ruleCategory, "Herbs")
        eq(s.ruleName:GetText(), "In your bags: Peacebloom")
        eq(s:EditorKey(), "a:category:herbs")
        choose(s.ruleMark, "Player Bank")
        s.ruleSave:Fire("OnClick")
        eq(A.db.rules.categories.herbs.mark, "bank")
        assert(A.UI.confirm:IsShown() and A.UI.confirm.body:GetText():find("Herbs matches 1 unmarked stack", 1, true))
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Store:Get(herb.guid), "bank")
        local row = rowFor("a:category:herbs")
        eq(row.item:GetText(), "Herbs"); eq(row.id:GetText(), "Crafting material"); eq(row.mark:GetText(), "Player Bank")
        eq(row.icon.texture, 133939)
        row.scope:Fire("OnClick")
        eq(A.db.rules.categories.herbs, nil); eq(A.db.characterRules["Player-1-Main"].categories.herbs.mark, "bank")
        row = rowFor("c:category:herbs")
        row:Fire("OnClick")
        eq(s.ruleCategory:IsShown(), true); eq(s.ruleCategory:IsEnabled(), false, "a saved rule's condition is fixed")
        s.ruleRemove:Fire("OnClick")
        eq(A.db.characterRules["Player-1-Main"], nil)
    end)

    test("a rule started from an item suggests its kind of material", function()
        setup()
        local s = A.Settings
        material("Item-Ore", 1, 7, "Copper Ore")
        M.item("Item-Sword", 0, 2, { itemID = 700, class = 2, name = "Sword" }); bagsChanged()
        s:OpenItemRoutes(601)
        choose(s.ruleMatch, "Crafting material")
        eq(s.editCategory, "metal"); eq(s.ruleCategory:GetText(), "Ore, bars and stone")
        choose(s.ruleMatch, "Item ID")
        eq(s.ruleItem:GetText(), "601"); eq(s.ruleItem:IsShown(), true); eq(s.ruleCategory:IsShown(), false)
        s.ruleFrame:Hide()
        s:OpenItemRoutes(700)
        choose(s.ruleMatch, "Crafting material")
        eq(s.editCategory, "materials")
        s.ruleFrame:Hide()
    end)

    test("Check an item names the material and the rule that decides it", function()
        setup()
        rule("materials", "locked"); rule("herbs", "bank")
        material("Item-Herb", 1, 9, "Peacebloom"); bagsChanged()
        local text = table.concat(A.Settings:RuleCheckLines(601), "\n")
        assert(text:find("(ID 601, |cffffffffCommon|r, herbs)", 1, true), text)
        assert(text:find("New copies: Player Bank, from Herbs.", 1, true), text)
        assert(text:find("Also matches, but doesn't decide: All crafting materials (Locked).", 1, true), text)
    end)

    test("material rules choose mail recipients, are saved, and survive a reload and a backup", function()
        setup()
        assert(A.Store:SetRuleRecipient({ category = "metal" }, "Smith"))
        rule("metal", "mail")
        local ore = material("Item-Ore", 1, 7, "Copper Ore")
        bagsChanged()
        eq(A.Store:Get(ore.guid), "mail")
        local to, label = A.MailRoutes:Resolve(ore.itemID, "mail", ore.link)
        eq(to, "Smith-Realm"); eq(label, "Ore, bars and stone")
        local text = A.Backup:Export()
        BagMarksDB.rules.categories.gems = { mark = "junk" }
        BagMarksDB.rules.categories[5] = { mark = "junk" }
        BagMarksDB.characterRules["Player-1-Alt"] = { categories = { herbs = { mark = "bank" } } }
        A.Store:Initialize()
        eq(A.db.rules.categories.metal.to, "Smith-Realm")
        eq(A.db.rules.categories.gems, nil); eq(A.db.rules.categories[5], nil)
        eq(A.db.characterRules["Player-1-Alt"].categories.herbs.mark, "bank", "a character with only material rules is kept")
        eq(A.Rules:Counts().account.category, 1)
        assert(A.Diagnostics:Report():find("material=1", 1, true))
        A.db.rules.categories = {}
        assert(A.Store:Import(A.Backup:Read(text)))
        eq(A.db.rules.categories.metal.mark, "mail")
        -- Add rules brings in another account's material rules, marks only.
        A.db.rules.categories = {}
        local added = A.Store:NewRules(A.Backup:Read(text))
        eq(#added, 1); eq(added[1].kind, "category"); eq(added[1].value, "metal")
        eq(A.Store:AddRules(A.Backup:Read(text)), 1)
        eq(A.db.rules.categories.metal.mark, "mail"); eq(A.db.rules.categories.metal.to, nil)
    end)
end
