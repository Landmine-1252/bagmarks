-- Shared item rules: match an item ID, text in the item's name, a kind of
-- crafting material or a quality, then mark new copies, choose where marked Mail goes, or both. Editing one
-- action must preserve the other.
local _, A = ...
local S, UI = A.Settings, A.UI
local pageSize = 7
local markChoices = { { false, "No automatic mark" }, { "locked", "Locked" }, { "mail", "Mail" }, { "junk", "Junk" },
    { "disenchant", "Disenchant" }, { "auction", "Auction House" }, { "bank", "Player Bank" }, { "bankAlt", "Bank Character" } }
local markFilters = { { "all", "All future marks" }, { "locked", "Locked" }, { "mail", "Mail" }, { "junk", "Junk" },
    { "disenchant", "Disenchant" }, { "auction", "Auction House" }, { "bank", "Player Bank" }, { "bankAlt", "Bank Character" }, { "none", "No automatic mark" },
    { "off", "Turned off rules" } }
local recipientFilters = { { "all", "All mail recipients" }, { "custom", "Rule recipient" }, { "category", "Use mail settings" } }
local matchLabels = { id = "Item ID", name = "Name contains", category = "Crafting material", quality = "Quality" }
local matchKinds = { "id", "name", "category", "quality" }
local destinationLabels = { name = "Name rule", category = "Material rule", quality = "Quality rule" }
-- Quality conditions offered in the editor: { level, or better }.
local qualityChoices = { { 0 }, { 1 }, { 2 }, { 2, true }, { 3 }, { 3, true }, { 4 }, { 4, true }, { 5 } }
local matchHints = { id = "Enter an item ID or paste an item link", name = "Part of the item name. * matches any text" }
local nameIcon = "Interface\\Icons\\INV_Misc_Spyglass_03"
local warning = { 1, .55, .3 }
local previewLimit = 3

local function characterName()
    local name = A.MailRoutes:DisplayName(A.MailRoutes:PlayerAddress())
    return name ~= "" and name or "this character"
end

local function scopeTip(scope)
    if scope == "character" then
        return "Only " .. characterName() .. ". It keeps its place in the list.\nClick to share this rule with all your characters."
    end
    return "All your characters.\nClick to keep this rule for " .. characterName() .. " only."
end

local function loopText(path)
    local names = {}
    for i, address in ipairs(path) do names[i] = A.MailRoutes:DisplayName(address) end
    return table.concat(names, " > ")
end

-- A small arrow button that moves a rule up or down the priority list.
local function arrowButton(parent, direction, x, y, onClick, tip)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(32, 20)
    button:SetPoint("TOPLEFT", x, y)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(17, 17)
    button.icon:SetPoint("CENTER")
    UI.Glyph(button.icon, direction, "accent")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnClick", onClick)
    UI.Tip(button, tip, "Rules are checked from the top. The first turned-on rule that matches an item decides.")
    function button:SetUsable(usable)
        self:SetEnabled(usable)
        self.icon:SetDesaturated(not usable)
        self.icon:SetAlpha(usable and 1 or .35)
    end
    return button
end

-- A small icon button that shows a rule's scope and switches it when clicked.
local function scopeButton(parent, size, onClick, scopeOf)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints(button)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnClick", onClick)
    UI.Tip(button, "Applies to", function() return scopeTip(scopeOf()) end)
    function button:SetScope(scope)
        self.scope = scope
        UI.Glyph(self.icon, scope, scope == "character" and "sky" or "muted")
    end
    return button
end

local function itemID(text)
    local id = tonumber(text:match("^%s*(%d+)%s*$") or text:match("|Hitem:(%d+)[:|]"))
    if id and id > 0 and id <= 2147483647 then return id end
end
S.ItemIDFrom = itemID

local function itemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if A.Safe(name) and type(name) == "string" and name ~= "" then return name end
end

local function qualityText(level, better)
    local text = A.Rules.qualities[level] .. (better and " or better" or "")
    return "|cff" .. A.Rules.qualityColors[level] .. text .. "|r"
end

-- The material category an item suggests: its own, or all materials.
local function suggestedCategory(id)
    local category = A.Rules:Category(id and A.Rules:ItemCategory(id))
    return category and category.key or "materials"
end

-- The quality condition an item suggests: its own quality, gear only for gear.
local function suggestedQuality(id)
    local quality = id and A.Rules:ItemQuality(id)
    if not quality or not A.Rules.qualities[quality] then return "4+" end
    return A.Rules:QualityValue(math.min(quality, 5), false, A.Rules:IsGear(id) == true)
end

function S:RuleName(id)
    self.requestedRuleItems = self.requestedRuleItems or {}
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
    if self.checkFrame and self.checkFrame:IsShown() then self:RefreshRuleCheck() end
    if not self.requestedRuleItems or not A.Safe(id) or type(id) ~= "number" or not A.Safe(success) or not success then return end
    if self.requestedRuleItems[id] then
        local name = itemName(id)
        if name then self.requestedRuleItems[id] = nil end
        if name and self.frame and self.frame:IsVisible() then A.QueueRefresh() end
        if self.ruleFrame and self.ruleFrame:IsShown() and self.editKind == "id" and itemID(self.ruleItem:GetText()) == id then
            self.ruleName:SetText(name or ("Item " .. id))
        end
    else
        local own = A.Rules:Table("character")
        if not A.db.rules.ids[id] and not (own and own.ids[id]) then return end
    end
    self:RulesChanged()
