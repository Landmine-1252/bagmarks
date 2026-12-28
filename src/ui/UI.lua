-- Shared window and control styles, a reusable confirmation dialog, and item
-- menus. Menu callbacks carry GUIDs so delayed choices survive slot movement.
local _, A = ...
A.UI = {}
local UI = A.UI
local colors = {
    window = { .065, .084, .105 }, rail = { .047, .061, .078 }, panel = { .098, .125, .151 },
    field = { .039, .053, .07 }, edge = { .235, .26, .281 }, accent = { 1, .806, .407 },
    text = { .972, .96, .922 }, muted = { .723, .76, .793 }, bronze = { .59, .447, .235 },
    brass = { .82, .632, .33 }, active = { .234, .182, .116 }, row = { .084, .108, .132 },
    mint = { .42, .866, .733 }, sky = { .518, .8, 1 }, warning = { 1, .674, .405 },
    button = { .147, .18, .215 }, buttonEdge = { .335, .373, .4 }, hover = { .201, .244, .276 },
    primary = { .423, .167, .09 }, primaryHover = { .553, .224, .127 }, disabled = { .53, .57, .6 },
}
UI.colors = colors
local white = "Interface\\Buttons\\WHITE8X8"
local backdrop = { bgFile = white, edgeFile = white, edgeSize = 1 }

function UI.Skin(frame, surface, edge)
    frame:SetBackdrop(backdrop)
    frame:SetBackdropColor(unpack(colors[surface]))
    frame:SetBackdropBorderColor(unpack(colors[edge or "edge"]))
end

function UI.Panel(parent, x, y, width, height, surface)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetSize(width, height)
    panel:SetPoint("TOPLEFT", x, y)
    UI.Skin(panel, surface or "panel")
    return panel
end

function UI.Line(parent, x, y, width, height, color)
    local texture = parent:CreateTexture(nil, "ARTWORK")
    texture:SetColorTexture(unpack(colors[color or "edge"]))
    texture:SetPoint("TOPLEFT", x, y)
    texture:SetSize(width, height or 1)
    return texture
end

function UI.Label(parent, text, x, y, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    if font == "GameFontHighlightSmall" then label:SetTextColor(unpack(colors.muted)) end
    if font == "GameFontNormal" or font == "GameFontNormalLarge" then label:SetTextColor(unpack(colors.accent)) end
    label:SetJustifyH("LEFT")
    return label
end

-- A single baseline with a hard right edge. The full value is also in the
-- row tooltip, so long item, character and realm names never displace actions.
function UI.Caption(parent, text, x, y, width, font, color, align)
    local label = UI.Label(parent, text, x, y, font)
    label:SetSize(width, font == "GameFontNormalLarge" and 23 or 17)
    label:SetWordWrap(false)
    label:SetJustifyH(align or "LEFT")
    label:SetJustifyV("MIDDLE")
    if color then label:SetTextColor(unpack(colors[color])) end
    return label
end

function UI.Icon(parent, path, x, y, side)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(side, side)
    icon:SetPoint("TOPLEFT", x, y)
    icon:SetTexture(path)
    icon:SetTexCoord(.075, .925, .075, .925)
    return icon
end

-- The first eleven tiles follow the sidebar order in Settings.lua.
local controls = { account = 12, character = 13, up = 14, down = 15, warning = 16 }
function UI.Glyph(texture, name, color)
    local index = (controls[name] or name) - 1
    local u, v = index % 4 / 4, math.floor(index / 4) / 4
    texture:SetTexture("Interface\\AddOns\\" .. A.name .. "\\Media\\Navigation.tga")
    texture:SetTexCoord(u, u + .25, v, v + .25)
    texture:SetVertexColor(unpack(colors[color or "muted"]))
end

-- Draw brass selection and a faint bevel over the stone surface, keeping
-- the native game fonts. Avoid a locked hover highlight on selected buttons.
local function paintButton(button)
    local enabled, hover = button:IsEnabled(), button.over
    local active = button.selected
    local base, edge = "button", "buttonEdge"
    local ink = "text"
    if not enabled then base, edge, ink = "row", "edge", "disabled"
    elseif button.down then base, edge, ink = "field", "brass", "accent"
    elseif button.primary then base, edge, ink = hover and "primaryHover" or "primary", "brass", "accent"
    elseif active then base, edge, ink = "active", "bronze", "accent"
    elseif hover then base, edge = "hover", "brass" end
    button:SetBackdropColor(unpack(colors[base]))
    button:SetBackdropBorderColor(unpack(colors[edge]))
    button:GetFontString():SetTextColor(unpack(colors[ink]))
    button.bevel:SetShown(enabled and not button.down)
end

function UI.Primary(button)
    button.primary = true
    paintButton(button)
    return button
end

function UI.Select(button, selected)
    button.selected = selected
    if button.bevel then paintButton(button)
    elseif button.selection then button.selection:SetShown(selected)
    elseif selected then button:LockHighlight() else button:UnlockHighlight() end
    if button.navIcon then
        button.navIcon:SetVertexColor(unpack(selected and colors.accent or colors.muted))
        button:GetFontString():SetTextColor(unpack(selected and colors.accent or colors.text))
    end
    if button.indicator then button.indicator:SetShown(selected) end
end

function UI.Button(parent, text, width, x, y, callback)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, 26)
    button:SetPoint("TOPLEFT", x, y)
    button:SetBackdrop(backdrop)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("CENTER")
    label:SetSize(width - 8, 18)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    button:SetFontString(label)
    button:SetText(text)
    local bevel = button:CreateTexture(nil, "BORDER")
    bevel:SetPoint("TOPLEFT", 1, -1)
    bevel:SetPoint("BOTTOMRIGHT", -1, 1)
    bevel:SetColorTexture(1, 1, 1, 1)
    bevel:SetGradient("VERTICAL", CreateColor(0, 0, 0, .12), CreateColor(1, .925, .78, .065))
    button.bevel = bevel
    button:HookScript("OnEnter", function(self) self.over = true; paintButton(self) end)
    button:HookScript("OnMouseDown", function(self) self.down = true; paintButton(self) end)
    button:HookScript("OnMouseUp", function(self) self.down = nil; paintButton(self) end)
    local function reset(self) self.over, self.down = nil, nil; paintButton(self) end
    for _, event in ipairs({ "OnDisable", "OnEnable", "OnLeave", "OnHide" }) do button:HookScript(event, reset) end
    button:SetScript("OnClick", callback)
    paintButton(button)
    return button
