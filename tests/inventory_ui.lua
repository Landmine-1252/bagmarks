return function(M, A, test, eq, mark)
    local S, main, alt = A.Settings, "Player-1-Mira", "Player-1-Nera"
    local function click(widget)
        assert(widget:IsVisible() and widget:IsEnabled(), "control must be usable")
        widget:Fire("OnClick", "LeftButton")
    end
    local function toggle(key, on)
        S.checks[key]:SetChecked(on)
        click(S.checks[key])
    end
    local function login()
        M.playerGUID, M.playerName, M.bags[0] = main, "Mira Vale", {}
        A.eventFrame:Fire("OnEvent", "PLAYER_LOGIN")
        M.tick(0)
        A.db.roster[alt] = { address = "Nera Vale-Realm", counts = {}, incoming = {},
            crafts = { [197] = true }, seen = GetServerTime() }
        if S.bagSearch then S.bagAll:Fire("OnClick") end
        if S.stockSearch then S.stock.guid = nil; S.stockSearch:SetText("") end
    end

    test("first open leads to Overview and its first action starts marking", function()
        login()
        S.selectedTab = nil
        A.Slash("")
        eq(S.selectedTab, "Overview")
        eq(S.bagAction:GetText(), "Start marking")
        click(S.bagAction); eq(A.mode, true)
        eq(S.bagAction:GetText(), "Stop marking")
        mark("Item-First", 0, 1, "locked")
        A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
        eq(S.overview.total, 1)
        eq(S.bagAction:GetText(), "Stop marking")
        click(S.bagAction); eq(A.mode, false)
        eq(S.bagAction:GetText(), "Manage stock")
        eq(#M.sold, 0); eq(#M.attachments, 0)
    end)

    test("navigation and actions fit the window at desktop and small UI scales", function()
        login()
        A.Slash("overview")
        for _, size in ipairs({ { 640, 480 }, { 1024, 600 }, { 1280, 720 } }) do
            UIParent:SetSize(unpack(size))
            S.frame:Fire("OnEvent", "DISPLAY_SIZE_CHANGED")
            local scale = S.frame:GetEffectiveScale()
            assert(S.frame:GetWidth() * scale <= size[1] - 11)
            assert(S.frame:GetHeight() * scale <= size[2] - 11)
        end
        local bottom = 0
        for _, name in ipairs({ "Overview", "Review", "Stock", "Item rules", "Mail", "Professions", "Safeguards",
            "General", "Marking", "Appearance", "Backup" }) do
            local tab = S.tabs[name]
            local _, x, y = tab:GetPoint()
            assert(-y >= bottom and x + tab:GetWidth() <= S.rail:GetWidth())
            bottom = -y + tab:GetHeight()
            click(tab)
            eq(S.pageTitle:GetText(), name)
            for key, panel in pairs(S.panels) do eq(panel:IsVisible(), key == name) end
            assert(tab.selection:IsVisible() and tab.indicator:IsVisible())
        end
        assert(bottom < 535)
        eq(A.Operations.job, nil); eq(#M.sold, 0); eq(#M.attachments, 0); eq(#M.deposited, 0)
    end)

    test("overview totals, destination search, holds, paging, and a stale stack click", function()
        login()
        A.Store:SetMailRoute("cloth", "Nera Vale")
        mark("Item-A", 0, 1, "mail", { itemID = 2589, name = "Linen Cloth", class = 7, subclass = 5 })
        mark("Item-B", 0, 2, "locked", { itemID = 202 })
        mark("Item-C", 0, 3, "bank", { itemID = 203 })
        for i = 4, 10 do mark("Item-J"..i, 0, i, "junk", { itemID = 200+i, price = 120, count = 3 }) end
        A.Slash("overview")
        local list, tiles = S.overview, S.summary
        eq(tiles.junk.total:GetText(), "7 stacks")
        eq(tiles.junk.detail:GetText(), "2520 copper")
        eq(tiles.mail.detail:GetText(), "1 recipient")
        eq(tiles.bank.total:GetText(), "1 stack")
        eq(tiles.held.total:GetText(), "1 stack")
        list.rows[2]:Fire("OnEnter"); eq(GameTooltip:GetText(), list.rows[2].title:GetText())
        local tip = GameTooltip.lines[#GameTooltip.lines]
        list.rows[2]:Fire("OnMouseWheel", -1); eq(list.page, 2)
        eq(GameTooltip:GetText(), list.rows[2].title:GetText())
        assert(GameTooltip.lines[#GameTooltip.lines] ~= tip)
        click(tiles.held.button); eq(list.page, 1); eq(list.rows[1].data.guid, "Item-B")
        eq(GameTooltip:IsShown(), false)
        click(tiles.held.button); eq(list.filter, nil)
        S.bagSearch:SetFocus(); S.bagSearch:SetText("nerA")
        eq(list.rows[1].data.guid, "Item-A"); eq(list.rows[2].data, nil)
        S.bagSearch:Fire("OnEscapePressed"); eq(M.keyboardFocus, nil)
        click(tiles.junk.button)
        eq(list.count:GetText(), "1 to 6 of 7")
        M.item("Item-Replacement", 0, 4, { itemID = 204 })
        M.menu = nil; click(list.rows[1]); eq(M.menu, nil)
        M.tick(0); eq(A.Store:Get("Item-Replacement"), nil); eq(#M.sold, 0)
    end)

    test("Overview updates nine held stacks in place and pages through fifteen identical Junk copies", function()
        login()
        M.ellesmere(); A.Bags:InstallHooks()
        A.SetOption("modifier", "SHIFT")
        A.db.autoSellJunk = true
        A.Store:SetMailRoute("bank", "Mira Vale")
        for i, pos in ipairs({ {0,1}, {0,6}, {0,7}, {1,14}, {4,2}, {4,4}, {4,5}, {4,6} }) do
            mark("Item-H"..i, pos[1], pos[2], "locked", { itemID = 200 + i })
        end
        mark("Item-M", 5, 8, "mail", { itemID = 12203 })
        local slots = { {1,9}, {2,2}, {2,5}, {2,8}, {2,10}, {2,12}, {3,1}, {3,2},
            {3,4}, {3,6}, {3,7}, {3,8}, {4,3}, {4,7}, {4,8} }
        for i, pos in ipairs(slots) do
            M.item("Item-J"..i, pos[1], pos[2], { itemID = 7944, quality = 2, price = 12345 })
        end
        A.Slash("overview")
        local list, tiles = S.overview, S.summary
        eq(list.count:GetText(), "1 to 6 of 9")
        local button = M.ellesmereButton(1, 9)
        EUI_Bags.RunItemOverlays(button, { bag = 1, slot = 9, info = { itemID = 7944 },
            itemLink = M.bags[1][9].link, _mergedCount = #slots })
        M.shift = true; A.Bags:Refresh()
        A.Bags.overlays[button]:Fire("OnClick", "RightButton")
        M.shift = false
        M.menu.checks[1].callback()
        M.menuButton(M.menu, "Mark as Junk").callback()
        eq(tiles.junk.total:GetText(), "15 stacks")
        eq(tiles.junk.detail:GetText(), "185175 copper")
        eq(tiles.held.total:GetText(), "9 stacks")
        eq(tiles.mail.total:GetText(), "0 stacks")
        eq(list.previous:IsEnabled(), false)
        local seen = {}
        for page, range in ipairs({ "1 to 6", "7 to 12", "13 to 18", "19 to 24" }) do
            if page > 1 then click(list.next) end
            A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
            eq(list.count:GetText(), range .. " of 24")
            for _, row in ipairs(list.rows) do
                assert(row:IsVisible() and not seen[row.data.guid])
                seen[row.data.guid] = true
                if row.data.state == "junk" then
                    eq(row.to:GetText(), "Vendor"); eq(row.value:GetText(), "12345 copper")
                end
            end
        end
        eq(list.next:IsEnabled(), false)
        eq(list.rows[6].data.held, "route")
        for i = 1, #slots do assert(seen["Item-J"..i]) end
        click(list.previous); eq(list.count:GetText(), "13 to 18 of 24")
        click(tiles.junk.button); eq(list.count:GetText(), "1 to 6 of 15")
        click(list.next); click(list.next); eq(list.count:GetText(), "13 to 15 of 15")
        eq(list.rows[4]:IsVisible(), false)
        eq(list.rows[3].data.guid, "Item-J15")
        eq(#A.Operations:CollectJunk(nil, true), 15)
        MerchantFrame:Show(); A.eventFrame:Fire("OnEvent", "MERCHANT_SHOW"); M.tick(0)
        A.Slash("sell")
        local preview = A.UI.confirm.body:GetText()
        assert(preview:find("Estimated total: 148140 copper", 1, true))
        assert(preview:find("3 more stack(s)", 1, true))
        click(A.UI.confirm.cancel); M.tick(1)
        eq(#M.sold, 0); eq(M.saleAttempts, 0); eq(A.Operations.job, nil)
        eq(#A.Operations:CollectJunk(nil, true), 15)
    end)

    test("The last Vendor page moves back after clearing a mark and empties after a batch", function()
        login()
        mark("Item-L", 0, 1, "locked", { itemID = 201 })
        for i = 1, 13 do mark("Item-J"..i, 0, i + 1, "junk", { itemID = 7944 }) end
        A.Slash("overview")
        local list = S.overview
        click(S.summary.junk.button); click(list.next); click(list.next)
        eq(list.count:GetText(), "13 to 13 of 13")
        click(list.rows[1])
        local clear = M.menu.choices[#M.menu.choices]
        eq(clear.text, "Clear Mark"); clear.callback()
        eq(list.count:GetText(), "7 to 12 of 12")
        eq(list.next:IsEnabled(), false)
        MerchantFrame:Show(); A.eventFrame:Fire("OnEvent", "MERCHANT_SHOW"); M.tick(0)
        eq(#M.sold, 0); M.tick(5)
        eq(#M.sold, 12); eq(S.summary.junk.total:GetText(), "0 stacks")
        eq(list.page, 1); eq(list.count:GetText(), nil); eq(list.empty:IsVisible(), true)
        eq(list.previous:IsVisible(), false); eq(list.next:IsVisible(), false)
        click(S.bagAll); eq(list.rows[1].data.guid, "Item-L")
        eq(A.Store:Get("Item-L"), "locked")
        eq(A.Store:Get("Item-J13"), nil); eq(M.bags[0][14].guid, "Item-J13")
    end)

    test("Missing or unusable coin icons cannot interrupt paging or the sale preview", function()
        login()
        local currency = C_CurrencyInfo
        C_CurrencyInfo = nil
        eq(A.API:CoinText(0), "0c"); eq(A.API:CoinText(35), "35c")
        eq(A.API:CoinText(2500), "25s"); eq(A.API:CoinText(10000), "1g")
        eq(A.API:CoinText(10007), "1g 7c")
        for i = 1, 7 do mark("Item-J"..i, 0, i, "junk", { itemID = 7944, price = 12345 }) end
        A.Slash("overview")
        eq(S.summary.junk.detail:GetText(), "8g 64s 15c")
        C_CurrencyInfo = { GetCoinTextureString = function() error("coins unavailable") end }
        click(S.overview.next); eq(S.overview.count:GetText(), "7 to 7 of 7")
        eq(S.overview.rows[1].value:GetText(), "1g 23s 45c")
        C_CurrencyInfo.GetCoinTextureString = function() return M.secret end
        click(S.overview.previous); eq(S.overview.count:GetText(), "1 to 6 of 7")
        MerchantFrame:Show(); A.merchantOpen = true
        A.Operations:PreviewJunk()
        assert(A.UI.confirm.body:GetText():find("Estimated total: 8g 64s 15c", 1, true))
        click(A.UI.confirm.cancel)
        eq(#M.sold, 0); eq(A.Operations.job, nil)
        C_CurrencyInfo = currency
    end)

    test("An uncached vendor price updates an open Overview when item data arrives", function()
        login()
        local item = mark("Item-Late", 0, 1, "junk", { itemID = 7944, price = 35, uncached = true })
        A.Slash("overview"); M.tick(0)
        eq(S.overview.rows[1].data.held, "value")
        click(S.summary.junk.button)
        eq(S.summary.junk.total:GetText(), "0 stacks")
        local reads = M.reads
        A.eventFrame:Fire("OnEvent", "ITEM_DATA_LOAD_RESULT", 1000, true); M.tick(0)
        A.eventFrame:Fire("OnEvent", "ITEM_DATA_LOAD_RESULT", item.itemID, false); M.tick(0)
        A.eventFrame:Fire("OnEvent", "GET_ITEM_INFO_RECEIVED", item.itemID, M.secret); M.tick(0)
        eq(M.reads, reads)
        item.uncached = nil
        A.eventFrame:Fire("OnEvent", "ITEM_DATA_LOAD_RESULT", item.itemID, true)
        A.eventFrame:Fire("OnEvent", "GET_ITEM_INFO_RECEIVED", item.itemID, true); M.tick(0)
        eq(S.summary.junk.total:GetText(), "1 stack")
        eq(S.summary.held.total:GetText(), "0 stacks")
        eq(S.overview.rows[1].value:GetText(), "35 copper")
        eq(S.overview.filter, "junk"); eq(#M.sold, 0)
        reads = M.reads
        A.eventFrame:Fire("OnEvent", "GET_ITEM_INFO_RECEIVED", item.itemID, true); M.tick(0)
        eq(M.reads, reads)
    end)

    test("Closing Overview stops watching vendor prices until the next open", function()
        login()
        local item = mark("Item-Late", 0, 1, "junk", { itemID = 7944, price = 35, uncached = true })
        A.Slash("overview"); M.tick(0)
        eq(S.summary.junk.total:GetText(), "0 stacks")
        S.frame:Hide(); M.tick(0)
        local reads = M.reads
        item.uncached = nil
        A.eventFrame:Fire("OnEvent", "GET_ITEM_INFO_RECEIVED", item.itemID, true); M.tick(0)
        eq(M.reads, reads)
        A.Slash("overview")
        eq(S.summary.junk.total:GetText(), "1 stack")
        eq(S.overview.rows[1].value:GetText(), "35 copper")
    end)

    test("Diagnostics distinguish displayed rows from a fresh bag plan without repainting or sharing search text", function()
        login()
        local item = mark("Item-A", 0, 1, "junk", { itemID = 201, name = "Private search" })
        A.Slash("overview")
        S.bagSearch:SetText("Private search")
        click(S.summary.junk.button)
        item.price = 0
        local report = A.Diagnostics:Report()
        assert(report:find("Overview: page=1/1, range=1 to 1 of 1, filter=junk, vendor=1 stack, held=0 stacks", 1, true))
        assert(report:find("searching=true", 1, true))
        assert(report:find("Bag plan: stacks=1, vendor=0, held=1", 1, true))
        assert(not report:find("Private", 1, true))
        eq(S.summary.junk.total:GetText(), "1 stack")
        eq(S.bagSearch:GetText(), "Private search")
        eq(#M.sold, 0)
    end)

    test("Held includes unmarked stacks that need review and lets the player leave them unmarked", function()
        login()
        local item = M.item("Item-Disputed", 0, 1, { itemID = 2589, count = 6 })
        A.char.review[item.guid] = true
        A.Slash("overview")
        click(S.summary.held.button)
        eq(S.summary.held.total:GetText(), "1 stack")
        S.bagSearch:SetText("unmarked")
        local row = S.overview.rows[1]
        eq(row.status:GetText(), "Choose a mark or clear review")
        assert(row.mark.texture:find("Navigation.tga", 1, true))
        click(row)
        local clear = M.menu.choices[#M.menu.choices]
        eq(clear.text, "Clear review and leave unmarked"); clear.callback()
        eq(A.char.review[item.guid], nil); eq(A.Store:Get(item.guid), nil)
        eq(S.summary.held.total:GetText(), "0 stacks")
        click(S.bagAll)
        A.Store:Set(A.API:Read(0, 1), "locked")
        assert(row.mark.texture:find("Lock.tga", 1, true)); eq(row.mark.uv[1], .075)
    end)

    test("stock targets accept a shift-click, validate quantities and open a character rule for the same item", function()
        login()
        local item = M.item("Item-A", 0, 1, { itemID = 2589, name = "Linen Cloth", count = 52 })
        A.Slash("stock"); click(S.stock.add)
        local f = S.targetFrame
        assert(S.targetItem:HasFocus())
        ChatEdit_InsertLink(item.link)
        eq(f.itemName:GetText(), "Linen Cloth")
        S.targetItem:Fire("OnEnterPressed"); assert(S.targetCount:HasFocus())
        for _, amount in ipairs({ "0", "1.5", "-3", "off" }) do
            S.targetCount:SetText(amount); eq(f.save:IsEnabled(), false); eq(f.rule:IsEnabled(), false)
            S.targetCount:Fire("OnEnterPressed")
            assert(f:IsVisible()); eq(A.Stock:Target(2589), 0)
        end
        S.targetCount:SetText("40"); eq(f.status:GetText(), "Keep 40 in bags. Up to 12 can leave."); click(f.rule)
        eq(A.Stock:Target(2589), 40); eq(f:IsVisible(), false)
        eq(S.selectedTab, "Item rules"); assert(S.ruleFrame:IsVisible())
        eq(S.editScope, "character"); eq(S.ruleItem:GetText(), "2589")
        eq(S.ruleKeep:GetText(), "Keep 40 on this character"); eq(S.ruleKeep:IsVisible(), true)
        eq(A.Rules:IDMark(2589, "character"), nil)
        S.editMark = "mail"; S.ruleRecipient:SetText("Nera Vale")
        click(S.ruleSave); click(A.UI.confirm.cancel)
        S.ruleSearch:SetText("keep 40")
        eq(S.ruleRows[1].id:GetText(), "ID 2589   /   Keep 40")
        eq(A.Store:Get(item.guid), nil)
        S.ruleSearch:SetText("")
    end)

    test("Overview can stop an automatic deposit but has no button to start another one", function()
        login()
        mark("Item-A", 0, 1, "bank", { itemID = 301 })
        mark("Item-B", 0, 2, "bank", { itemID = 302 })
        A.Slash("overview")
        eq(S.bagAction:GetText(), "Manage stock")
        BankFrame:Show(); A.eventFrame:Fire("OnEvent", "BANKFRAME_OPENED"); M.tick(.21)
        eq(S.bagAction:GetText(), "Stop depositing"); eq(#M.deposited, 1)
        click(S.bagAction); M.tick(1)
        eq(#M.deposited, 1); eq(A.Store:Get("Item-B"), "bank")
        eq(S.bagAction:GetText(), "Manage stock")
    end)

    test("rule checker and support report describe holds without disclosing the recipient", function()
        login()
        A.Stock:SetTarget(main, 2589, 10); A.Stock:SetTarget(alt, 2589, 30)
        A.Stock:SetRouting("supplyStock", true)
        M.item("Item-Supply", 0, 1, { itemID = 2589, count = 18 })
        A.Store:RefreshInventory()
        S:OpenRuleCheck("2589")
        assert(S.checkResult:GetText():find("BagMarks keeps 10", 1, true))
        assert(S.checkResult:GetText():find("stock target", 1, true))
        S.checkFrame:Hide()
        local report = A.Diagnostics:Report(2589)
        assert(report:find("Planned=8/18, reserve=10", 1, true))
        assert(not report:find("Nera Vale", 1, true))
        assert(not report:find("Item-Supply", 1, true))
        eq(#M.attachments, 0)
    end)

    test("an item menu opens the stock editor and edits can be cancelled or removed", function()
        login()
        mark("Item-C", 0, 1, "bank", { itemID = 301 })
        A.Slash("overview"); click(S.overview.rows[1])
        M.menuButton(M.menu, "Keep quantity...").callback()
        local f = S.targetFrame
        eq(S.selectedTab, "Stock"); eq(S.targetItem:GetText(), "301")
        S.targetCount:SetText("20"); S.targetCount:Fire("OnEscapePressed")
        eq(M.keyboardFocus, nil); eq(f:GetParent():IsShown(), false); eq(A.Stock:Target(301), 0)
        click(S.stock.add); click(f.pick)
        M.menu.children[1].callback(); S.targetCount:SetText("20"); S.targetCount:Fire("OnEnterPressed")
        eq(A.Stock:Target(301), 20); eq(f:IsVisible(), false)
        click(S.stock.rows[1]); eq(S.targetItem:IsEnabled(), false); eq(f.owner:IsEnabled(), false)
        click(f.remove); click(A.UI.confirm.cancel); eq(A.Stock:Target(301), 20)
        click(f.remove); click(A.UI.confirm.accept); eq(A.Stock:Target(301), 0)
        eq(A.Store:Get("Item-C"), "bank"); assert(S.stock.empty:IsVisible())
    end)

    test("stock search, recipient filtering, transit and Supply have distinct explicit actions", function()
        login()
        local item = M.item("Item-B", 0, 1, { itemID = 2589, count = 20, name = "Linen Cloth" })
        assert(A.Stock:SetTarget(main, 2589, 5)); assert(A.Stock:SetTarget(alt, 2589, 12))
        A.db.roster[alt].incoming[2589] = 2
        A.Slash("stock")
        S.stockSearch:SetText("NERA")
        local row = S.stock.rows[1]
        eq(row.need:GetText(), "Needs 10")
        click(row); eq(S.targetFrame.rule:IsShown(), false)
        click(S.targetFrame.clear); click(A.UI.confirm.accept)
        eq(A.db.roster[alt].incoming[2589], nil); eq(row.need:GetText(), "Needs 12")
        S.targetCount:Fire("OnEscapePressed")
        S.stockSearch:SetText("")
        click(S.stock.filter); M.menu.choices[3].callback()
        eq(S.stock.guid, alt); eq(S.stock.rows[2].data, nil)
        eq(row.action:GetText(), "Supply")
        click(row.action); eq(A.Store:Get(item.guid), nil)
        click(A.UI.confirm.accept)
        eq(A.Store:Get(item.guid), "mail"); eq(A.char.marks[item.guid].limit, 12)
        eq(M.splits, 0); eq(#M.attachments, 0)
    end)

    test("profession and safeguard choices update the correct account and character settings", function()
        login()
        A.Slash("professions"); toggle("routeProfessions", true)
        eq(A.char.routeProfessions, true)
        click(S.professionRows[197].choice); M.menu.choices[2].callback()
        eq(A.db.crafters[197], alt)
        click(S.tabs.Stock); toggle("supplyStock", true); eq(A.char.supplyStock, true)
        A.Slash("safeguards")
        click(S.guardQuality); M.menu.choices[3].callback(); eq(A.db.protectQuality, 2)
        click(S.guardBuyback); M.menu.choices[5].callback(); eq(A.db.protectBuyback, 120)
        S.guardGold:SetFocus(); S.guardGold:SetText("8x"); click(S.applyGold)
        eq(A.db.protectGold, 10)
        S.guardGold:SetText("28"); click(S.applyGold)
        eq(A.db.protectGold, 28)
        S.guardGold:SetFocus(); S.guardGold:SetText("0"); S.guardGold:Fire("OnEscapePressed")
        eq(S.guardGold:GetText(), "28")
        A.SetFeatureEnabled("junk", false)
        eq(S.tabs.Safeguards:IsShown(), false); eq(S.selectedTab, "General")
        A.SetFeatureEnabled("mail", false)
        eq(S.tabs.Professions:IsShown(), false)
        click(S.tabs.Stock); eq(S.stock.send:IsVisible(), false)
    end)
end
