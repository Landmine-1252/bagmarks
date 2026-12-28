return function(M, A, test, eq, mark)
    local function hover(bag, slot, bank)
        local button = M.button(bag or 0, slot or 1, bank)
        A.Bags:Discover()
        M.mouseFoci = { button }
        return button
    end

    local function paint(button, total)
        local item = M.bags[button.bag][button.slot]
        EUI_Bags.RunItemOverlays(button, { bag = button.bag, slot = button.slot,
            info = { itemID = item.itemID }, itemLink = item.link, _mergedCount = total })
    end

    test("hover key opens the mark menu by default without marking mode", function()
        M.item("Item-A", 0, 1); M.item("Item-Copy", 0, 2)
        local button = hover()
        BagMarks_MarkHoveredItem()
        eq(A.Store:Get("Item-A"), nil); eq(M.menu.owner, button)
        eq(M.menu.choices[1].text, "Lock Item"); M.menu.choices[1].callback()
        eq(A.Store:Get("Item-A"), "locked"); eq(A.Store:Get("Item-Copy"), nil)
        eq(A.mode, false); eq(A.db.markingAction, "menu")
    end)

    test("hover key cycles all marks when the click action cycles", function()
        M.item("Item-A", 0, 1); M.item("Item-Copy", 0, 2)
        local button = hover()
        A.SetOption("markingAction", "cycle")
        for _, state in ipairs({ "locked", "junk", "mail", "disenchant", "auction", "bank", "bankAlt", false }) do
            BagMarks_MarkHoveredItem()
            eq(A.Store:Get("Item-A"), state or nil)
            eq(A.Store:Get("Item-Copy"), nil)
            eq(A.Bags.overlays[button].icon:IsShown(), state ~= false)
        end
        eq(A.mode, false); eq(M.menu, nil)
    end)

    -- Like the client, give a click to the highest click-enabled frame under
    -- the pointer: higher strata first, then higher frame level. A frame lets
    -- the mouse buttons it passes through reach the frames below it.
    local strata = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5 }
    local function click(mouse, frames)
        local target
        for _, frame in ipairs(frames) do
            local passes = false
            for _, other in ipairs(frame.passthrough or {}) do passes = passes or other == mouse end
            local rank = strata[frame:GetFrameStrata()] * 100000 + frame:GetFrameLevel()
            if frame:IsVisible() and frame.mouse ~= false and not passes
                and (not target or rank > strata[target:GetFrameStrata()] * 100000 + target:GetFrameLevel()) then
                target = frame
            end
        end
        target:Fire("OnClick", mouse)
    end

    test("marking clicks reach BagMarks after Blizzard raises its bag window", function()
        M.item("Item-A", 0, 1)
        -- Blizzard's slots live in a toplevel bag window. The client raises it
        -- when the bag opens and whenever it is clicked.
        local window = CreateFrame("Frame", nil, UIParent)
        local button = M.button(0, 1)
        button:SetParent(window)
        button:SetScript("OnClick", function() M.nativeClicks = M.nativeClicks + 1 end)
        A.Bags:Discover(); M.mouseFoci = { button }
        local overlay = A.Bags.overlays[button]
        local function raise() window:SetFrameLevel(window:GetFrameLevel() + 50) end
        -- Item Marking Mode, then the bag window is reopened or clicked.
        A.ToggleMode(); raise()
        click("RightButton", { button, overlay })
        eq(M.menu.owner, button); eq(M.nativeClicks, 0)
        M.menu = nil; A.ToggleMode()
        -- Shift + Right Click, with the window raised after the Shift repaint.
        M.shift = true; A.eventFrame:Fire("OnEvent", "MODIFIER_STATE_CHANGED"); raise()
        click("LeftButton", { button, overlay })
        eq(M.nativeClicks, 1); eq(M.menu, nil)
        click("RightButton", { button, overlay })
        eq(M.menu.owner, button); eq(M.nativeClicks, 1)
        -- Other clicks still reach the slot.
        M.shift = false; A.eventFrame:Fire("OnEvent", "MODIFIER_STATE_CHANGED")
        click("RightButton", { button, overlay }); eq(M.nativeClicks, 2)
        assert(A.Diagnostics:Report():find("MarkingClicks: caught=2, missed=0", 1, true))
        -- /bm debug counts a marking click that reaches the slot instead.
        M.shift = true; button:Fire("OnClick", "RightButton"); eq(M.nativeClicks, 3)
        assert(A.Diagnostics:Report():find("MarkingClicks: caught=2, missed=1", 1, true))
    end)

    test("hover shortcut rereads pooled slots and leaves moved copies alone", function()
        A.SetOption("markingAction", "cycle")
        mark("Item-Moved", 0, 1, "mail")
        hover()
        M.bags[0][2], M.bags[0][1] = M.bags[0][1], nil
        M.item("Item-New", 0, 1)
        BagMarks_MarkHoveredItem()
        eq(A.Store:Get("Item-Moved"), "mail"); eq(A.Store:Get("Item-New"), "locked")
    end)

    test("hover resolves item children and owned overlays without trusting arbitrary owners", function()
        A.SetOption("markingAction", "cycle")
        M.item("Item-A", 0, 1)
        local button = hover()
        M.mouseFoci = { CreateFrame("Frame", nil, button) }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), "locked")
        M.mouseFoci = { A.Bags.overlays[button] }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), "junk")
        local foreign = CreateFrame("Button", nil, UIParent)
        foreign.owner = button
        M.mouseFoci = { foreign }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), "junk")
    end)

    test("hover never marks behind a window or through a stale tooltip", function()
        M.item("Item-A", 0, 1)
        local button = hover()
        GameTooltip:SetOwner(button); GameTooltip:Show()
        M.mouseFoci = { CreateFrame("Frame", nil, UIParent), button }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.mouseFoci = {}
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
    end)

    test("hover rejects hidden, forbidden, empty and unidentified slots", function()
        A.SetOption("markingAction", "cycle")
        local item = M.item("Item-A", 0, 1)
        local button = hover()
        button:Hide(); BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        button:Show()
        button.IsForbidden = function() return true end
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.mouseFoci = { A.Bags.overlays[button] }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.mouseFoci = { button }
        button.IsForbidden = nil
        M.bags[0][1] = nil
        BagMarks_MarkHoveredItem(); eq(next(A.char.marks), nil)
        M.bags[0][1] = item; item.guid = nil
        BagMarks_MarkHoveredItem(); eq(next(A.char.marks), nil)
    end)

    test("hover waits during combat, typing, capture, cursor carry and spell targeting", function()
        A.SetOption("markingAction", "cycle")
        M.item("Item-A", 0, 1); hover()
        M.combat = true; BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.combat = false; M.keyboardFocus = CreateFrame("EditBox", nil, UIParent)
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.keyboardFocus = nil; A.Bindings:StartCapture()
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        A.Bindings:StopCapture(); M.cursor = { item = {} }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.cursor = nil; M.targeting = true
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
        M.targeting = false; A.SetOption("enabled", false)
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), nil)
    end)

    test("hover marks live bank items and refuses a hidden bank", function()
        A.SetOption("markingAction", "cycle")
        M.item("Item-Bank", 6, 1); A.bankOpen = true; BankFrame:Show()
        hover(6, 1, true)
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-Bank"), "locked")
        A.bankOpen = false; BankFrame:Hide()
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-Bank"), "locked")
    end)

    test("hover asks for explicit review of changed stacks", function()
        mark("Item-Stack", 0, 1, "junk"); A.char.review["Item-Stack"] = true
        hover(); BagMarks_MarkHoveredItem()
        eq(A.Store:Get("Item-Stack"), "junk"); assert(M.menu)
        M.menu.choices[1].callback(); eq(A.Store:Get("Item-Stack"), "locked")
        eq(A.char.review["Item-Stack"], nil)
    end)

    test("hover works in Ellesmere list view and revalidates recycled data", function()
        A.SetOption("markingAction", "cycle")
        M.ellesmere(); A.Ellesmere:Install()
        M.item("Item-A", 0, 1)
        local button = M.ellesmereButton(0, 1, true)
        paint(button); M.mouseFoci = { button._textOverlay }
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-A"), "locked")
        M.item("Item-NewType", 0, 1, { itemID = 200 })
        BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-NewType"), nil)
        paint(button); BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-NewType"), "locked")
        EUI_Bags:Hide(); BagMarks_MarkHoveredItem(); eq(A.Store:Get("Item-NewType"), "locked")
    end)

    test("hover opens an Ellesmere stack selector without changing all copies", function()
        M.ellesmere(); A.Ellesmere:Install()
        M.item("Item-A", 0, 1); M.item("Item-B", 0, 2)
        local button = M.ellesmereButton(0, 1)
        paint(button, 2); M.mouseFoci = { button }
        BagMarks_MarkHoveredItem()
        eq(next(A.char.marks), nil); eq(#M.menu.checks, 3)
        M.menu.checks[3].callback(); M.menuButton(M.menu, "Lock").callback()
        eq(A.Store:Get("Item-A"), nil); eq(A.Store:Get("Item-B"), "locked")
    end)

    test("hover and mode shortcuts have independent capture, clear and restore", function()
        eq(A.Bindings:Text(A.Bindings.hoverAction), "Unbound")
        assert(A.Bindings:Apply({ "F7" }))
        A.Settings:Toggle(); A.Settings:SelectTab("Marking")
        A.Settings.bindingChoice:Fire("OnClick"); M.menu.choices[2].callback()
        A.Settings.bindButton:Fire("OnClick")
        M.ctrl = true; A.Bindings.capture:Fire("OnKeyDown", "H")
        eq(M.bindings["CTRL-H"], A.Bindings.hoverAction)
        eq(M.bindings.F7, A.Bindings.action); eq(M.savedBindingSet, 1)
        eq(A.Settings.binding:GetText(), "Assigned key: CTRL-H")
        A.Settings.clearButton:Fire("OnClick"); eq(M.bindings["CTRL-H"], nil)
        A.Settings.restoreButton:Fire("OnClick"); eq(M.bindings["CTRL-H"], A.Bindings.hoverAction)
        assert(A.Bindings:Apply({ "F8" }))
        assert(A.Bindings:Restore()); eq(M.bindings.F7, A.Bindings.action)
        eq(M.bindings["CTRL-H"], A.Bindings.hoverAction)
    end)

    test("hover binding never takes Jump, overrides or the mode shortcut", function()
        M.bindings.SPACE = "JUMP"
        assert(A.Bindings:Apply({ "F7" }))
        assert(A.Bindings:Apply({ "F8" }, false, A.Bindings.hoverAction))
        for _, key in ipairs({ "SPACE", "F7" }) do
            eq(A.Bindings:Apply({ key }, false, A.Bindings.hoverAction), false)
        end
        M.overrides = { F9 = "OTHER_ADDON" }
        eq(A.Bindings:Apply({ "F9" }, false, A.Bindings.hoverAction), false)
        eq(M.bindings.SPACE, "JUMP"); eq(M.bindings.F7, A.Bindings.action)
        eq(M.bindings.F8, A.Bindings.hoverAction)
        -- Space is usable only after the player explicitly frees it.
        M.bindings.SPACE = nil
        assert(A.Bindings:Apply({ "SPACE" }, false, A.Bindings.hoverAction))
        eq(M.bindings.SPACE, A.Bindings.hoverAction)
    end)

    test("hover binding rollback and binding-set restore leave the other action intact", function()
        assert(A.Bindings:Apply({ "F7" }))
        assert(A.Bindings:Apply({ "F8" }, false, A.Bindings.hoverAction))
        M.failKey = "F9"
        eq(A.Bindings:Apply({ "F9" }, false, A.Bindings.hoverAction), false)
        eq(M.bindings.F8, A.Bindings.hoverAction); eq(M.bindings.F7, A.Bindings.action)
        M.failKey = nil
        assert(A.Bindings:Apply({ "F9" }, false, A.Bindings.hoverAction))
        M.bindingSet = 2
        eq(A.Bindings:Restore(A.Bindings.hoverAction), false)
        eq(M.bindings.F9, A.Bindings.hoverAction)
    end)

    test("sidebar navigation shows one page and highlights its selected destination", function()
        A.Settings:Toggle()
        for _, name in ipairs({ "General", "Marking", "Mail", "Item rules", "Appearance" }) do
            A.Settings.tabs[name]:Fire("OnClick")
            eq(A.Settings.selectedTab, name)
            eq(A.Settings.pageTitle:GetText(), name)
            for page, tab in pairs(A.Settings.tabs) do
                eq(tab.indicator:IsShown(), page == name)
                eq(tab.selected, page == name)
                eq(A.Settings.panels[page]:IsShown(), page == name)
            end
        end
    end)

    test("native and bag settings share switches and expose only relevant workflows", function()
        local s = A.Settings
        s:Toggle()
        M.category.panel:Show()
        local function toggle(check, on)
            check:SetChecked(on)
            check:Fire("OnClick")
        end
        toggle(s.nativeChecks.junk, false)
        eq(s.featureChecks.junk:GetChecked(), false)
        eq(s.checks.autoSellJunk:IsVisible(), false)
        toggle(s.featureChecks.mail, false)
        eq(s.nativeChecks.mail:GetChecked(), false)
        eq(s.tabs.Mail:IsVisible(), true)
        s:SelectTab("Mail")
        assert(s.pageDetail:GetText():find("Disenchant", 1, true))
        toggle(s.nativeChecks.disenchant, false)
        eq(s.tabs.Mail:IsVisible(), true, "Auction House still uses the Mail tab")
        toggle(s.nativeChecks.auction, false)
        eq(s.tabs.Mail:IsVisible(), true, "Bank Character still uses the Mail tab")
        toggle(s.nativeChecks.bankAlt, false)
        eq(s.selectedTab, "General")
        eq(s.tabs.Mail:IsVisible(), false)
        -- Locked rules keep the rule list and its switch available.
        eq(s.tabs["Item rules"]:IsVisible(), true)
        eq(s.checks.rememberItemTypes:IsVisible(), true)
        toggle(s.nativeChecks.bank, false)
        eq(s.checks.autoDepositBank:IsVisible(), false)
        toggle(s.nativeChecks.locked, false)
        eq(s.modeButton:IsEnabled(), false)
        eq(s.tabs["Item rules"]:IsVisible(), false)
        eq(s.checks.rememberItemTypes:IsVisible(), false)
        toggle(s.nativeChecks.junk, true)
        eq(s.checks.autoSellJunk:IsVisible(), true)
        eq(s.tabs["Item rules"]:IsVisible(), true)
        eq(s.tabs.Mail:IsVisible(), false)
        toggle(s.nativeChecks.bank, true)
        eq(s.checks.autoDepositBank:IsVisible(), true)
        M.category.panel:Hide()
    end)

    test("the General page keeps every automation option above the marking mode footer", function()
        local s = A.Settings
        s:Create(); s.frame:Show(); s:SelectTab("General"); s:Refresh()
        local function y(frame) local point = { frame:GetPoint() }; return point[#point] end
        -- Page offsets from the window top: the footer's top edge and each check's bottom edge.
        local page, footer = y(s.panels.General), y(s.modeFooter)
        local top = page + y(s.automation)
        for _, key in ipairs({ "rememberItemTypes", "autoSellJunk", "autoDepositBank" }) do
            local check = s.checks[key]
            assert(top + y(check) - check:GetHeight() > footer, key .. " overlaps the footer")
        end
        assert(top - s.automation:GetHeight() >= footer)
        -- Without Junk, the deposit option moves up into the sell option's row.
        A.SetFeatureEnabled("junk", false); s:Refresh()
        eq(y(s.checks.autoDepositBank), y(s.checks.autoSellJunk))
        A.SetFeatureEnabled("junk", true); s:Refresh()
        assert(y(s.checks.autoDepositBank) < y(s.checks.autoSellJunk))
        s.frame:Hide()
    end)

    test("mark menus filter disabled features and reject stale actions", function()
        local stack = mark("Item-Menu", 0, 1, "locked")
        local button = M.button(0, 1)
        A.UI:ItemMenu(button, A.API:Read(0, 1))
        local previous = M.menu
        A.SetFeatureEnabled("junk", false)
        A.SetFeatureEnabled("mail", false)
        previous.choices[2].callback()
        eq(A.Store:Get(stack.guid), "locked")
        A.UI:ItemMenu(button, A.API:Read(0, 1))
        eq(#M.menu.choices, 6)
        eq(M.menu.choices[1].text, "Lock Item")
        eq(M.menu.choices[2].text, "Mark for Disenchanting")
        eq(M.menu.choices[3].text, "Mark for Auction House")
        eq(M.menu.choices[4].text, "Mark for Player Bank (deposit)")
        eq(M.menu.choices[5].text, "Mark for Bank Character (mail)")
        eq(M.menu.choices[6].text, "Clear Mark")
        eq(#M.menu.children, 1)
        eq(M.menu.children[1].text, "Item rule...")
        M.menu.children[1].callback()
        eq(A.Settings.ruleItem:GetText(), tostring(stack.itemID))
        A.SetFeatureEnabled("disenchant", false); A.SetFeatureEnabled("auction", false)
        A.UI:ItemMenu(button, A.API:Read(0, 1))
        -- Locked alone still supports rules for future copies.
        eq(#M.menu.children, 1); eq(M.menu.children[1].text, "Item rule...")
    end)

    test("changing binding selection, tabs or closing settings cancels capture", function()
        A.Settings:Toggle(); A.Settings:SelectTab("Marking")
        A.Settings.bindButton:Fire("OnClick")
        A.Settings.bindingChoice:Fire("OnClick"); M.menu.choices[2].callback()
        eq(A.Bindings.capture:IsShown(), false)
        A.Settings.bindButton:Fire("OnClick"); A.Settings:SelectTab("General")
        eq(A.Bindings.capture:IsShown(), false)
        A.Settings:SelectTab("Marking"); A.Settings.bindButton:Fire("OnClick")
        A.Settings:Toggle(); eq(A.Bindings.capture:IsShown(), false)
        eq(next(M.bindings), nil)
    end)

    test("a rule editor fits the scaled settings window and gives back keyboard focus on dismissal", function()
        local s = A.Settings
        UIParent:SetSize(640, 480)
        s:OpenItemRoutes(2589)
        local scale = s.frame:GetEffectiveScale()
        assert(scale < 1 and s.frame:GetWidth() * scale <= 640 and s.frame:GetHeight() * scale <= 480)
        eq(s.ruleFrame:GetEffectiveScale(), scale); eq(s.ruleFrame:GetParent():IsVisible(), true)
        eq(s.ruleRecipient:HasFocus(), true)
        s.ruleRecipient:Fire("OnEscapePressed")
        eq(s.ruleFrame:GetParent():IsShown(), false); eq(s.ruleRecipient:HasFocus(), false)
        eq(s.panels["Item rules"]:IsVisible(), true)
        UIParent:SetSize(1280, 720); s.frame:Fire("OnEvent", "DISPLAY_SIZE_CHANGED")
        eq(s.frame:GetEffectiveScale(), 1)
    end)

    test("General leads with the usable shortcut and the selected click action", function()
        local s = A.Settings
        s:Toggle()
        eq(s.pageDetail:GetText(), "Shift + Right Click on a bag item to open its mark menu.")
        A.SetOption("mouseButton", "MiddleButton"); A.SetOption("modifier", "ALT"); A.SetOption("markingAction", "cycle")
        eq(s.pageDetail:GetText(), "Alt + Middle Click on a bag item to cycle its mark.")
        s.modeButton:Fire("OnClick")
        eq(s.pageDetail:GetText(), "Middle Click on a bag item to cycle its mark.")
        s.modeButton:Fire("OnClick"); A.SetOption("modifier", "NONE")
        eq(s.pageDetail:GetText(), "Middle Click on a bag item to cycle its mark.")
        assert(s.modeHint:GetText():find("already works without modifiers", 1, true))
        A.SetOption("modifier", "MODE"); s:SelectTab("Marking"); s:SelectTab("General")
        assert(s.pageDetail:GetText():find("Turn on marking mode, then use Middle Click", 1, true))
        M.combat = true; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
        assert(s.pageDetail:GetText():find("after combat", 1, true))
        A.SetOption("enabled", false); assert(s.pageDetail:GetText():find("Enable BagMarks", 1, true))
    end)

    test("mode footer explains on, off, disabled and combat states", function()
        A.Settings:Toggle()
        eq(A.Settings.modeButton:GetText(), "Turn marking mode on")
        assert(A.Settings.modeStatus:GetText():find("OFF", 1, true))
        A.Settings.modeButton:Fire("OnClick")
        assert(A.Settings.modeStatus:GetText():find("ON", 1, true))
        assert(A.Settings.modeHint:GetText():find("Right Click marks items without modifiers", 1, true))
        A.SetOption("mouseButton", "MiddleButton")
        assert(A.Settings.modeHint:GetText():find("Middle Click marks items", 1, true))
        A.SetOption("enabled", false)
        eq(A.Settings.modeButton.enabled, false)
        assert(A.Settings.modeHint:GetText():find("Enable BagMarks", 1, true))
        A.SetOption("enabled", true); M.combat = true
        A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
        assert(A.Settings.modeHint:GetText():find("combat", 1, true))
        A.Settings.tabs.Appearance:Fire("OnClick")
        eq(A.Settings.panels.Appearance:IsVisible(), true)
        A.Settings:Toggle(); eq(A.Settings.frame:IsShown(), false)
    end)

    test("mode badge tracks pointer scale and hides immediately when mode ends", function()
        M.item("Item-A", 0, 1); hover()
        M.cursorX, M.cursorY = 300, 200
        UIParent:SetScale(.8)
        A.ToggleMode()
        eq(A.Hover.badge:IsVisible(), true); eq(A.Hover.badge.mouse, false)
        eq(A.Hover.badge.point[4], 393); eq(A.Hover.badge.point[5], 232)
        M.cursorX = 400; A.Hover.driver:Fire("OnUpdate", .01)
        eq(A.Hover.badge.point[4], 518)
        UIParent:SetScale(1)
        A.ToggleMode()
        eq(A.Hover.driver:IsShown(), false); eq(A.Hover.badge:IsShown(), false)
    end)

    test("mode badge hides for nonitems, typing, cursor carry, targeting and combat", function()
        M.item("Item-A", 0, 1); local button = hover(); A.ToggleMode()
        M.mouseFoci = {}; A.Hover.driver:Fire("OnUpdate", .1)
        eq(A.Hover.badge:IsShown(), false)
        M.mouseFoci = { button }; A.Hover:Refresh(); eq(A.Hover.badge:IsShown(), true)
        M.keyboardFocus = {}; A.Hover.driver:Fire("OnUpdate", .1); eq(A.Hover.badge:IsShown(), false)
        M.keyboardFocus = nil; M.cursor = { item = {} }; A.Hover:Refresh(); eq(A.Hover.badge:IsShown(), false)
        M.cursor = nil; M.targeting = true; A.Hover:Refresh(); eq(A.Hover.badge:IsShown(), false)
        M.targeting = false; A.Hover:Refresh(); eq(A.Hover.badge:IsShown(), true)
        M.ctrl = true; A.eventFrame:Fire("OnEvent", "MODIFIER_STATE_CHANGED")
        eq(A.Hover.badge:IsShown(), false)
        M.ctrl = false; A.eventFrame:Fire("OnEvent", "MODIFIER_STATE_CHANGED")
        eq(A.Hover.badge:IsShown(), true)
        M.combat = true; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
        eq(A.Hover.driver:IsShown(), false); eq(A.Hover.badge:IsShown(), false)
        M.combat = false; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_ENABLED"); M.tick(0)
        eq(A.Hover.driver:IsShown(), false)
    end)

    test("mode badge does not poll item identities while mode is off", function()
        M.item("Item-A", 0, 1); hover()
        A.Hover:Refresh()
        local reads = M.reads
        A.Hover.driver:Fire("OnUpdate", 1)
        eq(A.Hover.driver:IsShown(), false); eq(M.reads, reads)
    end)
end
