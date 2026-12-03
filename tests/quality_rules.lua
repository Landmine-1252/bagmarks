-- Quality rules: matching by quality and gear, precedence below item and name
-- rules, waiting for item data, the editor, the list, and saved data.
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
    local function rule(value, state, scope)
        assert(A.Store:SetRuleMark({ quality = value }, state, scope))
        return A.Rules:KeyFor({ quality = value }, scope)
    end
    -- class 2 is a weapon, 4 armor and 7 trade goods.
    local function item(guid, slot, quality, class, name)
        return M.item(guid, 0, slot, { itemID = 400 + slot, quality = quality, class = class or 7, name = name or ("Item " .. slot) })
    end
    local function setup()
        M.playerName, M.playerGUID = "Main", "Player-1-Main"
        event("PLAYER_LOGIN"); M.tick(0)
        M.bags[0] = {}; bagsChanged()
    end

    test("a quality rule marks new copies of its quality, and Gear only limits it to weapons and armor", function()
        setup()
        local old = item("Item-OldEpic", 1, 4, 2); bagsChanged()
        rule("4+g", "locked"); rule("0", "junk")
        eq(A.Store:Get(old.guid), nil, "stacks already in the bags keep their marks")
        local sword = item("Item-Sword", 2, 4, 2)
        local legendary = item("Item-Legendary", 3, 5, 4)
        local epicCloth = item("Item-EpicCloth", 4, 4, 7)
        local rareSword = item("Item-RareSword", 5, 3, 2)
        local grey = item("Item-Grey", 6, 0, 7)
        local plainItem = item("Item-Common", 7, 1, 7)
        bagsChanged()
        eq(A.Store:Get(sword.guid), "locked"); eq(A.Store:Get(legendary.guid), "locked")
        eq(A.Store:Get(epicCloth.guid), nil, "Gear only skips trade goods")
        eq(A.Store:Get(rareSword.guid), nil, "Epic or better skips Rare")
        eq(A.Store:Get(grey.guid), "junk"); eq(A.Store:Get(plainItem.guid), nil)
        A.UI:ItemMenu(M.button(0, 2), A.API:Read(0, 2))
        eq(M.menu.title, "New copies: Locked (Epic or better gear)")
    end)

    test("item and name rules beat quality rules, and the narrowest quality wins", function()
        setup()
        rule("2+", "disenchant"); rule("3", "auction"); rule("4+g", "locked")
        assert(A.Store:SetRuleMark({ text = "Blade" }, "junk"))
        assert(A.Store:SetRuleMark({ id = 409 }, "mail"))
        local epic = item("Item-Epic", 1, 4, 2)
        local rare = item("Item-Rare", 2, 3, 2)
        local green = item("Item-Green", 3, 2, 4)
        local rareCloth = item("Item-RareCloth", 4, 3, 7)
        local blade = item("Item-Blade", 5, 4, 2, "Shadow Blade")
        local exact = item("Item-Exact", 9, 4, 2)
        bagsChanged()
        eq(A.Store:Get(epic.guid), "locked", "gear only outranks broader qualities")
        eq(A.Store:Get(rare.guid), "auction", "an exact quality outranks or better")
        eq(A.Store:Get(green.guid), "disenchant"); eq(A.Store:Get(rareCloth.guid), "auction")
        eq(A.Store:Get(blade.guid), "junk", "a name rule outranks quality rules")
        eq(A.Store:Get(exact.guid), "mail", "an item rule outranks everything")
        -- A broad rule moved to the top of the list decides first.
        local broad = rule("1+", "junk", "character")
        while A.Store:MoveRulePriority(broad, -1) do end
        local later = item("Item-Later", 6, 4, 2); bagsChanged()
        eq(A.Store:Get(later.guid), "junk")
    end)

    test("gear only outranks an exact quality, which outranks or better at the same quality", function()
        setup()
        rule("4", "auction"); rule("3+g", "locked")
        for level = 1, 3 do rule(tostring(level), "junk"); rule(level .. "+", "disenchant") end
        local sword = item("Item-Sword", 1, 4, 2)
        local robe = item("Item-Robe", 2, 4, 7)
        local common, green, rare = item("Item-Common", 3, 1, 7), item("Item-Green", 4, 2, 7), item("Item-Rare", 5, 3, 7)
        bagsChanged()
        eq(A.Store:Get(sword.guid), "locked"); eq(A.Store:Get(robe.guid), "auction")
        for _, stack in ipairs({ common, green, rare }) do eq(A.Store:Get(stack.guid), "junk", stack.guid) end
    end)

    test("a quality rule waits for item data before deciding", function()
        setup()
        rule("4", "locked")
        local loading = item("Item-Loading", 1, 4, 2)
        loading.uncached = true
        bagsChanged()
        eq(A.Store:Get(loading.guid), nil); eq(A.Store:NeedsItemData(loading.itemID), true)
        loading.uncached = nil
        event("ITEM_DATA_LOAD_RESULT", loading.itemID, true); M.tick(0)
        eq(A.Store:Get(loading.guid), "locked")
    end)

    test("the editor creates, lists, moves and removes quality rules", function()
        setup()
        local s = A.Settings
        local epic = item("Item-Epic", 1, 4, 4, "Robe of Stars")
        item("Item-Rare", 2, 3, 2, "Rare Sword"); bagsChanged()
        s:OpenItemRoutes()
        s.addRule:Fire("OnClick")
        choose(s.ruleMatch, "Quality")
        eq(s.ruleItem:IsShown(), false); eq(s.ruleQuality:IsShown(), true); eq(s.ruleGear:IsShown(), true)
        choose(s.ruleQuality, "Epic or better")
        eq(s.ruleName:GetText(), "In your bags: Robe of Stars")
        s.ruleGear:SetChecked(true); s.ruleGear:Fire("OnClick")
        eq(s:EditorKey(), "a:quality:4+g")
        choose(s.ruleMark, "Locked")
        s.ruleSave:Fire("OnClick")
        eq(A.db.rules.qualities["4+g"].mark, "locked")
        assert(A.UI.confirm:IsShown() and A.UI.confirm.body:GetText():find("Epic or better gear matches 1 unmarked stack", 1, true))
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Store:Get(epic.guid), "locked")
        local row = rowFor("a:quality:4+g")
        eq(plain(row.item:GetText()), "Epic or better gear"); eq(row.id:GetText(), "Item quality"); eq(row.mark:GetText(), "Locked")
        assert(row.item:GetText():find("|cffa335ee", 1, true), "the rule shows its quality's color")
        row.scope:Fire("OnClick")
        eq(A.db.rules.qualities["4+g"], nil); eq(A.db.characterRules["Player-1-Main"].qualities["4+g"].mark, "locked")
        row = rowFor("c:quality:4+g")
        row:Fire("OnClick")
        eq(s.ruleQuality:IsEnabled(), false, "a saved rule's condition is fixed"); eq(s.ruleGear:IsEnabled(), false)
        s.ruleRemove:Fire("OnClick")
        eq(A.db.characterRules["Player-1-Main"], nil)
    end)

    test("a rule started from an item suggests its quality, and gear only for gear", function()
        setup()
        local s = A.Settings
        item("Item-Rare", 1, 3, 2, "Rare Sword"); bagsChanged()
        s:OpenItemRoutes(401)
        choose(s.ruleMatch, "Quality")
        eq(s.editQuality, "3g"); eq(plain(s.ruleQuality:GetText()), "Rare"); eq(s.ruleGear:GetChecked(), true)
        choose(s.ruleMatch, "Item ID")
        eq(s.ruleItem:GetText(), "401"); eq(s.ruleItem:IsShown(), true)
        choose(s.ruleMatch, "Name contains")
        eq(s.ruleItem:GetText(), "Rare Sword", "the item's name is offered after Quality too")
        s.ruleFrame:Hide()
    end)

    test("quality rules choose mail recipients, are saved, and survive a reload and a backup", function()
        setup()
        assert(A.Store:SetRuleRecipient({ quality = "2g" }, "Enchanter"))
        rule("2g", "mail")
        local green = item("Item-Green", 1, 2, 4)
        bagsChanged()
        eq(A.Store:Get(green.guid), "mail")
        local to, label = A.MailRoutes:Resolve(green.itemID, "mail", green.link)
        eq(to, "Enchanter-Realm"); eq(label, "Uncommon gear")
        local text = A.Backup:Export()
        BagMarksDB.rules.qualities["9"] = { mark = "junk" }
        BagMarksDB.rules.qualities["4x"] = { mark = "junk" }
        BagMarksDB.rules.qualities["+4"] = { mark = "junk" }
        A.Store:Initialize()
        eq(A.db.rules.qualities["2g"].to, "Enchanter-Realm")
        eq(A.db.rules.qualities["9"], nil); eq(A.db.rules.qualities["4x"], nil); eq(A.db.rules.qualities["+4"], nil)
        eq(A.Rules:Counts().account.quality, 1)
        assert(A.Diagnostics:Report():find("quality=1", 1, true))
        A.db.rules.qualities = {}
        assert(A.Store:Import(A.Backup:Read(text)))
        eq(A.db.rules.qualities["2g"].mark, "mail")
    end)
end
