-- Vendor and bank windows that replace Blizzard's, BetterBags item buttons,
-- DaylightUI's bags, and the Sell All Junk guard.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function modifiers(on)
        M.shift = on
        event("MODIFIER_STATE_CHANGED")
    end
    local function report(text)
        local full = A.Diagnostics:Report()
        assert(full:find(text, 1, true), text .. "\n" .. full)
    end
    local function notices()
        local count = 0
        for _, message in ipairs(M.messages) do
            if message:find("hidden Blizzard's merchant window", 1, true) then count = count + 1 end
        end
        return count
    end
    -- The addon keeps Blizzard's merchant window shown but out of sight:
    -- at alpha zero (DaylightUI) or under a hidden frame (BetterBags).
    local function parkMerchant(faded)
        local holder = CreateFrame("Frame", nil, UIParent)
        if faded then holder:SetAlpha(0) else holder:Hide() end
        MerchantFrame:SetParent(holder)
        MerchantFrame:Show(); MerchantFrame.selectedTab = 1
        return holder
    end
    local function openBank()
        local hidden = CreateFrame("Frame", nil, UIParent)
        hidden:Hide(); BankFrame:SetParent(hidden)
        BankFrame:Show(); event("BANKFRAME_OPENED")
    end

    test("the Sell All Junk guard stays over Blizzard's button when the merchant window rises", function()
        mark("Item-GrayMail", 0, 1, "mail", { quality = 0 })
        MerchantFrame:Show(); MerchantFrame.selectedTab = 1; event("MERCHANT_SHOW"); M.tick(0)
        local guard, button = A.Operations.nativeJunkGuard, MerchantSellAllJunkButton
        eq(guard:IsVisible(), true)
        -- The merchant window is toplevel: the client raises it when clicked.
        MerchantFrame:SetFrameLevel(MerchantFrame:GetFrameLevel() + 50)
        assert(guard:GetFrameLevel() > button:GetFrameLevel(), "Blizzard's button rose above the guard")
        eq(guard:GetFrameStrata(), button:GetFrameStrata())
    end)

    test("DaylightUI's vendor window sells Junk while Blizzard's waits out of sight", function()
        A.SetOption("autoSellJunk", true)
        mark("Item-J1", 0, 1, "junk"); mark("Item-J2", 0, 2, "junk")
        parkMerchant(true)
        local vendor = CreateFrame("Frame", "DaylightUINpc", UIParent)
        eq(MerchantFrame:IsVisible(), true); eq(A.API:WindowVisible(MerchantFrame), false)
        event("MERCHANT_SHOW"); M.tick(2)
        eq(#M.sold, 2); eq(notices(), 0)
        report("MerchantWindow: shown=false, tab=1, ready=true, pending=false, vendor=DaylightUI")
        -- Without a vendor window in view, nothing sells and chat explains once.
        event("MERCHANT_CLOSED"); MerchantFrame:Hide(); vendor:Hide()
        mark("Item-J3", 0, 3, "junk")
        MerchantFrame:Show(); event("MERCHANT_SHOW"); M.tick(6)
        eq(#M.sold, 2); eq(notices(), 1)
        report("ready=false, pending=false, vendor=none")
    end)

    test("BetterBags' vendor window sells Junk only on its Buy tab", function()
        A.SetOption("autoSellJunk", true)
        local bags = M.betterBags()
        mark("Item-J1", 0, 1, "junk")
        parkMerchant()
        local vendor = { frame = CreateFrame("Frame", "BetterBagsNextVendor", UIParent), atMerchant = true, tab = 1 }
        bags.Vendor = vendor
        event("MERCHANT_SHOW"); M.tick(2)
        eq(#M.sold, 1); eq(notices(), 0)
        report("vendor=BetterBags")
        vendor.tab = 2; eq(A.API:MerchantReady(), false)
        -- TradeSkillMaster's vendor window stands in for it.
        vendor.tab, vendor.aside = 1, true; eq(A.API:MerchantReady(), false)
        vendor.aside = nil; vendor.frame:Hide(); eq(A.API:MerchantReady(), false)
        vendor.frame:Show(); eq(A.API:MerchantReady(), true)
        -- The visit ends when Blizzard's window closes, whatever BetterBags shows.
        MerchantFrame:Hide(); eq(A.API:MerchantReady(), false)
    end)

    test("Bagnon's live bank deposits Bank stacks, and another character's saved bank does not", function()
        M.bagnon()
        local view, owner = CreateFrame("Frame", nil, UIParent), { offline = true }
        -- Bagnon's bank answers IsCached with nil at the bank when given no bag.
        function view:IsCached() return nil end
        function view:GetOwner() return owner end
        Bagnon.Frames = { Get = function(_, id) if id == "bank" then return view end end }
        mark("Item-B1", 0, 1, "bank"); mark("Item-B2", 0, 2, "bank")
        openBank(); M.tick(.4)
        eq(M.depositAttempts, 0); report("BankWindow: live=none")
        owner.offline = false; M.tick(3)
        eq(#M.deposited, 2); report("BankWindow: live=Bagnon")
    end)

    test("BetterBags' bank deposits only while its character bank is in view", function()
        local bags = M.betterBags()
        local bank = { frame = CreateFrame("Frame", "BetterBagsNextBank", UIParent), bankTab = Enum.BagIndex.AccountBankTab_1 }
        bags.Bags.Bank, bags.atBank = bank, true
        mark("Item-B1", 0, 1, "bank")
        openBank(); M.tick(.4)
        eq(M.depositAttempts, 0)
        bank.bankTab = Enum.BagIndex.CharacterBankTab_1; M.tick(2)
        eq(#M.deposited, 1); report("BankWindow: live=BetterBags")
        bags.atBank = false; eq(A.API:BankReady(), false)
    end)

    test("DaylightUI's bank deposits Bank stacks with Blizzard's bank hidden", function()
        local view = CreateFrame("Frame", "DaylightUIBank", UIParent)
        mark("Item-B1", 0, 1, "bank")
        openBank(); M.tick(2)
        eq(#M.deposited, 1); report("BankWindow: live=DaylightUI")
        view:Hide(); eq(A.API:BankReady(), false)
    end)

    test("BetterBags slots show marks and take marking clicks", function()
        local _, events = M.betterBags()
        A.Bags:InstallHooks(); A.Bags:InstallHooks(); M.tick(0)
        eq(A.BetterBags.registered, true); eq(#events.handlers["item/Updated"], 1)
        -- Slots drawn before BagMarks listened are drawn again in full.
        eq(events.sent[1].name, "bags/Redraw"); eq(events.sent[1].args[1].buttons, true)
        report("BetterBags: hooked=true")
        mark("Item-A", 0, 1, "locked"); M.item("Item-B", 0, 2)
        local marked, plain = M.betterBagsItem(0, 1), M.betterBagsItem(0, 2)
        M.betterBagsDraw(marked); M.betterBagsDraw(plain)
        local overlay = A.Bags.overlays[marked.button]
        eq(overlay.icon:IsShown(), true); eq(A.Bags.overlays[plain.button].icon:IsShown(), false)
        eq(overlay:GetParent(), marked.button)
        modifiers(true)
        A.Bags.overlays[plain.button]:Fire("OnClick", "RightButton")
        eq(M.menu.owner, plain.button); eq(M.menu.choices[2].text, "Mark as Junk"); M.menu.choices[2].callback()
        eq(A.Store:Get("Item-B"), "junk"); eq(A.Bags.overlays[plain.button].icon:IsShown(), true)
        -- BetterBags releases a button, then reuses it for another slot.
        events:SendMessage({ context = "clear" }, "item/Clearing", marked, {})
        eq(overlay.icon:IsShown(), false)
        M.item("Item-C", 1, 3, { itemID = 300 })
        marked.button.bagID = 1; marked.button:SetID(3); M.betterBagsDraw(marked)
        eq(overlay.icon:IsShown(), false)
        A.Store:Set(A.API:Read(1, 3), "mail"); eq(overlay.icon:IsShown(), true)
        eq(A.Store:Get("Item-A"), "locked")
    end)

    test("a BetterBags button that merges identical stacks acts on the stacks it shows", function()
        M.betterBags(); A.Bags:InstallHooks(); M.tick(0)
        M.item("Item-A", 0, 1, { count = 5 }); M.item("Item-B", 0, 2, { count = 7 })
        A.Store:RefreshInventory()
        local group = M.betterBagsItem(0, 1); M.betterBagsDraw(group, 12)
        eq(A.Bags.views[group.button].total, 12)
        modifiers(true)
        A.Bags.overlays[group.button]:Fire("OnClick", "RightButton")
        assert(M.menu and M.menu.checks and #M.menu.checks > 0, "a merged button picks its stacks")
        eq(next(A.char.marks), nil)
        -- Drawn alone again, it is one stack.
        M.betterBagsDraw(group); eq(A.Bags.views[group.button].total, nil)
    end)

    test("DaylightUI's bags show marks above their slot art through Baganator's widget calls", function()
        M.daylight(); A.Bags:InstallHooks()
        mark("Item-A", 0, 1, "locked")
        local button = M.baganatorButton(0, 1)
        M.daylightPaint(button)
        local widget = button.cornerPlugins.bagmarks
        eq(widget:IsShown(), true); eq(widget.mark:GetParent(), widget)
        assert(widget:GetParent():GetFrameLevel() > button:GetFrameLevel())
        report("Baganator: loaded=false, registered=true")
        report("DaylightUI: bags=true")
        modifiers(true); A.Bags.overlays[button]:Fire("OnClick", "RightButton")
        eq(M.menu.owner, button)
    end)
end
