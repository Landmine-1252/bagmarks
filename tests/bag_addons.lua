-- Other bag addons: the tooltip-based hover key and tooltip lines that work in
-- any bag window, and native marks and clicks in Baganator and Bagnon.
return function(M, A, test, eq, mark)
    local function modifiers(on)
        M.shift = on
        A.eventFrame:Fire("OnEvent", "MODIFIER_STATE_CHANGED")
    end

    test("another bag window's item tooltip shows the mark of the stack it names", function()
        local herbs = mark("Item-Herbs", 0, 1, "locked")
        M.item("Item-Copy", 0, 2, { itemID = herbs.itemID })
        A.Store:RefreshInventory()
        local foreign = CreateFrame("Button", nil, UIParent)
        M.showTooltip(foreign, { type = 0, guid = herbs.guid })
        eq(GameTooltip.lines[1], "BagMarks: Locked")
        M.showTooltip(foreign, { type = 0, guid = "Item-Copy" }); eq(#GameTooltip.lines, 0)
        -- Links (offline views, chat) carry no GUID, and other items are not ours.
        M.showTooltip(foreign, { type = 0 }); eq(#GameTooltip.lines, 0)
        M.showTooltip(foreign, { type = 0, guid = "Item-Equipped" }); eq(#GameTooltip.lines, 0)
        A.SetOption("tooltips", false)
        M.showTooltip(foreign, { type = 0, guid = herbs.guid }); eq(#GameTooltip.lines, 0)
    end)

    test("the hover key marks the stack another bag window's tooltip names", function()
        M.item("Item-A", 0, 1); M.item("Item-B", 0, 2)
        local foreign = CreateFrame("Button", nil, UIParent)
        M.showTooltip(foreign, { type = 0, guid = "Item-B" })
        M.mouseFoci = { CreateFrame("Frame", nil, foreign) }
        BagMarks_MarkHoveredItem()
        eq(A.Store:Get("Item-B"), nil); eq(M.menu.owner, foreign)
        eq(M.menu.choices[1].text, "Lock Item"); M.menu.choices[1].callback()
        eq(A.Store:Get("Item-B"), "locked"); eq(A.Store:Get("Item-A"), nil)
        A.SetOption("markingAction", "cycle")
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-B"), "junk")
        -- The bags are read again by GUID: a moved stack is still the one marked.
        M.bags[1] = { [4] = M.bags[0][2] }; M.bags[0][2] = nil
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-B"), "mail")
    end)

    test("the hover key ignores tooltips it is not over and stacks it cannot reach", function()
        A.SetOption("markingAction", "cycle")
        M.item("Item-A", 0, 1); M.item("Item-Bank", 6, 1)
        local foreign = CreateFrame("Button", nil, UIParent)
        M.showTooltip(foreign, { type = 0, guid = "Item-A" })
        -- A window in front of the tooltip's owner.
        M.mouseFoci = { CreateFrame("Frame", nil, UIParent), foreign }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.mouseFoci = { foreign }; GameTooltip:Hide()
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.showTooltip(foreign, { type = 0 })
        BagMarks_MarkHoveredItem(); eq(next(A.char.marks), nil)
        -- A bank stack with the bank closed, then a stack that left the bags.
        M.showTooltip(foreign, { type = 0, guid = "Item-Bank" })
        BagMarks_MarkHoveredItem(); eq(next(A.char.marks), nil)
        M.showTooltip(foreign, { type = 0, guid = "Item-A" }); M.bags[0][1] = nil
        BagMarks_MarkHoveredItem(); eq(next(A.char.marks), nil)
        -- Marking mode's pointer badge leaves out buttons BagMarks cannot click.
        M.item("Item-A", 0, 1); A.ToggleMode()
        eq(A.Hover.badge:IsShown(), false)
        A.ToggleMode()
    end)

    test("Baganator shows marks in its icon corner and repaints when they change", function()
        local api = M.baganator(); A.Bags:InstallHooks()
        eq(A.Baganator.registered, true); eq(api.widgets.bagmarks.label, "BagMarks")
        eq(api.corners.top_right[1], "bagmarks"); eq(A.Baganator:Active(), true)
        assert(A.Diagnostics:Report():find("Baganator: loaded=true, registered=true, inCorner=true; Bagnon: loaded=false, hooked=false", 1, true))
        mark("Item-A", 0, 1, "locked"); M.item("Item-B", 0, 2)
        local marked, plain = M.baganatorButton(0, 1), M.baganatorButton(0, 2)
        M.baganatorPaint(marked); M.baganatorPaint(plain)
        local widget = marked.cornerPlugins.bagmarks
        eq(widget.padding, 0); eq(widget:IsShown(), true); eq(plain.cornerPlugins.bagmarks:IsShown(), false)
        assert(widget.mark.texture:find("\\Media\\Lock.tga", 1, true), widget.mark.texture)
        eq(widget.mark.point[1], "TOPRIGHT"); eq(widget.mark.width, 14)
        eq(widget.mark:GetParent(), marked); eq(widget.mark.layer, "OVERLAY"); eq(widget.mark:IsShown(), true)
        eq(plain.cornerPlugins.bagmarks.mark:IsShown(), false)
        eq(A.Bags.views[marked].total, nil)
        -- Baganator draws the mark; BagMarks' own icon stays hidden.
        eq(A.Bags.overlays[marked].icon:IsShown(), false); eq(api.refreshes, 0)
        A.Store:Set(A.API:Read(0, 2), "junk")
        eq(api.refreshes, 1); M.tick(0); A.Refresh(); M.tick(0); eq(api.refreshes, 1)
        M.baganatorPaint(plain); eq(plain.cornerPlugins.bagmarks:IsShown(), true)
        A.Refresh(); M.tick(0); eq(api.refreshes, 1)
        -- Appearance settings apply in Baganator's corner too.
        A.SetOption("iconSize", "full"); M.tick(0); eq(api.refreshes, 2)
        M.baganatorPaint(marked); eq(widget.mark.anchored, marked); eq(widget.mark.alpha, .6)
        -- A full mark stays below the stack count, as on Blizzard bags.
        eq(widget.mark.layer, "ARTWORK"); eq(widget.mark.sublevel, -1)
        -- Turning BagMarks off clears its marks there.
        A.SetOption("enabled", false); M.tick(0); eq(api.refreshes, 3)
        M.baganatorPaint(marked); eq(widget:IsShown(), false); eq(widget.mark:IsShown(), false)
    end)

    test("Baganator shows a bottom-right lock while Forever Leveling BiS wins top right", function()
        local api = M.baganator(); A.Bags:InstallHooks()
        local upgrade = true
        api.RegisterCornerWidget("Forever Leveling BiS", "forever_leveling_bis",
            function() return upgrade end, function(button) return CreateFrame("Frame", nil, button) end,
            { corner = "top_right", priority = 1 })
        A.SetOption("iconPosition", "BOTTOMRIGHT")
        mark("Item-Trinket", 0, 1, "locked")
        local button = M.baganatorButton(0, 1)
        button.SetItemDetails = M.baganatorWidgets
        M.baganatorPaint(button)
        local arrow = button.cornerPlugins.forever_leveling_bis
        eq(arrow:IsVisible(), true)
        local overlay = assert(A.Bags.overlays[button], "upgrade arrow skipped the BagMarks callback")
        local icon = overlay.icon
        eq(icon:IsVisible(), true); eq(icon.point[1], "BOTTOMRIGHT")
        assert(icon.texture:find("Lock.tga", 1, true))
        A.SetOption("overlays", false); eq(icon:IsVisible(), false)
        A.SetOption("overlays", true); eq(icon:IsVisible(), true)
        api.corners.top_right = { "bagmarks", "forever_leveling_bis" }
        M.baganatorPaint(button)
        eq(arrow:IsVisible(), true); eq(icon:IsVisible(), true)
        upgrade = false; M.baganatorPaint(button)
        eq(arrow:IsVisible(), false); eq(icon:IsVisible(), true)
        eq(button.cornerPlugins.bagmarks:IsShown(), false)
        upgrade = true
        api.corners.top_right = { "forever_leveling_bis", "bagmarks" }
        M.item("Item-Replacement", 0, 1)
        M.baganatorPaint(button)
        eq(arrow:IsVisible(), true); eq(icon:IsVisible(), false)
        mark("Item-Another", 0, 1, "locked")
        M.baganatorPaint(button); eq(icon:IsVisible(), true)
        api.corners.top_right = { "forever_leveling_bis" }
        M.baganatorPaint(button); eq(icon:IsVisible(), false)
    end)

    test("a Baganator category sort keeps the right lock when an arrow wins the widget callback", function()
        local api = M.baganator(); A.Bags:InstallHooks()
        api.RegisterCornerWidget("Upgrade", "upgrade", function() return true end,
            function(button) return CreateFrame("Frame", nil, button) end, { corner = "top_right", priority = 1 })
        local locked = mark("Item-Locked", 0, 1, "locked")
        local plain = M.item("Item-Twin", 0, 2)
        local slot = M.baganatorButton(0, 1)
        slot.SetItemDetails = M.baganatorWidgets
        M.baganatorPaint(slot)
        local icon = A.Bags.overlays[slot].icon
        eq(icon:IsVisible(), true)
        -- Category rows can be moved by changing the slot and BGR without SetItemDetails.
        M.bags[0][1], M.bags[0][2] = plain, locked
        local function reuse(index, item)
            slot:SetID(index)
            slot.BGR = { itemID = item.itemID, itemLink = item.link, itemCount = item.count, guid = item.guid }
            M.baganatorWidgets(slot, slot.BGR)
            A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
        end
        reuse(2, locked)
        eq(icon:IsVisible(), true); eq(A.Bags:Read(slot).guid, locked.guid)
        reuse(1, plain)
        eq(icon:IsVisible(), false); eq(A.Bags:Read(slot).guid, plain.guid)
        reuse(1, locked)
        eq(icon:IsVisible(), false); eq(A.Bags:Read(slot), nil)
        reuse(2, locked)
        eq(icon:IsVisible(), true)
        slot.BGR.guid = M.secret
        A.Refresh(); eq(icon:IsVisible(), false); eq(A.Bags:Read(slot), nil)
        reuse(2, locked)
        eq(icon:IsVisible(), true)
        api.corners.top_right = { "upgrade" }
        A.Refresh(); eq(icon:IsVisible(), false)
    end)

    test("an empty Baganator button reused by a sort can show its first mark", function()
        M.baganator(); A.Bags:InstallHooks()
        local slot = M.baganatorButton(0, 1)
        slot.SetItemDetails = M.baganatorWidgets
        M.baganatorPaint(slot)
        local locked = mark("Item-First", 0, 1, "locked")
        slot.BGR = { itemID = locked.itemID, itemCount = 1, guid = locked.guid }
        A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
        local overlay = assert(A.Bags.overlays[slot], "no overlay on the newly occupied slot")
        eq(overlay.icon:IsVisible(), true); eq(A.Bags:Read(slot).guid, locked.guid)
        slot.BGR = {}; A.Refresh()
        eq(overlay.icon:IsVisible(), false); eq(A.Bags:Read(slot), nil)
    end)

    test("Baganator moves an open inventory mark to Bottom right and keeps it after reload", function()
        local api = M.baganator(); A.Bags:InstallHooks()
        mark("Item-Position", 0, 1, "locked")
        local button = M.baganatorButton(0, 1)
        M.baganatorPaint(button)
        local widget = button.cornerPlugins.bagmarks
        eq(widget.mark.point[1], "TOPRIGHT")
        A.Settings:OpenPage("Appearance")
        A.Settings.positionChoice:Fire("OnClick")
        for _, choice in ipairs(M.menu.choices) do
            if choice.text == "Bottom right" then choice.callback() end
        end
        eq(BagMarksDB.iconPosition, "BOTTOMRIGHT")
        M.tick(0); eq(api.refreshes, 1, "position change should request a repaint")
        local function checkBottomRight(slot, inset)
            M.baganatorPaint(slot)
            local plugin = slot.cornerPlugins.bagmarks
            eq(plugin.point[1], "TOPRIGHT") -- Baganator still owns the widget slot.
            local point, host, edge, x, y = plugin.mark:GetPoint()
            eq(plugin.mark:IsVisible(), true)
            eq(point, "BOTTOMRIGHT"); eq(host, slot); eq(edge, "BOTTOMRIGHT")
            eq(x, -inset); eq(y, inset)
        end
        checkBottomRight(button, 3)
        A.Store:Initialize()
        local rebuilt = M.baganatorButton(0, 1)
        checkBottomRight(rebuilt, 3)
        A.SetOption("iconSize", "medium"); M.tick(0)
        checkBottomRight(rebuilt, 1)
    end)

    test("Baganator's live buttons take marking clicks and cached ones show nothing", function()
        M.baganator(); A.Bags:InstallHooks()
        M.item("Item-A", 0, 1)
        local live, cached = M.baganatorButton(0, 1), M.baganatorButton(0, 1, "cached")
        M.baganatorPaint(live); M.baganatorPaint(cached)
        eq(A.Bags.overlays[cached], nil); eq(cached.cornerPlugins.bagmarks:IsShown(), false)
        modifiers(true)
        local overlay = A.Bags.overlays[live]
        eq(overlay:IsShown(), true)
        overlay:Fire("OnClick", "RightButton")
        eq(M.menu.owner, live); M.menu.choices[1].callback()
        eq(A.Store:Get("Item-A"), "locked")
        modifiers(false)
        M.mouseFoci = { live }; A.SetOption("markingAction", "cycle")
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), "junk")
        -- The button now shows another slot that Baganator has not repainted yet.
        M.item("Item-Other", 0, 3, { itemID = 300 }); live:SetID(3)
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-Other"), nil)
    end)

    test("Baganator's bank tab buttons show marks only while the bank is open", function()
        M.baganator(); A.Bags:InstallHooks()
        M.item("Item-Bank", 6, 1)
        BankFrame:Show(); A.eventFrame:Fire("OnEvent", "BANKFRAME_OPENED"); M.tick(1)
        local tab = M.baganatorButton(6, 1, "bank")
        M.baganatorPaint(tab); eq(tab.cornerPlugins.bagmarks:IsShown(), false)
        modifiers(true); A.Bags.overlays[tab]:Fire("OnClick", "RightButton")
        eq(M.menu.owner, tab); eq(M.menu.choices[1].text, "Lock Item"); M.menu.choices[1].callback()
        eq(A.Store:Get("Item-Bank"), "locked")
        M.baganatorPaint(tab); eq(tab.cornerPlugins.bagmarks:IsShown(), true)
        -- A pooled button pointed at another tab before its repaint marks nothing.
        modifiers(false); A.SetOption("markingAction", "cycle")
        tab.bankTab = 7; M.mouseFoci = { tab }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-Bank"), "locked")
        tab.bankTab = 6
        BankFrame:Hide(); A.eventFrame:Fire("OnEvent", "BANKFRAME_CLOSED")
        M.baganatorPaint(tab); eq(tab.cornerPlugins.bagmarks:IsShown(), false)
    end)

    test("a Baganator group of identical stacks picks stacks and shows a mark all of them share", function()
        M.baganator(); A.Bags:InstallHooks()
        M.item("Item-A", 0, 1, { count = 5 }); M.item("Item-B", 0, 2, { count = 7 }); M.item("Item-C", 1, 1, { count = 2 })
        A.Store:RefreshInventory()
        -- One category combines two of the three stacks.
        local group = M.baganatorButton(0, 1); M.baganatorPaint(group, 12)
        local widget, overlay = group.cornerPlugins.bagmarks, A.Bags.overlays[group]
        eq(A.Bags.views[group].total, 12)
        A.SetOption("markingAction", "cycle"); modifiers(true)
        overlay:Fire("OnClick", "RightButton")
        eq(next(A.char.marks), nil); eq(#M.menu.checks, 4)
        M.menu.checks[2].callback(); M.menuButton(M.menu, "Lock").callback()
        eq(A.Store:Get("Item-A"), "locked"); eq(A.Store:Get("Item-B"), nil)
        M.baganatorPaint(group, 12); eq(widget:IsShown(), false, "a mixed group must not appear Locked")
        overlay:Fire("OnClick", "RightButton"); M.menu.checks[1].callback(); M.menuButton(M.menu, "Lock").callback()
        M.baganatorPaint(group, 12); eq(widget:IsShown(), true)
        -- The hover key opens the same picker. Locked stacks are listed to edit one by one.
        modifiers(false); M.mouseFoci = { group }; M.menu = nil
        BagMarks_MarkHoveredItem(); assert(M.menuButton(M.menu, "Bag 1, slot 1 (2) - Locked"))
    end)

    test("a Baganator mark first painted in combat gets its size after combat", function()
        local api = M.baganator(); A.Bags:InstallHooks()
        mark("Item-A", 0, 1, "locked")
        local button = M.baganatorButton(0, 1)
        M.combat = true; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
        M.baganatorPaint(button)
        local widget = button.cornerPlugins.bagmarks
        eq(widget:IsShown(), true); eq(widget.mark.point, nil); eq(A.Bags.overlays[button], nil)
        local before = api.refreshes
        M.combat = false; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_ENABLED"); M.tick(0)
        eq(api.refreshes, before + 1); assert(A.Bags.overlays[button])
        M.baganatorPaint(button); eq(widget.mark.point[1], "TOPRIGHT")
    end)

    test("a BagMarks error while another bag addon paints is reported without stopping it", function()
        M.baganator(); M.bagnon(); A.Bags:InstallHooks()
        M.item("Item-A", 0, 1)
        local reported, handler, repainted = {}, geterrorhandler, A.Bags.Repainted
        geterrorhandler = function() return function(err) reported[#reported + 1] = tostring(err) end end
        A.Bags.Repainted = function() error("broken repaint") end
        local baganator, bagnon = M.baganatorButton(0, 1), M.bagnonButton(0, 1)
        local paintedBaganator = pcall(M.baganatorPaint, baganator)
        local paintedBagnon = pcall(M.bagnonUpdate, bagnon)
        A.Bags.Repainted, geterrorhandler = repainted, handler
        eq(paintedBaganator, true); eq(paintedBagnon, true); eq(#reported, 2)
        assert(reported[1]:find("broken repaint", 1, true), reported[1])
        eq(baganator.cornerPlugins.bagmarks:IsShown(), false); eq(bagnon.info.itemID, 100)
    end)

    test("Bagnon's bag buttons show marks and take marking clicks", function()
        M.bagnon(); A.Bags:InstallHooks(); eq(A.Bagnon.hooked, true)
        assert(A.Diagnostics:Report():find("Baganator: loaded=false, registered=false, inCorner=false; Bagnon: loaded=true, hooked=true", 1, true))
        mark("Item-A", 0, 1, "locked"); M.item("Item-B", 0, 2)
        local marked, plain = M.bagnonButton(0, 1), M.bagnonButton(0, 2)
        M.bagnonUpdate(marked); M.bagnonUpdate(plain)
        local overlay = A.Bags.overlays[marked]
        eq(overlay.icon:IsShown(), true); eq(A.Bags.overlays[plain].icon:IsShown(), false)
        eq(overlay:GetParent(), marked); eq(overlay.icon:GetParent(), marked)
        A.SetOption("iconSize", "full"); eq(overlay.icon.layer, "ARTWORK"); eq(overlay.icon.sublevel, -1)
        modifiers(true)
        A.Bags.overlays[plain]:Fire("OnClick", "RightButton")
        eq(M.menu.choices[2].text, "Mark as Junk"); M.menu.choices[2].callback()
        eq(A.Store:Get("Item-B"), "junk")
        -- Bagnon repaints a button with another stack.
        M.bags[0][2] = nil; M.item("Item-C", 0, 2, { itemID = 300 }); M.bagnonUpdate(plain)
        eq(A.Bags.overlays[plain].icon:IsShown(), false)
    end)

    test("Bagnon's offline, guild bank and closed bank views get no marks", function()
        M.bagnon(); A.Bags:InstallHooks()
        mark("Item-A", 0, 1, "locked"); mark("Item-Bag1", 1, 1, "junk")
        local offline = M.bagnonButton(0, 1); offline.frame.offline = true
        M.bagnonUpdate(offline); eq(A.Bags.overlays[offline], nil)
        -- Switching a live view to another character's bags hides the mark.
        local live = M.bagnonButton(0, 1); M.bagnonUpdate(live)
        eq(A.Bags.overlays[live].icon:IsShown(), true)
        live.frame.offline = true; M.bagnonUpdate(live)
        eq(A.Bags.overlays[live].icon:IsShown(), false); eq(A.Bags.overlays[live]:IsShown(), false)
        -- Guild bank tab 1 is not bag 1.
        local guild = M.bagnonButton(1, 1, "guild"); M.bagnonUpdate(guild)
        eq(A.Bags.overlays[guild], nil); eq(A.Bags.views[guild], nil)
        -- Bagnon shows the bank from saved data until the bank opens.
        M.item("Item-Bank", 6, 1)
        local bank = M.bagnonButton(6, 1, "bank"); bank.frame.offline = true
        M.bagnonUpdate(bank); eq(A.Bags.overlays[bank], nil)
        BankFrame:Show(); A.eventFrame:Fire("OnEvent", "BANKFRAME_OPENED"); M.tick(1)
        bank.frame.offline = false; M.bagnonUpdate(bank)
        modifiers(true); A.Bags.overlays[bank]:Fire("OnClick", "RightButton"); M.menu.choices[1].callback()
        eq(A.Store:Get("Item-Bank"), "locked")
    end)
end
