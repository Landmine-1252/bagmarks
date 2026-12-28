-- Shared item rules: ID and name conditions, Locked rules, most-specific
-- resolution, marking existing stacks on request, migration, and forgetting
-- marks once BagMarks confirms a sale or a sent letter.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end
    local function scroll(guid, slot, name, itemID)
        return M.item(guid, 0, slot, { itemID = itemID or 211000 + slot, name = name })
    end
    local function nameRule(text, state, to)
        local match = { text = text }
        if to then assert(A.Store:SetRuleRecipient(match, to)) end
        if state then assert(A.Store:SetRuleMark(match, state)) end
        return A.Rules:KeyFor(match)
    end
    local function choose(button, label)
        button:Fire("OnClick")
        for _, choice in ipairs(M.menu.choices) do
            if choice.text == label then choice.callback(); return end
        end
        error("Missing menu choice " .. label)
    end
    -- Switch characters: the account save is shared, each character keeps its own.
    local saves = {}
    local function login(playerName)
        if not M.playerGUID then saves = {} else saves[M.playerName] = BagMarksCharDB end
        local account = BagMarksDB
        M.reset(A)
        M.playerName, M.playerGUID = playerName, "Player-1-" .. playerName
        BagMarksDB, BagMarksCharDB = account, saves[playerName]
        A.Store:Initialize()
        event("PLAYER_LOGIN"); M.tick(0)
        M.bags[0] = {}; bagsChanged()
    end
    local function linen(guid, slot)
        return M.item(guid, 0, slot, { itemID = 2589, name = "Linen Cloth" })
    end
    local function loopMessages(path)
        local count = 0
        for _, message in ipairs(M.messages) do
            if message:find("would be mailed in a loop: " .. path, 1, true) then count = count + 1 end
        end
        return count
    end
    local function rowFor(key)
        for _, row in ipairs(A.Settings.ruleRows) do if row:IsShown() and row.key == key then return row end end
    end

    test("a name rule marks new matching copies, ignoring case, and leaves existing stacks alone", function()
        local old = scroll("Item-OldScroll", 1, "Scroll: Intellect")
        bagsChanged()
        nameRule("scroll:", "junk")
        eq(A.Store:Get(old.guid), nil)
        local fresh = scroll("Item-NewScroll", 2, "Untranslated Scroll: Frost")
        local other = scroll("Item-Agility", 3, "Scroll of Agility")
        bagsChanged()
        eq(A.Store:Get(fresh.guid), "junk"); eq(A.Store:Get(other.guid), nil)
        nameRule("SCROLL*AGILITY", "disenchant")
        local wild = scroll("Item-Agility2", 4, "Scroll of Agility II")
        -- Pattern characters in the text match literally.
        nameRule("(Rare).", "junk")
        local literal = scroll("Item-Literal", 5, "Gem (Rare).")
        local near = scroll("Item-Near", 6, "Gem Rare!")
        bagsChanged()
        eq(A.Store:Get(wild.guid), "disenchant"); eq(A.Store:Get(literal.guid), "junk"); eq(A.Store:Get(near.guid), nil)
    end)

    test("wildcards match literal pieces in order without reusing characters", function()
        eq(A.Rules:TextMatches("*a.**%*b*", "A.%B"), true)
        eq(A.Rules:TextMatches("ab*bc", "abc"), false)
        eq(A.Rules:TextMatches(("a*"):rep(20) .. "b", ("a"):rep(48)), false)
    end)

    test("the most specific rule decides the mark and the recipient separately", function()
        M.bags[0] = {}; bagsChanged()
        nameRule("Scroll", "junk", "Mage")
        nameRule("Scroll: Intellect", "mail")
        A.Store:SetTypeRule(213001, "locked")
        local short = scroll("Item-Short", 1, "Scroll of Stamina")
        local long = scroll("Item-Long", 2, "Scroll: Intellect")
        local exact = scroll("Item-Exact", 3, "Scroll: Intellect II", 213001)
        bagsChanged()
        eq(A.Store:Get(short.guid), "junk"); eq(A.Store:Get(long.guid), "mail"); eq(A.Store:Get(exact.guid), "locked")
        eq(A.Store.lockedGUIDs[exact.guid], true)
        -- Only the shorter rule names a recipient, so it decides where mail goes.
        eq(A.MailRoutes:Tooltip(long.itemID, "mail", long.link), 'Mail to Mage (Name contains "Scroll")')
        A.Store:SetMailRoute(long.itemID, "Friend")
        eq(A.MailRoutes:Tooltip(long.itemID, "mail", long.link), "Mail to Friend (Item rule)")
        A.UI:ItemMenu(M.button(0, 2), A.API:Read(0, 2))
        eq(M.menu.title, 'New copies: Mail (Name contains "Scroll: Intellect")')
    end)

    test("a Locked rule protects new copies at once, including while they grow", function()
        M.bags[0] = {}; bagsChanged()
        A.Store:SetTypeRule(6948, "locked")
        local keep = M.item("Item-Keep", 0, 1, { itemID = 6948, name = "Hearthstone", count = 1 })
        bagsChanged()
        eq(A.Store:Get(keep.guid), "locked"); eq(A.Store.lockedGUIDs[keep.guid], true)
        keep.count = 2; bagsChanged(); eq(A.char.review[keep.guid], nil)
        MerchantFrame:Show(); MerchantFrame.selectedTab = 1; event("MERCHANT_SHOW"); M.tick(.1)
        eq(keep.held, true)
    end)

    test("a Mail rule's recipient keeps its own copies and receives everyone else's", function()
        login("Mage")
        nameRule("Scroll:", "mail", "Mage")
        local own = scroll("Item-MageScroll", 1, "Scroll: Frost"); bagsChanged()
        eq(A.Store:Get(own.guid), nil)
        login("Main")
        M.messages = {}
        local fresh = scroll("Item-MainScroll", 2, "Scroll: Frost"); bagsChanged()
        eq(A.Store:Get(fresh.guid), "mail"); eq(#M.messages, 0, "a shared recipient is no loop")
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(1)
        eq(M.attachments[1], fresh); eq(SendMailNameEditBox:GetText(), "Mage")
    end)

    test("a Mail rule waits for a material destination that could be this character", function()
        M.bags[0] = {}
        A.Store:SetMailRoute("cloth", "Sender")
        A.Store:SetTypeRule(2589, "mail")
        local item = M.item("Item-LateCloth", 0, 1, { itemID = 2589, class = 7, subclass = 5, missingClass = true })
        bagsChanged()
        eq(A.Store:Get(item.guid), nil)
        eq(A.Store:NeedsItemData(2589), true)
        item.missingClass = nil
        event("ITEM_DATA_LOAD_RESULT", 2589, true); M.tick(0)
        eq(A.Store:Get(item.guid), nil)
        eq(A.Store:NeedsItemData(2589), false)
    end)

    test("a Mail rule without a recipient leaves received mail alone", function()
        A.db.autoAttachMail = false
        A.char.recipient = "Bankalt-Realm"
        M.bags[0] = {}; bagsChanged()
        nameRule("Scroll:", "mail")
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(0)
        local early = scroll("Item-BeforeInbox", 1, "Scroll: Fire"); bagsChanged()
        eq(A.Store:Get(early.guid), "mail", "opening the mailbox alone is not receiving mail")
        TakeInboxItem(1, 1)
        local received = scroll("Item-Received", 2, "Scroll: Frost"); bagsChanged()
        eq(A.Store:Get(received.guid), nil)
        event("MAIL_CLOSED"); SendMailFrame:Hide()
        local looted = scroll("Item-Looted", 3, "Scroll: Fire"); bagsChanged()
        eq(A.Store:Get(looted.guid), "mail")
        -- A named recipient is shared by every character, so forwarding is safe.
        A.Store:SetRuleRecipient({ text = "Scroll:" }, "Mage")
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(0); AutoLootMailItem(1)
        local bought = scroll("Item-Bought", 4, "Scroll: Arcane"); bagsChanged()
        eq(A.Store:Get(bought.guid), "mail")
    end)

    test("saving a rule offers to mark the stacks it matches and respects manual marks", function()
        local s = A.Settings
        local hand = scroll("Item-Hand", 1, "Scroll: Frost")
        local a = scroll("Item-A", 2, "Scroll: Fire")
        local b = scroll("Item-B", 3, "Scroll: Arcane")
        local potion = scroll("Item-Potion", 4, "Potion")
        bagsChanged(); A.Store:Set(A.API:Read(0, 1), "locked")
        s:OpenItemRoutes(); s.addRule:Fire("OnClick")
        choose(s.ruleMatch, "Name contains")
        s.ruleItem:SetText("scroll:")
        eq(s.ruleName:GetText(), "In your bags: Scroll: Arcane, Scroll: Fire, Scroll: Frost")
        choose(s.ruleMark, "Junk"); s.ruleSave:Fire("OnClick")
        assert(A.UI.confirm:IsShown())
        assert(A.UI.confirm.body:GetText():find("matches 2 unmarked stack", 1, true), A.UI.confirm.body:GetText())
        eq(A.UI.confirm.cancel:GetText(), "New items only")
        A.UI.confirm.cancel:Fire("OnClick")
        eq(A.Store:Get(a.guid), nil); eq(A.Store:Get(b.guid), nil); eq(A.Store:Get(hand.guid), "locked")
        local row = s.ruleRows[1]
        eq(row.item:GetText(), 'Name contains "scroll:"'); eq(row.itemID, nil); eq(row.mark:GetText(), "Junk")
        row:Fire("OnClick"); eq(s.ruleMatch:IsEnabled(), false); eq(s.ruleItem:IsEnabled(), false)
        choose(s.ruleMark, "Disenchant"); s.ruleSave:Fire("OnClick")
        eq(A.UI.confirm.accept:GetText(), "Mark 2 now")
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Store:Get(a.guid), "disenchant"); eq(A.Store:Get(b.guid), "disenchant")
        eq(A.Store:Get(hand.guid), "locked"); eq(A.Store:Get(potion.guid), nil)
        -- Saving again without changing the mark does not ask a second time.
        row:Fire("OnClick"); s.ruleSave:Fire("OnClick"); eq(A.UI.confirm:IsShown(), false)
    end)

    test("Mark now never approves a changed, busy or replacement stack", function()
        local first = linen("Item-First", 1)
        local changed = linen("Item-Changed", 2)
        local busy = linen("Item-Busy", 3)
        local original = linen("Item-Original", 4)
        busy.busy = true
        A.Store:SetTypeRule(2589, "junk")
        A.char.review[changed.guid] = true
        A.Settings:OfferRuleApply("a:id:2589")
        eq(A.UI.confirm.accept:GetText(), "Mark 2 now")
        M.bags[0][1], M.bags[0][5] = nil, first
        local replacement = linen("Item-Replacement", 4)
        -- A manually cleared stack is an existing copy, outside the offer.
        A.Store:Set(A.API:Read(0, 4), nil)
        busy.busy = nil
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Store:Get(first.guid), "junk")
        for _, stack in ipairs({ changed, busy, original, replacement }) do eq(A.Store:Get(stack.guid), nil) end
        eq(A.char.review[changed.guid], true)
    end)

    test("Mark now cannot apply a different mark from a later edit", function()
        local stack = linen("Item-Old", 1)
        A.Store:SetTypeRule(2589, "mail")
        A.Settings:OfferRuleApply("a:id:2589")
        A.Store:SetTypeRule(2589, "junk")
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Store:Get(stack.guid), nil)
    end)

    test("a rule started from an item can match the item's name instead", function()
        local item = scroll("Item-Menu", 1, "Scroll: Frost", 4321)
        bagsChanged()
        A.UI:ItemMenu(M.button(0, 1), A.API:Read(0, 1))
        M.menuButton(M.menu, "Item rule...").callback()
        local s = A.Settings
        eq(s.ruleItem:GetText(), "4321"); eq(s.ruleItem:IsEnabled(), false); eq(s.ruleMatch:IsEnabled(), true)
        choose(s.ruleMatch, "Name contains")
        eq(s.ruleItem:GetText(), "Scroll: Frost"); eq(s.ruleItem:IsEnabled(), true)
        s.ruleItem:SetText("Scroll:"); choose(s.ruleMark, "Locked"); s.ruleSave:Fire("OnClick")
        eq(A.db.rules.names["scroll:"].mark, "locked"); eq(A.Rules:IDMark(item.itemID), nil)
        A.UI.confirm.accept:Fire("OnClick"); eq(A.Store:Get(item.guid), "locked")
    end)

    test("a first login cannot mark existing stacks when a name finishes loading", function()
        nameRule("Linen", "junk")
        BagMarksCharDB = nil; A.Store:Initialize()
        local item = linen("Item-Existing", 1)
        item.link, item.uncached = nil, true
        bagsChanged()
        item.uncached = false
        linen("Item-New", 2); bagsChanged()
        eq(A.Store:Get(item.guid), nil)
        eq(A.Store:Get("Item-New"), "junk")
    end)

    test("a name rule waits for an item's name before deciding", function()
        M.bags[0] = {}; bagsChanged()
        nameRule("Scroll:", "junk")
        local item = M.item("Item-Loading", 0, 1, { itemID = 9001, uncached = true })
        item.link = "|Hitem:9001|h[]|h"
        bagsChanged()
        eq(A.Store:Get(item.guid), nil); eq(A.Store:NeedsItemData(9001), true); eq(M.requestedItems[9001], 1)
        item.uncached, item.name, item.link = nil, "Scroll: Frost", "|Hitem:9001|h[Scroll: Frost]|h"
        event("ITEM_DATA_LOAD_RESULT", 9001, true); M.tick(0)
        eq(A.Store:Get(item.guid), "junk")
    end)


    test("saved rules reject malformed entries and reset clears only shared recipients", function()
        BagMarksDB = { schema = 11, rules = {
            ids = { [800] = { mark = "locked", to = " Friend-Realm| " }, [0] = { mark = "junk" }, [801] = { mark = "bad" } },
            names = { { text = " Scroll: ", mark = "mail", to = "Mage-Realm" }, { text = "***", mark = "junk" },
                { text = ("x"):rep(A.Rules.maxText + 1), mark = "junk" }, { text = "Potion", mark = "nope" } } } }
        A.Store:Initialize()
        eq(A.Rules:IDMark(800), "locked"); eq(A.Rules:IDRecipient(800), "Friend-Realm")
        eq(A.db.rules.ids[0], nil); eq(A.db.rules.ids[801], nil)
        eq(A.db.rules.names["scroll:"].text, "Scroll:"); eq(A.Rules:Counts().account.id, 1); eq(A.Rules:Counts().account.name, 1)
        assert(A.Diagnostics:Report():find("Rules: item=1, name=1", 1, true))
        A.Store:ResetSettings()
        eq(A.Rules:IDMark(800), "locked"); eq(A.Rules:IDRecipient(800), nil)
        eq(A.db.rules.names["scroll:"].mark, "mail"); eq(A.db.rules.names["scroll:"].to, nil)
    end)

    test("a confirmed sale forgets the Junk mark and a refused sale keeps it", function()
        mark("Item-J1", 0, 1, "junk", { itemID = 101 }); mark("Item-J2", 0, 2, "junk", { itemID = 102 })
        local locked = mark("Item-L", 0, 3, "locked")
        A.SetOption("autoSellJunk", true)
        M.rejectSale = true
        MerchantFrame:Show(); MerchantFrame.selectedTab = 1; event("MERCHANT_SHOW"); M.tick(3)
        eq(#M.sold, 0); eq(A.char.marks["Item-J1"].state, "junk")
        event("MERCHANT_CLOSED"); M.rejectSale = false
        event("MERCHANT_SHOW"); M.tick(3)
        eq(#M.sold, 2); eq(A.char.marks["Item-J1"], nil); eq(A.char.marks["Item-J2"], nil)
        eq(A.Store:Get(locked.guid), "locked")
    end)

    test("a sent letter forgets its stacks' marks and a failed send keeps them", function()
        A.char.recipient = "Bankalt-Realm"
        local stack = mark("Item-M1", 0, 1, "mail", { itemID = 201 })
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(1)
        eq(M.attachments[1], stack)
        M.playerSending = true; SendMailFrame_SendMail(); M.playerSending = nil
        event("MAIL_FAILED"); eq(A.char.marks[stack.guid].state, "mail")
        M.playerSending = true; SendMailFrame_SendMail(); M.playerSending = nil
        M.attachments = {}; event("MAIL_SEND_SUCCESS"); M.tick(1)
        eq(A.char.marks[stack.guid], nil)
    end)

    test("a character rule applies only to its owner and shares the priority list with account rules", function()
        login("Main")
        A.Store:SetRuleMark({ text = "Scroll" }, "junk")
        A.Store:SetTypeRule(211001, "disenchant")
        assert(A.Store:SetRuleMark({ text = "Scroll" }, "locked", "character"))
        eq(A.db.characterRules["Player-1-Main"].owner, "Main-Realm")
        -- A new rule goes above broader rules: below the item rule, and above
        -- the account's equal name rule.
        eq(A.Rules:Position("a:id:211001"), 1); eq(A.Rules:Position("c:name:scroll"), 2); eq(A.Rules:Position("a:name:scroll"), 3)
        local first = scroll("Item-MainFirst", 1, "Scroll: Frost")
        local other = scroll("Item-MainOther", 2, "Scroll: Fire"); bagsChanged()
        eq(A.Store:Get(first.guid), "disenchant", "the item rule comes first")
        eq(A.Store:Get(other.guid), "locked", "this character's rule comes before the account's name rule")
        assert(A.Store:MoveRulePriority("c:name:scroll", -1))
        local mine = scroll("Item-MainScroll", 3, "Scroll: Frost"); bagsChanged()
        eq(A.Store:Get(mine.guid), "locked", "moved to the top, this character's rule wins")
        login("Alt")
        local alt = scroll("Item-AltScroll", 1, "Scroll: Frost")
        local altOther = scroll("Item-AltOther", 2, "Scroll: Fire"); bagsChanged()
        eq(A.Store:Get(alt.guid), "disenchant"); eq(A.Store:Get(altOther.guid), "junk")
        local s = A.Settings; s:OpenItemRoutes()
        eq(s.ruleRows[1].key, "a:id:211001"); eq(s.ruleRows[2].key, "a:name:scroll"); eq(s.ruleRows[3]:IsShown(), false)
        eq(s.ruleRows[1].number:GetText(), 1); eq(s.ruleRows[2].scope.scope, "account")
    end)

    test("the scope icon moves a rule between all characters and this one", function()
        login("Main")
        A.Store:SetRuleMark({ text = "Scroll:" }, "junk")
        local s = A.Settings; s:OpenItemRoutes()
        local row = rowFor("a:name:scroll:")
        row.scope:Fire("OnEnter"); assert(GameTooltip.lines[#GameTooltip.lines]:find("for Main only", 1, true)); row.scope:Fire("OnLeave")
        row.scope:Fire("OnClick")
        eq(A.db.rules.names["scroll:"], nil); eq(A.db.characterRules["Player-1-Main"].names["scroll:"].mark, "junk")
        eq(rowFor("c:name:scroll:").scope.scope, "character")
        A.Store:SetRuleMark({ text = "Scroll:" }, "locked"); s:RefreshRules()
        M.messages = {}
        rowFor("c:name:scroll:").scope:Fire("OnClick")
        assert(M.messages[1] and M.messages[1]:find("already matches", 1, true), M.messages[1])
        eq(A.db.characterRules["Player-1-Main"].names["scroll:"].mark, "junk"); eq(A.db.rules.names["scroll:"].mark, "locked")
        A.Store:SetRuleMark({ text = "Scroll:" }, nil); s:RefreshRules()
        rowFor("c:name:scroll:").scope:Fire("OnClick")
        eq(A.db.characterRules["Player-1-Main"], nil, "a character without rules keeps no entry")
        eq(A.db.rules.names["scroll:"].mark, "junk")
    end)

    test("the editor saves a rule for this character and moves it when its scope changes", function()
        login("Main")
        local s = A.Settings; s:OpenItemRoutes(); s.addRule:Fire("OnClick")
        eq(s.ruleScope.scope, "account"); eq(s.ruleMarkLabel:GetText(), "Mark new copies on all characters")
        s.ruleScope:Fire("OnClick")
        eq(s.ruleScope.scope, "character"); eq(s.ruleMarkLabel:GetText(), "Mark new copies on Main only")
        s.ruleItem:SetText("6948"); choose(s.ruleMark, "Locked"); s.ruleSave:Fire("OnClick")
        eq(A.Rules:IDMark(6948, "character"), "locked"); eq(A.Rules:IDMark(6948), nil)
        rowFor("c:id:6948"):Fire("OnClick"); eq(s.ruleScope.scope, "character")
        s.ruleScope:Fire("OnClick"); s.ruleSave:Fire("OnClick")
        eq(A.Rules:IDMark(6948), "locked"); eq(A.db.characterRules["Player-1-Main"], nil)
        M.playerGUID = nil
        eq(A.Store:SetRuleMark({ id = 7000 }, "junk", "character"), false, "character rules wait for the player's GUID")
    end)

    test("a stack waits for this character's GUID before its own rules decide", function()
        login("Main")
        A.Store:SetRuleMark({ text = "Scroll:" }, "locked", "character")
        M.playerGUID = nil
        local item = scroll("Item-Early", 1, "Scroll: Frost"); bagsChanged()
        eq(A.Store:Get(item.guid), nil); eq(A.char.observed[item.guid].pendingRule, true)
        M.playerGUID = "Player-1-Main"; event("PLAYER_ENTERING_WORLD"); M.tick(0)
        eq(A.Store:Get(item.guid), "locked")
    end)

    test("an automatic Mail mark that would loop stays unmarked and is reported once", function()
        login("Main")
        A.Store:SetRuleMark({ text = "Linen" }, "mail"); A.Store:SetRuleRecipient({ text = "Linen" }, "Tailor")
        login("Tailor")
        local kept = linen("Item-TailorKeeps", 1); bagsChanged()
        eq(A.Store:Get(kept.guid), nil)
        assert(A.Store:SetRuleRecipient({ text = "Linen" }, "Main", "character"))
        M.messages = {}
        local first, second = linen("Item-Loop1", 2), linen("Item-Loop2", 3); bagsChanged()
        eq(A.Store:Get(first.guid), nil); eq(A.Store:Get(second.guid), nil)
        eq(loopMessages("Tailor > Main > Tailor"), 1)
        login("Main")
        local sent = linen("Item-MainLinen", 1); bagsChanged()
        eq(A.Store:Get(sent.guid), nil)
        A.Store:SetRuleRecipient({ text = "Linen" }, "Bank")
        local fixed = linen("Item-Fixed", 2); bagsChanged()
        eq(A.Store:Get(fixed.guid), "mail")
    end)

    test("a stack that overflows a full Mail stack stays unmarked when mail would loop", function()
        login("Tailor")
        assert(A.Store:SetRuleMark({ text = "Linen" }, "mail", "character"))
        assert(A.Store:SetRuleRecipient({ text = "Linen" }, "Main", "character"))
        login("Main")
        A.Store:SetRecipient("Tailor")
        M.item("Item-Full", 0, 1, { itemID = 2589, name = "Linen Cloth", count = 20 }); bagsChanged()
        A.Store:Set(A.API:Read(0, 1), "mail")
        M.messages = {}
        local spill = M.item("Item-Spill", 0, 2, { itemID = 2589, name = "Linen Cloth", count = 3 }); bagsChanged()
        eq(A.Store:Get(spill.guid), nil); eq(loopMessages("Main > Tailor > Main"), 1)
        -- Without the loop, the overflow joins the Mail stack.
        A.Store:SetRecipient("Bank")
        local again = M.item("Item-Next", 0, 3, { itemID = 2589, name = "Linen Cloth", count = 1 }); bagsChanged()
        eq(A.Store:Get(again.guid), nil, "the unmarked stack above makes the item's stacks mixed")
        M.bags[0][2] = nil; M.bags[0][3] = nil; bagsChanged()
        local last = M.item("Item-Last", 0, 4, { itemID = 2589, name = "Linen Cloth", count = 1 }); bagsChanged()
        eq(A.Store:Get(last.guid), "mail")
    end)

    test("a loop through this character's own default recipient is caught", function()
        login("Main")
        A.Store:SetRecipient("Tailor")
        A.Store:SetRuleMark({ text = "Linen" }, "mail")
        login("Tailor")
        assert(A.Store:SetRuleRecipient({ text = "Linen" }, "Main", "character"))
        login("Main")
        M.messages = {}
        local stack = linen("Item-MainLinen", 1); bagsChanged()
        eq(A.Store:Get(stack.guid), nil); eq(loopMessages("Main > Tailor > Main"), 1)
    end)

    test("saving a rule that closes a loop raises an alert and the list marks it", function()
        login("Main")
        A.Store:SetTypeRule(2589, "mail"); A.Store:SetMailRoute(2589, "Tailor")
        login("Tailor")
        local s = A.Settings; s:OpenItemRoutes(); s.addRule:Fire("OnClick")
        s.ruleScope:Fire("OnClick")
        s.ruleItem:SetText("2589"); choose(s.ruleMark, "Mail"); s.ruleRecipient:SetText("Main"); s.ruleSave:Fire("OnClick")
        local alert = A.UI.confirm
        assert(alert:IsShown()); eq(alert.TitleText:GetText(), "BagMarks: Mail loop")
        assert(alert.body:GetText():find("Tailor > Main > Tailor", 1, true), alert.body:GetText())
        eq(alert.accept:GetText(), "Edit rule"); eq(alert.cancel:GetText(), "Keep")
        eq(rowFor("c:id:2589").source:GetText(), "Loop: Tailor > Main > Tailor")
        eq(rowFor("a:id:2589").source:GetText(), "Loop: Tailor > Main > Tailor")
        -- Every other character sends linen here, so forwarding it anywhere loops.
        alert.accept:Fire("OnClick")
        eq(s.ruleFrame:IsShown(), true); eq(s.ruleScope.scope, "character")
        s.ruleRecipient:SetText("Bank"); s.ruleSave:Fire("OnClick")
        assert(alert:IsShown() and alert.body:GetText():find("Tailor > Bank > Tailor", 1, true), alert.body:GetText())
        alert.accept:Fire("OnClick"); s.ruleRemove:Fire("OnClick")
        eq(alert:IsShown(), false); eq(A.db.characterRules["Player-1-Tailor"], nil)
        eq(rowFor("a:id:2589").address:GetText(), "Keep on this character"); eq(rowFor("a:id:2589").source:GetText(), nil)
    end)

    test("a field's placeholder hides whenever it has text, including text BagMarks fills in", function()
        local s = A.Settings
        local stack = linen("Item-Linen", 1); bagsChanged()
        A.UI:ItemMenu(M.button(0, 1), A.API:Read(0, 1))
        M.menuButton(M.menu, "Item rule...").callback()
        eq(s.ruleItem:GetText(), tostring(stack.itemID)); eq(s.ruleItem.Instructions:IsShown(), false)
        s.ruleFrame:Hide(); s:EditRule()
        eq(s.ruleItem:GetText(), ""); s.ruleItem:ClearFocus(); eq(s.ruleItem.Instructions:IsShown(), true)
        s.ruleItem:SetText("2589"); eq(s.ruleItem.Instructions:IsShown(), false)
        choose(s.ruleMatch, "Name contains"); s.ruleItem:ClearFocus()
        eq(s.ruleItem:GetText(), "Linen Cloth"); eq(s.ruleItem.Instructions:IsShown(), false)
        s.ruleFrame:Hide()
        s.ruleSearch:SetText("linen"); eq(s.ruleSearch.Instructions:IsShown(), false)
        s.clearRuleFilters:Fire("OnClick"); eq(s.ruleSearch:GetText(), ""); eq(s.ruleSearch.Instructions:IsShown(), true)
        s:SelectTab("Mail")
        local field = s.addressFields[1]
        field:SetFocus(); eq(field.Instructions:IsShown(), false)
        field:ClearFocus(); eq(field:GetText(), ""); eq(field.Instructions:IsShown(), true)
        field:SetFocus(); field:SetText("Bankalt"); field:ClearFocus(); eq(field.Instructions:IsShown(), false)
        field:SetFocus(); field:SetText(""); field:ClearFocus(); eq(field.Instructions:IsShown(), true)
    end)

    test("switching a new rule's match back to Item ID restores its item", function()
        local s = A.Settings
        linen("Item-Linen", 1); bagsChanged()
        s:OpenItemRoutes(2589); eq(s.ruleItem:IsEnabled(), false)
        choose(s.ruleMatch, "Name contains"); eq(s.ruleItem:GetText(), "Linen Cloth"); eq(s.ruleItem:IsEnabled(), true)
        choose(s.ruleMatch, "Item ID")
        eq(s.ruleItem:GetText(), "2589"); eq(s.ruleItem:IsEnabled(), false); eq(s.ruleName:GetText(), "Linen Cloth")
        -- A typed item comes back too, and stays editable.
        s.ruleFrame:Hide(); s:EditRule(); s.ruleItem:SetText("2589")
        choose(s.ruleMatch, "Name contains"); choose(s.ruleMatch, "Item ID")
        eq(s.ruleItem:GetText(), "2589"); eq(s.ruleItem:IsEnabled(), true)
        s.ruleFrame:Hide(); s:EditRule(); eq(s.ruleItem:GetText(), "")
        choose(s.ruleMatch, "Name contains"); choose(s.ruleMatch, "Item ID"); eq(s.ruleItem:GetText(), "")
    end)
end