end

function UI.ListButton(parent, text, width, x, y, callback)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", x, y)
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    if text ~= "" then
        local caption = UI.Label(button, text, 12, -8)
        button:SetFontString(caption)
        button:SetText(text)
    end
    button:SetScript("OnClick", callback)
    return button
end

function UI.Input(parent, x, y, width, hint)
    local field = CreateFrame("EditBox", nil, parent, "InputBoxInstructionsTemplate")
    field:SetSize(width, 26)
    field:SetPoint("TOPLEFT", x, y)
    field:SetFontObject("ChatFontNormal")
    field:SetTextInsets(7, 7, 0, 0)
    field:SetAutoFocus(false)
    field.Instructions:ClearAllPoints()
    field.Instructions:SetPoint("LEFT", 7, 0)
    field.Instructions:SetSize(width - 14, 18)
    field.Instructions:SetWordWrap(false)
    field.Instructions:SetJustifyH("LEFT")
    field.Instructions:SetTextColor(unpack(colors.muted))
    field.Instructions:SetText(hint or "")
    -- The placeholder hides whenever the field has text, including text set by
    -- BagMarks. Callers must use HookScript for the scripts below: SetScript
    -- removes earlier hooks, which would leave the placeholder over the text.
    local function placeholder()
        field.Instructions:SetShown(field:GetText() == "" and not field:HasFocus())
    end
    field:HookScript("OnTextChanged", placeholder)
    field:HookScript("OnEditFocusGained", placeholder)
    field:HookScript("OnEditFocusLost", placeholder)
    -- Text can be set while a window is hidden. Check again when it opens.
    field:HookScript("OnShow", placeholder)
    return field
end

function UI.MenuButton(parent, text, width, x, y, callback)
    local button = UI.Button(parent, text, width, x, y, callback)
    local label = button:GetFontString()
    label:ClearAllPoints()
    label:SetPoint("LEFT", 10, 0)
    label:SetSize(width - 29, 18)
    label:SetJustifyH("LEFT")
    local caret = button:CreateTexture(nil, "ARTWORK")
    caret:SetSize(15, 15)
    caret:SetPoint("RIGHT", -7, 0)
    UI.Glyph(caret, "down")
    return button
end

