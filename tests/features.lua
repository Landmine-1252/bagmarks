return function(M, A, test, eq, mark)
    local function merchant()
        MerchantFrame:Show()
        A.eventFrame:Fire("OnEvent", "MERCHANT_SHOW")
    end

    test("native feature switches update an open rule editor without losing its other edits", function()
        local s = A.Settings
        s.nativePanel:Show()
        local function toggle(key, enabled)
            s.nativeChecks[key]:SetChecked(enabled)
            s.nativeChecks[key]:Fire("OnClick")
        end
        s:OpenItemRoutes(2589)
        s.ruleRecipient:SetText("Tailor")
        toggle("mail", false)
        eq(s.ruleRecipient:IsVisible(), false); eq(s.ruleRecipient:HasFocus(), false)
        s.ruleSave:Fire("OnClick")
        eq(s.ruleFrame:IsVisible(), true)
        eq(s.ruleStatus:GetText(), "Choose a mark for future copies.")
        eq(A.Rules:IDRecipient(2589), nil)
        toggle("mail", true)
        eq(s.ruleRecipient:GetText(), "Tailor"); eq(s.ruleRecipient:IsVisible(), true)
        s.ruleMark:Fire("OnClick")
        for _, choice in ipairs(M.menu.choices) do if choice.text == "Junk" then choice.callback() end end
        toggle("junk", false)
        eq(s.ruleMark:GetText(), "Junk (off)")
        s.ruleSave:Fire("OnClick"); eq(s.ruleFrame:IsVisible(), true)
        eq(s.ruleStatus:GetText(), "Choose an enabled mark for future copies.")
        toggle("junk", true)
        eq(s.ruleMark:GetText(), "Junk"); eq(s.ruleStatus:GetText(), nil)
        s.ruleSave:Fire("OnClick")
        eq(A.Rules:IDMark(2589), "junk"); eq(A.Rules:IDRecipient(2589), "Tailor-Realm")
        s.nativePanel:Hide()
    end)

    test("the bag's future-copy action suggests the current mark and writes only on Save", function()
        local id = 17056
        local feather = mark("Item-Feather", 0, 1, "mail", { itemID = id })
        local existing = M.item("Item-ExistingFeather", 0, 2, { itemID = id })
        local function openRule()
            A.UI:ItemMenu(M.button(0, 1), A.API:Read(0, 1))
            for _, entry in ipairs(M.menu.children) do
                if entry.text == "Item rule..." then entry.callback(); return end
            end
            error("Missing menu action for future copies")
        end
        local s = A.Settings
        openRule()
        -- A Mail rule starts in the recipient field.
        eq(s.editMark, "mail"); eq(s.ruleRecipient:HasFocus(), true)
        s.ruleRecipient:SetText("Cancelled"); s.ruleFrame:Hide()
        eq(A.Rules:IDMark(id), nil); eq(A.Rules:IDRecipient(id), nil)
        openRule(); eq(s.ruleRecipient:GetText(), "")
        s.ruleSave:Fire("OnClick")
        eq(A.Rules:IDMark(id), "mail"); eq(A.Store:Get(existing.guid), nil)
        A.Store:Set(A.API:Read(0, 1), "junk")
        openRule(); eq(s.editMark, "mail")
        s.ruleFrame:Hide()
        local newCopy = M.item("Item-FutureFeather", 0, 3, { itemID = id })
        A.Store:RefreshInventory()
        eq(A.Store:Get(feather.guid), "junk"); eq(A.Store:Get(newCopy.guid), "mail")
        -- Other marks have no recipient to enter.
        local hearth = mark("Item-Hearth", 0, 4, "locked", { itemID = 6948 })
        A.UI:ItemMenu(M.button(0, 4), A.API:Read(0, 4)); M.menuButton(M.menu, "Item rule...").callback()
        eq(s.editMark, "locked"); eq(s.ruleItem:GetText(), tostring(hearth.itemID)); eq(s.ruleRecipient:HasFocus(), false)
    end)

    test("saves without feature switches enable all features and switches survive a reload", function()
        BagMarksDB = { schema = A.schema, enabled = true, autoSellJunk = true, rules = { ids = { [123] = { mark = "junk" } } } }
        BagMarksCharDB = { schema = A.schema, marks = { ["Item-Saved"] = { state = "junk" } } }
        A.Store:Initialize()
        for _, state in ipairs(A.markOrder) do eq(A.IsFeatureEnabled(state), true) end
        A.SetFeatureEnabled("junk", false)
        A.Store:Initialize()
        eq(A.Store:Get("Item-Saved"), nil)
        eq(A.char.marks["Item-Saved"].state, "junk")
        eq(A.Rules:IDMark(123), "junk")
        eq(A.db.autoSellJunk, true)
        A.SetFeatureEnabled("junk", true)
        eq(A.Store:Get("Item-Saved"), "junk")
    end)

    test("disabled features release only their own holds and skip cycle positions", function()
        local keep = mark("Item-Keep", 0, 1, "locked")
        local post = mark("Item-Post", 0, 2, "mail")
        local dust = mark("Item-Dust", 0, 3, "disenchant")
        merchant()
        A.SetFeatureEnabled("locked", false)
        A.SetFeatureEnabled("mail", false)
        eq(keep.held, nil); eq(post.held, nil); eq(dust.held, true)
        eq(A.Store:Set(A.API:Read(0, 1), "locked"), false)
        A.SetFeatureEnabled("locked", true)
        eq(keep.held, true); eq(post.held, nil)
        local item = M.item("Item-Cycle", 0, 4)
        for _, state in ipairs({ "locked", "junk", "disenchant", "auction", "bank", "bankAlt", false }) do
            A.Interaction:Cycle(nil, A.API:Read(0, 4))
            eq(A.Store:Get(item.guid), state or nil)
        end
    end)

    test("disabling Junk dismisses an open preview and invalidates the captured sale", function()
        mark("Item-Junk", 0, 1, "junk")
        merchant()
        A.Operations:PreviewJunk()
        local confirm = A.UI.confirm.callback
        assert(confirm)
        A.SetFeatureEnabled("junk", false)
        eq(A.UI.confirm:IsShown(), false); eq(A.Operations.sellButton, nil)
        A.SetFeatureEnabled("junk", true)
        confirm(); M.tick(1); eq(#M.sold, 0)
    end)

    test("disabling Junk stops an in-flight queue and preserves auto-sale for future visits", function()
        for i = 1, 3 do mark("Item-Junk" .. i, 0, i, "junk") end
        A.SetOption("autoSellJunk", true)
        merchant(); M.tick(.2); eq(#M.sold, 1)
        A.SetFeatureEnabled("junk", false)
        M.tick(1); eq(#M.sold, 1); eq(A.Operations.job, nil)
        A.SetFeatureEnabled("junk", true)
        M.tick(1); eq(#M.sold, 1)
        A.eventFrame:Fire("OnEvent", "MERCHANT_CLOSED")
        merchant(); M.tick(1); eq(#M.sold, 3)
    end)

    test("resumed marks do not buy back items sold while their feature was off", function()
        local outgoing = mark("Item-OldSale", 0, 1, "mail")
        merchant()
        A.SetFeatureEnabled("mail", false)
        M.bags[0][1] = nil
        M.buyback[1] = outgoing
        A.SetFeatureEnabled("mail", true)
        A.eventFrame:Fire("OnEvent", "MERCHANT_UPDATE")
        M.tick(1); eq(#M.buybacks, 0); eq(M.buyback[1], outgoing)
    end)

    test("resuming a saved feature while merchant is open protects live marks immediately", function()
        local post = mark("Item-StoredPost", 0, 1, "mail", { quality = 0 })
        for _, state in ipairs(A.markOrder) do A.SetFeatureEnabled(state, false) end
        A.Store:Initialize()
        A.inventory = nil
        merchant(); M.tick(0)
        eq(A.IsEnabled(), false); eq(post.held, nil)
        local reads = M.reads
        A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED")
        M.tick(0); eq(M.reads, reads)
        A.SetFeatureEnabled("mail", true)
        eq(post.held, true); eq(A.Operations.nativeJunkGuard:IsShown(), true)
        eq(A.Operations.sellButton, nil)
    end)

    test("a paused learned rule neither marks new copies nor erases older saved marks", function()
        A.SetOption("rememberItemTypes", true)
        mark("Item-Recipe", 0, 1, "junk", { itemID = 123 })
        A.Store:SetTypeRule(123, "junk")
        A.SetFeatureEnabled("junk", false)
        M.item("Item-Paused", 0, 2, { itemID = 123 })
        A.Store:Set(A.API:Read(0, 1), nil)
        eq(A.char.marks["Item-Recipe"].state, "junk"); eq(A.Rules:IDMark(123), "junk")
        A.SetFeatureEnabled("junk", true)
        eq(A.Store:Get("Item-Paused"), nil); eq(A.Store:Get("Item-Recipe"), "junk")
        M.item("Item-New", 0, 3, { itemID = 123 })
        A.Store:RefreshInventory()
        eq(A.Store:Get("Item-New"), "junk")
    end)

    test("an unreadable baseline survives reload until that bag is readable", function()
        A.SetOption("rememberItemTypes", true)
        mark("Item-Teacher", 0, 1, "junk", { itemID = 125 })
        A.Store:SetTypeRule(125, "junk")
        A.SetFeatureEnabled("junk", false)
        local paused = M.item("Item-Paused", 1, 1, { itemID = 125, secretID = M.secret })
        A.SetFeatureEnabled("junk", true)
        A.Store:Initialize()
        paused.secretID = nil
        A.Store:RefreshInventory()
        eq(A.Store:Get(paused.guid), nil)
        M.item("Item-New", 1, 2, { itemID = 125 }); A.Store:RefreshInventory()
        eq(A.Store:Get("Item-New"), "junk")
    end)

    for _, otherBagReadable in ipairs({ true, false }) do
        test("material opt-in waits for equipped bags reporting zero slots, other bag readable " .. tostring(otherBagReadable), function()
            local function cloth(guid, bag, slot)
                return M.item(guid, bag, slot, { itemID = 2589, class = 7, subclass = 5 })
            end
            local backpack = cloth("Item-AlreadyInBackpack", 0, 1)
            local pouch = cloth("Item-AlreadyInPouch", 1, 1)
            A.char.observed["Item-OldBagContents"] = { bag = 3, count = 1, itemID = 999 }
            M.loadingBags[0], M.loadingBags[1] = true, true
            if otherBagReadable then M.bags[2] = {} end
            A.Store:SetMailRoute("cloth", "Tailor")
            A.Store:SetAutoMarkMaterials(true)
            eq(A.char.observed[backpack.guid], nil); eq(A.char.observed[pouch.guid], nil)
            local newBag = cloth("Item-AcquiredInNewBag", 3, 1)
            A.Store:RefreshInventory()
            eq(A.Store:Get(newBag.guid), "mail")
            M.loadingBags = {}
            A.Store:RefreshInventory()
            eq(A.Store:Get(backpack.guid), nil); eq(A.Store:Get(pouch.guid), nil)
            local fresh = cloth("Item-AcquiredInPouch", 1, 2)
            A.Store:RefreshInventory()
            eq(A.Store:Get(fresh.guid), "mail")
        end)
    end

    test("resuming Junk preserves pending material decisions and unscanned Mail acquisitions", function()
        M.bags[0] = {}
        A.Store:SetMailRoute("cloth", "Tailor")
        A.Store:SetAutoMarkMaterials(true)
        A.SetOption("rememberItemTypes", true)
        A.Store:SetTypeRule(111, "junk")
        A.SetFeatureEnabled("junk", false)
        local waiting = M.item("Item-Waiting", 0, 1, { itemID = 2589, class = 7, subclass = 5, missingClass = true })
        A.Store:RefreshInventory()
        eq(A.Store:NeedsItemData(2589), true)
        local fresh = M.item("Item-FreshCloth", 0, 2, { itemID = 2592, class = 7, subclass = 5 })
        local paused = M.item("Item-PausedJunk", 0, 3, { itemID = 111 })
        A.SetFeatureEnabled("junk", true)
        eq(A.Store:Get(fresh.guid), "mail"); eq(A.Store:Get(paused.guid), nil)
        eq(A.Store:NeedsItemData(2589), true)
        waiting.missingClass = nil
        A.eventFrame:Fire("OnEvent", "ITEM_DATA_LOAD_RESULT", 2589, true)
        M.tick(0); eq(A.Store:Get(waiting.guid), "mail")
    end)

    test("material opt-in during combat distinguishes existing, growing and new stacks", function()
        local function cloth(guid, bag, slot)
            return M.item(guid, bag, slot, { itemID = 2589, class = 7, subclass = 5 })
        end
        A.Store:SetMailRoute("cloth", "Tailor")
        local old, growing = cloth("Item-Old", 0, 1), cloth("Item-Growing", 0, 2)
        local loading = cloth("Item-Loading", 1, 1)
        M.loadingBags[1] = true
        M.combat = true; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
        A.Store:SetAutoMarkMaterials(true)
        local fresh = cloth("Item-Fresh", 0, 3)
        growing.count = growing.count + 1
        A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
        eq(A.Store:Get(fresh.guid), nil)
        M.loadingBags[1], M.combat = nil, false
        A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_ENABLED"); M.tick(0)
        eq(A.Store:Get(old.guid), nil); eq(A.Store:Get(loading.guid), nil)
        eq(A.Store:Get(growing.guid), "mail"); eq(A.Store:Get(fresh.guid), "mail")
    end)

    test("marking a stack scans once and preserves its existing rule", function()
        local item = M.item("Item-First", 0, 1, { itemID = 123 })
        A.SetOption("rememberItemTypes", true)
        A.Store:SetTypeRule(item.itemID, "mail")
        local live = A.API:Read(0, 1)
        local reads = M.reads
        A.Store:Set(live, "junk")
        eq(M.reads - reads, 32)
        eq(A.Rules:IDMark(item.itemID), "mail")
    end)

    test("junk-only rules hide recipients and preserve paused Mail settings on removal", function()
        A.Store:SetMailRoute(100, "Bank")
        A.Store:SetTypeRule(100, "junk")
        A.SetFeatureEnabled("mail", false)
        A.SetFeatureEnabled("disenchant", false)
        A.SetFeatureEnabled("auction", false)
        A.SetFeatureEnabled("bankAlt", false)
        A.Settings:OpenItemRoutes(100)
        eq(A.Settings.ruleRecipient:IsVisible(), false)
        eq(A.Settings.ruleAddressHeading:IsVisible(), false)
        A.Settings.ruleRemove:Fire("OnClick")
        eq(A.Rules:IDMark(100), nil); eq(A.Rules:IDRecipient(100), "Bank-Realm")
    end)
end
