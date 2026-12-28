-- Rule priority and on/off: rules are checked from the top like firewall
-- rules, new rules go above broader ones, the list reorders them, and a
-- turned-off rule stays listed without acting. Also per-material Mail marks.
return function(M, A, test, eq)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end
    local function rowFor(key)
        for _, row in ipairs(A.Settings.ruleRows) do if row:IsShown() and row.key == key then return row end end
    end
    local function keys()
        local list = {}
        for i, entry in ipairs(A.Rules:Ordered()) do list[i] = entry.key end
        return table.concat(list, " ")
    end
    local function setup()
        M.playerName, M.playerGUID = "Main", "Player-1-Main"
        event("PLAYER_LOGIN"); M.tick(0)
        M.bags[0] = {}; bagsChanged()
    end
    local function herb(guid, slot, name)
        return M.item(guid, 0, slot, { itemID = 2440 + slot, class = 7, subclass = 9, quality = 1, name = name or "Peacebloom" })
    end

    test("new rules go above broader rules, whatever order they are added in", function()
        setup()
        assert(A.Store:SetRuleMark({ quality = "1" }, "junk"))
        assert(A.Store:SetRuleMark({ category = "materials" }, "locked"))
        assert(A.Store:SetRuleMark({ category = "herbs" }, "bank"))
        assert(A.Store:SetRuleMark({ text = "Bloom" }, "auction"))
        assert(A.Store:SetRuleMark({ text = "Peacebloom" }, "mail"))
        assert(A.Store:SetRuleMark({ id = 2441 }, "disenchant"))
        assert(A.Store:SetRuleMark({ text = "Bloom" }, "junk", "character"))
        eq(keys(), "a:id:2441 a:name:peacebloom c:name:bloom a:name:bloom a:category:herbs a:category:materials a:quality:1")
        -- Orders are saved as 1, 2, 3...
        eq(A.db.rules.ids[2441].order, 1); eq(A.db.characterRules["Player-1-Main"].names.bloom.order, 3)
    end)

    test("the first matching rule decides, so moving a broad rule up lets it win", function()
        setup()
        assert(A.Store:SetRuleMark({ category = "herbs" }, "bank"))
        assert(A.Store:SetRuleMark({ text = "Peacebloom" }, "mail"))
        local first = herb("Item-First", 1); bagsChanged()
        eq(A.Store:Get(first.guid), "mail")
        assert(A.Store:MoveRulePriority("a:category:herbs", -1))
        eq(A.Store:MoveRulePriority("a:category:herbs", -1), false, "the top rule can't move up")
        local second = herb("Item-Second", 2); bagsChanged()
        eq(A.Store:Get(second.guid), "bank")
        A.UI:ItemMenu(M.button(0, 2), A.API:Read(0, 2))
        eq(M.menu.title, "New copies: Player Bank (Herbs)")
        -- Recipients follow the same order, separately from marks.
        assert(A.Store:SetRuleRecipient({ text = "Peacebloom" }, "Alchemist"))
        assert(A.Store:SetRuleRecipient({ category = "herbs" }, "Herbalist"))
        eq(A.Rules:RecipientFor(2442, "|Hitem:2442|h[Peacebloom]|h"), "Herbalist-Realm")
        assert(A.Store:MoveRulePriority("a:category:herbs", 1))
        eq(A.Rules:RecipientFor(2442, "|Hitem:2442|h[Peacebloom]|h"), "Alchemist-Realm")
    end)

    test("the list shows rules in priority order with numbers and arrows that reorder them", function()
        setup()
        local s = A.Settings
        assert(A.Store:SetRuleMark({ quality = "0" }, "junk"))
        assert(A.Store:SetRuleMark({ text = "Scroll" }, "mail"))
        assert(A.Store:SetRuleMark({ id = 6948 }, "locked"))
        s:OpenItemRoutes()
        eq(s.ruleRows[1].key, "a:id:6948"); eq(s.ruleRows[2].key, "a:name:scroll"); eq(s.ruleRows[3].key, "a:quality:0")
        eq(s.ruleRows[1].number:GetText(), 1); eq(s.ruleRows[3].number:GetText(), 3)
        eq(s.ruleRows[1].up:IsEnabled(), false); eq(s.ruleRows[1].down:IsEnabled(), true)
        eq(s.ruleRows[3].down:IsEnabled(), false)
        s.ruleRows[3].up:Fire("OnClick")
        eq(s.ruleRows[2].key, "a:quality:0"); eq(s.ruleRows[3].key, "a:name:scroll")
        s.ruleRows[1].down:Fire("OnClick")
        eq(keys(), "a:quality:0 a:id:6948 a:name:scroll")
        -- Filtering keeps the full list's numbers.
        s.ruleSearch:SetText("scroll")
        eq(s.ruleRows[1].key, "a:name:scroll"); eq(s.ruleRows[1].number:GetText(), 3); eq(s.ruleRows[1].up:IsEnabled(), true)
        s.ruleSearch:SetText("")
        s.frame:Hide()
    end)

    test("a turned-off rule stays listed but neither marks nor chooses a recipient", function()
        setup()
        local s = A.Settings
        assert(A.Store:SetRuleRecipient({ category = "herbs" }, "Herbalist"))
        assert(A.Store:SetRuleMark({ category = "herbs" }, "mail"))
        assert(A.Store:SetRuleMark({ category = "materials" }, "locked"))
        local old = herb("Item-Old", 1); bagsChanged()
        eq(A.Store:Get(old.guid), "mail")
        s:OpenItemRoutes()
        local row = rowFor("a:category:herbs")
        eq(row.enabled:GetChecked(), true)
        row.enabled:SetChecked(false); row.enabled:Fire("OnClick")
        eq(A.db.rules.categories.herbs.off, true)
        eq(A.Store:Get(old.guid), "mail", "existing marks are kept")
        row = rowFor("a:category:herbs")
        eq(row.enabled:GetChecked(), false); eq(row.item.textColor[1], .5)
        local later = herb("Item-Later", 2); bagsChanged()
        eq(A.Store:Get(later.guid), "locked", "the next rule decides instead")
        eq(A.Rules:RecipientFor(later.itemID, later.link), nil)
        local text = table.concat(s:RuleCheckLines(later.itemID, later.link), "\n")
        assert(text:find("Herbs (Mail, turned off)", 1, true), text)
        -- The filter finds turned-off rules.
        s.markFilter:Fire("OnClick")
        for _, choice in ipairs(M.menu.choices) do if choice.text == "Turned off rules" then choice.callback() end end
        eq(rowFor("a:category:herbs") ~= nil, true); eq(rowFor("a:category:materials"), nil)
        s.clearRuleFilters:Fire("OnClick")
        -- Editing a turned-off rule says so, and saving keeps it off.
        rowFor("a:category:herbs"):Fire("OnClick")
        assert(s.ruleStatus:GetText():find("turned off", 1, true))
        s.ruleSave:Fire("OnClick")
        eq(A.db.rules.categories.herbs.off, true)
        -- Turning it back on doesn't mark stacks already in the bags.
        local waiting = herb("Item-Waiting", 3); A.Store:RefreshInventory()
        rowFor("a:category:herbs").enabled:SetChecked(true); rowFor("a:category:herbs").enabled:Fire("OnClick")
        eq(A.db.rules.categories.herbs.off, nil)
        bagsChanged(); eq(A.Store:Get(waiting.guid), "locked")
        local newest = herb("Item-Newest", 4); bagsChanged()
        eq(A.Store:Get(newest.guid), "mail")
        s.frame:Hide()
    end)

    test("saves from before priorities keep the old precedence, and order survives a reload and a backup", function()
        setup()
        BagMarksDB.rules = { ids = { [5] = { mark = "mail" } }, names = { ["scroll"] = { text = "Scroll", mark = "junk" } },
            qualities = { ["4+g"] = { mark = "locked" }, ["2"] = { mark = "disenchant" } }, categories = {} }
        BagMarksDB.characterRules = { ["Player-1-Main"] = { ids = {}, names = {}, categories = {},
            qualities = { ["0"] = { mark = "junk" } } } }
        A.Store:Initialize()
        eq(keys(), "c:quality:0 a:id:5 a:name:scroll a:quality:4+g a:quality:2")
        assert(A.Store:MoveRulePriority("a:quality:2", -1))
        assert(A.Store:SetRuleEnabled("a:id:5", false))
        local text = A.Backup:Export()
        A.Store:Initialize()
        eq(keys(), "c:quality:0 a:id:5 a:name:scroll a:quality:2 a:quality:4+g")
        eq(A.db.rules.ids[5].off, true)
        BagMarksDB.rules.qualities["2"].order = "first"
        A.Store:Initialize()
        eq(A.Rules:Position("a:quality:2"), 5, "a damaged order goes last")
        assert(A.Store:Import(A.Backup:Read(text)))
        eq(keys(), "c:quality:0 a:id:5 a:name:scroll a:quality:2 a:quality:4+g"); eq(A.db.rules.ids[5].off, true)
        -- Add rules places each new rule above the first broader rule.
        local backup = A.Backup:Read(text)
        A.db.rules.ids, A.db.rules.qualities = {}, {}
        A.Rules:Renumber()
        eq(A.Store:AddRules(backup), 3)
        eq(keys(), "a:id:5 a:quality:4+g a:quality:2 c:quality:0 a:name:scroll")
    end)

    test("each material is marked for Mail on its own", function()
        setup()
        local s = A.Settings
        A.Store:SetMailRoute("cloth", "Tailor"); A.Store:SetMailRoute("herbs", "Alchemist")
        s:Create(); s.frame:Show(); s:SelectTab("Mail")
        local cloth = s.materialChecks.cloth
        eq(cloth:GetChecked(), false)
        cloth:SetChecked(true); cloth:Fire("OnClick")
        local silk = M.item("Item-Silk", 0, 1, { itemID = 4306, class = 7, subclass = 5, name = "Silk Cloth" })
        local mageweave = M.item("Item-Mageweave", 0, 2, { itemID = 4338, class = 7, subclass = 5, name = "Mageweave Cloth" })
        local peacebloom = herb("Item-Herb", 3); bagsChanged()
        eq(A.Store:Get(silk.guid), "mail"); eq(A.Store:Get(mageweave.guid), "mail")
        eq(A.Store:Get(peacebloom.guid), nil, "herbs are off")
        cloth:SetChecked(false); cloth:Fire("OnClick")
        local more = M.item("Item-MoreSilk", 0, 4, { itemID = 4306, class = 7, subclass = 5, name = "Silk Cloth" }); bagsChanged()
        eq(A.Store:Get(more.guid), nil)
        -- The checkbox column sits right of the Choose button.
        local function x(frame) local point = { frame:GetPoint() }; return point[#point - 1] end
        local field = s.addressFields[1]
        assert(x(field) + field:GetWidth() <= x(field.choose), "the field overlaps Choose")
        assert(x(field.choose) + 68 <= x(cloth), "Choose overlaps the checkbox")
        assert(x(cloth) + 25 <= s.width)
        s.frame:Hide()
        -- A save from before per-material choices had one switch for all.
        BagMarksCharDB.materialMarks, BagMarksCharDB.autoMarkMaterials = nil, true
        A.Store:Initialize()
        for _, material in ipairs(A.MailRoutes.materials) do eq(A.Store:MarksMaterial(material.key), true, material.key) end
        assert(A.Diagnostics:Report():find("materialMarks=cloth,cooking,herbs,leather,metal", 1, true))
    end)
end
