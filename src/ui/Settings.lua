-- Settings, bag menus and the Blizzard launcher all open this same window.
local _, A = ...
local UI = A.UI
local S = { width = 654, tabs = {}, panels = {}, checks = {} }
A.Settings = S
local windowWidth, windowHeight = 886, 660

local function generalDetail()
    if A.readOnly then return "Your saved settings belong to a newer version of BagMarks." end
    if not A.db.enabled then return "Enable BagMarks below to start marking items." end
    if not A.AnyFeatureEnabled() then return "Choose a mark below to start using it in your bags." end
    if not A.IsEnabled() then return "Item marking is currently unavailable." end
    local shortcut = A.Interaction:Shortcut()
    if A.db.modifier == "MODE" and not A.mode then
        if A.InCombat() then return "You can turn on marking mode after combat." end
        shortcut = "Turn on marking mode, then use " .. shortcut
    end
    local action = A.db.markingAction == "menu" and "open its mark menu." or "cycle its mark."
    return shortcut .. " on a bag item to " .. action
end

local function rulesDetail()
    if not A.db.rememberItemTypes then
        local detail = "Future marks are paused. Turn on Apply saved item rules in General."
        if A.IsFeatureEnabled("mail") then detail = detail .. "\nRecipients still apply to items you mark for mail." end
        return detail
    end
    return "Rules are checked from the top, and the first turned-on rule that matches an item decides. Use the arrows to reorder."
end

local function mailDetail()
    if not A.IsFeatureEnabled("mail") then return "Choose who receives items marked Disenchant, Auction House or Bank Character." end
    return "Choose who receives your marked items. Review each letter at the mailbox."
end

local pages = {
    { "Overview", "See what leaves your bags, where it goes and what stays behind.", "CreateOverview", "Inventory" },
    { "Review", "Save repeat decisions as character rules or review items that have been sitting in your bags.", "CreateReview" },
    { "Stock", "Set a quantity to keep in your bags. Mail can fill shortages on your other characters.", "CreateStock" },
    { "Item rules", rulesDetail, "CreateRuleList", "Automation" },
    { "Mail", mailDetail, "CreateMailPanel" },
    { "Professions", "Route new materials to the characters who craft with them.", "CreateProfessions" },
    { "Safeguards", "Decide which Junk stacks need your approval before a merchant sale.", "CreateSafeguards" },
    { "General", generalDetail, "CreateGeneral", "Settings" },
    { "Marking", "Choose how to mark an item with your mouse or keyboard.", "CreateMarking" },
    { "Appearance", "Choose how marks appear in your bags and bank.", "CreateAppearance" },
    { "Backup", function()
        if A.readOnly then return "Your saved settings belong to a newer version of BagMarks." end
        return "Save settings, item rules, mail recipients and stock targets as text, or restore a backup."
    end, "CreateBackup" },
}

local function optionValue(key)
    return A.db[key]
end

local function checkbox(parent, key, label, x, y, width, getValue, setValue)
    local button = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    button:SetSize(25, 25)
    button:SetPoint("TOPLEFT", x, y)
    button:SetHitRectInsets(0, 25 - width, 0, 0)
    button.Text:ClearAllPoints()
    button.Text:SetPoint("LEFT", button, "RIGHT", 2, 0)
    button.Text:SetText(label)
    button.Text:SetFontObject("GameFontHighlight")
    button.key, button.getValue = key, getValue
    button:SetScript("OnClick", function()
        if not A.readOnly then setValue(key, button:GetChecked() == true) end
    end)
    return button
end

local function paintCheck(check)
    check:SetChecked(check.getValue(check.key))
    check:SetEnabled(not A.readOnly)
end

function S:Check(parent, key, label, x, y, width, getValue, setValue)
    local button = checkbox(parent, key, label, x, y, width, getValue or optionValue, setValue or A.SetOption)
    self.checks[key] = button
    return button
end

local featureDetails = {
    locked = "Guard a stack against accidental sale or transfer.",
    junk = "Sell marked stacks at a merchant.",
    mail = "Prepare marked stacks for the right recipient.",
    disenchant = "Set gear aside or mail it to your enchanter.",
    auction = "Keep items to sell, or mail them to your auction alt.",
    bank = "Deposit in this character's own bank. Nothing is mailed.",
    bankAlt = "Mail to the character who stores your items.",
}

