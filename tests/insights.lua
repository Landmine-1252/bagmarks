return function(M, A, test, eq, mark)
    local S = A.Settings
    local function event(name) A.eventFrame:Fire("OnEvent", name) end
    local function start()
        M.playerName, M.playerGUID = "Rhea Vale", "Player-1-Rhea"
        M.bags[0] = {}; event("PLAYER_LOGIN"); M.tick(0)
    end
    local function merchant()
        MerchantFrame:Show(); event("MERCHANT_SHOW")
    end
    local function junk(slot, opts)
        opts.itemID = opts.itemID or 1000 + slot
        return mark("Item-J" .. slot, 0, slot, "junk", opts)
    end
    local function day(days)
        M.tick(86400 * (days or 1)); A.Store:RefreshInventory()
    end
    local function suggest(id, to, oneOff)
        M.item("Item-" .. id, 0, id - 99, { itemID = id, name = "Trophy " .. id })
        local row = { itemID = id, state = to and "mail" or "junk", to = to, oneOff = oneOff, repeated = true }
        table.insert(A.char.suggestions, row)
        return row
    end
    local function check(widget, value)
        widget:SetChecked(value); widget:Fire("OnClick")
    end

    test("default safeguards exclude Rare items and high-value stacks only from automatic sales", function()
        start(); A.db.autoSellJunk = true
        local rare = junk(1, { quality = 3 })
        local valuable = junk(2, { price = 50000, count = 2 })
        local ordinary = junk(3, { quality = 2, price = 99999 })
        local preview, _, total, held = A.Operations:CollectJunk(nil, true)
        eq(held.quality, 1); eq(held.valuable, 1); eq(#preview, 1); eq(total, 99999)
        merchant(); M.tick(2)
        eq(#M.sold, 1); eq(M.sold[1], ordinary.guid)
        eq(M.bags[0][1], rare); eq(M.bags[0][2], valuable)
        A.Operations:PreviewJunk(); assert(A.UI.confirm:IsShown())
        assert(A.UI.confirm.body:GetText():find("protected quality", 1, true))
        assert(A.UI.confirm.body:GetText():find("high vendor value", 1, true))
        A.UI.confirm.accept:Fire("OnClick"); M.tick(3)
        eq(#M.sold, 3)
    end)

    test("a quality or guard policy change during automatic selling is checked on the next step", function()
        start(); A.db.autoSellJunk = true
        junk(1, {}); local second = junk(2, {})
        merchant(); M.tick(.21); eq(#M.sold, 1)
        second.quality = 4; M.tick(1); eq(#M.sold, 1)
        eq(A.Store:Get(second.guid), "junk")
        event("MERCHANT_CLOSED")
        second.quality = 1; second.price = 50000; junk(1, {})
        merchant(); M.tick(.21); A.SetOption("protectGold", 3); M.tick(1)
        eq(#M.sold, 2); eq(M.bags[0][2], second)
    end)

    test("recent buybacks protect a merged return and survive reloads until the time limit", function()
        start()
        local sold = M.item("Item-Sold", 0, 1, { itemID = 410 })
        M.bags[0][1] = nil; M.buyback[1] = sold
        A.Store:SetTypeRule(410, "junk")
        merchant(); BuybackItem(1); event("BAG_UPDATE_DELAYED"); M.tick(.1)
        eq(A.Store:Get(sold.guid), "junk")
        eq(A.char.buybacks[410], GetServerTime())
        event("MERCHANT_CLOSED"); A.Store:Initialize()
        local merged = junk(2, { itemID = 410, count = 4 })
        A.db.autoSellJunk = true
        merchant(); M.tick(3)
        eq(#M.sold, 0); eq(M.bags[0][2], merged)
        event("MERCHANT_CLOSED"); M.tick(1800)
        merchant(); M.tick(3); eq(#M.sold, 2)
    end)

    test("buyback tracking follows a newly sold stack after merchant updates", function()
        start(); merchant()
        M.buyback[1] = { guid = "Item-Back", itemID = 256, count = 2 }
        event("MERCHANT_UPDATE"); M.tick(.1)
        M.reentrantBuyback = true; BuybackItem(1)
        eq(A.char.buybacks[256], GetServerTime())
        assert(not A.Backup:Export():find("Item-Back", 1, true))
    end)

    test("sale preferences persist, sanitize malformed data and reset to protective defaults", function()
        start(); A.Slash("safeguards")
        S.guardQuality:Fire("OnClick"); M.menu.choices[1].callback()
        S.guardBuyback:Fire("OnClick"); M.menu.choices[2].callback()
        S.guardGold:SetFocus(); S.guardGold:SetText("50"); S.applyGold:Fire("OnClick")
        eq(A.db.protectQuality, 0); eq(A.db.protectGold, 50); eq(A.db.protectBuyback, 15)
        S.guardGold:SetFocus(); S.guardGold:SetText("-2"); S.guardGold:Fire("OnEnterPressed")
        eq(A.db.protectGold, 50); assert(S.guardNote:GetText():find("whole gold"))
        S.guardGold:Fire("OnEscapePressed"); eq(S.guardGold:GetText(), "50")
        A.Store:Initialize(); eq(A.db.protectGold, 50)
        A.db.protectGold, A.db.protectBuyback, A.db.protectQuality = 1.2, math.huge, -5
        A.Store:Initialize()
        eq(A.db.protectGold, 10); eq(A.db.protectQuality, 3); eq(A.db.protectBuyback, 30)
        A.db.protectGold = 0; A.Store:ResetSettings(); eq(A.db.protectGold, 10)
    end)

    test("cleanup needs repeated observations and never disposes of unchanged items", function()
        start()
        local item = M.item("Item-Keep", 0, 1, { count = 4 })
        A.Store:RefreshInventory(); day(14); eq(#A.Insights:Cleanup(), 0)
        A.Store:Initialize(); day()
        local rows = A.Insights:Cleanup(); eq(#rows, 1); eq(rows[1].count, 4)
        eq(A.Store:Get(item.guid), nil)
        A.db.autoSellJunk = true; merchant(); M.tick(2); eq(#M.sold, 0)
        A.Slash("cleanup"); eq(S.review.tracking:GetChecked(), true)
        S.review.rows[1].dismiss:Fire("OnClick"); eq(#A.Insights:Cleanup(), 0)
        A.Store:RefreshInventory(); eq(#A.Insights:Cleanup(), 0)
        check(S.review.tracking, false); eq(next(A.char.cleanup), nil)
        day(20); eq(next(A.char.cleanup), nil); eq(M.bags[0][1], item)
    end)

    test("growing piles need multiple stacks and the same accumulation stops after a decrease", function()
        start()
        local item = M.item("Item-Grow", 0, 1, { count = 10 })
        A.Store:RefreshInventory()
        for i = 1, 3 do item.count = item.count + 1; A.Store:RefreshInventory() end
        eq(#A.Insights:Cleanup(), 0)
        M.item("Item-Two", 0, 2, { count = 4 }); A.Store:RefreshInventory()
        local rows = A.Insights:Cleanup()
        eq(#rows, 1); eq(#rows[1].stacks, 2); assert(rows[1].reason:find("Grew"))
        item.count = 10; A.Store:RefreshInventory(); eq(#A.Insights:Cleanup(), 0)
    end)

    test("cleanup ignores claimed, quest, refundable, profession and stock items, including disabled marks", function()
        start(); M.professions = { 197 }; event("SKILL_LINES_CHANGED")
        M.item("Item-Quest", 0, 1, { itemID = 301, quest = true })
        M.item("Item-Refund", 0, 2, { itemID = 302, refundable = true })
        M.item("Item-Local", 0, 3, { itemID = 2589 })
        M.item("Item-Stock", 0, 4, { itemID = 304 })
        M.item("Item-Loose", 0, 5, { itemID = 305 })
        mark("Item-Lock", 0, 6, "locked", { itemID = 305 })
        A.Stock:SetTarget(M.playerGUID, 304, 1)
        A.SetFeatureEnabled("locked", false)
        day(); day(18)
        eq(#A.Insights:Cleanup(), 0)
    end)

    test("a cleanup confirmation checks the same stacks and makes no future rule", function()
        start()
        local item = M.item("Item-Dust", 0, 1, { count = 3, name = "Dust" })
        A.Store:RefreshInventory(); day(); day(14)
        A.Slash("cleanup"); S.review.rows[1]:Fire("OnClick")
        M.menuButton(M.menu, "Mark 1 stack as Junk...").callback()
        item.count = 2
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Store:Get(item.guid), nil); eq(#M.sold, 0)
        day(); day(14); S:Refresh()
        S.review.rows[1].edit:Fire("OnClick"); M.menuButton(M.menu, "Mark 1 stack as Player Bank...").callback()
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Store:Get(item.guid), "bank"); eq(A.Rules:HasMarks(), false)
    end)

    test("bulk approval selects across pages and saves future character marks with one inventory scan", function()
        start()
        for id = 100, 108 do suggest(id) end
        suggest(109, "Nera Vale-Realm", true)
        A.Slash("review"); local list = S.review
        eq(list.rules:GetText(), "Rule suggestions (10)")
        list.selectAll:Fire("OnClick"); eq(list.chosen, 10)
        list.next:Fire("OnClick"); eq(list.page, 2); eq(list.rows[1].check:GetChecked(), true)
        list.rows[1].check:Fire("OnClick"); eq(list.chosen, 9)
        list.approve:Fire("OnClick"); assert(A.UI.confirm:IsShown())
        eq(A.Rules:HasMarks(), false)
        local before = M.reads
        A.UI.confirm.accept:Fire("OnClick"); eq(M.reads - before, 32)
        eq(A.Rules:IDMark(100, "character"), "junk"); eq(A.Rules:IDMark(107, "character"), nil)
        eq(A.Rules:IDMark(100), nil); eq(A.Store:Get("Item-100"), nil)
        eq(A.Rules:IDRecipient(109, "character"), "Nera Vale-Realm")
        eq(#A.Suggestions:List(), 1); eq(list.chosen, 0)
        M.item("Item-Future", 0, 12, { itemID = 100 }); A.Store:RefreshInventory()
        eq(A.Store:Get("Item-Future"), "junk")
    end)

    test("bulk approval never overwrites prior recipients and holds the whole batch on a stale preview", function()
        start()
        A.Store:SetRuleRecipient({ id = 102 }, "Alia Vale", "character")
        local first, second = suggest(101), suggest(102, "Alia Vale-Realm")
        local preview = { first, second }
        A.Store:SetRuleRecipient({ id = 102 }, "Rena Vale", "character")
        eq(A.Store:ApproveSuggestions(preview, M.playerGUID), false)
        eq(A.Rules:IDMark(101, "character"), nil)
        A.Store:SetRuleRecipient({ id = 102 }, "Alia Vale", "character")
        assert(A.Store:ApproveSuggestions(preview, M.playerGUID))
        eq(A.Rules:IDRecipient(102, "character"), "Alia Vale-Realm")
        eq(A.Rules:IDMark(102, "character"), "mail")
    end)

    test("bulk review rejects a changed automatic sale preference, cancelled batch, repeated row or changed owner", function()
        start()
        A.SetOption("autoSellJunk", false)
        local row = suggest(100)
        A.Slash("review"); local list = S.review
        list.selectAll:Fire("OnClick"); list.approve:Fire("OnClick")
        A.UI.confirm.cancel:Fire("OnClick"); eq(A.Rules:HasMarks(), false)
        list.approve:Fire("OnClick")
        A.SetOption("autoSellJunk", true)
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Rules:HasMarks(), false)
        eq(A.Store:ApproveSuggestions({ row, row }, M.playerGUID), false)
        eq(A.Store:ApproveSuggestions({ row }, "Player-1-Other"), false)
        eq(A.Rules:HasMarks(), false)
    end)

    test("bulk approval preserves a per-item baseline for bags that are loading", function()
        start()
        local row = suggest(100)
        M.loadingBags[0] = true
        assert(A.Store:ApproveSuggestions({ row }, M.playerGUID))
        A.Store:Initialize(); M.loadingBags[0] = nil
        A.Store:RefreshInventory()
        eq(A.Store:Get("Item-100"), nil)
    end)

    test("bulk rules respect existing priority including character recipients and disabled rules", function()
        start()
        A.Store:SetTypeRule(999, "bank")
        A.Store:SetRuleRecipient({ id = 101 }, "Alia Vale", "character")
        A.Store:SetRuleMark({ text = "Trophy" }, "locked")
        assert(A.Store:SetRuleEnabled("a:name:trophy", false))
        suggest(100); suggest(101, "Alia Vale-Realm"); suggest(102)
        A.Slash("suggestions")
        eq(S.selectedTab, "Review"); eq(S.suggestionCount, 3)
        assert(A.Store:ApproveSuggestions(A.Suggestions:List(), M.playerGUID))
        local keys = {}
        for i, entry in ipairs(A.Rules:Ordered()) do
            eq(entry.rule.order, i); keys[#keys+1] = entry.key
        end
        eq(table.concat(keys, " "), "c:id:101 c:id:100 c:id:102 a:id:999 a:name:trophy")
        A.Store:Initialize()
        eq(A.Rules:IDRecipient(101, "character"), "Alia Vale-Realm")
    end)
end