local function showTip(widget)
    local title, body = widget.tipTitle, widget.tipBody
    if type(title) == "function" then title = title(widget) end
    if type(body) == "function" then body = body(widget) end
    if not title or not body then return end
    GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(body, .9, .9, .9, true)
    GameTooltip:Show()
end

function UI.Tip(widget, title, body)
    widget.tipTitle, widget.tipBody = title, body
    widget:HookScript("OnEnter", showTip)
    widget:HookScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
end

-- Wheel paging can replace the data under a stationary pointer without
-- another OnEnter event. Refresh only our own currently visible tooltip.
function UI.RefreshTip(widget)
    if widget and GameTooltip:IsShown() and GameTooltip:GetOwner() == widget then
        if widget:IsVisible() then showTip(widget) else GameTooltip:Hide() end
    end
end

function UI.Window(name, title, width, height, parent, strata)
    local frame = CreateFrame("Frame", name, parent or UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata(strata or "DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    if not parent then
        frame:SetToplevel(true)
        frame:SetMovable(true)
        frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart", frame.StartMoving)
        frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    end
    frame.TitleText:SetText(title)
    local function fit()
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        if w > 0 and h > 0 then frame:SetScale(math.min(1, (w - 12) / width, (h - 12) / height)) end
    end
    if not parent then
        frame:HookScript("OnShow", fit)
        frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
        frame:RegisterEvent("UI_SCALE_CHANGED")
        frame:SetScript("OnEvent", function() if frame:IsShown() then fit() end end)
    end
    -- Named windows join Blizzard's Escape-to-close list without key overrides.
    UISpecialFrames[#UISpecialFrames + 1] = name
    frame:Hide()
    return frame
end

-- Cancel, Escape and closing all decline. cancelText names that choice.
-- extra, { text, callback }, adds a third choice between the two.
function UI:Confirm(title, text, acceptText, callback, cancelText, extra)
    if not self.confirm then
        local f = self.Window("BagMarksConfirm", "BagMarks", 390, 340, nil, "FULLSCREEN_DIALOG")
        local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 20, -42)
        scroll:SetPoint("BOTTOMRIGHT", -38, 52)
        local content = CreateFrame("Frame", nil, scroll)
        content:SetSize(330, 240)
        scroll:SetScrollChild(content)
        f.scroll, f.content = scroll, content
        f.body = self.Label(content, "", 0, 0)
        f.body:SetWidth(330)
        f.body:SetJustifyH("LEFT")
        f.body:SetJustifyV("TOP")
        f.accept = self.Button(f, "Confirm", 160, 20, -298, function()
            -- OnHide clears the stored callback for cancellation. Copy it first
            -- so accepting can close the dialog before running the chosen action.
            local action = f.callback
            f:Hide()
            if action then action() end
        end)
        f.cancel = self.Button(f, "Cancel", 160, 210, -298, function() f:Hide() end)
        self.Primary(f.accept)
        f.extra = self.Button(f, "", 112, 139, -298, function()
            local action = f.extraCallback
            f:Hide()
            if action then action() end
        end)
        -- Escape, Cancel, and programmatic close all discard the pending action.
        f:SetScript("OnHide", function() f.callback, f.extraCallback = nil, nil end)
        self.confirm = f
    end
    local f = self.confirm
    f.TitleText:SetText(title)
    f.body:SetText(text)
    f.content:SetHeight(math.max(240, f.body:GetStringHeight() + 10))
    f.scroll:SetVerticalScroll(0)
    f.accept:SetText(acceptText)
    f.cancel:SetText(cancelText or "Cancel")
    f.callback = callback
    f.extraCallback = extra and extra[2]
    f.extra:SetShown(extra ~= nil)
    f.extra:SetText(extra and extra[1] or "")
    -- Three choices share the row; two keep their full width.
    local width = extra and 112 or 160
    f.accept:SetWidth(width)
    f.cancel:SetWidth(width)
    f.accept:GetFontString():SetWidth(width - 8)
    f.cancel:GetFontString():SetWidth(width - 8)
    f.cancel:SetPoint("TOPLEFT", extra and 258 or 210, -298)
    f:Show()
    f:Raise()
end

function UI:CloseConfirmation()
    if self.confirm then self.confirm:Hide() end
end

local markActions = {
    locked = "Lock Item", junk = "Mark as Junk", mail = "Mark for Mail", disenchant = "Mark for Disenchanting",
    auction = "Mark for Auction House", bank = "Mark for Player Bank (deposit)",
    bankAlt = "Mark for Bank Character (mail)",
}

local function ruleStatus(root, item)
    local rule, key = A.Rules:Find(item.itemID, item.link, "mark")
    if rule and A.db.rememberItemTypes and A.IsFeatureEnabled(rule.mark) then
        root:CreateTitle("New copies: " .. A.states[rule.mark] .. " (" .. A.Rules:Describe(key) .. ")")
    elseif not rule and A.Store:MarksMaterials() then
        local enabled, _, source = A.MailRoutes:ShouldMarkMaterial(item.itemID, item.link)
        if source == "stock" then root:CreateTitle("New stacks can supply a stock target by Mail.")
        elseif source == "craft" then root:CreateTitle("Profession routing marks new stacks for Mail.")
        elseif enabled then root:CreateTitle("New stacks are marked Mail by your material settings.") end
    end
end

-- One editor sets the mark for an item's new copies and where its Mail goes.
local function itemRuleActions(root, item, grouped)
    local suggestion = A.Suggestions:ForItem(item.itemID, item.link)
    local saved = A.char.marks[item.guid]
    if suggestion and not A.char.review[item.guid] and (not saved or saved.state == suggestion.state) then
        local label = suggestion.to and ("Mail new copies to " .. A.MailRoutes:DisplayName(suggestion.to))
            or "Mark new copies as Junk"
        root:CreateButton(label .. "...", function() A.Settings:EditSuggestion(suggestion, item.link) end)
    end
    root:CreateButton("Item rule...", function()
        if not A.IsEnabled() then return end
        -- Suggest the clicked stack's mark. A combined row has no single stack.
        local mark = not grouped and A.Store:Get(item.guid)
        A.Settings:OpenItemRoutes(item.itemID, mark or false)
    end)
    if A.Rules:PlayerGUID() then
        root:CreateButton("Keep quantity...", function()
            if A.IsEnabled() then A.Settings:OpenTarget(item.itemID) end
        end)
    end
end

-- Apply a mark chosen from a menu, if the stack is still the one it showed.
local function setFromMenu(item, state, keep)
    if not A.IsEnabled() or (state and not A.IsFeatureEnabled(state)) then return end
    local current = A.API:Find(item.guid, true, true, item)
    local saved = A.char.marks[item.guid]
    if current and current.itemID == item.itemID and current.count == item.count and current.link == item.link
        and saved == item.record and (saved and saved.state) == item.state and A.char.review[item.guid] == item.review then
        A.Store:Set(current, state, keep)
    elseif current then A.Print("That stack changed. Reopen its menu to review it.")
    else A.Print("That item is no longer available. Open its menu again.") end
end

-- A dimmed stack took items from another stack of the same item. Keeping the
-- mark accepts them, as reapplying it does.
local function changedChoices(root, item)
    local state = A.Store:Get(item.guid)
    if not state then
        root:CreateTitle("Stack changed. Reapply a mark to review.")
        return
    end
    root:CreateTitle("Stack changed. Review its mark.")
    root:CreateButton("Keep " .. A.states[state] .. " mark", function() setFromMenu(item, state, true) end)
    local changed = A.Store:ChangedStacks()
    if #changed > 1 then
        root:CreateButton("Keep marks on all " .. #changed .. " changed stacks", function()
            local kept = A.Store:KeepChanged(changed)
            if kept then A.Print("Kept the marks on " .. kept .. " changed stack(s).")
            else A.Print("You can keep changed marks after combat.") end
        end)
    end
end

function UI:ItemChoices(root, item)
    local guid = item.guid
    local row = A.Store:CaptureStack(item)
    if row.review then changedChoices(root, row) end

    local function addChoice(label, state)
        local option = root:CreateRadio(label, function() return A.Store:Get(guid) == state end, function()
            setFromMenu(row, state)
        end)
        if state then
            option:AddInitializer(function(button)
                local icon = button:AttachTexture()
                icon:SetSize(16, 16)
                icon:SetPoint("RIGHT", -4, 0)
                A.PaintIcon(icon, state)
                return button.fontString:GetUnboundedStringWidth() + 48, 20
            end)
        end
    end
    for _, state in ipairs(A.markOrder) do
        if A.IsFeatureEnabled(state) and A.Store:CanMark(item, state) then addChoice(markActions[state], state) end
    end
    addChoice(row.review and not row.state and "Clear review and leave unmarked" or "Clear Mark")
end

local function stackLabel(row)
    local location = "Bank tab"
    if row.bag == 0 then location = "Backpack"
    elseif A.API:IsCarriedBag(row.bag) then location = "Bag " .. row.bag end
    local mark = A.states[row.state] or "Unmarked"
    if row.blocked and row.blocked ~= mark then mark = mark .. " (" .. row.blocked .. ")" end
    return ("%s, slot %d (%d) - %s"):format(location, row.slot, row.count, mark)
end

-- Native menu checkboxes keep the menu open while the player builds a selection.
-- Capture identities when the menu opens so Select all never includes later loot.
local function stackPicker(root, stacks, clickedGUID)
    local rows, selected = {}, {}
    local eligible, checked = 0, 0
    local function toggleAll()
        local value = checked < eligible
        for _, row in ipairs(rows) do
            if not row.blocked then selected[row.guid] = value or nil end
        end
        checked = value and eligible or 0
    end
    local all = root:CreateCheckbox("Select all", function() return checked > 0 and checked == eligible end, toggleAll)
    -- Keep the action buttons and Select all reachable even with a bank full of stacks.
    local list = root
    if #stacks > 10 then
        list = root:CreateButton("Individual stacks (" .. #stacks .. ")")
        list:SetScrollMode(320)
    end
    for _, item in ipairs(stacks) do
        local row = A.Store:CaptureStack(item)
        rows[#rows + 1] = row
        local label = stackLabel(row)
        if row.blocked then
            -- A protected or changed stack can be edited individually in a merged row.
            local source = list:CreateButton(label)
            if row.blocked == "Locked" or row.blocked == "Needs review" then UI:ItemChoices(source, item)
            else source:SetEnabled(false) end
        else
            eligible = eligible + 1
            if row.guid == clickedGUID then selected[row.guid], checked = true, 1 end
            list:CreateCheckbox(label, function() return selected[row.guid] == true end, function()
                if selected[row.guid] then selected[row.guid], checked = nil, checked - 1
                else selected[row.guid], checked = true, checked + 1 end
            end)
        end
    end
    all:SetEnabled(eligible > 0)
    local function addAction(label, mark)
        local action = root:CreateButton(label, function()
            if checked == 0 then return end
            local selection = {}
            for _, row in ipairs(rows) do
                if selected[row.guid] then selection[#selection + 1] = row end
            end
            local ok, reason = A.Store:SetStacks(selection, mark)
            if not ok and reason then A.Print(reason) end
        end)
        action:SetEnabled(function() return checked > 0 and A.IsEnabled() and (not mark or A.IsFeatureEnabled(mark)) end)
    end
    for _, state in ipairs(A.markOrder) do
        if A.IsFeatureEnabled(state) then addAction(state == "locked" and "Lock" or markActions[state], state) end
    end
    addAction("Clear Mark")
end

local function menuStacks(item)
    local cached = A.inventory and A.inventory[item.guid]
    if cached and cached.bag == item.bag and cached.slot == item.slot and cached.link == item.link
        and cached.count == item.count and A.pendingRefresh ~= "inventory"
        and not A.Store.incompleteInventory and not A.Store.inventoryDirty then
        local matches = A.API:MatchingStacks(item, false, true)
        if #matches <= 1 then return matches end
        for i, copy in ipairs(matches) do
            local live = copy.guid == item.guid and item or A.API:Read(copy.bag, copy.slot, true)
            if not live or live.guid ~= copy.guid or live.link ~= copy.link or live.count ~= copy.count then
                return A.API:MatchingStacks(item, true)
            end
            matches[i] = live
        end
        return matches
    end
    return A.API:MatchingStacks(item, true)
end

function UI:ItemMenu(owner, item, stacks)
    if not A.IsEnabled() or not item then return end
    if not MenuUtil or not MenuUtil.CreateContextMenu then
        A.Print("This client does not expose Blizzard's context menu API.")
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("BagMarks")
        ruleStatus(root, item)
        if stacks then
            root:CreateTitle("Choose stacks")
            stackPicker(root, stacks)
        else
            self:ItemChoices(root, item)
            local matches = menuStacks(item)
            if #matches > 1 then stackPicker(root:CreateButton("Choose stacks..."), matches, item.guid) end
        end
        itemRuleActions(root, item, stacks ~= nil)
    end)
end
