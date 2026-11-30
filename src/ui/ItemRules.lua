-- One item can have an account-wide mail destination and a personal mark for
-- future copies. Editing one field must preserve the other.
local _, A = ...
local S, UI = A.Settings, A.UI
local pageSize = 7
local markChoices = { { false, "No automatic mark" }, { "mail", "Mail" }, { "junk", "Junk" }, { "disenchant", "Disenchant" } }
local markFilters = { { "all", "All future marks" }, { "mail", "Mail" }, { "junk", "Junk" }, { "disenchant", "Disenchant" }, { "none", "No automatic mark" } }
local recipientFilters = { { "all", "All mail recipients" }, { "custom", "Item-specific recipient" }, { "category", "Use mail settings" } }

local function itemID(text)
    local id = tonumber(text:match("^%s*(%d+)%s*$") or text:match("|Hitem:(%d+)[:|]"))
    if id and id > 0 and id <= 2147483647 then return id end
end

local function itemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if A.Safe(name) and type(name) == "string" and name ~= "" then return name end
end

function S:RuleName(id)
    local name = itemName(id)
    if not name and not self.requestedRuleItems[id] and C_Item and C_Item.RequestLoadItemDataByID then
        self.requestedRuleItems[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
    return name or ("Item " .. id)
end

function S:RulesChanged()
    -- Several marks or item-data events may arrive in one bag update.
    if self.rulesQueued or not self.ruleSearch or not self.panels["Item rules"]:IsVisible() then return end
    self.rulesQueued = true
    C_Timer.After(0, function()
        self.rulesQueued = nil
        if self.panels["Item rules"]:IsVisible() then self:RefreshRules() end
    end)
end

function S:RuleItemLoaded(id, success)
    if not self.requestedRuleItems or not A.Safe(id) or type(id) ~= "number" or not A.Safe(success) or not success then return end
    if self.requestedRuleItems[id] then
        local name = itemName(id)
        if name then self.requestedRuleItems[id] = nil end
        if self.ruleFrame and self.ruleFrame:IsShown() and itemID(self.ruleItem:GetText()) == id then
            self.ruleName:SetText(name or ("Item " .. id))
        end
    elseif not A.char.itemRules[id] and not A.db.itemRecipients[id] then
        return
    end
    self:RulesChanged()
end

function S:CreateRuleList(panel)
    local w = self.width
    self.requestedRuleItems, self.ruleRows, self.rulePage = {}, {}, 1
    local search = UI.Input(panel, 0, 0, w - 126, "Search by item, ID, mark or recipient")
    self.ruleSearch = search
    search:SetScript("OnTextChanged", function() self.rulePage = 1; self:RefreshRules() end)
    search:SetScript("OnEnterPressed", function() search:ClearFocus() end)
    search:SetScript("OnEscapePressed", function() search:SetText(""); search:ClearFocus() end)
    self.addRule = UI.Button(panel, "Add rule", 114, w - 114, -1, function() self:EditItemRule() end)
    UI.Select(self.addRule, true)

    local function filterMenu(x, width, choices, includeRecipients)
        local button = UI.MenuButton(panel, choices[1][2], width, x, -37, function(owner)
            search:ClearFocus()
            MenuUtil.CreateContextMenu(owner, function(_, root)
                local function addChoice(value, label)
                    root:CreateRadio(label, function() return owner.value == value end, function()
                        owner.value = value
                        owner:SetText(label)
                        self.rulePage = 1
                        self:RefreshRules()
                    end)
                end
                for _, choice in ipairs(choices) do addChoice(unpack(choice)) end
                if includeRecipients then
                    local names = {}
                    for _, name in pairs(self.ruleRecipientNames) do names[#names + 1] = name end
                    table.sort(names, function(a, b) return a:lower() < b:lower() end)
                    if #names > 0 then root:CreateTitle("Recipients") end
                    if #names > 7 then root:SetScrollMode(300) end
                    for _, name in ipairs(names) do addChoice("name:" .. name:lower(), name) end
                end
            end)
        end)
        local caption = button:GetFontString()
        caption:SetSize(width - 32, 18)
        caption:SetJustifyH("LEFT")
        caption:SetWordWrap(false)
        button.value = "all"
        button:SetEnabled(MenuUtil and type(MenuUtil.CreateContextMenu) == "function" or false)
        return button
    end
    self.markFilter = filterMenu(0, 201, markFilters)
    self.recipientFilter = filterMenu(210, 230, recipientFilters, true)
    self.clearRuleFilters = UI.Button(panel, "Clear filters", 114, w - 114, -37, function()
        self.markFilter.value, self.recipientFilter.value = "all", "all"
        self.markFilter:SetText(markFilters[1][2])
        self.recipientFilter:SetText(recipientFilters[1][2])
        self.rulePage = 1
        if search:GetText() ~= "" then search:SetText("") else self:RefreshRules() end
    end)
    UI.Label(panel, "Item", 12, -83, "GameFontHighlightSmall")
    UI.Label(panel, "Future copies", 262, -83, "GameFontHighlightSmall")
    self.ruleAddressHeading = UI.Label(panel, "When mailed", 363, -83, "GameFontHighlightSmall")
    for i = 1, pageSize do
        local row = UI.ListButton(panel, "", w, 0, -103 - (i - 1) * 44, function(owner) self:EditItemRule(owner.itemID) end)
        row:SetHeight(42)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("TOPLEFT", 9, -6)
        row.icon:SetSize(30, 30)
        row.item = UI.Label(row, "", 49, -6)
        row.item:SetSize(204, 16)
        row.item:SetWordWrap(false)
        row.id = UI.Label(row, "", 49, -23, "GameFontHighlightSmall")
        row.mark = UI.Label(row, "", 262, -14, "GameFontHighlightSmall")
        row.address = UI.Label(row, "", 363, -6)
        row.source = UI.Label(row, "", 363, -23, "GameFontHighlightSmall")
        for _, label in ipairs({ row.address, row.source }) do
            label:SetSize(w - 413, 16)
            label:SetWordWrap(false)
        end
        local edit = UI.Label(row, "Edit", w - 40, -14, "GameFontHighlightSmall")
        edit:SetTextColor(unpack(UI.colors.accent))
        UI.Tip(row, "Edit item rule", function()
            local value = row.item:GetText() .. "\nFuture copies   " .. row.mark:GetText()
            if not A.MailFeaturesEnabled() then return value end
            return value .. "\n" .. A.MailRoutes:Tooltip(row.itemID, A.char.itemRules[row.itemID])
        end)
        self.ruleRows[i] = row
    end
    self.ruleEmpty = UI.Label(panel, "", 12, -136)
    self.ruleEmpty:SetWidth(w - 24)
    self.ruleEmpty:SetJustifyH("CENTER")
    self.ruleCount = UI.Label(panel, "", 2, -431, "GameFontHighlightSmall")
    self.prevRules = UI.Button(panel, "Previous", 80, w - 166, -424, function() self.rulePage = self.rulePage - 1; self:RefreshRules() end)
    self.nextRules = UI.Button(panel, "Next", 78, w - 78, -424, function() self.rulePage = self.rulePage + 1; self:RefreshRules() end)
end

function S:RefreshRules(revealID)
    local search = self.ruleSearch:GetText():match("^%s*(.-)%s*$"):lower()
    local mail = A.MailFeaturesEnabled()
    self.recipientFilter:SetShown(mail)
    self.ruleAddressHeading:SetShown(mail)
    local markFilter, recipientFilter = self.markFilter.value, mail and self.recipientFilter.value or "all"
    local filtered = markFilter ~= "all" or recipientFilter ~= "all"
    local ids, rows, recipientNames = {}, {}, {}
    if A.IsFeatureEnabled("mail") then
        for id in pairs(A.db.itemRecipients) do ids[id] = true end
    end
    for id in pairs(A.char.itemRules) do ids[id] = true end
    for id in pairs(ids) do
        local state = A.char.itemRules[id]
        local filterKind = state ~= "disenchant" and A.db.itemRecipients[id] and "custom" or "category"
        local to, reason, configured
        if A.IsFeatureEnabled("mail") or (state == "disenchant" and A.IsFeatureEnabled(state)) then
            to, reason, configured = A.MailRoutes:Resolve(id, state)
        end
        -- Keep the saved recipient searchable when this character is the destination.
        local filterName = A.MailRoutes:DisplayName(to or configured)
        local nameKey = filterName:lower()
        if filterName ~= "" then recipientNames[nameKey] = filterName end
        local recipientMatches = recipientFilter == "all" or recipientFilter == filterKind or recipientFilter == "name:" .. nameKey
        if (markFilter == "all" or markFilter == (state or "none"))
            and recipientMatches then
            local name = self:RuleName(id)
            local mark = A.states[state] or "None"
            if state and not A.IsFeatureEnabled(state) then mark = mark .. " (off)" end
            local searchable = name .. " " .. id .. " " .. mark .. " " .. filterName .. " " .. (reason or "")
            if search == "" or searchable:lower():find(search, 1, true) then
                rows[#rows + 1] = { id = id, name = name, mark = mark, address = to and filterName or reason or "",
                    source = to and ("(" .. reason .. ")") or "", sortName = name:lower() }
            end
        end
    end
    self.ruleRecipientNames = recipientNames
    table.sort(rows, function(a, b)
        if a.sortName ~= b.sortName then return a.sortName < b.sortName end
        return a.id < b.id
    end)
    if revealID then
        local position
        for i, row in ipairs(rows) do
            if row.id == revealID then position = i; break end
        end
        if position then
            self.rulePage = math.ceil(position / pageSize)
        elseif not filtered and search ~= "" then
            self.ruleSearch:SetText("")
            return self:RefreshRules(revealID)
        end
    end
    local pages = math.max(1, math.ceil(#rows / pageSize))
    self.rulePage = math.max(1, math.min(self.rulePage, pages))
    local first = (self.rulePage - 1) * pageSize
    for i, row in ipairs(self.ruleRows) do
        local data = rows[first + i]
        row.itemID = data and data.id
        row:SetShown(data ~= nil)
        if data then
            row.item:SetText(data.name)
            row.id:SetText("ID " .. data.id)
            row.mark:SetText(data.mark)
            row.address:SetText(data.address)
            row.source:SetText(data.source)
            local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(data.id)
            row.icon:SetTexture(A.Safe(icon) and icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        end
    end
    self.ruleEmpty:SetShown(#rows == 0)
    self.ruleEmpty:SetText(next(ids) and "No rules match. Clear filters to see all rules."
        or "No item rules yet.\nAdd a rule to choose how to mark future copies.")
    self.clearRuleFilters:SetEnabled(filtered or self.ruleSearch:GetText() ~= "")
    self.ruleCount:SetText(#rows > 0 and string.format("%d to %d of %d", first + 1, math.min(first + pageSize, #rows), #rows) or "")
    self.prevRules:SetShown(pages > 1)
    self.nextRules:SetShown(pages > 1)
    self.prevRules:SetEnabled(self.rulePage > 1)
    self.nextRules:SetEnabled(self.rulePage < pages)
    self.addRule:SetEnabled(not A.readOnly and (A.IsFeatureEnabled("junk") or A.MailFeaturesEnabled()))
end

function S:CreateRuleEditor()
    local shade = CreateFrame("Frame", nil, self.frame)
    shade:SetAllPoints(self.frame)
    shade:SetFrameLevel(self.frame:GetFrameLevel() + 16)
    shade:EnableMouse(true)
    local dim = shade:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints(shade)
    dim:SetColorTexture(.02, .03, .04, .7)
    shade:Hide()
    local f = UI.Window("BagMarksItemRecipients", "Item rule", 470, 312, shade)
    f:SetFrameLevel(shade:GetFrameLevel() + 1)
    self.ruleFrame = f
    local item = UI.Input(f, 16, -66, 438, "Enter an item ID or paste an item link")
    local recipient = UI.Input(f, 16, -211, 362, "Use mail settings")
    self.ruleItem, self.ruleRecipient = item, recipient
    recipient:SetMaxLetters(100)
    UI.Label(f, "Item ID or link", 16, -46, "GameFontHighlightSmall")
    self.ruleName = UI.Label(f, "", 16, -98, "GameFontHighlightSmall")
    self.ruleName:SetWidth(438)
    UI.Label(f, "Future copies on this character", 16, -130, "GameFontHighlightSmall")
    self.ruleMark = UI.MenuButton(f, "", 206, 16, -148, function(owner)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for _, option in ipairs(markChoices) do
                local value, label = option[1] or nil, option[2]
                if not value or A.IsFeatureEnabled(value) then
                    root:CreateRadio(label, function() return self.editMark == value end, function()
                        if value and not A.IsFeatureEnabled(value) then return end
                        self.editMark = value
                        self.ruleStatus:SetText("")
                        self.ruleMark:SetText(label)
                    end)
                end
            end
        end)
    end)
    self.rulePaused = UI.Label(f, "Item rules are paused in General.", 233, -155, "GameFontHighlightSmall")
    self.ruleRecipientLabel = UI.Label(f, "Recipient for copies marked Mail (account-wide)", 16, -191, "GameFontHighlightSmall")
    self.ruleChoose = self:ChooseButton(f, 386, -212, function() return recipient:GetText() end, function(address)
        self.pickedRuleAddress = address
        recipient:SetText(A.MailRoutes:DisplayName(address))
    end)
    self.ruleStatus = UI.Label(f, "", 16, -244, "GameFontHighlightSmall")
    self.ruleStatus:SetWidth(438)
    item:SetScript("OnTextChanged", function() self:LoadItemRule() end)
    local function nextField()
        if A.IsFeatureEnabled("mail") then recipient:SetFocus() else item:ClearFocus() end
    end
    item:SetScript("OnTabPressed", nextField)
    item:SetScript("OnEnterPressed", nextField)
    item:SetScript("OnEscapePressed", function() f:Hide() end)
    recipient:SetScript("OnEscapePressed", function() f:Hide() end)
    local function finish(revealID)
        f:Hide()
        self:RefreshRules(revealID)
        A.Mail:QueueDraftUpdate()
        A.Refresh()
    end
    local function saveRule()
        if A.readOnly then return end
        local id = itemID(item:GetText())
        if not id then self.ruleStatus:SetText("Enter an item ID or paste an item link."); item:SetFocus(); return end
        local mail = A.IsFeatureEnabled("mail")
        local address = mail and recipient:GetText():gsub("[%c|]", ""):match("^%s*(.-)%s*$") or ""
        if self.editMark and not A.IsFeatureEnabled(self.editMark) and self.editMark ~= A.char.itemRules[id] then
            self.ruleStatus:SetText("Choose an enabled mark for future copies.")
            return
        end
        if address == "" and not self.editMark then
            self.ruleStatus:SetText(mail and "Choose a future mark or enter a mail recipient." or "Choose a mark for future copies.")
            return
        end
        if self.pickedRuleAddress and A.MailRoutes:MatchesToField(address, self.pickedRuleAddress) then address = self.pickedRuleAddress end
        if mail and not A.Store:SetMailRoute(id, address) then
            self.ruleStatus:SetText("Your character name is loading. Try again in a moment.")
            return
        end
        A.Store:SetTypeRule(id, self.editMark)
        finish(id)
    end
    self.ruleRemove = UI.Button(f, "Remove rule", 106, 16, -274, function()
        local id = itemID(item:GetText())
        if not id or A.readOnly then return end
        if A.IsFeatureEnabled("mail") then A.Store:SetMailRoute(id, "") end
        A.Store:SetTypeRule(id, nil)
        finish()
    end)
    UI.Tip(self.ruleRemove, "Remove rule", function()
        if A.IsFeatureEnabled("mail") then return "Clear the future mark and the shared mail recipient for this item." end
        return "Clear the future mark for this item. Existing stacks keep their marks."
    end)
    local cancel = UI.Button(f, "Cancel", 78, 268, -274, function() f:Hide() end)
    self.ruleSave = UI.Button(f, "Save rule", 98, 356, -274, saveRule)
    local function anchorBottom(widget, x, y)
        widget:ClearAllPoints()
        widget:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, y)
    end
    anchorBottom(self.ruleStatus, 16, 49)
    anchorBottom(self.ruleRemove, 16, 12)
    anchorBottom(cancel, 268, 12)
    anchorBottom(self.ruleSave, 356, 12)
    UI.Select(self.ruleSave, true)
    recipient:SetScript("OnEnterPressed", saveRule)
    f:HookScript("OnHide", function()
        item:ClearFocus()
        recipient:ClearFocus()
        shade:Hide()
        A.Mail:QueueDraftUpdate()
    end)
end

function S:RefreshRuleEditor()
    local mail = A.IsFeatureEnabled("mail")
    local id = itemID(self.ruleItem:GetText())
    local saved = id and (A.char.itemRules[id] or (mail and A.db.itemRecipients[id]))
    self.ruleRemove:SetShown(saved and true or false)
    self.ruleFrame.TitleText:SetText(saved and "Edit item rule" or "Add item rule")
    local label = A.states[self.editMark] or "No automatic mark"
    local available = not self.editMark or A.IsFeatureEnabled(self.editMark)
    if not available then label = label .. " (off)" end
    if self.ruleMarkAvailable == false and available then self.ruleStatus:SetText("") end
    self.ruleMarkAvailable = available
    self.ruleMark:SetText(label)
    self.rulePaused:SetShown(not A.db.rememberItemTypes)
    local hasMenu = MenuUtil and type(MenuUtil.CreateContextMenu) == "function" or false
    self.ruleMark:SetEnabled(hasMenu)
    if self.ruleFrame:IsVisible() and mail ~= self.ruleRecipient:IsShown() then
        self.ruleStatus:SetText(mail and "" or "Mail is off. Turn it back on to edit the recipient.")
        if not mail then self.ruleRecipient:ClearFocus() end
    end
    self.ruleFrame:SetHeight(mail and 312 or 242)
    self.ruleRecipient:SetShown(mail)
    self.ruleRecipientLabel:SetShown(mail)
    self.ruleChoose:SetShown(mail)
    self.ruleChoose:SetEnabled(mail and hasMenu)
end

function S:LoadItemRule()
    local id = itemID(self.ruleItem:GetText())
    self.pickedRuleAddress = nil
    self.editMark = id and A.char.itemRules[id]
    self.ruleRecipient:SetText(A.MailRoutes:DisplayName(id and A.db.itemRecipients[id]))
    self.ruleName:SetText(id and self:RuleName(id) or "")
    self.ruleStatus:SetText("")
    self:RefreshRuleEditor()
end

function S:EditItemRule(id, suggestedMark)
    if A.readOnly or not (A.IsFeatureEnabled("junk") or A.MailFeaturesEnabled()) then return end
    if not self.ruleFrame then self:CreateRuleEditor() end
    self.ruleSearch:ClearFocus()
    self.ruleItem:SetEnabled(not id)
    local text = id and tostring(id) or ""
    -- Reopening the same item must discard any edits cancelled last time.
    if self.ruleItem:GetText() == text then self:LoadItemRule() else self.ruleItem:SetText(text) end
    if id and not self.editMark and suggestedMark and suggestedMark ~= "locked" and A.IsFeatureEnabled(suggestedMark) then
        self.editMark = suggestedMark
    end
    self:RefreshRuleEditor()
    self.ruleFrame:GetParent():Show()
    self.ruleFrame:Show()
    self.ruleFrame:Raise()
    if not id then self.ruleItem:SetFocus()
    elseif suggestedMark == nil and A.IsFeatureEnabled("mail") then self.ruleRecipient:SetFocus() end
end

function S:OpenItemRoutes(id, suggestedMark)
    if not (A.IsFeatureEnabled("junk") or A.MailFeaturesEnabled()) then return end
    self:Create()
    self.frame:Show()
    self:SelectTab("Item rules")
    if id then self:EditItemRule(id, suggestedMark) end
end
