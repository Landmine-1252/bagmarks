return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function openMerchant()
        MerchantFrame:Show()
        MerchantFrame.selectedTab = 1
        event("MERCHANT_SHOW")
    end
    local function closeMerchant()
        MerchantFrame:Hide()
        event("MERCHANT_CLOSED")
    end
    local function enable() A.SetOption("autoSellJunk", true) end
    local function twoItems()
        mark("Item-J1", 0, 1, "junk")
        return mark("Item-J2", 0, 2, "junk")
    end

    test("normal merchant visits sell Junk without any BagMarks buttons or confirmation", function()
        twoItems(); openMerchant(); M.tick(1)
        eq(#M.sold, 2); eq(A.Operations.sellButton, nil)
        assert(not A.UI.confirm or not A.UI.confirm:IsShown())
        assert(not A.Settings.frame:IsShown())
    end)

    test("a late merchant window still sells the opening stacks once", function()
        mark("Item-Old", 0, 1, "junk")
        event("MERCHANT_SHOW"); M.tick(.35)
        eq(M.saleAttempts, 0)
        mark("Item-New", 0, 2, "junk")
        MerchantFrame:Show(); event("MERCHANT_SHOW"); M.tick(1)
        eq(M.saleAttempts, 1); eq(M.sold[1], "Item-Old"); eq(A.Store:Get("Item-New"), "junk")
    end)

    test("Junk waiting for vendor data sells once the price loads during opening", function()
        local item = mark("Item-Loading", 0, 1, "junk", { uncached = true, price = 42 })
        openMerchant(); M.tick(.35); eq(M.saleAttempts, 0)
        item.uncached = false; event("ITEM_DATA_LOAD_RESULT", item.itemID, true); M.tick(1)
        eq(M.saleAttempts, 1); eq(M.sold[1], item.guid)
    end)

    test("default merchant visit automatically sells only eligible marked carried Junk", function()
        A.SetOption("protectQuality", 4) -- This player allows Rare but protects Epic and better.
        mark("Item-L", 0, 1, "locked")
        mark("Item-M", 0, 2, "mail")
        M.item("Item-N", 0, 3, { quality = 0 })
        mark("Item-J", 0, 4, "junk", { quality = 3, count = 5 })
        local gear = mark("Item-DE", 0, 5, "disenchant", { quality = 0 })
        A.bankOpen = true; mark("Item-Bank", 6, 1, "junk")
        openMerchant(); eq(#M.sold, 0, "allow the merchant UI to finish opening")
        M.tick(1)
        eq(#M.sold, 1); eq(M.sold[1], "Item-J")
        eq(M.bags[0][5], gear); eq(gear.held, true)
        assert(M.bags[0][1] and M.bags[0][2] and M.bags[0][3] and M.bags[6][1])
        assert(not A.UI.confirm or not A.UI.confirm:IsShown())
        eq(A.Operations.job, nil)
    end)

    test("an unreadable stack cannot confirm a refused sale or advance the queue", function()
        enable(); twoItems()
        M.rejectSale = true
        openMerchant(); M.tick(.2); eq(M.saleAttempts, 1)
        local first = M.bags[0][1]
        first.secretID = M.secret; M.rejectSale = false; M.tick(1)
        eq(M.saleAttempts, 1); eq(#M.sold, 0)
        first.secretID = nil; M.tick(2)
        eq(A.Operations.job, nil); eq(#M.sold, 0); eq(A.Store:Get(first.guid), "junk")
    end)

    test("a sale preview uses the quoted price and rechecks it on confirmation", function()
        local stack = mark("Item-Quote", 0, 1, "junk", { price = 250, count = 3 })
        openMerchant()
        local getInfo, quotes = C_Item.GetItemInfo, 0
        C_Item.GetItemInfo = function(link)
            quotes = quotes + 1
            if quotes == 1 then return getInfo(link) end
        end
        local ok, err = pcall(function()
            A.Operations:PreviewJunk()
            A.UI.confirm.accept:Fire("OnClick")
        end)
        C_Item.GetItemInfo = getInfo
        assert(ok, err); eq(quotes, 2); eq(#M.sold, 0); eq(M.bags[0][1], stack)
    end)

    test("automatic selling defaults on and a saved opt-out survives reload", function()
        eq(A.db.autoSellJunk, true)
        A.SetOption("autoSellJunk", false); A.Store:Initialize(); eq(A.db.autoSellJunk, false)
        mark("Item-J", 0, 1, "junk"); openMerchant(); M.tick(1); eq(#M.sold, 0)
        enable(); A.Store:Initialize(); eq(A.db.autoSellJunk, true)
        BagMarksDB.autoSellJunk = "true"; A.Store:Initialize(); eq(A.db.autoSellJunk, false)
        BagMarksDB.autoSellJunk = nil; A.Store:Initialize(); eq(A.db.autoSellJunk, true)
        eq(A.Store:Get("Item-J"), "junk")
    end)

    test("General checkbox enables future visits and does not sell at the already-open merchant", function()
        A.SetOption("autoSellJunk", false)
        mark("Item-J", 0, 1, "junk"); openMerchant(); M.tick(1)
        local check = assert(A.Settings.checks.autoSellJunk)
        check:SetChecked(true); check:Fire("OnClick"); eq(A.db.autoSellJunk, true)
        event("MERCHANT_UPDATE"); A.Refresh(); M.tick(1); eq(#M.sold, 0)
        closeMerchant(); openMerchant(); M.tick(1); eq(#M.sold, 1)
    end)

    test("automatic selling processes all opening candidates beyond the manual twelve-stack cap", function()
        enable()
        for slot = 1, 20 do mark("Item-J" .. slot, 0, slot, "junk") end
        openMerchant(); M.tick(5)
        eq(#M.sold, 20); eq(A.Operations.job, nil)
        for slot = 1, 20 do eq(M.sold[slot], "Item-J" .. slot) end
    end)

    test("merchant and inventory updates never repeat auto-sale or add newly marked items", function()
        enable(); twoItems(); openMerchant(); M.tick(.2); eq(#M.sold, 1)
        mark("Item-New", 0, 3, "junk")
        event("MERCHANT_SHOW"); event("MERCHANT_UPDATE"); event("BAG_UPDATE_DELAYED"); M.tick(1)
        eq(#M.sold, 2); eq(M.bags[0][3].guid, "Item-New")
        event("MERCHANT_SHOW"); event("MERCHANT_UPDATE"); A.Refresh(); M.tick(1); eq(#M.sold, 2)
        closeMerchant(); openMerchant(); M.tick(1); eq(#M.sold, 3)
    end)

    test("the merchant opening delay cannot add new, re-marked or enlarged Junk", function()
        enable()
        local moved = mark("Item-Old", 0, 1, "junk")
        local larger = mark("Item-Larger", 0, 2, "junk", { itemID = 201 })
        local again = mark("Item-Again", 0, 3, "junk", { itemID = 202 })
        local busy = M.item("Item-Busy", 0, 4, { itemID = 203, busy = true })
        openMerchant(); M.tick(.5)
        eq(M.saleAttempts, 0)
        M.bags[0][5], M.bags[0][1] = moved, nil
        local added = mark("Item-New", 0, 1, "junk", { itemID = 204 })
        larger.count = 5
        A.Store:Set(A.API:Read(0, 3), nil)
        A.Store:Set(A.API:Read(0, 3), "junk")
        busy.busy = false
        event("BAG_UPDATE_DELAYED"); M.tick(2)
        eq(#M.sold, 1); eq(M.sold[1], moved.guid)
        for _, item in ipairs({ added, again, larger }) do eq(A.Store:Get(item.guid), "junk") end
        closeMerchant(); openMerchant(); M.tick(2)
        eq(#M.sold, 4)
    end)

    test("a visit with no opening Junk cannot sell a mark made during startup", function()
        enable(); openMerchant()
        local item = mark("Item-After", 0, 1, "junk")
        M.tick(1); eq(#M.sold, 0); eq(M.bags[0][1], item)
        A.Operations:PreviewJunk()
        A.UI.confirm.accept:Fire("OnClick"); M.tick(1)
        eq(M.sold[1], item.guid)
    end)

    test("manual preview takes priority over a pending automatic sale", function()
        enable(); twoItems(); openMerchant()
        A.Operations:PreviewJunk(); assert(A.UI.confirm:IsShown())
        M.tick(1); eq(#M.sold, 0)
        A.UI.confirm.accept:Fire("OnClick"); M.tick(1); eq(#M.sold, 2)
    end)

    test("an open BagMarks confirmation prevents a background automatic sale", function()
        enable(); twoItems()
        A.Slash("reset"); openMerchant(); M.tick(1)
        eq(#M.sold, 0); assert(A.UI.confirm:IsShown())
        A.UI:CloseConfirmation(); event("MERCHANT_UPDATE"); M.tick(1); eq(#M.sold, 0)
    end)

    for _, state in ipairs({ "locked", "mail", "disenchant", "normal" }) do
        test("automatic queue rechecks a Junk item changed to " .. state, function()
            enable(); twoItems(); openMerchant(); M.tick(.2); eq(#M.sold, 1)
            A.Store:Set(A.API:Read(0, 2), state ~= "normal" and state or nil)
            M.tick(1); eq(#M.sold, 1); assert(M.bags[0][2]); eq(A.Operations.job, nil)
        end)
    end

    test("automatic queue follows a moved GUID and never sells its replacement", function()
        enable(); local second = twoItems(); openMerchant(); M.tick(.2)
        M.bags[1] = { [4] = second }; M.bags[0][2] = nil
        mark("Item-Replacement", 0, 2, "locked")
        M.tick(1); eq(#M.sold, 2); eq(M.sold[2], second.guid)
        eq(M.bags[0][2].guid, "Item-Replacement")
    end)

    for _, mode in ipairs({ "automatic", "manual" }) do
        test(mode .. " sale skips stacks already taken or held by another seller and continues", function()
            for slot = 1, 4 do mark("Item-Sale" .. slot, 0, slot, "junk", { itemID = 100 + slot }) end
            if mode == "automatic" then enable() end
            openMerchant()
            if mode == "automatic" then M.tick(.2)
            else A.Operations:PreviewJunk(); A.UI.confirm.accept:Fire("OnClick") end
            eq(M.sold[1], "Item-Sale1")
            M.bags[0][2] = nil
            local replacement = M.item("Item-Replacement", 0, 2, { itemID = 102 })
            M.bags[0][3].busy = true
            event("MERCHANT_UPDATE"); event("BAG_UPDATE_DELAYED"); M.tick(1)
            eq(M.saleAttempts, 2); eq(M.sold[2], "Item-Sale4"); eq(M.bags[0][2], replacement)
            eq(M.bags[0][3].busy, true); eq(A.Operations.job, nil)
            assert(M.messages[#M.messages]:find("Skipped 2", 1, true))
        end)
    end

    test("automatic sale waits for another seller's sweep, then sells marked stacks it left", function()
        enable()
        local grey = M.item("Item-Grey", 0, 1, { itemID = 201, quality = 0, busy = true })
        local taken = mark("Item-Taken", 0, 2, "junk", { itemID = 202, quality = 0, busy = true })
        local left = mark("Item-Left", 0, 3, "junk", { itemID = 203, quality = 0, busy = true })
        mark("Item-Marked", 0, 4, "junk", { itemID = 204 })
        openMerchant(); M.tick(1)
        eq(M.saleAttempts, 0, "wait while another seller's sales are in flight")
        -- The other seller sells its grey items and releases one it skipped.
        M.bags[0][1], M.bags[0][2], left.busy = nil, nil, nil
        assert(grey and taken)
        event("BAG_UPDATE_DELAYED"); M.tick(1)
        eq(#M.sold, 2); eq(M.sold[1], "Item-Left"); eq(M.sold[2], "Item-Marked")
        eq(A.Operations.job, nil)
    end)

    test("automatic sale gives up waiting on a stuck stack and sells the rest", function()
        enable()
        local stuck = M.item("Item-Stuck", 0, 1, { itemID = 201, busy = true })
        mark("Item-Marked", 0, 2, "junk", { itemID = 202 })
        openMerchant(); M.tick(5); eq(M.saleAttempts, 0)
        M.tick(1); eq(#M.sold, 1); eq(M.sold[1], "Item-Marked"); eq(M.bags[0][1], stuck)
    end)

    test("automatic sale outlasts another seller holding the cursor, then says when it gives up", function()
        enable(); mark("Item-J", 0, 1, "junk")
        M.cursor = { item = { guid = "Item-Other", itemID = 999, count = 1 } }
        openMerchant(); M.tick(3); eq(M.saleAttempts, 0); eq(#M.messages, 0)
        M.cursor = nil; M.tick(1); eq(#M.sold, 1)
        closeMerchant(); mark("Item-J2", 0, 2, "junk")
        M.cursor = { item = { guid = "Item-Other", itemID = 999, count = 1 } }
        openMerchant(); M.tick(6); eq(#M.sold, 1)
        assert(M.messages[#M.messages]:find("Automatic junk sale skipped", 1, true), M.messages[#M.messages])
        M.cursor = nil
    end)

    test("manual and automatic sellers respect Blizzard backpack and bag junk exclusions", function()
        mark("Item-Backpack", 0, 1, "junk"); mark("Item-Bag", 1, 1, "junk")
        mark("Item-Allowed", 2, 1, "junk"); mark("Item-Unknown", 3, 1, "junk")
        M.excludedBags[0], M.excludedBags[1], M.excludedBags[3] = true, true, M.secret
        openMerchant()
        local preview, skipped = A.Operations:CollectJunk(12)
        eq(#preview, 1); eq(preview[1].guid, "Item-Allowed"); eq(skipped, 3)
        A.Operations:PreviewJunk()
        M.excludedBags[2] = true
        A.UI.confirm.accept:Fire("OnClick"); M.tick(1); eq(M.saleAttempts, 0)
        closeMerchant(); M.excludedBags[1] = false
        enable(); openMerchant(); M.tick(1)
        eq(#M.sold, 1); eq(M.sold[1], "Item-Bag"); eq(M.saleAttempts, 1)
    end)

    for _, change in ipairs({ "count", "price", "link" }) do
        test("automatic queue stops when a captured stack's " .. change .. " changes", function()
            enable(); local second = twoItems(); openMerchant(); M.tick(.2)
            second[change] = change == "count" and 3 or change == "link" and "|Hitem:100:1|h[Variant]|h" or 500
            M.info[second.link] = second
            M.tick(1); eq(#M.sold, 1); assert(M.bags[0][2]); eq(A.Operations.job, nil)
        end)
    end

    test("automatic selling skips ineligible and review-needed items without repeated notifications", function()
        enable()
        mark("Item-Quest", 0, 1, "junk", { itemID = 101, quest = true })
        mark("Item-Refund", 0, 2, "junk", { itemID = 102, refundable = true })
        mark("Item-Busy", 0, 3, "junk", { itemID = 103, busy = true })
        mark("Item-NoValue", 0, 4, "junk", { itemID = 104, noValue = true })
        mark("Item-Uncached", 0, 5, "junk", { itemID = 105, uncached = true })
        mark("Item-Review", 0, 6, "junk", { itemID = 106 }); A.char.review["Item-Review"] = true
        -- A stack locked throughout only delays the sale by the settle window.
        openMerchant(); M.tick(6); event("MERCHANT_UPDATE"); M.tick(1)
        -- Only the actionable hold-back is explained, once per visit.
        eq(#M.sold, 0); eq(#M.messages, 1)
        assert(M.messages[1]:find("1 Junk stack(s) changed", 1, true), M.messages[1])
        eq(A.Store:Get("Item-Review"), "junk"); eq(A.char.review["Item-Review"], true)
        closeMerchant(); openMerchant(); M.tick(6); eq(#M.messages, 2)
    end)

    test("closing and reopening invalidates the previous visit's delayed sale", function()
        enable(); twoItems(); openMerchant(); M.tick(.1); closeMerchant()
        openMerchant(); M.tick(.1); eq(#M.sold, 0)
        M.tick(1); eq(#M.sold, 2)
    end)

    for _, phase in ipairs({ "pending", "running" }) do
        for _, stop in ipairs({ "close", "combat", "disable", "option", "reset", "logout", "buyback", "cursor", "targeting" }) do
            test("automatic sale " .. phase .. " is cancelled by " .. stop, function()
                enable(); twoItems(); openMerchant()
                if phase == "running" then M.tick(.2); eq(#M.sold, 1) end
                local sold = #M.sold
                if stop == "close" then closeMerchant()
                elseif stop == "combat" then M.combat = true; event("PLAYER_REGEN_DISABLED")
                elseif stop == "disable" then A.SetOption("enabled", false)
                elseif stop == "option" then A.SetOption("autoSellJunk", false)
                elseif stop == "reset" then A.Store:ResetSettings()
                elseif stop == "buyback" then MerchantFrame.selectedTab = 2
                elseif stop == "cursor" then M.item("Item-Cursor", 0, 5); C_Container.PickupContainerItem(0, 5)
                elseif stop == "targeting" then M.targeting = true
                else event("PLAYER_LOGOUT") end
                M.tick(3); eq(#M.sold, sold); eq(A.Operations.job, nil)
                assert(M.bags[0][2]); eq(A.Store:Get("Item-J2"), "junk")
            end)
        end
    end

    test("automatic sale never starts with a nonempty cursor, Buyback tab or combat", function()
        enable(); mark("Item-J", 0, 1, "junk"); M.item("Item-Cursor", 0, 2)
        C_Container.PickupContainerItem(0, 2); openMerchant(); M.tick(1)
        eq(#M.sold, 0); eq(M.cursor.item.guid, "Item-Cursor")
        ClearCursor(); closeMerchant(); openMerchant(); MerchantFrame.selectedTab = 2; M.tick(1)
        eq(#M.sold, 0)
        closeMerchant(); M.combat = true; openMerchant(); M.tick(1); eq(#M.sold, 0)
        M.combat = false; event("PLAYER_REGEN_ENABLED"); M.tick(1); eq(#M.sold, 0)
    end)

    test("a refused automatic sale stops once and never restarts from updates", function()
        enable(); twoItems(); M.rejectSale = true; openMerchant(); M.tick(3)
        eq(#M.sold, 0); eq(M.saleAttempts, 1); eq(A.Operations.job, nil)
        M.rejectSale = false; event("MERCHANT_UPDATE"); event("BAG_UPDATE_DELAYED"); M.tick(3)
        eq(#M.sold, 0); eq(M.saleAttempts, 1); eq(A.Store:Get("Item-J1"), "junk")
    end)

    test("disabling auto-sale leaves an explicitly confirmed manual sale alone", function()
        enable(); twoItems(); openMerchant(); A.Operations:PreviewJunk()
        A.UI.confirm.accept:Fire("OnClick"); eq(#M.sold, 1)
        A.SetOption("autoSellJunk", false); M.tick(1); eq(#M.sold, 2)
    end)

    test("stop interrupts an automatic sale and sell previews the remaining stacks", function()
        enable(); twoItems(); openMerchant(); M.tick(.2); eq(#M.sold, 1)
        A.Slash("stop"); eq(A.Operations.job, nil)
        eq(A.Store:Get("Item-J1"), nil)
        eq(A.Operations.lastResult.completed, 1)
        eq(A.Store:Get("Item-J2"), "junk")
        event("MERCHANT_UPDATE"); M.tick(1); eq(#M.sold, 1)
        A.Slash("sell"); assert(A.UI.confirm:IsShown())
        A.UI.confirm.accept:Fire("OnClick"); M.tick(1); eq(#M.sold, 2)
    end)

    test("stop during the opening delay cancels only this merchant visit", function()
        enable(); twoItems(); openMerchant()
        A.Slash("stop"); M.tick(1)
        eq(M.saleAttempts, 0); eq(A.Store:Get("Item-J1"), "junk")
        closeMerchant(); openMerchant(); M.tick(1)
        eq(#M.sold, 2)
    end)

    test("stop confirms a delayed sale without starting another one", function()
        M.saleDelay = .5
        enable(); twoItems(); openMerchant(); M.tick(.25)
        A.Slash("stop")
        eq(A.Operations.job, nil); eq(A.Store:Get("Item-J1"), "junk")
        M.tick(2)
        eq(#M.sold, 1); eq(M.saleAttempts, 1); eq(A.Operations.lastResult.completed, 1)
        eq(A.Store:Get("Item-J1"), nil); eq(A.Store:Get("Item-J2"), "junk")
    end)

    test("stop keeps an unconfirmed sale marked even when the stack is unreadable", function()
        M.rejectSale = true
        enable(); twoItems(); openMerchant(); M.tick(.25)
        M.bags[0][1].secretID = M.secret
        A.Slash("stop"); M.tick(2)
        eq(M.saleAttempts, 1); eq(A.Operations.lastResult.completed, 0)
        eq(A.Store:Get("Item-J1"), "junk"); eq(A.Store:Get("Item-J2"), "junk")
    end)

    local function notices()
        local count = 0
        for _, message in ipairs(M.messages) do
            if message:find("hidden Blizzard's merchant window", 1, true) then count = count + 1 end
        end
        return count
    end

    test("a hidden merchant window explains once per session why Junk stays", function()
        enable(); mark("Item-J", 0, 1, "junk")
        MerchantFrame:Hide(); event("MERCHANT_SHOW"); M.tick(6)
        eq(#M.sold, 0); eq(notices(), 1)
        local report = A.Diagnostics:Report()
        assert(report:find("MerchantWindow: shown=false, tab=1, ready=false", 1, true), report)
        event("MERCHANT_CLOSED"); event("MERCHANT_SHOW"); M.tick(6)
        eq(#M.sold, 0); eq(notices(), 1)
    end)

    test("a merchant reparented into a hidden frame cannot sell Junk", function()
        enable(); twoItems()
        local parent = MerchantFrame:GetParent()
        local hidden = CreateFrame("Frame", nil, UIParent)
        hidden:Hide(); MerchantFrame:SetParent(hidden)
        openMerchant(); M.tick(1.1)
        eq(MerchantFrame:IsShown(), true); eq(M.saleAttempts, 0); eq(notices(), 1)
        eq(A.API:MerchantReady(), false)
        MerchantFrame:SetParent(parent)
        eq(A.API:MerchantReady(), true)
    end)

    test("the merchant stays quiet with Blizzard's window or nothing to sell", function()
        A.SetOption("autoSellJunk", false)
        mark("Item-J", 0, 1, "junk")
        openMerchant(); M.tick(2); eq(notices(), 0)
        local report = A.Diagnostics:Report()
        assert(report:find("MerchantWindow: shown=true, tab=1, ready=true", 1, true), report)
        closeMerchant(); A.Store:Set(A.API:Read(0, 1), nil)
        event("MERCHANT_SHOW"); M.tick(2); eq(notices(), 0)
    end)

    test("the report shows when the automatic merchant sale is pending", function()
        twoItems(); openMerchant()
        local report = A.Diagnostics:Report()
        assert(report:find("ready=true, pending=true", 1, true), report)
        M.tick(1)
        assert(A.Diagnostics:Report():find("ready=true, pending=false", 1, true))
    end)
end