local featureRow = 26

-- The same controls work in Blizzard Settings and the bag-side window.
-- Returns the checks and the y offset just below them.
local function createFeatures(parent, x, y, w)
    local checks = {}
    checks.enabled = checkbox(parent, "enabled", "Enable BagMarks", x, y, w, optionValue, A.SetOption)
    UI.Label(parent, "Item marks", x + 4, y - 42, "GameFontNormal")
    for i, state in ipairs(A.markOrder) do
        local rowY = y - 61 - (i - 1) * featureRow
        checks[state] = checkbox(parent, state, A.states[state], x, rowY, w, A.IsFeatureEnabled, A.SetFeatureEnabled)
        UI.Label(parent, featureDetails[state], x + 131, rowY - 6, "GameFontHighlightSmall")
    end
    local noteY = y - 63 - #A.markOrder * featureRow
    UI.Label(parent, "Turning off a mark pauses it and keeps your saved choices.", x + 4, noteY, "GameFontHighlightSmall")
    return checks, noteY - 14
end

function S:CreateGeneral(panel)
    local w = self.width
    local checks, bottom = createFeatures(panel, 0, 0, w)
    self.featureChecks = checks
    -- The automation section must end above the marking mode footer, which
    -- starts 436 below the top of the page.
    local automation = CreateFrame("Frame", nil, panel)
    automation:SetPoint("TOPLEFT", 0, bottom - 12)
    automation:SetSize(w, 128)
    self.automation = automation
    UI.Line(automation, 0, 0, w)
    UI.Label(automation, "Automation", 4, -12, "GameFontNormal")
    local remember = self:Check(automation, "rememberItemTypes", "Apply saved item rules", 0, -30, w - 142)
    UI.Tip(remember, "Apply saved item rules", "Rules apply to all your characters or to one. Turn this off to pause their marks everywhere. Mail recipients in rules keep working.")
    local hint = UI.Label(automation, "Choose Item rule in an item's menu to save a rule.", 26, -57, "GameFontHighlightSmall")
    hint:SetWidth(w - 34)
    UI.Button(automation, "View item rules", 120, w - 120, -30, function() self:OpenItemRoutes() end)
    local sell = self:Check(automation, "autoSellJunk", "Automatically sell marked junk", 0, -76, w - 142)
    self.guardLink = UI.Button(automation, "Safeguards", 120, w - 120, -75, function() self:SelectTab("Safeguards") end)
    UI.Tip(sell, "Automatically sell marked junk", "Sell eligible Junk when the merchant opens. Use /bm stop to interrupt a sale or /bm sell to review held Junk.")
    local deposit = self:Check(automation, "autoDepositBank", "Automatically deposit Player Bank items", 0, -102, w)
    UI.Tip(deposit, "Automatically deposit Player Bank items", "Move Player Bank stacks into this character's own bank when it opens. Bank Character stacks go by mail instead. Use /bm stop to interrupt or /bm deposit to retry.")
end

