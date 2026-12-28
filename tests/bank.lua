-- The Bank mark moves stacks into the character bank, then clears itself so
-- the stack can be taken out again without being deposited or protected.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end
    local function openBank() BankFrame:Show(); event("BANKFRAME_OPENED") end
    local function closeBank() BankFrame:Hide(); event("BANKFRAME_CLOSED") end
    local function lastMessage() return M.messages[#M.messages] or "" end

    local function ellesmereBank()
        M.ellesmere()
        -- Ellesmere keeps Blizzard's bank shown under a hidden parent so
        -- the client interaction stays open while its own frame is in use.
        local hidden = CreateFrame("Frame", nil, UIParent)
        hidden:Hide()
        BankFrame:SetParent(hidden)
        local view = CreateFrame("Frame", "EUI_BankFrame", UIParent)
        view._scrollFrame = CreateFrame("ScrollFrame", nil, view)
        return view
    end

    test("opening Ellesmere's bank automatically deposits Bank stacks with Blizzard's window hidden", function()
        local view = ellesmereBank()
        local first = mark("Item-B1", 0, 1, "bank")
        local second = mark("Item-B2", 1, 2, "bank", { itemID = 101 })
        local keep = mark("Item-Keep", 0, 3, "locked")
        local mail = mark("Item-Mail", 0, 4, "mail")
        openBank()
        eq(BankFrame:IsShown(), true); eq(BankFrame:IsVisible(), false)
        M.tick(3)
        eq(#M.deposited, 2); eq(M.bags[6][1], first); eq(M.bags[6][2], second)
        eq(A.Store:Get(first.guid), nil); eq(A.Store:Get(second.guid), nil)
        eq(M.bags[0][3], keep); eq(M.bags[0][4], mail); eq(#M.used, 0)
        eq(A.API:BankWindow(), view)
        closeBank(); eq(A.API:BankReady(), false)
    end)

    test("Ellesmere waits for the live bank and character access, then deposits only once", function()
        local view = ellesmereBank()
        mark("Item-B1", 0, 1, "bank")
        view:SetAlpha(0)
        openBank(); M.tick(.4); eq(M.depositAttempts, 0)
        M.bankUsable = false
        view:SetAlpha(1); M.tick(.4); eq(M.depositAttempts, 0)
        assert(A.Diagnostics:Report():find("BankWindow: live=EllesmereUI, ready=false, pending=true", 1, true))
        M.bankUsable = true; M.tick(1)
        eq(M.depositAttempts, 1); eq(M.deposited[1], "Item-B1")
        assert(A.Diagnostics:Report():find("BankWindow: live=EllesmereUI, ready=true, pending=false", 1, true))
        event("BANKFRAME_OPENED"); bagsChanged(); M.tick(1)
        eq(M.depositAttempts, 1)
    end)

    test("Ellesmere's offline character overlay blocks new and in-progress deposits", function()
        local view = ellesmereBank()
        mark("Item-B1", 0, 1, "bank"); mark("Item-B2", 0, 2, "bank")
        -- The offline panel covers the live slots by setting their alpha to zero.
        view._scrollFrame:SetAlpha(0)
        openBank(); M.tick(3)
        assert(A.Diagnostics:Report():find("BankWindow: live=none, ready=false, pending=false", 1, true))
        A.Slash("deposit")
        eq(M.depositAttempts, 0); eq(A.API:BankReady(), false)
        closeBank(); view._scrollFrame:SetAlpha(1)
        openBank(); M.tick(.21); eq(M.depositAttempts, 1)
        view._scrollFrame:SetAlpha(0); M.tick(1)
        eq(M.depositAttempts, 1); eq(A.Store:Get("Item-B2"), "bank")
        view._scrollFrame:SetAlpha(1); view:Hide()
        eq(A.API:BankReady(), false); eq(#M.used, 0)
    end)

    local function baganatorBank()
        local api = M.baganator()
        local view = CreateFrame("Frame", nil, UIParent)
        view.Character = CreateFrame("Frame", nil, view)
        view.currentTab, view.liveBankActive, view.Character.isLive = view.Character, true, true
        local frames = { { regionType = "ButtonFrame", region = view, tags = { "bank" } } }
        api.Skins = { GetAllFrames = function() return frames end }
        BankFrame:Hide()
        view:Show()
        return view
    end

    test("the live Baganator bank automatically deposits without a BagMarks button", function()
        local view = baganatorBank()
        mark("Item-B1", 0, 1, "bank"); mark("Item-B2", 0, 2, "bank")
        event("BANKFRAME_OPENED"); M.tick(.21)
        eq(#M.deposited, 1)
        eq(A.Operations.bankButton, nil)
        A.Slash("stop"); M.tick(1)
        eq(#M.deposited, 1); eq(A.Store:Get("Item-B2"), "bank")
        view:Hide(); closeBank(); openBank(); M.tick(1)
        eq(#M.deposited, 2); eq(A.Operations.bankButton, nil)
    end)

    test("Baganator deposits require the live visible character tab and client bank access", function()
        local view = baganatorBank()
        mark("Item-B1", 0, 1, "bank")
        view.Character.isLive = false
        event("BANKFRAME_OPENED"); M.tick(1)
        eq(M.depositAttempts, 0); eq(A.API:BankReady(), false)
        view.Character.isLive = true
        view.currentTab = { isLive = true }; eq(A.API:BankReady(), false)
        view.currentTab, view.liveBankActive = view.Character, false
        eq(A.API:BankReady(), false)
        view.liveBankActive = true; view:Hide(); eq(A.API:BankReady(), false)
        view:Show(); M.bankUsable = false; eq(A.API:BankReady(), false)
        M.bankUsable = true; eq(A.API:BankReady(), true)
        closeBank(); eq(A.API:BankReady(), false)
        A.Operations:DepositBank(); eq(M.depositAttempts, 0)
    end)

    test("bank opening waits for Baganator's live view and client access", function()
        local view = baganatorBank()
        view:Hide(); M.bankUsable = false
        mark("Item-Bank", 0, 1, "bank"); mark("Item-Lock", 0, 2, "locked")
        event("BANKFRAME_OPENED"); M.tick(.35)
        view:Show(); M.tick(.35); eq(M.depositAttempts, 0)
        M.bankUsable = true; M.tick(1)
        eq(M.depositAttempts, 1); eq(M.deposited[1], "Item-Bank")
        eq(A.Store:Get("Item-Lock"), "locked")
    end)

    test("switching Baganator to a cached character stops the deposit queue", function()
        local view = baganatorBank()
        mark("Item-B1", 0, 1, "bank"); mark("Item-B2", 0, 2, "bank")
        event("BANKFRAME_OPENED"); M.tick(.21)
        eq(M.depositAttempts, 1)
        view.Character.isLive = false; M.tick(1)
        eq(M.depositAttempts, 1); eq(A.Store:Get("Item-B2"), "bank"); eq(A.Operations.job, nil)
        eq(A.API:BankReady(), false)
        view.Character.isLive = true; A.eventFrame:Fire("OnUpdate", .21); M.tick(1)
        eq(A.API:BankReady(), true)
        eq(M.depositAttempts, 1, "returning to the live tab must not restart a stopped batch")
        A.Slash("deposit"); M.tick(1)
        eq(#M.deposited, 2)
    end)

    test("a Bank mark shows its icon, tooltip and menu choice", function()
        mark("Item-Bank", 0, 1, "bank")
        local button = M.button(0, 1); A.Bags:Discover()
        local overlay = A.Bags.overlays[button]
        assert(overlay.icon.texture:find("\\Media\\Bank.tga", 1, true), overlay.icon.texture)
        eq(overlay.icon.color[2], A.Themes.Colorful.bank[2])
        GameTooltip:SetOwner(button); GameTooltip:SetBagItem(0, 1)
        eq(GameTooltip.lines[1], "BagMarks: Player Bank")
        A.SetOption("theme", "Letters")
        assert(overlay.icon.texture:find("LettersBank.tga", 1, true), overlay.icon.texture)
        A.UI:ItemMenu(button, A.API:Read(0, 1))
        eq(M.menu.choices[6].text, "Mark for Player Bank (deposit)"); eq(M.menu.choices[6].selected(), true)
        eq(M.menu.choices[8].text, "Clear Mark")
    end)

    test("opening the bank deposits only Bank stacks and clears their marks", function()
        local first = mark("Item-B1", 0, 1, "bank", { count = 5 })
        local second = mark("Item-B2", 1, 3, "bank", { itemID = 101 })
        local post = mark("Item-Mail", 0, 2, "mail")
        local keep = mark("Item-Lock", 0, 3, "locked")
        M.item("Item-Plain", 0, 4)
        openBank(); eq(M.depositAttempts, 0, "let the bank frame finish opening")
        M.tick(1)
        eq(#M.deposited, 2); eq(M.deposited[1], "Item-B1"); eq(M.deposited[2], "Item-B2")
        eq(M.bags[6][1], first); eq(M.bags[6][2], second)
        eq(A.Store:Get("Item-B1"), nil); eq(A.Store:Get("Item-B2"), nil)
        eq(A.char.marks["Item-B1"], nil)
        eq(A.Store:Get(post.guid), "mail"); eq(A.Store:Get(keep.guid), "locked")
        eq(M.bags[0][4].guid, "Item-Plain"); eq(A.Operations.job, nil)
        eq(lastMessage():find("2 stack(s) moved to this character's bank.", 1, true) ~= nil, true, lastMessage())
        -- The banked copies show no mark.
        local button = M.button(6, 1, true); A.Bags:Discover()
        eq(A.Bags.overlays[button].icon:IsShown(), false)
    end)

    test("a stack taken back out of the bank stays unmarked, even with a Bank rule", function()
        A.Store:SetTypeRule(100, "bank")
        local stack = mark("Item-B1", 0, 1, "bank")
        openBank(); M.tick(1); eq(M.bags[6][1], stack)
        -- Withdraw it, and another copy that was already in the bank.
        local other = M.item("Item-Stored", 6, 2)
        A.Store:RefreshInventory()
        M.bags[6][1], M.bags[6][2], M.bags[0][1], M.bags[0][2] = nil, nil, stack, other
        bagsChanged()
        eq(A.Store:Get(stack.guid), nil); eq(A.Store:Get(other.guid), nil)
        closeBank(); bagsChanged()
        eq(A.Store:Get(stack.guid), nil); eq(A.Store:Get(other.guid), nil)
        -- New loot away from the bank still follows the rule.
        M.item("Item-Loot", 0, 3); bagsChanged()
        eq(A.Store:Get("Item-Loot"), "bank")
    end)

    test("a Bank stack that joins a bank stack leaves it unchanged and unmarked", function()
        M.mergeDeposits = true
        local stored = M.item("Item-Stored", 6, 1, { itemID = 2447, count = 10 })
        local herbs = mark("Item-Herbs", 0, 1, "bank", { itemID = 2447, count = 5 })
        openBank(); M.tick(1)
        eq(stored.count, 15); eq(M.bags[0][1], nil); eq(#M.deposited, 1)
        eq(A.char.marks[herbs.guid], nil); eq(A.Store:Get(stored.guid), nil)
        eq(A.char.review[stored.guid], nil, "the bank stack needs no review")
        -- Taken back out, it is an ordinary unmarked stack.
        M.bags[6][1], M.bags[0][1] = nil, stored
        bagsChanged(); closeBank(); bagsChanged()
        eq(A.Store:Get(stored.guid), nil); eq(A.char.review[stored.guid], nil)
        -- Units from another kind of mark still need review.
        A.Store:Set(A.API:Read(0, 1), "mail")
        openBank(); M.tick(1)
        local fresh = M.item("Item-Fresh", 6, 2, { itemID = 2447, count = 3 }); bagsChanged()
        M.bags[0][1], fresh.count = nil, 18; bagsChanged()
        eq(A.char.review[fresh.guid], true)
    end)

    test("a Bank stack the player moves into the bank loses its mark", function()
        local stack = mark("Item-B1", 0, 1, "bank")
        A.SetOption("autoDepositBank", false)
        openBank(); M.tick(1); eq(M.depositAttempts, 0)
        M.bags[0][1], M.bags[6] = nil, { [4] = stack }
        bagsChanged()
        eq(A.Store:Get(stack.guid), nil); eq(A.char.marks[stack.guid], nil)
    end)

    test("the deposit command works with automatic deposits off and requires a live bank", function()
        A.SetOption("autoDepositBank", false)
        mark("Item-B1", 0, 1, "bank")
        openBank(); M.tick(1); eq(#M.deposited, 0)
        eq(A.Operations.bankButton, nil)
        A.Slash("deposit"); M.tick(1)
        eq(#M.deposited, 1); eq(A.Store:Get("Item-B1"), nil)
        closeBank(); mark("Item-B2", 0, 2, "bank")
        A.Slash("deposit"); M.tick(1)
        eq(M.depositAttempts, 1); eq(A.Store:Get("Item-B2"), "bank")
    end)

    test("/bm stop ends an automatic deposit and keeps the remaining marks", function()
        M.depositDelay = .5
        mark("Item-B1", 0, 1, "bank"); mark("Item-B2", 0, 2, "bank", { itemID = 101 })
        openBank(); M.tick(.3)
        eq(A.Operations.job.kind, "bank")
        A.Slash("stop"); M.tick(2)
        eq(A.Operations.job, nil); eq(#M.deposited, 1)
        eq(A.Store:Get("Item-B1"), nil)
        eq(A.Store:Get("Item-B2"), "bank")
    end)

    test("stop cancels an automatic deposit before the bank finishes opening", function()
        mark("Item-B1", 0, 1, "bank")
        openBank(); A.Slash("stop"); M.tick(1)
        eq(M.depositAttempts, 0); eq(A.Store:Get("Item-B1"), "bank")
        A.Slash("deposit"); M.tick(1)
        eq(#M.deposited, 1)
    end)

    test("closing the bank mid-deposit stops the queue and never uses an item", function()
        M.depositDelay = .5
        mark("Item-B1", 0, 1, "bank"); mark("Item-B2", 0, 2, "bank", { itemID = 101 })
        openBank(); M.tick(.3); closeBank(); M.tick(2)
        eq(A.Operations.job, nil); eq(#M.used, 0); eq(M.depositAttempts, 1)
        eq(A.Store:Get("Item-B2"), "bank")
    end)

    test("a full bank stops the deposit and keeps the marks", function()
        M.bankFull = true
        mark("Item-B1", 0, 1, "bank"); mark("Item-B2", 0, 2, "bank", { itemID = 101 })
        openBank(); M.tick(3)
        eq(A.Operations.job, nil); eq(M.depositAttempts, 1)
        assert(lastMessage():find("refused the deposit", 1, true), lastMessage())
        eq(A.Store:Get("Item-B1"), "bank"); eq(A.Store:Get("Item-B2"), "bank")
    end)

    test("stacks the bank refuses or that changed stay in the bags with a reason", function()
        mark("Item-No", 0, 1, "bank", { unbankable = true })
        mark("Item-Changed", 0, 2, "bank", { itemID = 102 }); A.char.review["Item-Changed"] = true
        mark("Item-Ok", 0, 3, "bank", { itemID = 103 })
        openBank(); M.tick(1)
        eq(#M.deposited, 1); eq(M.deposited[1], "Item-Ok")
        local notice = false
        for _, message in ipairs(M.messages) do
            if message:find("1 Player Bank stack(s) changed", 1, true) then notice = true end
        end
        eq(notice, true)
        A.Operations:DepositBank()
        assert(lastMessage():find("not allowed in this character's bank", 1, true), lastMessage())
        eq(A.Store:Get("Item-No"), "bank")
    end)

    test("a stack in the bank cannot be marked Bank", function()
        local stored = M.item("Item-Stored", 6, 1)
        openBank(); M.tick(1)
        local button = M.button(6, 1, true)
        A.UI:ItemMenu(button, A.API:Read(6, 1))
        for _, choice in ipairs(M.menu.choices) do assert(choice.text ~= "Mark for Player Bank (deposit)") end
        eq(A.Store:Set(A.API:Read(6, 1), "bank"), false)
        A.Interaction:Cycle(nil, A.API:Read(6, 1)); A.Interaction:Cycle(nil, A.API:Read(6, 1))
        A.Interaction:Cycle(nil, A.API:Read(6, 1)); A.Interaction:Cycle(nil, A.API:Read(6, 1))
        A.Interaction:Cycle(nil, A.API:Read(6, 1))
        eq(A.Store:Get(stored.guid), "auction")
        A.Interaction:Cycle(nil, A.API:Read(6, 1)); eq(A.Store:Get(stored.guid), "bankAlt")
        A.Interaction:Cycle(nil, A.API:Read(6, 1)); eq(A.Store:Get(stored.guid), nil)
    end)

    test("Bank stacks are reserved at a merchant and never sold as junk", function()
        local stack = mark("Item-B1", 0, 1, "bank", { quality = 0 })
        A.SetOption("autoSellJunk", true)
        MerchantFrame:Show(); MerchantFrame.selectedTab = 1; event("MERCHANT_SHOW"); M.tick(1)
        eq(stack.held, true); eq(#M.sold, 0)
        A.Operations:RefreshButtons(); eq(A.Operations.nativeJunkGuard:IsShown(), true)
    end)

    test("turning off the Bank mark pauses deposits and keeps saved marks", function()
        mark("Item-B1", 0, 1, "bank")
        A.SetFeatureEnabled("bank", false)
        openBank(); M.tick(1)
        eq(#M.deposited, 0); eq(A.char.marks["Item-B1"].state, "bank")
        eq(A.Operations.bankButton, nil)
        A.SetFeatureEnabled("bank", true); A.Operations:DepositBank(); M.tick(1)
        eq(#M.deposited, 1); eq(A.char.marks["Item-B1"], nil)
    end)
end