end

function S:CreateRuleList(panel)
    local w = self.width
    self.ruleRows, self.rulePage = {}, 1
    local search = UI.Input(panel, 0, 0, w - 126, "Search by item, text, mark or recipient")
    self.ruleSearch = search
    search:HookScript("OnTextChanged", function() self.rulePage = 1; self:RefreshRules() end)
    search:SetScript("OnEnterPressed", function() search:ClearFocus() end)
    search:SetScript("OnEscapePressed", function() search:SetText(""); search:ClearFocus() end)
    self.addRule = UI.Button(panel, "Add rule", 114, w - 114, -1, function() self:EditRule() end)
    UI.Primary(self.addRule)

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
    UI.Label(panel, "#", 18, -83, "GameFontHighlightSmall")
    UI.Label(panel, "On", 33, -83, "GameFontHighlightSmall")
    UI.Label(panel, "Match", 98, -83, "GameFontHighlightSmall")
    UI.Label(panel, "New copies", 332, -83, "GameFontHighlightSmall")
    self.ruleAddressHeading = UI.Label(panel, "When mailed", 432, -83, "GameFontHighlightSmall")
    UI.Label(panel, "Order", w - 38, -83, "GameFontHighlightSmall")
    UI.Line(panel, 0, -99, w)
    UI.Line(panel, 0, -414, w)
    for i = 1, pageSize do
        local row = UI.ListButton(panel, "", w, 0, -103 - (i - 1) * 44, function(owner) self:EditRule(owner.key) end)
        row:SetHeight(42)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta)
            local button = delta > 0 and self.prevRules or self.nextRules
            if button:IsEnabled() then
                self.rulePage = self.rulePage + (delta > 0 and -1 or 1)
                self:RefreshRules()
            end
        end)
        local fill = row:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints(row)
        fill:SetColorTexture(unpack(i % 2 == 0 and UI.colors.row or UI.colors.panel))
        row.number = UI.Label(row, "", 2, -14, "GameFontHighlightSmall")
        row.number:SetWidth(24)
        row.number:SetJustifyH("RIGHT")
        row.enabled = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.enabled:SetSize(25, 25)
        row.enabled:SetPoint("TOPLEFT", 30, -8)
        row.enabled:SetScript("OnClick", function(button)
            A.Store:SetRuleEnabled(row.key, button:GetChecked() == true)
            self:RefreshRules()
            A.Mail:QueueDraftUpdate()
        end)
        UI.Tip(row.enabled, "Turn rule on or off", "A rule that is off stays in the list but doesn't mark items or choose a recipient.")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("TOPLEFT", 60, -6)
        row.icon:SetSize(30, 30)
        row.item = UI.Label(row, "", 98, -6)
        row.item:SetSize(196, 16)
        row.item:SetWordWrap(false)
        row.id = UI.Label(row, "", 98, -23, "GameFontHighlightSmall")
        row.id:SetSize(196, 16)
        row.id:SetWordWrap(false)
        row.mark = UI.Label(row, "", 332, -14, "GameFontHighlightSmall")
        row.mark:SetSize(96, 16)
        row.mark:SetWordWrap(false)
        row.address = UI.Label(row, "", 432, -6)
        row.source = UI.Label(row, "", 432, -23, "GameFontHighlightSmall")
        row.scope = scopeButton(row, 22, function() self:ToggleRuleScope(row.key) end, function() return row.scope.scope end)
        row.scope:SetPoint("TOPLEFT", 300, -10)
        for _, label in ipairs({ row.address, row.source }) do
            label:SetSize(w - 470, 16)
            label:SetWordWrap(false)
        end
        row.up = arrowButton(row, "up", w - 36, -1,
            function() self:MoveRule(row.key, -1) end, "Move up")
        row.down = arrowButton(row, "down", w - 36, -21,
            function() self:MoveRule(row.key, 1) end, "Move down")
        UI.Tip(row, "Edit rule", function()
            local value = row.item:GetText() .. "\nNew copies   " .. row.mark:GetText()
            if row.itemID and A.Stock:Target(row.itemID) > 0 then
                value = value .. "\nKeep " .. A.Stock:Target(row.itemID) .. " in this character's bags."
            end
            if not A.MailFeaturesEnabled() then return value end
            if row.loop then return value .. "\nMail loop: " .. row.loop .. "\nChange one of these recipients." end
            if row.itemID then return value .. "\n" .. A.MailRoutes:Tooltip(row.itemID, A.Rules:Get(row.key) and A.Rules:Get(row.key).mark) end
            -- An empty label's GetText returns nil, not "".
            local to, source = row.address:GetText(), row.source:GetText()
            return value .. (to and "\nWhen mailed   " .. to .. (source and " " .. source or "") or "")
        end)
        self.ruleRows[i] = row
    end
    self.ruleEmpty = UI.Label(panel, "", 12, -136)
    self.ruleEmpty:SetWidth(w - 24)
    self.ruleEmpty:SetJustifyH("CENTER")
    self.ruleCheck = UI.Button(panel, "Check an item", 124, 0, -424, function() self:OpenRuleCheck() end)
    UI.Tip(self.ruleCheck, "Check an item", "See which rule marks an item's new copies, which other rules match it, and where its Mail goes.")
    self.ruleCount = UI.Label(panel, "", 136, -431, "GameFontHighlightSmall")
    self.prevRules = UI.Button(panel, "Previous", 80, w - 166, -424, function() self.rulePage = self.rulePage - 1; self:RefreshRules() end)
    self.nextRules = UI.Button(panel, "Next", 78, w - 78, -424, function() self.rulePage = self.rulePage + 1; self:RefreshRules() end)
    local check = self:Check(panel, "suggestRules", "Suggest rules for repeat sales and mail on this character", 0, -460, w - 180,
        function() return A.char.suggestRules end, function(_, enabled)
            A.char.suggestRules = enabled
            if not enabled then A.char.suggestions = {} end
            self:RefreshRules()
        end)
    UI.Tip(check, "Rule suggestions", "After two sales or letters to the same recipient, review a suggested rule for items you marked by hand. Turning this off clears this character's history.")
    self.suggestionButton = UI.MenuButton(panel, "Suggestions", 166, w - 166, -460, function() self:ShowSuggestions() end)