function S:CreateMarking(panel)
    local w = self.width
    local mouse = UI.Panel(panel, 0, 0, w, 158)
    UI.Label(mouse, "Mouse shortcut", 14, -11, "GameFontNormal")
    local function choice(key, label, y, options)
        UI.Label(mouse, label, 14, y - 5)
        local button = UI.MenuButton(mouse, "", w - 218, 204, y, function(owner)
            MenuUtil.CreateContextMenu(owner, function(_, root)
                for _, option in ipairs(options) do
                    local value = option[1]
                    root:CreateRadio(option[2], function() return A.db[key] == value end, function() A.SetOption(key, value) end)
                end
            end)
        end)
        return button
    end
    self.modifier = choice("modifier", "Modifier keys", -31, A.Interaction.modifiers)
    self.mouseButton = choice("mouseButton", "Mouse button", -60, A.Interaction.buttons)
    self.markingAction = choice("markingAction", "Click action", -89, A.Interaction.actions)
    UI.Tip(self.modifier, "Modifier keys", "Marking Mode only reserves the mouse button while the mode is on.")
    UI.Tip(self.markingAction, "Click action", "Cycle through your enabled marks or choose one from a menu. The Mark hovered item key does the same.")
    self.interactionHint = UI.Label(mouse, "", 14, -128, "GameFontHighlightSmall")
    self.interactionHint:SetWidth(w - 208)
    self.interactionHint:SetJustifyH("LEFT")
    self.mouseDefaults = UI.Button(mouse, "Reset mouse shortcut", 166, w - 180, -121, function()
        if A.readOnly then return end
        A.db.modifier, A.db.mouseButton, A.db.markingAction = A.defaults.modifier, A.defaults.mouseButton, A.defaults.markingAction
        A.Refresh()
    end)
    UI.Tip(self.mouseDefaults, "Reset mouse shortcut", "Use " .. A.Interaction:Shortcut(A.defaults)
        .. " to open the mark menu. Keeps your keyboard shortcuts and other settings.")
    local keys = UI.Panel(panel, 0, -171, w, 175)
    UI.Label(keys, "Keyboard shortcut", 14, -15, "GameFontNormal")
    self.bindingChoice = UI.MenuButton(keys, "", w - 218, 204, -9, function(owner)
        A.Bindings:StopCapture()
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for _, option in ipairs({ { A.Bindings.action, "Toggle marking mode" }, { A.Bindings.hoverAction, "Mark hovered item" } }) do
                local action = option[1]
                root:CreateRadio(option[2], function() return self.bindingAction == action end,
                    function() self.bindingAction = action; self:Refresh() end)
            end
        end)
    end)
    self.binding = UI.Label(keys, "", 14, -48)
    self.bindButton = UI.Button(keys, "Set Key", 114, 14, -73, function() A.Bindings:StartCapture(self.bindingAction) end)
    self.clearButton = UI.Button(keys, "Clear", 86, 138, -73, function()
        A.Bindings:StopCapture()
        local ok, message = A.Bindings:Apply({}, false, self.bindingAction)
        if not ok then self:SetBindingMessage(message) end
    end)
    self.restoreButton = UI.Button(keys, "Restore", 86, 234, -73, function()
        A.Bindings:StopCapture()
        local ok, message = A.Bindings:Restore(self.bindingAction)
        if not ok then self:SetBindingMessage(message) end
    end)
    UI.Tip(self.restoreButton, "Restore shortcut", "Restore the shortcut from before your last change in this session.")
    self.bindingMessage = UI.Label(keys, "", 14, -113, "GameFontHighlightSmall")
    self.bindingMessage:SetWidth(w - 28)
end

local previewItems = {
    { "locked", "Locked", "INV_Sword_04" }, { "junk", "Junk", "INV_Misc_Bone_01" },
    { "mail", "Mail", "INV_Fabric_Linen_01" }, { "disenchant", "DE", "INV_Staff_13" }, { "auction", "AH", "INV_Misc_Coin_01" },
    { "bank", "Player\nbank", "INV_Misc_Bag_10" }, { "bankAlt", "Bank\ncharacter", "INV_Misc_Bag_08" },
}

