return function(M, A, test, eq, mark)
    local feather = 17056
    local function event(name) A.eventFrame:Fire("OnEvent", name) end
    local function bagsChanged()
        event("BAG_UPDATE_DELAYED")
        M.tick(0)
    end
    local function remember(value)
        local check = A.Settings.checks.rememberItemTypes
        check:SetChecked(value)
        check:Fire("OnClick")
    end
    local function item(guid, slot, count)
        return M.item(guid, 0, slot, { itemID = feather, name = "Light Feather", count = count })
    end
    local function choose(slot, label)
        local button = M.button(0, slot)
        A.UI:ItemMenu(button, A.API:Read(0, slot))
        for _, choice in ipairs(M.menu.choices) do
            if choice.text == label then choice.callback(); return end
        end
        error("missing marking choice " .. label)
    end
    local function markAndRemember(slot, label, state)
        choose(slot, label)
        A.Store:SetTypeRule(feather, state)
    end

    test("only an explicit rule marks future copies, even with saved rules enabled", function()
        eq(A.db.rememberItemTypes, true)
        item("Item-First", 1); choose(1, "Mark for Mail")
        item("Item-Old", 2); bagsChanged()
        eq(A.Store:Get("Item-Old"), nil); eq(A.Rules:HasMarks(), false)
        remember(true); item("Item-BeforeRule", 3); bagsChanged()
        eq(A.Store:Get("Item-BeforeRule"), nil)
        item("Item-Unscanned", 4); choose(1, "Mark for Mail")
        eq(A.Rules:IDMark(feather), nil)
        A.Store:SetTypeRule(feather, "mail")
        eq(A.Rules:IDMark(feather), "mail")
        for _, guid in ipairs({ "Item-Old", "Item-BeforeRule", "Item-Unscanned" }) do eq(A.Store:Get(guid), nil) end
        item("Item-After", 5); M.item("Item-DifferentID", 0, 6, { itemID = 123, name = "Light Feather" })
        bagsChanged(); eq(A.Store:Get("Item-After"), "mail"); eq(A.Store:Get("Item-DifferentID"), nil)
    end)

    test("later feathers auto-attach with the saved recipient and subject after a reload", function()
        remember(true); item("Item-Sent", 1); markAndRemember(1, "Mark for Mail", "mail")
        A.char.recipient = "Bankalt-Realm"
        M.bags[0][1] = nil
        A.Store:Initialize()
        local fresh = item("Item-New", 1, 7)
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(1)
        eq(M.attachments[1], fresh); eq(A.Store:Get(fresh.guid), "mail")
        eq(SendMailSubjectEditBox:GetText(), "Light Feather (7)"); eq(SendMailNameEditBox:GetText(), "Bankalt")
        eq(A.char.review[fresh.guid], nil)
    end)

    for _, interruption in ipairs({ "zero slots", "unreadable item" }) do
        test("an existing unmarked copy stays unmarked after a scan with " .. interruption, function()
            remember(true)
            item("Item-Teacher", 1)
            local existing = M.item("Item-AlreadyOwned", 1, 1, { itemID = feather })
            markAndRemember(1, "Mark for Disenchanting", "disenchant")
            local bag = M.bags[1]
            if interruption == "zero slots" then M.bags[1] = nil else existing.secretID = M.secret end
            bagsChanged()
            M.bags[1], existing.secretID = bag, nil
            local fresh = M.item("Item-NewCopy", 1, 2, { itemID = feather })
            bagsChanged()
            eq(A.Store:Get(existing.guid), nil)
            eq(A.Store:Get(fresh.guid), "disenchant")
        end)
    end

    test("a new rule waits for its unreadable bag without delaying another item rule", function()
        M.bags[0] = {}
        A.Store:SetTypeRule(100, "mail")
        local old = M.item("Item-Unreadable", 1, 1, { itemID = feather, secretID = M.secret })
        A.Store:SetTypeRule(feather, "junk")
        A.Store:Initialize()
        old.secretID = nil
        M.item("Item-NewOther", 1, 2, { itemID = 100 })
        bagsChanged()
        eq(A.Store:Get(old.guid), nil); eq(A.Store:Get("Item-NewOther"), "mail")
        M.item("Item-Next", 1, 3, { itemID = feather }); bagsChanged()
        eq(A.Store:Get("Item-Next"), "junk")
    end)

    test("an outstanding material lookup cannot apply a new item rule to existing cloth", function()
        M.bags[0] = {}
        A.Store:SetMailRoute("cloth", "Tailor"); A.Store:SetAutoMarkMaterials(true)
        local cloth = M.item("Item-UnknownCloth", 0, 1, { itemID = 2589, class = 7, subclass = 5, missingClass = true })
        bagsChanged(); eq(A.Store:NeedsItemData(2589), true)
        A.Store:SetTypeRule(2589, "junk")
        cloth.missingClass = nil; bagsChanged()
        eq(A.Store:Get(cloth.guid), nil)
        M.item("Item-FreshCloth", 0, 2, { itemID = 2589, class = 7, subclass = 5 }); bagsChanged()
        eq(A.Store:Get("Item-FreshCloth"), "junk")
    end)

    test("a split from a readable Locked stack is detected during a partial bag scan", function()
        remember(true)
        local source = item("Item-LockedSource", 1, 4)
        choose(1, "Lock Item")
        item("Item-Teacher", 2); markAndRemember(2, "Mark for Disenchanting", "disenchant")
        item("Item-Unreadable", 3).secretID = M.secret
        source.count = 2
        local split = item("Item-SplitOff", 4, 2)
        bagsChanged()
        eq(A.Store:Get(split.guid), nil)
        eq(A.char.review[split.guid], true)
    end)

    test("hover, explicit stack marks and Clear preserve the saved rule", function()
        remember(true); item("Item-First", 1); item("Item-Second", 2)
        A.SetOption("markingAction", "cycle")
        local button = M.button(0, 1)
        A.Bags:Discover(); M.mouseFoci = { button }
        BagMarks_MarkHoveredItem(); eq(A.Rules:IDMark(feather), nil)
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-First"), "junk"); eq(A.Rules:IDMark(feather), nil)
        A.Store:SetTypeRule(feather, "mail")
        item("Item-Mail", 3); bagsChanged()
        BagMarks_MarkHoveredItem(); eq(A.Rules:IDMark(feather), "mail"); eq(A.Store:Get("Item-Mail"), "mail")
        choose(2, "Lock Item")
        eq(A.Store:Get("Item-Second"), "locked")
        choose(1, "Mark for Disenchanting"); A.Store:Initialize()
        eq(A.Store:Get("Item-First"), "disenchant"); eq(A.Rules:IDMark(feather), "mail")
        choose(1, "Clear Mark"); item("Item-Another", 4); bagsChanged()
        eq(A.Store:Get("Item-First"), nil); eq(A.Store:Get("Item-Another"), "mail")
        A.Store:SetTypeRule(feather, nil); item("Item-Normal", 5); bagsChanged()
        eq(A.Rules:IDMark(feather), nil); eq(A.Store:Get("Item-Normal"), nil)
        eq(A.Store:Get("Item-Mail"), "mail"); eq(A.Store:Get("Item-Another"), "mail")
    end)

    test("Clear Mark keeps the short label when clearing only the selected stack", function()
        remember(true); item("Item-First", 1); choose(1, "Lock Item"); choose(1, "Clear Mark")
        markAndRemember(1, "Mark for Mail", "mail"); A.Store:SetMailRoute(feather, "Mage")
        remember(false); choose(1, "Clear Mark")
        eq(A.Store:Get("Item-First"), nil); eq(A.Rules:IDMark(feather), "mail")
        eq(A.MailRoutes:DisplayName(A.Rules:IDRecipient(feather)), "Mage")
        remember(true); choose(1, "Clear Mark")
        eq(A.Rules:IDMark(feather), "mail"); eq(A.MailRoutes:DisplayName(A.Rules:IDRecipient(feather)), "Mage")
    end)

    test("remembered types allow fresh units in existing stacks and matching split or merge sources", function()
        remember(true); local old = item("Item-Old", 1, 4)
        local source = item("Item-Source", 2, 3); markAndRemember(2, "Mark for Mail", "mail")
        old.count = 6; source.count = 4; bagsChanged()
        eq(A.Store:Get(old.guid), "mail"); assert(A.Store:Eligible(A.API:Read(0, 2), "mail"))
        source.count = 2; local split = item("Item-Split", 3, 2); bagsChanged()
        eq(A.Store:Get(split.guid), "mail"); eq(A.char.review[split.guid], nil)
        M.bags[0][3] = nil; old.count = 8; bagsChanged()
        assert(A.Store:Eligible(A.API:Read(0, 1), "mail"))
    end)

    for _, override in ipairs({ "locked", "junk", "review" }) do
        test("a remembered type still requires review after a merge from " .. override, function()
            remember(true)
            local first = item("Item-First", 1, 4); local second = item("Item-Second", 2, 3)
            if override ~= "review" then A.Store:Set(A.API:Read(0, 1), override) end
            markAndRemember(2, "Mark for Mail", "mail")
            if override == "review" then A.char.review[first.guid] = true end
            first.count = 1; second.count = 5; local split = item("Item-Split", 3); bagsChanged()
            eq(A.char.review[second.guid], true); eq(A.char.review[split.guid], true)
            eq(A.Store:Get(split.guid), nil); eq(A.Operations:Eligible(A.API:Read(0, 2), "mail"), false)
            second.count = 6; bagsChanged(); eq(A.char.review[second.guid], true)
            choose(2, "Mark for Mail"); eq(A.char.review[second.guid], nil)
        end)
    end

    test("pausing and resetting stop rule application and preserve previously marked stacks", function()
        remember(true); item("Item-First", 1); markAndRemember(1, "Mark for Mail", "mail")
        remember(false); choose(1, "Mark as Junk"); item("Item-Paused", 2)
        remember(true); bagsChanged()
        eq(A.Rules:IDMark(feather), "mail"); eq(A.Store:Get("Item-Paused"), nil)
        eq(A.Store:Get("Item-First"), "junk")
        item("Item-Resumed", 3); bagsChanged(); eq(A.Store:Get("Item-Resumed"), "mail")
        A.Store:ResetSettings(); item("Item-Reset", 4); bagsChanged()
        eq(A.db.rememberItemTypes, false); eq(A.Store:Get("Item-Reset"), nil); eq(A.Rules:IDMark(feather), "mail")
    end)

    test("resuming a rule cannot mark loot still waiting for a bag update", function()
        M.bags[0] = {}
        A.Store:SetTypeRule(feather, "junk")
        A.Store:SetRuleEnabled("a:id:" .. feather, false)
        item("Item-Paused", 1)
        A.Store:SetRuleEnabled("a:id:" .. feather, true)
        item("Item-Future", 2); bagsChanged()
        eq(A.Store:Get("Item-Paused"), nil)
        eq(A.Store:Get("Item-Future"), "junk")
    end)

    test("a matching Junk rule cannot accept a merge from an unmarked stack", function()
        local source = item("Item-Plain", 1, 4)
        A.Store:SetTypeRule(feather, "junk")
        local target = item("Item-Target", 2, 5); bagsChanged()
        source.count, target.count = 1, 8
        bagsChanged()
        eq(A.char.review[target.guid], true)
        eq(#A.Operations:CollectJunk(), 0)
    end)

    test("a cursor split from a Locked stack cannot pick up a Junk rule on drop", function()
        local source = item("Item-Keep", 1, 4)
        choose(1, "Lock Item")
        A.Store:SetTypeRule(feather, "junk")
        source.count = 2
        M.cursor = { item = { guid = "Item-Split", itemID = feather, count = 2 }, bag = 0, slot = 1 }
        bagsChanged()
        M.cursor = nil
        local split = item("Item-Split", 2, 2); bagsChanged()
        eq(A.Store:Get(split.guid), nil)
        eq(A.char.review[split.guid], true)
    end)

    test("inbox items joining outgoing Mail need review even with an explicit recipient", function()
        M.bags[0] = {}
        A.Store:SetMailRoute(feather, "Tailor")
        A.Store:SetTypeRule(feather, "mail")
        local stack = item("Item-Out", 1, 3); bagsChanged()
        event("MAIL_SHOW"); TakeInboxItem(1, 1)
        stack.count = 5; bagsChanged()
        eq(A.char.review[stack.guid], true)
        eq(#A.Operations:CollectMail(), 0)
    end)

    test("only carried copies acquire a rule and bank withdrawals are acquisitions", function()
        remember(true); item("Item-First", 1); markAndRemember(1, "Mark for Mail", "mail")
        local bank = M.item("Item-Bank", 6, 1, { itemID = feather })
        event("BANKFRAME_OPENED"); M.tick(0); eq(A.Store:Get(bank.guid), nil)
        M.bags[6][1] = nil; M.bags[0][2] = bank; bagsChanged()
        eq(A.Store:Get(bank.guid), "mail"); eq(A.char.review[bank.guid], nil)
    end)

    test("resuming memory during combat baselines the first readable inventory", function()
        remember(true); item("Item-First", 1); markAndRemember(1, "Mark for Mail", "mail"); remember(false)
        M.combat = true; event("PLAYER_REGEN_DISABLED")
        item("Item-Paused", 2); remember(true)
        M.combat = false; event("PLAYER_REGEN_ENABLED"); M.tick(0)
        eq(A.Store:Get("Item-Paused"), nil)
        item("Item-Next", 3); bagsChanged(); eq(A.Store:Get("Item-Next"), "mail")
    end)

    test("resuming rules waits for a partial bag while other bags can learn new copies", function()
        remember(true); item("Item-Teacher", 1); markAndRemember(1, "Mark as Junk", "junk"); remember(false)
        local paused = M.item("Item-DuringPause", 1, 1, { itemID = feather, secretID = M.secret })
        remember(true)
        local fresh = item("Item-AfterResume", 2); bagsChanged()
        eq(A.Store:Get(fresh.guid), "junk")
        paused.secretID = nil; bagsChanged()
        eq(A.Store:Get(paused.guid), nil)
        local nextCopy = M.item("Item-AfterLoad", 1, 2, { itemID = feather }); bagsChanged()
        eq(A.Store:Get(nextCopy.guid), "junk")
    end)

    test("rules are shared by every character, and an alt's existing copies stay unmarked", function()
        remember(true); item("Item-Main", 1); markAndRemember(1, "Mark for Mail", "mail")
        local main, mainBags = BagMarksCharDB, M.bags
        M.bags = {}; BagMarksCharDB = nil; A.Store:Initialize()
        item("Item-AltOld", 1); bagsChanged()
        eq(A.db.rememberItemTypes, true); eq(A.Rules:IDMark(feather), "mail")
        eq(A.Store:Get("Item-AltOld"), nil, "a first scan records the alt's inventory")
        item("Item-AltNew", 2); bagsChanged(); eq(A.Store:Get("Item-AltNew"), "mail")
        markAndRemember(1, "Mark as Junk", "junk"); eq(A.Rules:IDMark(feather), "junk")
        M.bags = mainBags; BagMarksCharDB = main; A.Store:Initialize()
        item("Item-NewMain", 2); bagsChanged(); eq(A.Store:Get("Item-NewMain"), "junk")
    end)

    test("malformed saved rules cannot teach future marks and a newer save stays untouched", function()
        BagMarksDB = { schema = A.schema, rememberItemTypes = false, autoSellJunk = true, rules = { ids = {
            [feather] = { mark = "mail" }, [2] = { mark = "junk" }, [3] = { mark = "locked" }, [4] = { mark = "different" },
            [0] = { mark = "mail" }, [-3] = { mark = "junk" }, [1.5] = { mark = "mail" }, ["17056"] = { mark = "junk" },
            [math.huge] = { mark = "mail" }, [5] = "junk" } } }
        BagMarksCharDB = { schema = A.schema, marks = { ["Item-Old"] = { itemID = feather, state = "mail" } } }
        A.Store:Initialize(); eq(A.db.rememberItemTypes, false); eq(A.db.autoSellJunk, true)
        eq(A.Store:Get("Item-Old"), "mail")
        local count = 0; for _ in pairs(A.db.rules.ids) do count = count + 1 end
        eq(count, 3); eq(A.Rules:IDMark(feather), "mail"); eq(A.Rules:IDMark(2), "junk"); eq(A.Rules:IDMark(3), "locked")
        local future = { schema = A.schema + 1, marks = { ["Item-Old"] = { state = "different" } } }
        BagMarksCharDB = future; A.Store:Initialize(); remember(true); bagsChanged()
        eq(BagMarksCharDB, future); eq(future.marks["Item-Old"].state, "different")
    end)

    test("remembered Junk follows normal sale settings and eligibility", function()
        A.SetOption("autoSellJunk", false)
        remember(true); item("Item-First", 1); markAndRemember(1, "Mark as Junk", "junk"); M.bags[0][1] = nil
        local fresh = item("Item-Fresh", 1); local quest = item("Item-Quest", 2); quest.quest = true
        MerchantFrame:Show(); event("MERCHANT_SHOW"); M.tick(1)
        eq(A.Store:Get(fresh.guid), "junk"); eq(A.Store:Get(quest.guid), "junk"); eq(#M.sold, 0)
        event("MERCHANT_CLOSED"); A.SetOption("autoSellJunk", true); event("MERCHANT_SHOW"); M.tick(1)
        eq(#M.sold, 1); eq(M.sold[1], fresh.guid); eq(M.bags[0][2], quest)
    end)
end
