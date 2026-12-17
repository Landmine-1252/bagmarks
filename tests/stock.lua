return function(M, A, test, eq, mark)
    local main, tailor, smith = "Player-1-Main", "Player-1-Tailor", "Player-1-Smith"
    local id = 2589
    local function fire(event) A.eventFrame:Fire("OnEvent", event) end
    local function login(guid, name)
        M.playerGUID, M.playerName = guid or main, name or "Main"
        M.bags[0] = {}
        fire("PLAYER_LOGIN"); M.tick(0)
    end
    local function alt(guid, name, skill, count)
        A.db.roster[guid] = { address = name .. "-Realm", counts = { [id] = count }, seen = GetServerTime(),
            crafts = { [skill] = true }, incoming = {} }
    end
    local function cloth(slot, count, state, fields)
        local data = fields or {}
        data.itemID, data.count, data.name, data.class, data.subclass = id, count, "Linen Cloth", 7, 5
        if state then return mark("Item-Cloth" .. slot, 0, slot, state, data) end
        return M.item("Item-Cloth" .. slot, 0, slot, data)
    end
    local function openMail()
        SendMailFrame:Show(); fire("MAIL_SHOW"); M.tick(2)
    end
    local function vendor()
        MerchantFrame:Show(); fire("MERCHANT_SHOW"); M.tick(2)
    end
    local function clickSend()
        SendMailMailButton:Fire("PreClick")
        M.playerSending = true; SendMailFrame_SendMail(); M.playerSending = nil
    end

    test("keep quantities prefer mailing a complete matching stack and leave Locked copies alone", function()
        login()
        A.Store:SetMailRoute("cloth", "Tailor")
        assert(A.Stock:SetTarget(main, id, 40))
        local locked = cloth(1, 20, "locked")
        local first = cloth(2, 20, "mail")
        local rest = cloth(3, 12, "mail")
        local plan = A.Operations:CollectMail()
        eq(#plan, 1); eq(plan[1].count, 12)
        openMail()
        eq(M.attachments[1].count, 12); eq(M.attachments[2], nil)
        eq(locked.count, 20); eq(first.count, 20); eq(M.attachments[1].guid, rest.guid)
        eq(A.Store:Get(locked.guid), "locked"); eq(A.Store:Get(first.guid), "mail")
        eq(M.splits, 0); eq(M.cursor, nil)
        A.Operations:AttachMail(false); M.tick(1); eq(M.attachments[2], nil)
    end)

    test("automatic deposit splits at the carry target and clears just the deposited mark", function()
        login(); assert(A.Stock:SetTarget(main, id, 5))
        local stack = cloth(1, 12, "bank")
        BankFrame:Show(); fire("BANKFRAME_OPENED"); M.tick(2)
        eq(stack.count, 5); eq(M.bags[6][1].count, 7); eq(#M.deposited, 1)
        eq(A.Store:Get(M.deposited[1]), nil); eq(A.Store:Get(stack.guid), "bank")
        eq(A.db.roster[main].counts[id], 5)
    end)

    test("sale preview quotes only excess and an increased reserve invalidates the preview", function()
        login(); assert(A.Stock:SetTarget(main, id, 12))
        A.SetOption("autoSellJunk", false)
        local stack = cloth(1, 18, "junk", { price = 200 })
        vendor()
        local rows, _, total = A.Operations:CollectJunk()
        eq(#rows, 1); eq(rows[1].count, 6); eq(total, 1200)
        A.Operations:PreviewJunk()
        assert(A.UI.confirm.body:GetText():find("x6 (keep 12)", 1, true))
        assert(A.Stock:SetTarget(main, id, 14))
        A.UI.confirm.accept:Fire("OnClick"); M.tick(1)
        eq(#M.sold, 0); eq(stack.count, 18)
        A.Operations:PreviewJunk(); A.UI.confirm.accept:Fire("OnClick"); M.tick(1)
        eq(#M.sold, 1); eq(stack.count, 14); eq(A.Store:Get(stack.guid), "junk")
        eq(#A.Operations:CollectJunk(), 0)
    end)

    test("automatic sales recheck the reserve after a stack is consumed", function()
        login(); A.Stock:SetTarget(main, id, 10)
        cloth(1, 10, "junk"); cloth(2, 10, "junk"); local last = cloth(3, 10)
        A.db.autoSellJunk = true
        MerchantFrame:Show(); fire("MERCHANT_SHOW"); M.tick(.21)
        last.count = 3; M.tick(1)
        eq(#M.sold, 1); eq(M.bags[0][2].count, 10)
    end)

    test("a split needs an ordinary free bag slot and cannot bypass excluded bags", function()
        login(); A.Stock:SetTarget(main, id, 5)
        cloth(1, 10, "junk")
        for slot = 2, 32 do M.item("Item-Fill" .. slot, 0, slot) end
        M.bags[1], M.families[1] = {}, 32
        local rows, _, _, held = A.Operations:CollectJunk()
        eq(#rows, 0); eq(held.space, 1)
        M.families[1], M.excludedBags[1] = 0, true
        eq(#A.Operations:CollectJunk(), 0)
        A.db.autoSellJunk = true; vendor(); eq(M.splits, 0); eq(#M.sold, 0)
    end)

    test("vendor, bank, and mail honor the same spare units when several marks share a stock target", function()
        login(); A.Stock:SetTarget(main, id, 15)
        A.Store:SetMailRoute("cloth", "Tailor")
        cloth(1, 10, "mail"); cloth(2, 10, "bank"); cloth(3, 10, "junk")
        local plan = A.Operations:Plan(A.inventory)
        eq(plan[1].count, 10); eq(plan[2].count, 5); eq(plan[3].held, "keep")
        eq(A.Operations:CollectBank()[1].count, 5)
        eq(A.Operations:CollectMail()[1].count, 10)
        A.db.autoSellJunk = true; vendor()
        eq(#M.sold, 0); eq(#A.Operations:CollectJunk(), 0)
        fire("MERCHANT_CLOSED"); BankFrame:Show(); fire("BANKFRAME_OPENED"); M.tick(2)
        eq(M.bags[6][1].count, 5)
        fire("BANKFRAME_CLOSED"); openMail(); eq(M.attachments[1].count, 10)
        eq(M.bags[0][2].count + M.bags[0][3].count, 15)
    end)

    test("the overview and individual helpers never allocate the same reserve twice across mixed marks", function()
        login(); A.Store:SetMailRoute("cloth", "Tailor")
        local states = { "locked", "bank", "mail", "junk" }
        local sizes = { 9, 7, 3 }
        for slot, n in ipairs(sizes) do cloth(slot, n) end
        cloth(4, 1)
        A.Store:RefreshInventory()
        for combo = 0, 63 do
            local eligible = 0
            for i, n in ipairs(sizes) do
                local state = states[1 + math.floor(combo / 4 ^ (i - 1)) % 4]
                A.char.marks["Item-Cloth" .. i] = { itemID = id, state = state, manual = true }
                if state ~= "locked" then eligible = eligible + n end
            end
            for _, keep in ipairs({ 0, 1, 4, 10, 13, 17, 19, 20, 21 }) do
                A.db.targets[main] = keep > 0 and { [id] = keep } or nil
                local expected, total = {}, 0
                for _, row in ipairs(A.Operations:Plan(A.inventory)) do
                    assert(row.count >= 0 and row.count <= row.whole)
                    if row.state == "locked" or row.held then eq(row.count, 0) end
                    total, expected[row.guid] = total + row.count, row.count
                end
                eq(total, math.min(eligible, math.max(0, 20 - keep)))
                for _, kind in ipairs({ "mail", "bank", "junk" }) do
                    for _, row in ipairs(A.Operations:Plan(A.inventory, kind)) do
                        eq(row.kind, kind); eq(row.count, expected[row.guid])
                        total = total - row.count
                    end
                end
                eq(total, 0)
            end
        end
    end)

    for _, issue in ipairs({ "refusal", "placement", "replacement", "moved", "cancel", "another cursor" }) do
        test("a failed split never sells the original or a substitute after " .. issue, function()
            login(); A.Stock:SetTarget(main, id, 5)
            local stack = cloth(1, 10, "junk")
            A.db.autoSellJunk = true
            if issue == "refusal" then M.rejectSplit = true
            elseif issue == "placement" then M.rejectPlacement = true
            elseif issue == "replacement" then M.afterPlace = function(child) child.guid = "Item-NotOurs" end
            elseif issue == "moved" then M.afterPlace = function() M.bags[0][4], M.bags[0][2] = M.bags[0][2], nil end
            elseif issue == "cancel" then M.afterSplit = function() fire("MERCHANT_CLOSED") end
            else
                local other = M.item("Item-Other", 0, 5)
                M.afterSplit = function() M.cursor = { item = other, bag = 0, slot = 5 }; M.bags[0][5] = nil end
            end
            vendor(); M.tick(3)
            eq(#M.sold, 0); eq(A.Operations.job, nil); eq(M.saleAttempts, 0)
            assert(stack.count >= 5)
            if issue == "another cursor" then eq(M.cursor.item.guid, "Item-Other")
            else eq(M.cursor, nil) end
        end)
    end

    test("receiving a delayed bag event during a split preserves the chosen destination", function()
        login(); A.Stock:SetTarget(main, id, 3)
        A.Store:SetMailRoute("cloth", "Tailor")
        local kept = cloth(1, 15, "mail")
        M.afterPlace = function() A.Store:RefreshInventory() end
        openMail()
        eq(M.attachments[1].count, 12); eq(kept.count, 3)
        eq(A.char.review[M.attachments[1].guid], nil)
    end)

    test("a split must still have its original context and a verified cursor", function()
        login(); A.Stock:SetTarget(main, id, 6)
        local stack = cloth(1, 10, "junk")
        A.db.autoSellJunk = true
        M.afterSplit = function() MerchantFrame.selectedTab = 2 end
        vendor()
        eq(#M.sold, 0); eq(stack.count, 10); eq(M.cursor, nil); eq(M.bags[0][2], nil)
        fire("MERCHANT_CLOSED"); MerchantFrame.selectedTab = 1
        M.afterSplit = function() M.cursorLocationMissing = true end
        vendor()
        eq(#M.sold, 0); eq(stack.count, 6)
        assert(M.cursor, "only the user may return an unidentified cursor item")
    end)

    test("a cancelled split stays under review even with an active Junk rule", function()
        login(); A.Stock:SetTarget(main, id, 6)
        local stack = cloth(1, 10, "junk"); A.Store:SetTypeRule(id, "junk")
        A.db.autoSellJunk = true
        M.afterPlace = function() A.Operations:Cancel(nil, "junk") end
        vendor()
        local child = assert(M.bags[0][2])
        eq(#M.sold, 0); eq(stack.count, 6)
        eq(A.char.review[child.guid], true); eq(A.Store:Get(child.guid), nil)
        M.afterPlace = nil
        fire("MERCHANT_CLOSED"); vendor(); eq(#M.sold, 0); eq(M.splits, 1)
    end)

    test("a cancelled split with only the source GUID cannot reenter the queue through a matching rule", function()
        login(); A.Stock:SetTarget(main, id, 6)
        cloth(1, 10, "junk"); A.Store:SetTypeRule(id, "junk")
        local normal = C_Cursor.GetCursorItem
        C_Cursor.GetCursorItem = function()
            if M.cursor and M.cursor.split then return { bag = 0, slot = 1 } end
            return normal()
        end
        M.afterPlace = function(child)
            A.Operations:Cancel(nil, "junk")
            M.bags[0][2] = nil
            M.bags[1], M.loadingBags[1] = { child }, true
        end
        A.db.autoSellJunk = true
        vendor(); C_Cursor.GetCursorItem = normal; M.afterPlace = nil
        fire("MERCHANT_CLOSED"); M.loadingBags[1] = nil
        A.Store:Initialize(); vendor(); eq(#M.sold, 0); eq(M.splits, 1)
        eq(A.char.review["Item-Split-1"], true); eq(A.Store:Get("Item-Split-1"), nil)
        local fresh = cloth(3, 4)
        A.Store:RefreshInventory()
        eq(A.Store:Get(fresh.guid), "junk")
    end)

    test("a zero-slot loading bag cannot make a refused sale look successful after a sort", function()
        login()
        local moved = cloth(1, 4, "junk")
        cloth(2, 2, "junk")
        M.rejectSale, A.db.autoSellJunk = true, true
        MerchantFrame:Show(); fire("MERCHANT_SHOW"); M.tick(.2); eq(M.saleAttempts, 1)
        M.bags[0][1] = nil
        M.bags[1], M.loadingBags[1] = { moved }, true
        M.rejectSale = false
        M.tick(3)
        eq(#M.sold, 0); eq(M.saleAttempts, 1); eq(A.Store:Get(moved.guid), "junk")
    end)

    test("a missing bag, unknown child or different captured mark cannot complete a split", function()
        login(); A.Stock:SetTarget(main, id, 6)
        M.bags[1] = {}
        cloth(1, 10, "junk")
        A.db.autoSellJunk = true
        M.afterPlace = function() M.loadingBags[1] = true end
        vendor(); M.tick(3); eq(A.Store.incompleteCarried, true)
        eq(#M.sold, 0); eq(A.Operations.job, nil)
    end)

    test("the client reporting the source GUID on a split still requires an untouched child", function()
        login(); A.Stock:SetTarget(main, id, 6)
        local stack = cloth(1, 10, "junk")
        local normal = C_Cursor.GetCursorItem
        C_Cursor.GetCursorItem = function()
            if M.cursor and M.cursor.split then return { bag = 0, slot = 1 } end
            return normal()
        end
        A.db.autoSellJunk = true
        vendor(); C_Cursor.GetCursorItem = normal
        eq(#M.sold, 1); eq(stack.count, 6); eq(M.sold[1], "Item-Split-1")
    end)

    test("a destination cap holds for unreadable draft contents and ignores failed letters", function()
        login(); alt(tailor, "Tailor", 197)
        A.Stock:SetTarget(tailor, id, 6)
        A.mailOpen = true; SendMailNameEditBox:SetText("Tailor")
        local normal = HasSendMailItem
        HasSendMailItem = function() return M.secret end
        local amount, why = A.Stock:Allowance("Tailor", id)
        A.Store:RefreshInventory()
        HasSendMailItem = normal
        eq(amount, 0); eq(why, "draft")
    end)

    test("a complete scan records only carried stock and keeps the previous snapshot while loading", function()
        login(); cloth(1, 20)
        M.item("Item-Bag", 1, 2, { itemID = id, count = 8 })
        M.item("Item-Bank", 6, 1, { itemID = id, count = 9 })
        A.bankOpen = true
        A.Store:RefreshInventory()
        local row = A.db.roster[main]
        eq(row.counts[id], 28)
        local stamp = row.seen
        M.loadingBags[1] = true; M.tick(100)
        A.Store:RefreshInventory()
        eq(row.counts[id], 28); eq(row.seen, stamp)
        M.loadingBags[1] = nil; M.bags[1][2].secretID = M.secret
        A.Store:RefreshInventory(); eq(row.seen, stamp)
    end)

    test("stock targets survive character switches and account backups exclude observations", function()
        login(tailor, "Tailor")
        cloth(1, 7); A.Store:RefreshInventory()
        assert(A.Stock:SetTarget(tailor, id, 20))
        A.char.supplyStock, A.char.routeProfessions = true, true
        A.db.crafters[197] = tailor
        local text = A.Backup:Export()
        assert(not text:find('"roster"', 1, true)); assert(not text:find('"cleanup"', 1, true))
        local backup = assert(A.Backup:Read(text))
        A.Stock:SetTarget(tailor, id, 0); A.char.supplyStock = false
        assert(A.Store:Import(backup)); eq(A.char.supplyStock, true)
        eq(A.db.crafters[197], tailor)
        BagMarksCharDB = nil; A.Store:Initialize(); login()
        eq(A.Stock:Target(id), 0); eq(A.Stock:Need(tailor, id), 13)
        eq(A.char.supplyStock, false); eq(A.char.routeProfessions, false)
    end)

    test("incomplete saved counts cannot look like a fresh zero or lose pending deliveries", function()
        login(); alt(tailor, "Tailor", 197, 1)
        A.Stock:SetTarget(tailor, id, 20)
        for _, field in ipairs({ "counts", "incoming" }) do
            for _, broken in ipairs({ false, { [id] = -1 }, { [id] = 4.5 }, { bad = 3 } }) do
                alt(tailor, "Tailor", 197, 1)
                A.db.roster[tailor][field] = broken
                A.Store:Initialize()
                eq(A.Stock:Need(tailor, id), nil)
                local amount, reason = A.Stock:Allowance("Tailor", id)
                eq(amount, 0); eq(reason, "stale")
            end
        end
        alt(tailor, "Tailor", 197)
        A.Store:Initialize(); eq(A.Stock:Need(tailor, id), 20)
    end)

    test("a malformed saved stock or profession assignment cannot fall back to ordinary Mail", function()
        login(); alt(tailor, "Tailor", 197)
        A.Stock:SetTarget(tailor, id, 20)
        A.Store:SetMailRoute("bank", "Fallback")
        local broken = { { smart = "other" }, { supply = "Tailor", limit = 3 }, { supply = tailor }, { limit = 4 },
            { supply = tailor, limit = 100000 }, { supply = tailor, limit = 3, smart = "craft" } }
        for i, fields in ipairs(broken) do
            local stack = cloth(i, 10, "mail")
            for key, value in pairs(fields) do A.char.marks[stack.guid][key] = value end
        end
        local valid = cloth(7, 10, "mail")
        A.char.marks[valid.guid].supply, A.char.marks[valid.guid].limit = tailor, 4
        A.Store:Initialize()
        for i in ipairs(broken) do
            eq(A.Store:Get("Item-Cloth" .. i), nil); eq(A.char.review["Item-Cloth" .. i], true)
        end
        local preview, to = A.Operations:CollectMail()
        eq(to, "Tailor-Realm"); eq(#preview, 1); eq(preview[1].count, 4)
    end)

    test("stock targets on a recipient cap a single batch and count only successful letters", function()
        login(); alt(tailor, "Tailor", 197, 7); A.Stock:SetTarget(tailor, id, 20)
        A.Store:SetMailRoute("cloth", "Tailor")
        cloth(1, 8, "mail"); cloth(2, 12, "mail")
        openMail()
        eq(M.attachments[1].count, 8); eq(M.attachments[2].count, 5)
        eq(A.Stock:Need(tailor, id), 13)
        A.Operations:AttachMail(false); M.tick(1); eq(M.attachments[3], nil)
        clickSend(); fire("MAIL_FAILED"); eq(A.Stock:Need(tailor, id), 13)
        clickSend(); M.attachments = {}; fire("MAIL_SEND_SUCCESS"); M.tick(2)
        eq(A.Stock:Need(tailor, id), 0); eq(M.attachments[1], nil)
        eq(M.bags[0][2].count, 7)
        fire("MAIL_CLOSED"); SendMailFrame:Hide()
        BagMarksCharDB = nil; A.Store:Initialize()
        M.playerGUID, M.playerName = tailor, "Tailor"
        M.bags[0] = {}; cloth(1, 7); A.Store:RefreshInventory()
        A.mailOpen = true; TakeInboxItem(1, 1)
        M.bags[0][1].count = 15; A.Store:RefreshInventory()
        eq(A.db.roster[tailor].incoming[id], 5)
        M.bags[0][1].count = 20; A.Store:RefreshInventory()
        eq(A.db.roster[tailor].incoming[id], nil)
    end)

    test("a second Supply uses only uncommitted stock and a delivery stays pending after looting", function()
        login(); alt(tailor, "Tailor", 197)
        A.Stock:SetTarget(main, id, 14); A.Stock:SetTarget(tailor, id, 7)
        cloth(1, 5, "bank"); cloth(2, 10); cloth(3, 10)
        A.Store:RefreshInventory()
        local preview = assert(A.Stock:SupplyPlan(tailor, id))
        eq(preview.count, 6); assert(A.Stock:Supply(preview))
        eq(A.Stock:SupplyPlan(tailor, id), nil)
        A.Stock:SetTarget(main, id, 8)
        eq(A.Stock:SupplyPlan(tailor, id).count, 1)
        A.Stock:Sent("Tailor-Realm", id, 6)
        BagMarksCharDB = nil; A.Store:Initialize(); login(tailor, "Tailor")
        cloth(1, 4); A.Store:RefreshInventory()
        eq(A.db.roster[tailor].incoming[id], 6)
        M.bags[0][1] = nil; A.Store:RefreshInventory()
        eq(A.Stock:Need(tailor, id), 1)
    end)

    test("in-place attachments do not count toward the local reserve", function()
        login(); alt(tailor, "Tailor", 197)
        A.Stock:SetTarget(main, id, 10)
        A.Store:SetMailRoute("cloth", "Tailor")
        cloth(1, 7, "mail"); cloth(2, 10, "mail")
        M.attachInPlace = true; openMail()
        eq(M.attachments[1].count, 7)
        A.Operations:AttachMail(false); M.tick(1)
        eq(M.attachments[2], nil); eq(M.bags[0][2].count, 10)
    end)

    test("a stock sender uses future pickups only and never falls back after a target is met", function()
        login(); alt(tailor, "Tailor", 197, 3); A.Stock:SetTarget(tailor, id, 10)
        A.Store:SetMailRoute("bank", "Fallback")
        local old = cloth(1, 6)
        A.Stock:SetRouting("supplyStock", true); eq(A.Store:Get(old.guid), nil)
        local nextStack = cloth(2, 14); A.Store:RefreshInventory()
        eq(A.char.marks[nextStack.guid].smart, "stock")
        eq(A.MailRoutes:Resolve(id, "mail", nextStack.link, nextStack.guid), "Tailor-Realm")
        A.db.roster[tailor].counts[id] = 10
        eq(#A.Operations:CollectMail(), 0)
        A.Stock:SetRouting("supplyStock", false); eq(#A.Operations:CollectMail(), 0)
    end)

    test("a new route only baselines its own pickups, including bags that load after a reload", function()
        login(); alt(tailor, "Tailor", 197)
        A.Store:SetMailRoute("metal", "Smith"); A.Store:SetMaterialMark("metal", true)
        A.Stock:SetTarget(tailor, id, 20)
        local ore = M.item("Item-Ore", 0, 1, { itemID = 2770, class = 7, subclass = 7 })
        local linen = cloth(2, 4)
        M.item("Item-Loading", 1, 1, { itemID = id, class = 7, subclass = 5 })
        M.loadingBags[1] = true
        A.Stock:SetRouting("supplyStock", true)
        eq(A.Store:Get(ore.guid), "mail"); eq(A.Store:Get(linen.guid), nil)
        A.Store:Initialize()
        M.loadingBags[1] = nil
        M.item("Item-NewOre", 1, 2, { itemID = 2770, class = 7, subclass = 7 })
        A.Store:RefreshInventory()
        eq(A.Store:Get("Item-Loading"), nil); eq(A.Store:Get("Item-NewOre"), "mail")
        local fresh = cloth(3, 2)
        A.Stock:SetRouting("routeProfessions", true)
        eq(A.char.marks[fresh.guid].smart, "stock")
    end)

    test("stock routes hold stale, future, self and ambiguous owners", function()
        login(); alt(tailor, "Tailor", 197, 6)
        A.Stock:SetTarget(tailor, id, 12); A.Stock:SetTarget(main, id, 4)
        A.Stock:SetRouting("supplyStock", true); eq(A.Stock:Destination(id), "Tailor-Realm")
        A.db.roster[tailor].seen = GetServerTime() + 1; eq(A.Stock:Destination(id), nil)
        A.db.roster[tailor].seen = GetServerTime() - 604801; eq(A.Stock:Destination(id), nil)
        A.Store:SetMailRoute("cloth", "Tailor"); cloth(1, 12, "mail")
        eq(#A.Operations:CollectMail(), 0); eq(A.Operations.mailHeld.stale, 1)
        A.db.roster[tailor].seen = GetServerTime(); alt(smith, "Tailor", 164)
        eq(A.Stock:Destination(id), nil); eq(#A.Operations:CollectMail(), 0)
    end)

    test("one-time Supply reserves only confirmed unmarked copies and exact units", function()
        login(); alt(tailor, "Tailor", 197, 2)
        A.Stock:SetTarget(tailor, id, 10); A.Stock:SetTarget(main, id, 3)
        local stack = cloth(1, 12); cloth(2, 6, "locked"); A.Store:RefreshInventory()
        local stale = assert(A.Stock:SupplyPlan(tailor, id))
        stack.count = 10; eq(A.Stock:Supply(stale), false)
        local plan = assert(A.Stock:SupplyPlan(tailor, id))
        eq(plan.count, 8); assert(A.Stock:Supply(plan))
        A.Stock:SetTarget(tailor, id, 30)
        openMail(); eq(SendMailNameEditBox:GetText(), "Tailor")
        eq(M.attachments[1].count, 8); eq(stack.count, 2); eq(A.Store:Get(stack.guid), nil)
        eq(A.Store:Get("Item-Cloth2"), "locked")
    end)

    test("profession routing prefers a selected crafter, respects local uses and avoids ties", function()
        login(); alt(tailor, "Tailor", 197); alt(smith, "Smith", 164)
        A.Stock:SetRouting("routeProfessions", true)
        local tie = cloth(1, 5); A.Store:RefreshInventory()
        eq(A.Store:Get(tie.guid), nil); eq(A.MailRoutes:Resolve(id, "mail"), nil)
        A.MailRoutes:SetCrafter(197, tailor)
        local new = cloth(2, 10); A.Store:RefreshInventory()
        eq(A.Store:Get(new.guid), "mail"); eq(A.MailRoutes:Resolve(id, "mail"), "Tailor-Realm")
        M.professions = { 197 }; fire("SKILL_LINES_CHANGED")
        local kept = cloth(3, 5); A.Store:RefreshInventory(); eq(A.Store:Get(kept.guid), nil)
        A.Store:SetRuleRecipient({ id = id }, "Another")
        eq(A.MailRoutes:Resolve(id, "mail"), "Another-Realm")
        A.Store:SetTypeRule(id, "junk")
        local ruled = cloth(4, 1); A.Store:RefreshInventory(); eq(A.Store:Get(ruled.guid), "junk")
    end)

    test("a learned crafting profession updates on login and a received reagent stays on the character", function()
        M.professions = { 197 }; login(tailor, "Tailor")
        eq(A.db.roster[tailor].crafts[197], true)
        BagMarksCharDB = nil; A.Store:Initialize(); M.professions = {}; login()
        A.Stock:SetRouting("routeProfessions", true)
        A.mailOpen = true; A.Mail.received = true
        local inbox = cloth(1, 3); A.Store:RefreshInventory()
        eq(A.Store:Get(inbox.guid), nil)
        A.mailOpen = false; cloth(2, 4); A.Store:RefreshInventory()
        openMail(); eq(SendMailNameEditBox:GetText(), "Tailor")
        eq(M.attachments[1].count, 4)
    end)

    test("a preferred crafter who drops a profession never silently redirects a stack to a different crafter", function()
        login(); alt(tailor, "Tailor", 197); alt(smith, "Smith", 164)
        A.MailRoutes:SetCrafter(197, tailor); A.Stock:SetRouting("routeProfessions", true)
        local stack = cloth(1, 5); A.Store:RefreshInventory()
        eq(A.Store:Get(stack.guid), "mail")
        A.db.roster[tailor].crafts = {}
        eq(#A.Operations:CollectMail(), 0)
        A.MailRoutes:SetCrafter(197)
        local plan, to = A.Operations:CollectMail()
        eq(#plan, 1); eq(to, "Smith-Realm")
        A.Stock:SetRouting("routeProfessions", false)
        A.Store:SetMailRoute("cloth", "Default")
        eq(#A.Operations:CollectMail(), 0)
    end)

    test("one-time restocks avoid an explicit route back to the sender", function()
        login(tailor, "Tailor")
        assert(A.Store:SetRuleMark({ id = id }, "mail", "character"))
        assert(A.Store:SetRuleRecipient({ id = id }, "Main", "character"))
        A.Stock:SetTarget(tailor, id, 10)
        BagMarksCharDB = nil; A.Store:Initialize(); login()
        cloth(1, 10); A.Store:RefreshInventory()
        eq(A.Stock:SupplyPlan(tailor, id), nil)
        A.Stock:SetRouting("supplyStock", true); cloth(2, 5); A.Store:RefreshInventory()
        eq(A.Store:Get("Item-Cloth2"), nil)
    end)

    test("merging ordinary Mail and a specific Supply reservation needs review in both directions", function()
        login(); alt(tailor, "Tailor", 197); A.Stock:SetTarget(tailor, id, 5)
        A.Store:SetMailRoute("bank", "Other")
        local function combine(first, second, source)
            local supply = cloth(first, 5)
            local manual = cloth(second, 6, "mail")
            assert(A.Stock:Supply(A.Stock:SupplyPlan(tailor, id)))
            local dest = source and manual or supply
            dest.count = 11; M.bags[0][source and first or second] = nil
            A.Store:RefreshInventory()
            eq(A.char.review[dest.guid], true); eq(#A.Operations:CollectMail(), 0)
        end
        combine(1, 2, true)
        combine(3, 4, false)
    end)

    test("an old backup and a settings reset preserve reserves and skip disabled tracking", function()
        login()
        assert(A.Stock:SetTarget(main, id, 45))
        A.char.trackCleanup, A.char.supplyStock = false, true
        local text = A.Backup.prefix .. "1:" .. A.Backup.Encode({ schema = A.schema, account = {}, character = { guid = main } })
        local old = assert(A.Backup:Read(text))
        assert(A.Backup:Describe(old):find("existing stock targets are kept", 1, true))
        assert(A.Store:Import(old))
        eq(A.char.trackCleanup, false); eq(A.char.supplyStock, true); eq(A.Stock:Target(id), 45)
        A.Store:ResetSettings()
        eq(A.Stock:Target(id), 45); eq(A.char.supplyStock, false)
    end)

    test("keeping a reviewed Supply mark keeps the destination and original quantity limit", function()
        login(); alt(tailor, "Tailor", 197)
        A.Store:SetMailRoute("bank", "Other"); A.Stock:SetTarget(tailor, id, 4)
        local item = cloth(1, 10); A.Store:RefreshInventory()
        assert(A.Stock:Supply(A.Stock:SupplyPlan(tailor, id)))
        A.char.review[item.guid] = true
        A.Stock:SetTarget(tailor, id, 20)
        A.UI:ItemMenu(M.button(0, 1), A.API:Read(0, 1))
        M.menuButton(M.menu, "Keep Mail mark").callback()
        eq(A.char.marks[item.guid].manual, nil)
        local preview, to = A.Operations:CollectMail()
        eq(to, "Tailor-Realm"); eq(preview[1].count, 4)
    end)

    test("reapplying the same mark after a preview invalidates the old action", function()
        login(); cloth(1, 10, "junk")
        A.SetOption("autoSellJunk", false)
        vendor(); A.Operations:PreviewJunk()
        A.Store:Set(A.API:Read(0, 1), nil); A.Store:Set(A.API:Read(0, 1), "junk")
        A.UI.confirm.accept:Fire("OnClick"); M.tick(1)
        eq(#M.sold, 0); eq(A.Operations.job, nil)
    end)

    test("a smart pickup never goes to a scroll or recipe fallback by accident", function()
        login(); alt(tailor, "Tailor", 197)
        A.Store:SetMailRoute("bank", "Other")
        A.Stock:SetRouting("supplyStock", true)
        for i, itemID in ipairs({ 211780, 273106 }) do
            assert(A.Stock:SetTarget(tailor, itemID, 1))
            local item = M.item("Item-Special" .. i, 0, i, { itemID = itemID })
            A.Store:RefreshInventory()
            eq(A.Store:Get(item.guid), nil)
        end
    end)
end