function S:CreateAppearance(panel)
    local w = self.width
    local display = UI.Panel(panel, 0, 0, w, 110)
    self:Check(display, "overlays", "Show item icons", 10, -6, w - 20)
    UI.Line(display, 14, -37, w - 28)
    self:Check(display, "tooltips", "Show tooltip labels", 10, -41, w - 20)
    UI.Line(display, 14, -71, w - 28)
    self:Check(display, "minimap", "Show minimap button", 10, -74, w - 20)
    local preview = UI.Panel(panel, 0, -125, w, 108)
    UI.Label(preview, "Mark size", 14, -12, "GameFontNormal")
    self.sizeButtons, self.previewMarks = {}, {}
    for i, option in ipairs(A.IconSizes) do
        local size = option[1]
        local button = UI.Button(preview, ({ "Small", "Medium", "Full icon" })[i], 86, 14 + (i - 1) * 92, -34, function() A.SetOption("iconSize", size) end)
        UI.Tip(button, option[2], "Preview the size of each mark on a bag item.")
        self.sizeButtons[size] = button
    end
    UI.Label(preview, "Position", 14, -77, "GameFontNormal")
    self.positionChoice = UI.MenuButton(preview, "", 186, 98, -71, function(owner)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for _, option in ipairs(A.IconPositions) do
                local position = option[1]
                root:CreateRadio(option[2], function() return A.db.iconPosition == position end,
                    function() A.SetOption("iconPosition", position) end)
            end
        end)
    end)
    UI.Tip(self.positionChoice, "Position", "Choose the corner, or the center, where small and medium marks appear on an item.")
    UI.Line(preview, 291, -12, 1, 84)
    for i, item in ipairs(previewItems) do
        local frame = UI.Panel(preview, 303 + (i - 1) * 50, -20, 38, 38, "field")
        local artwork = frame:CreateTexture(nil, "ARTWORK")
        artwork:SetTexture("Interface\\Icons\\" .. item[3])
        artwork:SetPoint("TOPLEFT", 1, -1)
        artwork:SetSize(36, 36)
        local mark = frame:CreateTexture(nil, "OVERLAY")
        self.previewMarks[item[1]] = mark
        local label = UI.Label(frame, item[2], -6, -48, "GameFontHighlightSmall")
        label:SetWidth(50)
        label:SetJustifyH("CENTER")
    end
    UI.Label(panel, "Icon theme", 4, -248, "GameFontNormal")
    self.themeButtons = {}
    local gap = 10
    local buttonWidth = (w - 2 * gap) / 3
    for i, theme in ipairs(A.themeOrder) do
        local column, row = (i - 1) % 3, math.floor((i - 1) / 3)
        local button = UI.Button(panel, theme, buttonWidth, column * (buttonWidth + gap), -270 - row * 43,
            function() A.SetOption("theme", theme) end)
        button:SetHeight(37)
        local label = button:GetFontString()
        label:ClearAllPoints()
        label:SetPoint("LEFT", 10, 0)
        label:SetJustifyH("LEFT")
        label:SetWidth(buttonWidth - 138)
        button.indicator = UI.Line(button, 3, -8, 3, 21, "accent")
        for j, item in ipairs(previewItems) do
            local icon = button:CreateTexture(nil, "OVERLAY")
            icon:SetSize(16, 16)
            icon:SetPoint("RIGHT", -7 - (#previewItems - j) * 17, 0)
            A.PaintIcon(icon, item[1], theme)
        end
        self.themeButtons[theme] = button
    end
    self.iconSizeNote = UI.Label(panel, "", 4, -450, "GameFontHighlightSmall")
    self.iconSizeNote:SetWidth(w - 8)
end

function S:Create()
    if self.frame then return end
    local f = UI.Window("BagMarksSettings", "BagMarks " .. A.version, windowWidth, windowHeight)
    self.frame, self.bindingAction = f, A.Bindings.action
    local surface = f:CreateTexture(nil, "BACKGROUND", nil, 7)
    surface:SetColorTexture(unpack(UI.colors.window))
    surface:SetPoint("TOPLEFT", 8, -29)
    surface:SetSize(windowWidth - 16, windowHeight - 38)
    local rail = UI.Panel(f, 8, -29, 176, windowHeight - 38, "rail")
    self.rail = rail
    UI.Icon(rail, "Interface\\AddOns\\" .. A.name .. "\\Media\\BagMarks.tga", 14, -11, 31)
    self.character = UI.Caption(rail, "", 52, -10, 116, "GameFontNormal", "text")
    self.activity = UI.Caption(rail, "", 52, -27, 116, "GameFontHighlightSmall", "mint")
    UI.Line(rail, 14, -54, 148)
    for i, entry in ipairs(pages) do
        local name = entry[1]
        local tab = UI.ListButton(rail, name, 160, 8, -19 - (i - 1) * 38, function() self:SelectTab(name) end)
        tab:SetHeight(32)
        local selection = tab:CreateTexture(nil, "BACKGROUND")
        selection:SetAllPoints(tab)
        selection:SetColorTexture(unpack(UI.colors.active))
        tab.selection = selection
        tab.navIcon = UI.Icon(tab, nil, 10, -7, 18)
        UI.Glyph(tab.navIcon, i)
        if entry[4] then tab.section = UI.Label(rail, entry[4]:upper(), 0, 0, "GameFontHighlightSmall") end
        local caption = tab:GetFontString()
        caption:ClearAllPoints()
        caption:SetPoint("LEFT", 37, 0)
        tab.indicator = UI.Line(tab, 0, -7, 3, 18, "accent")
        if name == "Review" then self.reviewBadge = UI.Caption(tab, "", 115, -7, 34, "GameFontNormal", "accent", "RIGHT") end
        self.tabs[name] = tab
        local panel = CreateFrame("Frame", nil, f)
        panel.detail, panel.build = entry[2], entry[3]
        panel:Hide()
        panel:SetPoint("TOPLEFT", 208, -121)
        panel:SetSize(self.width, 516)
        self.panels[name] = panel
    end
    UI.Line(rail, 14, -563, 148)
    UI.Button(rail, "Diagnostics", 148, 14, -579, function() A.Diagnostics:Open() end)
    self.pageTitle = UI.Label(f, "", 208, -47, "GameFontNormalLarge")
    self.pageDetail = UI.Label(f, "", 208, -74, "GameFontHighlightSmall")
    self.pageDetail:SetWidth(self.width)
    UI.Line(f, 208, -105, self.width)
    UI.Line(f, 208, -105, 54, 1, "brass")
    local footer = UI.Panel(f, 208, -557, self.width, 79)
    self.modeFooter = footer
    self.modeStatus = UI.Label(footer, "", 14, -12, "GameFontNormal")
    self.modeHint = UI.Label(footer, "", 14, -38, "GameFontHighlightSmall")
    self.modeHint:SetWidth(self.width - 180)
    self.modeButton = UI.Button(footer, "", 154, self.width - 168, -26, function() A.ToggleMode() end)
    f:HookScript("OnShow", function()
        self:SelectTab(self.selectedTab or (A.IsEnabled() and "Overview" or "General"))
    end)
    f:HookScript("OnHide", function()
        local field = self:EditingRecipient()
        if field then field:ClearFocus() end
        if self.ruleSearch then self.ruleSearch:ClearFocus() end
        if self.ruleFrame then self.ruleFrame:Hide() end
        self:LeaveInventoryPage()
        A.Bindings:StopCapture()
    end)
end

function S:SelectTab(name)
    self:Create()
    if name == "Mail" and not A.MailFeaturesEnabled() or name == "Item rules" and not A.AnyFeatureEnabled() then
        name = "General"
    end
    local panel = self.panels[name]
    if not panel then return end
    local previous = self.selectedTab
    self.selectedTab = name
    if previous ~= name then
        self:LeaveInventoryPage()
        local field = self:EditingRecipient()
        if field then field:ClearFocus() end
        if previous == "Item rules" then
            self.ruleSearch:ClearFocus()
            if self.ruleFrame then self.ruleFrame:Hide() end
        elseif previous == "Mail" then self:ShowMailRecipes(false)
        elseif previous == "Marking" then A.Bindings:StopCapture() end
    end
    if name == "Overview" or name == "Stock" or name == "Review" then
        self.requestedRuleItems = self.requestedRuleItems or {}
        if not A.Operations.job and A.CanAct() then A.Store:RefreshInventory() end
    end
    if panel.build then
        self[panel.build](self, panel)
        panel.build = nil
    end
    for _, page in ipairs(pages) do
        local active = page[1] == name
        self.panels[page[1]]:SetShown(active)
        UI.Select(self.tabs[page[1]], active)
    end
    self.pageTitle:SetText(name)
    self.modeFooter:SetShown(name == "General" or name == "Marking")
    if name == "Item rules" then self:RefreshRules() end
    self:Refresh()
end

function S:RefreshPageDetail()
    local panel = self.panels[self.selectedTab]
    if panel then
        self.pageDetail:SetText(type(panel.detail) == "function" and panel.detail() or panel.detail)
    end
end

function S:SetBindingMessage(message)
    if self.bindingMessage then self.bindingMessage:SetText(message) end
end

function S:RefreshMarking()
    self.modifier:SetText(A.Interaction.modifierLabels[A.db.modifier])
    self.mouseButton:SetText(A.Interaction.buttonLabels[A.db.mouseButton])
    self.markingAction:SetText(A.Interaction.actionLabels[A.db.markingAction])
    local menuEnabled = not A.readOnly and MenuUtil and MenuUtil.CreateContextMenu and true or false
    for _, button in ipairs({ self.modifier, self.mouseButton, self.markingAction, self.bindingChoice }) do button:SetEnabled(menuEnabled) end
    self.interactionHint:SetText(A.Interaction:Hint())
    self.mouseDefaults:SetEnabled(not A.readOnly and (A.db.modifier ~= A.defaults.modifier
        or A.db.mouseButton ~= A.defaults.mouseButton or A.db.markingAction ~= A.defaults.markingAction))
    local hovering = self.bindingAction == A.Bindings.hoverAction
    self.bindingChoice:SetText(hovering and "Mark hovered item" or "Toggle marking mode")
    self.binding:SetText("Assigned key: " .. A.Bindings:Text(self.bindingAction))
    local bindingAllowed = not A.InCombat()
    self.bindButton:SetEnabled(bindingAllowed)
    self.clearButton:SetEnabled(bindingAllowed)
    self.restoreButton:SetEnabled(bindingAllowed)
    if not A.Bindings.capture or not A.Bindings.capture:IsShown() then
        self:SetBindingMessage(bindingAllowed and (hovering
            and "Point at an item in any bag window and press the key to " .. (A.db.markingAction == "menu" and "open its mark menu." or "cycle its mark.")
                .. "\nChoose a free key or move its existing binding in WoW settings."
            or "Press the assigned key to turn marking mode on or off.")
            or "Keybinding changes are available after combat.")
    end
end

function S:RefreshAppearance()
    local size, theme = A.MarkSize(), A.db.theme
    local fullSize = A.Themes[theme].fullSize
    for choice, button in pairs(self.sizeButtons) do
        UI.Select(button, choice == size)
        button:SetEnabled(not A.readOnly and not fullSize)
    end
    for name, button in pairs(self.themeButtons) do
        UI.Select(button, name == theme)
        button:SetEnabled(not A.readOnly)
    end
    local position = A.db.iconPosition
    self.positionChoice:SetText(A.iconPositionLabels[position])
    self.positionChoice:SetEnabled(not A.readOnly and size ~= "full" and MenuUtil and MenuUtil.CreateContextMenu and true or false)
    if self.previewSize ~= size or self.previewTheme ~= theme or self.previewPosition ~= position then
        local side = size == "full" and 36 or size == "medium" and A.MediumMarkSize(36) or 14
        for state, mark in pairs(self.previewMarks) do
            mark:ClearAllPoints()
            if size == "full" then mark:SetPoint("TOPLEFT", 1, -1)
            else A.PlaceIcon(mark, mark:GetParent(), size == "corner" and 3 or 1) end
            mark:SetSize(side, side)
            mark:SetAlpha(A.MarkAlpha(size, theme))
            A.PaintIcon(mark, state)
        end
        self.previewSize, self.previewTheme, self.previewPosition = size, theme, position
    end
    local note = fullSize and "Border outlines the full item icon." or size == "full" and "Full marks cover the whole item icon." or ""
    if A.InCombat() then
        note = (note ~= "" and note .. " " or "") .. "Bag and bank size and position changes apply when combat ends."
    end
    self.iconSizeNote:SetText(note)
end

function S:RefreshMode()
    self.modeStatus:SetText("Marking mode  " .. (A.mode and "ON" or "OFF"))
    local hint
    if not A.db.enabled then hint = "Enable BagMarks in General to start marking items."
    elseif not A.AnyFeatureEnabled() then hint = "Choose a mark in General to start marking items."
    elseif not A.IsEnabled() then hint = "Item marking is currently unavailable."
    elseif A.InCombat() then hint = A.db.modifier == "MODE" and "Marking mode is available after combat." or "Use your marking shortcut during combat."
    elseif A.mode then hint = A.Interaction.buttonLabels[A.db.mouseButton] .. " marks items without modifiers."
    elseif A.db.modifier == "NONE" then hint = "Your mouse shortcut already works without modifiers."
    else hint = "Turn on marking mode to use " .. A.Interaction.buttonLabels[A.db.mouseButton] .. " alone." end
    self.modeHint:SetText(hint)
    self.modeButton:SetText(A.mode and "Turn marking mode off" or "Turn marking mode on")
    self.modeButton:SetEnabled(A.CanAct() and true or false)
end

function S:Refresh()
    if self.nativePanel and self.nativePanel:IsVisible() and self.nativeChecks then
        for _, check in pairs(self.nativeChecks) do paintCheck(check) end
        self.nativeHint:SetText(generalDetail())
    end
    if not self.frame or not self.frame:IsVisible() then return end
    if not self.selectedTab or self.panels[self.selectedTab].build then return end
    local mail = A.MailFeaturesEnabled()
    local rules = A.AnyFeatureEnabled() and true or false
    local regular, junk = A.IsFeatureEnabled("mail"), A.IsFeatureEnabled("junk")
    if mail ~= self.showMail or rules ~= self.showRules or regular ~= self.showProfessions or junk ~= self.showGuards then
        self.showMail, self.showRules, self.showProfessions, self.showGuards = mail, rules, regular, junk
        local y = -66
        for _, page in ipairs(pages) do
            local name = page[1]
            local visible = (name ~= "Mail" or mail) and (name ~= "Item rules" or rules)
                and (name ~= "Professions" or regular) and (name ~= "Safeguards" or junk)
                and (rules or (name ~= "Overview" and name ~= "Review" and name ~= "Stock"))
            local tab = self.tabs[name]
            tab:SetShown(visible)
            if tab.section then
                tab.section:SetShown(visible)
                tab.section:ClearAllPoints()
                tab.section:SetPoint("TOPLEFT", 17, y)
                if visible then y = y - 20 end
            end
            if visible then
                tab:ClearAllPoints()
                tab:SetPoint("TOPLEFT", 8, y)
                y = y - 34
                if name == "Stock" or name == "Safeguards" then y = y - 10 end
            end
        end
    end
    if not self.tabs[self.selectedTab]:IsShown() then return self:SelectTab("General") end
    local suggestions = self:RefreshIdentity()
    self:RefreshPageDetail()
    if self.selectedTab == "General" then
        for _, check in pairs(self.featureChecks) do paintCheck(check) end
        self.automation:SetShown(rules)
        local sell, deposit = self.checks.autoSellJunk, self.checks.autoDepositBank
        sell:SetShown(A.IsFeatureEnabled("junk"))
        self.guardLink:SetShown(A.IsFeatureEnabled("junk"))
        deposit:SetShown(A.IsFeatureEnabled("bank"))
        -- Without Junk, the deposit option takes the sell option's row.
        deposit:ClearAllPoints()
        deposit:SetPoint("TOPLEFT", 0, sell:IsShown() and -102 or -76)
        self:RefreshMode()
    elseif self.selectedTab == "Marking" then
        self:RefreshMarking()
        self:RefreshMode()
    elseif self.selectedTab == "Appearance" then self:RefreshAppearance()
    elseif self.selectedTab == "Mail" then self:RefreshRecipient()
    elseif self.selectedTab == "Backup" then self:RefreshBackup()
    elseif self.selectedTab == "Overview" then self:RefreshOverview()
    elseif self.selectedTab == "Stock" then self:RefreshStock()
    elseif self.selectedTab == "Review" then self:RefreshReview(suggestions)
    elseif self.selectedTab == "Professions" then self:RefreshProfessions()
    elseif self.selectedTab == "Safeguards" then self:RefreshSafeguards()
    elseif self.ruleFrame and self.ruleFrame:IsVisible() then self:RefreshRuleEditor() end
    for _, check in pairs(self.checks) do
        if check:IsVisible() then paintCheck(check) end
    end
end

function S:Toggle()
    self:Create()
    self.frame:SetShown(not self.frame:IsShown())
end

function S:RegisterCategory()
    if self.category or not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return end
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    self.nativePanel = panel
    panel:SetScript("OnShow", function()
        if not self.nativeChecks then
            UI.Label(panel, "BagMarks", 20, -20, "GameFontNormalLarge")
            self.nativeHint = UI.Label(panel, "", 20, -53)
            local checks, bottom = createFeatures(panel, 16, -92, 490)
            self.nativeChecks = checks
            UI.Button(panel, "Open BagMarks settings", 196, 20, bottom - 8, function()
                self:Create()
                self.frame:Show()
                self.frame:Raise()
            end)
        end
        self:Refresh()
    end)
    self.category = Settings.RegisterCanvasLayoutCategory(panel, "BagMarks")
    Settings.RegisterAddOnCategory(self.category)
end