end

function S:ShowSuggestions()
    if not A.AnyFeatureEnabled() or A.readOnly then return end
    if self.ruleFrame and self.ruleFrame:IsVisible() then
        A.Print("Finish editing the current rule first.")
        return
    end
    local list = A.Suggestions:List()
    if #list > 1 then return self:OpenReview("rules") end
    self:OpenItemRoutes()
    if #list == 0 or not MenuUtil or not MenuUtil.CreateContextMenu then
        A.Print("No rule suggestions available. Check your settings in /bm > Item rules.")
        return
    end
    self.ruleSearch:ClearFocus()
    MenuUtil.CreateContextMenu(self.suggestionButton, function(_, root)
        root:CreateTitle("Choose a rule to review")
        root:CreateButton("Review multiple rules...", function() self:OpenReview("rules") end)
        if #list > 10 then root:SetScrollMode(320) end
        for _, row in ipairs(list) do
            local action = row.to and ("Mail to " .. A.MailRoutes:DisplayName(row.to)) or "Junk"
            root:CreateButton(self:RuleName(row.itemID) .. "   " .. action, function() self:EditSuggestion(row) end)
        end
        local dismiss = root:CreateButton("Dismiss suggestion")
        if #list > 10 then dismiss:SetScrollMode(320) end
        for _, row in ipairs(list) do
            dismiss:CreateButton(self:RuleName(row.itemID), function()
                if A.Suggestions:ForItem(row.itemID) == row then A.Suggestions:Dismiss(row.itemID) end
            end)
        end
    end)
end

function S:EditSuggestion(row, link)
    if A.Suggestions:ForItem(row.itemID, link) ~= row then
        A.Print("That suggestion has changed. Check /bm suggestions again.")
        return
    end
    self:OpenItemRoutes()
    self:EditRule("c:id:" .. row.itemID, row.state)
    -- Only a one-time letter needs a new recipient. Existing mail routes
    -- should keep following the player's settings, including the guild bank.
    if row.oneOff then
        self.pickedRuleAddress = row.to
        self.ruleRecipient:SetText(A.MailRoutes:DisplayName(row.to))
        self.ruleStatus:SetText("You sent this item here twice. Save to use this recipient again.")
    elseif row.to then
        self.ruleStatus:SetText("Your current Mail settings send this item to " .. A.MailRoutes:DisplayName(row.to) .. ".")
    elseif A.db.autoSellJunk then
        self.ruleStatus:SetText("Automatic selling is on. Eligible Junk sells at your next merchant.")
    else
        self.ruleStatus:SetText("You sold this item twice. Save to mark new copies as Junk.")
    end
end

-- Where a rule's marked Mail goes. An item rule resolves fully; name,
-- material and quality rules can only name their own recipient, since mail
-- categories depend on each item.
local function ruleDestination(key, rule, kind, value)
    local state = rule.mark
    if kind == "id" then
        if A.IsFeatureEnabled("mail") or (A.MailRoutes.specialists[state] and A.IsFeatureEnabled(state)) then
            return A.MailRoutes:Resolve(value, state)
        end
    elseif A.MailRoutes.specialists[state] then
        if A.IsFeatureEnabled(state) then return A.MailRoutes:Resolve(nil, state) end
    elseif A.IsFeatureEnabled("mail") then
        if rule.to then
            local address, guild = A.MailRoutes:RuleAddress(rule.to)
            if guild and not address then return nil, "No guild bank set" end
            return A.MailRoutes:Deliverable(address, destinationLabels[kind] .. (guild and ", guild bank" or ""))
        end
        return nil, "Use mail settings"
    end
end

function S:RefreshRules(revealKey)
    local search = self.ruleSearch:GetText():match("^%s*(.-)%s*$"):lower()
    local mail = A.MailFeaturesEnabled()
    self.recipientFilter:SetShown(mail)
    self.ruleAddressHeading:SetShown(mail)
    local markFilter, recipientFilter = self.markFilter.value, mail and self.recipientFilter.value or "all"
    local filtered = markFilter ~= "all" or recipientFilter ~= "all"
    local rows, recipientNames, total = {}, {}, 0
    local ordered = A.Rules:Ordered()
    self.ruleTotal = #ordered
    for position, entry in ipairs(ordered) do
        local key, rule, kind, value, scope = entry.key, entry.rule, entry.kind, entry.value, entry.scope
        -- A recipient-only rule has nothing to show while Mail is off.
        if rule.mark or A.IsFeatureEnabled("mail") then
        total = total + 1
        local state = rule.mark
        local filterKind = not A.MailRoutes.specialists[state] and rule.to and "custom" or "category"
        local to, reason, configured = ruleDestination(key, rule, kind, value)
        -- Keep the saved recipient searchable when this character is the destination.
        local filterName = A.MailRoutes:DisplayName(to or configured)
        local nameKey = filterName:lower()
        if filterName ~= "" then recipientNames[nameKey] = filterName end
        local recipientMatches = recipientFilter == "all" or recipientFilter == filterKind or recipientFilter == "name:" .. nameKey
        local markMatches = markFilter == "all" or markFilter == (state or "none") or (markFilter == "off" and rule.off)
        if markMatches and recipientMatches then
            local title = kind == "id" and self:RuleName(value) or A.Rules:Describe(key)
            local detail = kind == "id" and ("ID " .. value) or kind == "quality" and "Item quality"
                or kind == "category" and "Crafting material" or "Any matching item"
            local keep = kind == "id" and A.Stock:Target(value) or 0
            if keep > 0 then detail = detail .. "   /   Keep " .. keep end
            local mark = A.states[state] or "None"
            if state and not A.IsFeatureEnabled(state) then mark = mark .. " (off)" end
            local where = scope == "character" and "this character" or "all characters account"
            local searchable = title .. " " .. detail .. " " .. mark .. " " .. filterName
                .. " " .. (reason or "") .. " " .. where .. (rule.off and " turned off" or "")
            if search == "" or searchable:lower():find(search, 1, true) then
                local level = kind == "quality" and A.Rules:ParseQuality(value)
                rows[#rows + 1] = { key = key, id = kind == "id" and value or nil, detail = detail, mark = mark,
                    name = level and ("|cff" .. A.Rules.qualityColors[level] .. title .. "|r") or title, level = level,
                    category = kind == "category" and value or nil,
                    address = to and filterName or reason or "", source = to and ("(" .. reason .. ")") or "", scope = scope,
                    position = position, off = rule.off == true }
            end
        end
        end
    end
    self.ruleRecipientNames = recipientNames
    -- Rows stay in priority order, the order rules are checked in.
    if revealKey then
        local position
        for i, row in ipairs(rows) do
            if row.key == revealKey then position = i; break end
        end
        if position then
            self.rulePage = math.ceil(position / pageSize)
        elseif not filtered and search ~= "" then
            self.ruleSearch:SetText("")
            return self:RefreshRules(revealKey)
        end
    end
    local pages = math.max(1, math.ceil(#rows / pageSize))
    self.rulePage = math.max(1, math.min(self.rulePage, pages))
    local first = (self.rulePage - 1) * pageSize
    for i, row in ipairs(self.ruleRows) do
        local data = rows[first + i]
        row.key, row.itemID = data and data.key, data and data.id
        row:SetShown(data ~= nil)
        if data then
            row.item:SetText(data.name)
            row.id:SetText(data.detail)
            row.mark:SetText(data.mark)
            row.address:SetText(data.address)
            local path = mail and self:RuleLoop(data.key)
            row.loop = path and loopText(path) or nil
            row.source:SetText(row.loop and ("Loop: " .. row.loop) or data.source)
            row.source:SetTextColor(unpack(row.loop and warning or UI.colors.muted))
            row.scope:SetScope(data.scope)
            row.scope:SetEnabled(not A.readOnly)
            row.number:SetText(data.position)
            row.enabled:SetChecked(not data.off)
            row.enabled:SetEnabled(not A.readOnly)
            row.up:SetUsable(not A.readOnly and data.position > 1)
            row.down:SetUsable(not A.readOnly and data.position < self.ruleTotal)
            -- A turned-off rule stays listed, dimmed.
            local color = data.off and { .5, .5, .5 } or { 1, 1, 1 }
            row.item:SetTextColor(unpack(color))
            row.mark:SetTextColor(unpack(color))
            row.address:SetTextColor(unpack(color))
            row.icon:SetAlpha(data.off and .4 or 1)
            local icon = data.id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(data.id)
            row.icon:SetTexture(data.id and (A.Safe(icon) and icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                or data.level and "Interface\\Buttons\\WHITE8X8" or data.category and A.Rules:Category(data.category).icon or nameIcon)
            -- A quality rule shows a swatch of its quality's color.
            local hex = data.level and A.Rules.qualityColors[data.level]
            if hex then
                row.icon:SetVertexColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
            else row.icon:SetVertexColor(1, 1, 1) end
        end
        UI.RefreshTip(row)
        UI.RefreshTip(row.scope)
    end
    self.ruleEmpty:SetShown(#rows == 0)
    self.ruleEmpty:SetText(total > 0 and "No rules match. Clear filters to see all rules."
        or "No item rules yet.\nAdd a rule to lock, sell or mail matching items automatically.")
    self.clearRuleFilters:SetEnabled(filtered or self.ruleSearch:GetText() ~= "")
    self.ruleCount:SetText(#rows > 0 and string.format("%d to %d of %d", first + 1, math.min(first + pageSize, #rows), #rows) or "")
    self.prevRules:SetShown(pages > 1)
    self.nextRules:SetShown(pages > 1)
    self.prevRules:SetEnabled(self.rulePage > 1)
    self.nextRules:SetEnabled(self.rulePage < pages)
    self.addRule:SetEnabled(not A.readOnly and A.AnyFeatureEnabled() and true or false)
    -- A suggestion may be waiting on a name or quality rule after login.
    -- Request those items only when the list is opened.
    local count = #self:RefreshSuggestions()
    self.suggestionButton:SetText("Suggestions (" .. count .. ")")
    self.suggestionButton:SetEnabled(count > 0 and MenuUtil and type(MenuUtil.CreateContextMenu) == "function" or false)
end

-- The rule key the editor's match fields describe, if they are valid.
function S:EditorKey()
    if self.editKind == "quality" then return A.Rules:KeyFor({ quality = self.editQuality }, self.editScope) end
    if self.editKind == "category" then return A.Rules:KeyFor({ category = self.editCategory }, self.editScope) end
    local text = self.ruleItem:GetText()
    if self.editKind == "name" then return A.Rules:KeyFor({ text = text }, self.editScope) end
    local id = itemID(text)
    return id and A.Rules:KeyFor({ id = id }, self.editScope)
end

-- Choose who a rule in the editor applies to. A new rule loads any rule
-- that scope already has for the same condition; a saved rule moves on Save.
function S:SetRuleScope(scope)
    self.editScope = scope
    self.ruleScope:SetScope(scope)
    if not self.originalKey and A.Rules:Get(self:EditorKey()) then self:LoadItemRule() else self:RefreshRuleEditor() end
end

-- Move a listed rule up (-1) or down (1) the priority list and keep it in view.
function S:MoveRule(key, offset)
    if not A.Store:MoveRulePriority(key, offset) then return end
    self:RefreshRules(key)
    A.Mail:QueueDraftUpdate()
end

-- Switch a listed rule between all characters and this one.
function S:ToggleRuleScope(key)
    local _, _, _, scope = A.Rules:Get(key)
    if not scope or A.readOnly then return end
    local ok, result = A.Store:MoveRule(key, scope == "account" and "character" or "account")
    if not ok then
        if result then A.Print(result) end
        return
    end
    self:RefreshRules(result)
    A.Mail:QueueDraftUpdate()
    self:AlertRuleLoop(result)
end

-- A loop path for items this rule can send, or nil. Name, material and quality rules
-- check the matching items in the bags, and a name rule its own text as an
-- item name.
function S:RuleLoop(key)
    local rule, kind, value = A.Rules:Get(key)
    if not rule or not (rule.mark == "mail" or rule.to) then return end
    if kind == "id" then return A.MailRoutes:AnyLoop(value) end
    local checked = {}
    for _, copy in pairs(A.inventory or {}) do
        if not checked[copy.itemID] and A.API:IsCarriedBag(copy.bag) and A.Rules:Matches(key, copy.itemID, copy.link) then
            checked[copy.itemID] = true
            local path = A.MailRoutes:AnyLoop(copy.itemID, copy.link)
            if path then return path end
        end
    end
    if kind == "name" then return A.MailRoutes:AnyLoop(nil, "|h[" .. rule.text:gsub("%*", "") .. "]|h") end
end

-- Warn when a rule would send items around a loop of characters.
function S:AlertRuleLoop(key)
    local path = self:RuleLoop(key)
    if not path then return false end
    A.UI:Confirm("BagMarks: Mail loop", A.Rules:Describe(key) .. " would mail matching items in a loop:\n\n" .. loopText(path)
        .. "\n\nBagMarks won't mark them for Mail while the loop exists. Change the recipient of one of these characters' rules.",
        "Edit rule", function() self:EditRule(key) end, "Keep")
    return true
end

-- Show the text field for item and name rules, or the material or quality choices.
function S:ShowMatchFields()
    local quality, category = self.editKind == "quality", self.editKind == "category"
    if quality or category then self.ruleItem:ClearFocus() end
    self.ruleItem:SetShown(not quality and not category)
    self.ruleCategory:SetShown(category)
    self.ruleQuality:SetShown(quality)
    self.ruleGear:SetShown(quality)
end

function S:SetRuleKind(kind)
    if self.editKind == kind then return end
    local id = self.editKind == "id" and itemID(self.ruleItem:GetText())
    if id then self.typedRuleID = id end
    local from = id or self.editItemID or self.typedRuleID
    self.editKind = kind
    self.ruleMatch:SetText(matchLabels[kind])
    self:ShowMatchFields()
    if kind == "quality" then
        -- Starting from an item, offer its quality, and gear only for gear.
        self.editQuality = suggestedQuality(from)
        self:LoadItemRule()
        return
    end
    if kind == "category" then
        -- Starting from a crafting material, offer its kind.
        self.editCategory = suggestedCategory(from)
        self:LoadItemRule()
        return
    end
    self.ruleItem.Instructions:SetText(matchHints[kind])
    -- Starting from an item, offer its name as the text to match. Switching
    -- back restores the item, fixed again when the editor opened for it.
    local text, fixed = "", false
    if kind == "name" then text = from and itemName(from) or ""
    elseif self.editItemID then text, fixed = tostring(self.editItemID), true
    elseif self.typedRuleID then text = tostring(self.typedRuleID) end
    self.ruleItem:SetEnabled(not fixed)
    if self.ruleItem:GetText() == text then self:LoadItemRule() else self.ruleItem:SetText(text) end
    if not fixed then self.ruleItem:SetFocus() end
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
    UI.Label(f, "Match items by", 16, -46, "GameFontHighlightSmall")
    self.ruleMatch = UI.MenuButton(f, matchLabels.id, 140, 16, -65, function(owner)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for _, kind in ipairs(matchKinds) do
                root:CreateRadio(matchLabels[kind], function() return self.editKind == kind end, function() self:SetRuleKind(kind) end)
            end
        end)
    end)
    local item = UI.Input(f, 164, -64, 254, matchHints.id)
    self.ruleQuality = UI.MenuButton(f, "", 150, 164, -65, function(owner)
        local _, _, gear = A.Rules:ParseQuality(self.editQuality)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for _, choice in ipairs(qualityChoices) do
                local value = A.Rules:QualityValue(choice[1], choice[2], gear)
                root:CreateRadio(qualityText(choice[1], choice[2]), function() return self.editQuality == value end, function()
                    self.editQuality = value
                    self:LoadItemRule()
                end)
            end
        end)
    end)
    self.ruleCategory = UI.MenuButton(f, "", 200, 164, -65, function(owner)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for _, category in ipairs(A.Rules.categories) do
                local key = category.key
                root:CreateRadio(category.label, function() return self.editCategory == key end, function()
                    self.editCategory = key
                    self:LoadItemRule()
                end)
            end
        end)
    end)
    UI.Tip(self.ruleCategory, "Crafting material", "Trade goods of this kind, as the auction house groups them. A new rule for one kind starts above a rule for all crafting materials.")
    self.ruleCategory:Hide()
    self.ruleGear = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    self.ruleGear:SetSize(25, 25)
    self.ruleGear:SetPoint("TOPLEFT", 322, -64)
    self.ruleGear:SetHitRectInsets(0, -70, 0, 0)
    self.ruleGear.Text:SetText("Gear only")
    self.ruleGear.Text:SetFontObject("GameFontHighlight")
    self.ruleGear:SetScript("OnClick", function(button)
        local level, better = A.Rules:ParseQuality(self.editQuality)
        self.editQuality = A.Rules:QualityValue(level, better, button:GetChecked() == true)
        self:LoadItemRule()
    end)
    UI.Tip(self.ruleGear, "Gear only", "Match only weapons and armor, including rings, necklaces, trinkets and cloaks.")
    self.ruleQuality:Hide()
    self.ruleGear:Hide()
    self.ruleScope = scopeButton(f, 26, function()
        self:SetRuleScope(self.editScope == "account" and "character" or "account")
    end, function() return self.editScope end)
    self.ruleScope:SetPoint("TOPLEFT", 428, -64)
    local recipient = UI.Input(f, 16, -211, 362, "Use mail settings")
    self.ruleItem, self.ruleRecipient = item, recipient
    self.editKind, self.editScope = "id", "account"
    item:SetMaxLetters(200)
    recipient:SetMaxLetters(100)
    self.ruleName = UI.Label(f, "", 16, -98, "GameFontHighlightSmall")
    self.ruleName:SetWidth(438)
    self.ruleMarkLabel = UI.Label(f, "", 16, -130, "GameFontHighlightSmall")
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
    self.ruleKeep = UI.Caption(f, "", 233, -152, 221, "GameFontHighlightSmall", "mint")
    self.ruleRecipientLabel = UI.Label(f, "When marked Mail, send to", 16, -191, "GameFontHighlightSmall")
    self.ruleChoose = self:ChooseButton(f, 386, -212, function() return recipient:GetText() end, function(address)
        self.pickedRuleAddress = address
        recipient:SetText(A.MailRoutes:DisplayName(address))
    end, true)
    self.ruleStatus = UI.Label(f, "", 16, -244, "GameFontHighlightSmall")
    self.ruleStatus:SetWidth(438)
    item:HookScript("OnTextChanged", function() self:LoadItemRule() end)
    local function nextField()
        if A.IsFeatureEnabled("mail") then recipient:SetFocus() else item:ClearFocus() end
    end
    item:SetScript("OnTabPressed", nextField)
    item:SetScript("OnEnterPressed", nextField)
    item:SetScript("OnEscapePressed", function() f:Hide() end)
    recipient:SetScript("OnEscapePressed", function() f:Hide() end)
    local function finish(revealKey)
        f:Hide()
        self:RefreshRules(revealKey)
        A.Mail:QueueDraftUpdate()
        A.Refresh()
    end
    local function saveRule()
        if A.readOnly then return end
        local match
        if self.editKind == "quality" then
            match = { quality = self.editQuality }
        elseif self.editKind == "category" then
            match = { category = self.editCategory }
        elseif self.editKind == "name" then
            local text = A.Rules:Normalize(item:GetText())
            if not text then
                self.ruleStatus:SetText("Enter part of the item name, up to " .. A.Rules.maxText .. " characters.")
                item:SetFocus()
                return
            end
            match = { text = text }
        else
            local id = itemID(item:GetText())
            if not id then self.ruleStatus:SetText("Enter an item ID or paste an item link."); item:SetFocus(); return end
            match = { id = id }
        end
        local scope = self.editScope
        local key = A.Rules:KeyFor(match, scope)
        local saved = A.Rules:Get(self.originalKey or key)
        local before = saved and saved.mark
        local mail = A.IsFeatureEnabled("mail")
        local address = mail and recipient:GetText():gsub("[%c|]", ""):match("^%s*(.-)%s*$") or ""
        if self.editMark and not A.IsFeatureEnabled(self.editMark) and self.editMark ~= before then
            self.ruleStatus:SetText("Choose an enabled mark for future copies.")
            return
        end
        if address == "" and not self.editMark then
            self.ruleStatus:SetText(mail and "Choose a future mark or enter a mail recipient." or "Choose a mark for future copies.")
            return
        end
        if self.pickedRuleAddress and A.MailRoutes:MatchesToField(address, self.pickedRuleAddress) then address = self.pickedRuleAddress end
        if self.originalKey and self.originalKey ~= key then
            local ok, reason = A.Store:MoveRule(self.originalKey, scope)
            if not ok then self.ruleStatus:SetText(reason or "That rule changed. Close the editor and try again."); return end
        end
        local function saveRecipient() return not mail or A.Store:SetRuleRecipient(match, address, scope) end
        local function saveMark() return A.Store:SetRuleMark(match, self.editMark, scope) ~= false end
        -- A rule left without a mark or a recipient is removed, losing its place
        -- and its off switch. Set the field that stays before clearing the other.
        local first, second = saveRecipient, saveMark
        if address == "" then first, second = saveMark, saveRecipient end
        if not (first() and second()) then
            self.ruleStatus:SetText("Your character name is loading. Try again in a moment.")
            return
        end
        finish(key)
        if self:AlertRuleLoop(key) then return end
        if self.editMark and self.editMark ~= before then self:OfferRuleApply(key) end
    end
    self.ruleRemove = UI.Button(f, "Remove rule", 106, 16, -274, function()
        local rule, kind, value, scope = A.Rules:Get(self.originalKey or self:EditorKey())
        if not rule or A.readOnly then return end
        local match = A.Rules:MatchOf(kind, value, rule)
        if A.IsFeatureEnabled("mail") then A.Store:SetRuleRecipient(match, "", scope) end
        A.Store:SetRuleMark(match, nil, scope)
        finish()
    end)
    UI.Tip(self.ruleRemove, "Remove rule", function()
        if A.IsFeatureEnabled("mail") then return "Clear the future mark and the shared mail recipient. Existing stacks keep their marks." end
        return "Clear the future mark. Existing stacks keep their marks."
    end)
    local cancel = UI.Button(f, "Cancel", 78, 268, -274, function() f:Hide() end)
    self.ruleSave = UI.Button(f, "Save rule", 98, 356, -274, saveRule)
    UI.Primary(self.ruleSave)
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

-- After a new mark is saved, offer to mark the matching stacks already in
-- the bags. Declining keeps the rule for items picked up later.
function S:OfferRuleApply(key)
    local rule = A.Rules:Get(key)
    if not rule or not rule.mark then return end
    local stacks = A.Store:RuleCandidates(key)
    if #stacks == 0 then return end
    local mark, state = rule.mark, A.states[rule.mark]
    local lines = { A.Rules:Describe(key) .. " matches " .. #stacks .. " unmarked stack(s) in your bags.", "" }
    for i = 1, math.min(#stacks, 8) do
        local stack = stacks[i]
        lines[#lines + 1] = (stack.link or ("Item " .. stack.itemID)) .. " x" .. stack.count
    end
    if #stacks > 8 then lines[#lines + 1] = "and " .. (#stacks - 8) .. " more" end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Mark them " .. state .. " now? Stacks you already marked keep their marks."
    A.UI:Confirm("BagMarks: Apply rule", table.concat(lines, "\n"), "Mark " .. #stacks .. " now", function()
        local marked = A.Store:ApplyRule(key, mark, stacks)
        A.Print("Marked " .. marked .. " stack(s) " .. state .. ".")
    end, "New items only")
end

-- Name, material and quality rules show which carried items they match, so
-- a rule can be checked before saving. ID rules show the item's name.
function S:RefreshRuleTarget()
    local matches
    if self.editKind == "quality" or self.editKind == "category" then
        local key = self:EditorKey()
        matches = function(copy) return A.Rules:Matches(key, copy.itemID, copy.link) end
    elseif self.editKind == "name" then
        local _, key = A.Rules:Normalize(self.ruleItem:GetText())
        if not key then
            self.ruleName:SetText("Matches any item whose name contains this text, ignoring case.")
            return
        end
        matches = function(_, name) return A.Rules:TextMatches(key, name) end
    else
        local id = itemID(self.ruleItem:GetText())
        self.ruleName:SetText(id and self:RuleName(id) or "")
        return
    end
    local names, seen = {}, {}
    for _, copy in pairs(A.inventory or {}) do
        local name = A.API:IsCarriedBag(copy.bag) and A.Rules:ItemName(copy.itemID, copy.link)
        if name and not seen[name] and matches(copy, name) then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    table.sort(names)
    if #names == 0 then
        self.ruleName:SetText("No item in your bags matches yet.")
        return
    end
    local shown = {}
    for i = 1, math.min(#names, previewLimit) do shown[i] = names[i] end
    local more = #names > previewLimit and (" and " .. (#names - previewLimit) .. " more") or ""
    self.ruleName:SetText("In your bags: " .. table.concat(shown, ", ") .. more)
end

function S:RefreshRuleEditor()
    local mail = A.IsFeatureEnabled("mail")
    local saved = A.Rules:Get(self.originalKey or self:EditorKey())
    saved = saved and (saved.mark or (mail and saved.to)) and saved
    self.ruleRemove:SetShown(saved and true or false)
    self.ruleFrame.TitleText:SetText(saved and "Edit item rule" or "Add item rule")
    local label = A.states[self.editMark] or "No automatic mark"
    local available = not self.editMark or A.IsFeatureEnabled(self.editMark)
    if not available then label = label .. " (off)" end
    if self.ruleMarkAvailable == false and available then self.ruleStatus:SetText("") end
    self.ruleMarkAvailable = available
    self.ruleMark:SetText(label)
    self.rulePaused:SetShown(not A.db.rememberItemTypes)
    local id = self.editKind == "id" and itemID(self.ruleItem:GetText())
    local keep = id and A.Stock:Target(id) or 0
    self.ruleKeep:SetShown(A.db.rememberItemTypes and keep > 0)
    if keep > 0 then self.ruleKeep:SetText("Keep " .. keep .. " on this character") end
    local hasMenu = MenuUtil and type(MenuUtil.CreateContextMenu) == "function" or false
    self.ruleMark:SetEnabled(hasMenu)
    self.ruleMatch:SetEnabled(hasMenu and not self.editingRule)
    if self.editKind == "quality" then
        local level, better, gear = A.Rules:ParseQuality(self.editQuality)
        self.ruleQuality:SetText(qualityText(level, better))
        self.ruleGear:SetChecked(gear)
    end
    if self.editKind == "category" then self.ruleCategory:SetText(A.Rules:Category(self.editCategory).label) end
    -- A saved rule's condition is its identity, as with the item field.
    self.ruleQuality:SetEnabled(hasMenu and not self.editingRule)
    self.ruleCategory:SetEnabled(hasMenu and not self.editingRule)
    self.ruleGear:SetEnabled(not A.readOnly and not self.editingRule)
    self.ruleScope:SetScope(self.editScope)
    self.ruleScope:SetEnabled(not A.readOnly)
    self.ruleMarkLabel:SetText(self.editScope == "character" and ("Mark new copies on " .. characterName() .. " only")
        or "Mark new copies on all characters")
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
    local rule = A.Rules:Get(self:EditorKey())
    self.pickedRuleAddress = nil
    self.editMark = rule and rule.mark
    self.ruleRecipient:SetText(A.MailRoutes:DisplayName(rule and rule.to))
    self:RefreshRuleTarget()
    self.ruleStatus:SetText(rule and rule.off and "This rule is turned off. Check its box in the list to turn it on." or "")
    self:RefreshRuleEditor()
end

-- Open the editor for a saved rule key, a new rule for one item (an
-- "id:" key without a saved rule), or a blank rule.
function S:EditRule(key, suggestedMark)
    if A.readOnly or not A.AnyFeatureEnabled() then return end
    if not self.ruleFrame then self:CreateRuleEditor() end
    self.ruleSearch:ClearFocus()
    local rule, kind, value, scope = A.Rules:Get(key)
    kind = kind or "id"
    self.editingRule = rule ~= nil
    self.originalKey = rule and key or nil
    self.editKind, self.editScope = kind, scope or "account"
    -- A new rule opened for one item can switch to its name and back.
    self.editItemID, self.typedRuleID = not rule and kind == "id" and value or nil, nil
    self.ruleMatch:SetText(matchLabels[kind])
    self.editQuality = kind == "quality" and value or nil
    self.editCategory = kind == "category" and value or nil
    self:ShowMatchFields()
    -- A saved rule's condition is its identity. Remove it to match differently.
    -- A new rule for one item can still switch to matching its name, material or quality.
    self.ruleItem:SetEnabled(value == nil)
    if kind == "quality" or kind == "category" then
        self:LoadItemRule()
    else
        self.ruleItem.Instructions:SetText(matchHints[kind])
        local text = kind == "name" and (rule and rule.text or value) or (value and tostring(value)) or ""
        -- Reopening the same rule must discard any edits cancelled last time.
        if self.ruleItem:GetText() == text then self:LoadItemRule() else self.ruleItem:SetText(text) end
    end
    if value and not self.editMark and suggestedMark and A.IsFeatureEnabled(suggestedMark) then
        self.editMark = suggestedMark
    end
    self:RefreshRuleEditor()
    self.ruleFrame:GetParent():Show()
    self.ruleFrame:Show()
    self.ruleFrame:Raise()
    if not value then self.ruleItem:SetFocus()
    elseif A.IsFeatureEnabled("mail") and (not self.editMark or self.editMark == "mail") then
        -- A Mail rule, or one that only chooses a recipient, needs a name next.
        self.ruleRecipient:SetFocus()
    end
end

-- An item's own rule for this character comes first, as it does when marking.
function S:EditItemRule(id, suggestedMark)
    local own = id and A.Rules:Get("c:id:" .. id)
    self:EditRule(id and ((own and "c:id:" or "a:id:") .. id), suggestedMark)
end

function S:OpenItemRoutes(id, suggestedMark)
    if not A.AnyFeatureEnabled() then return end
    self:Create()
    self.frame:Show()
    self:SelectTab("Item rules")
    if id then self:EditItemRule(id, suggestedMark) end
end
