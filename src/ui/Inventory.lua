-- Inventory pages share navigation, row spacing and paging. Build them on
-- first use. Painting a page never initiates a sale, deposit or attachment.
local _, A = ...
local UI, S = A.UI, A.Settings
local small = "GameFontHighlightSmall"
local colors = UI.colors

function S:OpenPage(name)
    self:Create()
    if not self.frame:IsShown() then
        self.selectedTab = name
        self.frame:Show()
    else self:SelectTab(name) end
    self.frame:Raise()
end

function S:LeaveInventoryPage()
    for _, field in ipairs({ self.bagSearch or false, self.stockSearch or false, self.guardGold or false }) do
        if field then field:ClearFocus() end
    end
    if self.targetFrame then self.targetFrame:Hide() end
    if self.review then self.review.selected = {} end
end

function S:RefreshIdentity()
    local name = A.MailRoutes:DisplayName(A.MailRoutes:PlayerAddress())
    self.character:SetText(name ~= "" and name or "BagMarks")
    local active = A.CanAct()
    self.activity:SetText(active and (A.mode and "Marking mode" or "Active") or (A.InCombat() and "In combat" or "Paused"))
    self.activity:SetTextColor(unpack(active and colors.mint or colors.warning))
    return self:RefreshSuggestions()
end

function S:RefreshSuggestions()
    -- A matching name or quality rule can still be waiting on item data.
    -- Ask once when displaying the count, even on a fresh login to Review.
    for _, row in ipairs(A.char.suggestions) do
        if row.repeated and A.IsFeatureEnabled(row.state) then self:RuleName(row.itemID) end
    end
    local list = A.Suggestions:List()
    local count = #list
    self.reviewBadge:SetText(count > 0 and tostring(count) or "")
    self.suggestionCount = count
    return list
end

function S:ItemIcon(texture, id)
    local ok, icon = pcall(C_Item and C_Item.GetItemIconByID, id)
    texture:SetTexture(ok and A.Safe(icon) and icon or "Interface\\Icons\\INV_Misc_QuestionMark")
end

function S:Search(parent, width, x, y, hint, changed)
    local field = UI.Input(parent, x, y, width, hint)
    field:SetMaxLetters(80)
    field:HookScript("OnTextChanged", changed)
    field:SetScript("OnEnterPressed", function() field:ClearFocus() end)
    field:SetScript("OnEscapePressed", function() field:SetText(""); field:ClearFocus() end)
    return field
end

function S:MakeList(panel, top, size, stride, refresh)
    local list = { rows = {}, size = size, page = 1, refresh = refresh }
    local w = self.width
    UI.Line(panel, 0, -top + 3, w)
    local function move(delta)
        if list.page + delta >= 1 and list.page + delta <= (list.pages or 1) then
            list.page = list.page + delta
            refresh()
        end
    end
    for i = 1, size do
        local row = UI.ListButton(panel, "", w, 0, -top - (i - 1) * stride, function(button)
            if button.data then list.click(button.data, button) end
        end)
        row:SetHeight(stride - 2)
        local fill = row:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints(row)
        fill:SetColorTexture(unpack(i % 2 == 0 and colors.row or colors.panel))
        row.fill = fill
        row.icon = UI.Icon(row, nil, 9, -math.floor((stride - 32) / 2), 30)
        row.title = UI.Caption(row, "", 49, -5, 204, nil, "text")
        row.detail = UI.Caption(row, "", 49, -22, 204, small, "muted")
        row:SetScript("OnMouseWheel", function(_, delta) move(delta > 0 and -1 or 1) end)
        row:EnableMouseWheel(true)
        UI.Tip(row, function(button) return button.data and button.title:GetText() end,
            function(button) return button.tip end)
        list.rows[i] = row
    end
    local center = top + math.floor(size * stride / 2)
    list.empty = UI.Caption(panel, "", 20, -center + 39, w - 40, "GameFontNormalLarge", "accent", "CENTER")
    list.hint = UI.Label(panel, "", 55, -center + 4, small)
    list.hint:SetWidth(w - 110)
    list.hint:SetJustifyH("CENTER")
    local bottom = -top - size * stride - 10
    UI.Line(panel, 0, bottom + 6, w)
    list.count = UI.Caption(panel, "", 0, bottom - 4, 250, small, "muted")
    list.previous = UI.Button(panel, "Previous", 82, w - 162, bottom, function() move(-1) end)
    list.next = UI.Button(panel, "Next", 72, w - 72, bottom, function() move(1) end)
    return list
end

function S:ShowList(list, entries, message, hint)
    list.pages = math.max(1, math.ceil(#entries / list.size))
    list.page = math.min(list.page, list.pages)
    local offset = (list.page - 1) * list.size
    for index, row in ipairs(list.rows) do
        local data = entries[index + offset]
        row.data = data
        row:SetShown(data ~= nil)
        if data then
            list.paint(row, data)
            self:ItemIcon(row.icon, data.itemID)
        end
        UI.RefreshTip(row)
        UI.RefreshTip(row.action)
    end
    list.empty:SetText(message)
    list.empty:SetShown(#entries == 0)
    list.hint:SetText(hint or "")
    list.hint:SetShown(#entries == 0)
    list.previous:SetEnabled(list.page > 1)
    list.next:SetEnabled(list.page < list.pages)
    list.previous:SetShown(list.pages > 1)
    list.next:SetShown(list.pages > 1)
    list.count:SetText(#entries > 0 and ("%d to %d of %d"):format(offset + 1, math.min(#entries, offset + list.size), #entries) or "")
end

local tiles = {
    { "junk", "Vendor", "junk", "accent" }, { "mail", "Mail", "mail", "sky" },
    { "bank", "Player Bank", "bank", "mint" }, { "held", "Held", "locked", "warning" },
}

local function destination(data)
    if data.kind == "mail" then return data.to and A.MailRoutes:DisplayName(data.to) or A.states[data.state] end
    if data.kind == "junk" then return "Vendor" end
    return data.kind == "bank" and "This character's bank" or "Keep in bags"
end

local function status(data)
    if data.held == "route" and data.label then return data.label end
    if data.held == "locked" then return "Locked" end
    local reason = A.Operations.holdReasons[data.held]
    if reason then return reason:sub(1, 1):upper() .. reason:sub(2) end
    if data.guard then return "Manual review" end
    return data.label or (data.kind == "junk" and "Ready to sell" or "Ready to deposit")
end

local function openItem(data, row)
    local item = data.item
    local live = A.API:Find(item.guid, false, true, item)
    if not live or live.count ~= item.count or live.itemID ~= item.itemID or live.link ~= item.link
        or A.Store:Get(item.guid) ~= data.state or A.char.marks[item.guid] ~= data.record
        or (not data.state and not A.char.review[item.guid]) then
        A.QueueRefresh(true)
        A.Print("This stack changed. Review the updated list and choose again.")
        return
    end
    A.UI:ItemMenu(row, live)
end

local function paintItem(row, data)
    local item = data.item
    local name = A.Rules:ItemName(item.itemID, item.link) or S:RuleName(item.itemID)
    local location = item.bag == 0 and "Backpack" or ("Bag " .. item.bag)
    local detail = location .. "   /   Slot " .. item.slot .. "   /   " .. (A.states[data.state] or "Unmarked")
    row.title:SetText(name)
    row.detail:SetText(detail)
    row.to:SetText(destination(data))
    local reason = status(data)
    row.status:SetText(reason)
    row.status:SetTextColor(unpack((data.held or data.guard) and colors.warning or colors.muted))
    row.amount:SetText(data.held and "Held" or ("x" .. data.count))
    row.amount:SetTextColor(unpack(data.held and colors.warning or colors.text))
    local left = data.whole - data.count
    row.value:SetText(data.held and ("x" .. data.whole) or data.price and A.API:CoinText(data.price * data.count)
        or left > 0 and ("Keep " .. left) or "Ready")
    row.value:SetTextColor(unpack(data.held and colors.muted or data.price and colors.accent or colors.mint))
    if data.state then
        row.mark:SetTexCoord(.075, .925, .075, .925)
        A.PaintIcon(row.mark, data.state, "Colorful")
    else UI.Glyph(row.mark, "warning", "warning") end
    row.tip = detail .. "\n" .. destination(data) .. "   /   " .. reason .. "\n"
        .. data.count .. " of " .. data.whole .. " planned. " .. left .. " stay in this stack."
        .. (data.guard and ("\nAutomatic selling skips this stack due to " .. A.Operations.holdReasons[data.guard] .. ".") or "")
        .. "\n\nClick to change the mark, make a rule or set a quantity to keep."
end

-- Overview can stop a batch but never starts one. Reject clicks on a
-- previous job if the queue changes between painting and clicking.
local function actionForContext()
    local job = A.Operations.job
    if job then return job, "Stop " .. ({ junk = "selling", mail = "attaching", bank = "depositing" })[job.kind] end
    if A.mode then return "mode", "Stop marking" end
    if S.suggestionCount > 0 then return "rules", "Review suggestions (" .. S.suggestionCount .. ")" end
    if S.overview.total == 0 then return "mode", "Start marking" end
    return "stock", "Manage stock"
end

function S:RefreshBagAction()
    if not self.overview or not self.panels.Overview:IsVisible() then return end
    local action, label = actionForContext()
    self.bagAction.action = action
    self.bagAction:SetText(label)
    self.bagAction:SetEnabled(A.CanAct() and true or false)
end

function S:CreateOverview(panel)
    local w = self.width
    self.summary = {}
    for i, tile in ipairs(tiles) do
        local key = tile[1]
        local frame = UI.Panel(panel, (i - 1) * 166, 0, 156, 80)
        local button = UI.ListButton(frame, "", 156, 0, 0, function()
            self.overview.filter = self.overview.filter ~= key and key or nil
            self.overview.page = 1
            self:RefreshOverview()
        end)
        button:SetHeight(80)
        local icon = UI.Icon(button, nil, 12, -11, 19)
        A.PaintIcon(icon, tile[3], "Colorful")
        UI.Caption(button, tile[2], 38, -11, 106, nil, tile[4])
        frame.total = UI.Caption(button, "", 12, -31, 132, "GameFontNormalLarge", "text")
        frame.detail = UI.Caption(button, "", 12, -56, 132, small, "muted")
        frame.button = button
        UI.Tip(button, tile[2], function() return frame.tip end)
        self.summary[key] = frame
    end
    self.bagSearch = self:Search(panel, 322, 0, -94, "Find an item, recipient or mark", function()
        self.overview.page = 1
        self:RefreshOverview()
    end)
    self.bagAll = UI.Button(panel, "Show all", 98, 332, -94, function()
        self.overview.page, self.overview.filter = 1, nil
        self.bagSearch:SetText("")
        self.bagSearch:ClearFocus()
        self:RefreshOverview()
    end)
    self.bagAction = UI.Primary(UI.Button(panel, "", 200, w - 200, -94, function(button)
        local action = actionForContext()
        if not A.CanAct() or action ~= button.action then self:RefreshBagAction(); return end
        if type(action) == "table" then A.Operations:Stop()
        elseif action == "rules" then self:OpenReview("rules")
        elseif action == "mode" then A.ToggleMode()
        else self:OpenPage("Stock") end
    end))
    UI.Tip(self.bagAction, "Next step", function()
        local which = self.bagAction.action
        if type(which) == "table" then return "Stop before the next stack. Items already processed stay where they are." end
        if which == "rules" then return "Choose which repeat sales and mail to remember on this character." end
        if which == "mode" then
            return A.mode and "End marking mode and return to your usual mouse shortcut."
                or "Use the marking mouse button without holding a modifier key."
        end
        return "Set quantities to keep in your bags or supply other characters."
    end)
    UI.Label(panel, "Item", 49, -136, small)
    UI.Label(panel, "Destination", 288, -136, small)
    UI.Label(panel, "Plan", w - 42, -136, small)
    local list = self:MakeList(panel, 159, 6, 48, function() self:RefreshOverview() end)
    self.overview = list
    for _, row in ipairs(list.rows) do
        row.mark = UI.Icon(row, nil, 260, -13, 20)
        row.to = UI.Caption(row, "", 288, -5, 193, nil, "text")
        row.status = UI.Caption(row, "", 288, -22, 193, small)
        row.amount = UI.Caption(row, "", w - 161, -5, 148, nil, nil, "RIGHT")
        row.value = UI.Caption(row, "", w - 161, -22, 148, small, nil, "RIGHT")
    end
    list.click, list.paint = openItem, paintItem
end

function S:NeedsVendorPrice(id)
    local pending = self.overview and self.overview.pendingPrices
    return pending and pending[id] and self.panels.Overview:IsVisible()
end

function S:RefreshOverview()
    local active, list = A.CanAct(), self.overview
    local plan = active and A.Operations:Plan(A.inventory or {}, nil, A.db.autoSellJunk) or {}
    local query = self.bagSearch:GetText():lower()
    local shown, totals, copper, recipients, people = {}, { mail = 0, bank = 0, junk = 0, held = 0 }, 0, {}, 0
    list.pendingPrices = {}
    for _, data in ipairs(plan) do
        local key = data.held and "held" or data.kind
        totals[key] = totals[key] + 1
        -- A link can already display the name while GetItemInfo is still
        -- loading the price. Watch the entire plan, including filtered rows.
        if data.held == "value" and data.item.noValue ~= true then list.pendingPrices[data.itemID] = true end
        if key == "junk" then copper = copper + data.count * data.price end
        if key == "mail" and not recipients[data.to] then recipients[data.to], people = true, people + 1 end
        if (not list.filter or list.filter == key) and (query == "" or
            table.concat({ A.Rules:ItemName(data.itemID, data.link) or "", data.itemID, destination(data),
                A.states[data.state] or "Unmarked", data.label or "", data.held or "", status(data) }, " "):lower():find(query, 1, true)) then
            shown[#shown + 1] = data
        end
    end
    local detail = { junk = copper > 0 and A.API:CoinText(copper) or "No sale planned",
        bank = "This character's bank", mail = people .. (people == 1 and " recipient" or " recipients"), held = "Staying in bags" }
    for key, frame in pairs(self.summary) do
        local selected = key == list.filter
        UI.Skin(frame, selected and "active" or "panel", selected and "brass" or "edge")
        frame.total:SetText(active and (totals[key] .. (totals[key] == 1 and " stack" or " stacks")) or "Paused")
        frame.detail:SetText(active and detail[key] or "")
        frame.tip = detail[key] .. "\n" .. (selected and "Click to show everything." or "Click to see just these items.")
        UI.RefreshTip(frame.button)
    end
    self.bagAll:SetEnabled(list.filter ~= nil or query ~= "")
    list.total = #plan
    self:RefreshBagAction()
    local empty, hint = "No items match this view", "Change the destination or clear your search to see other marks."
    if not active then empty, hint = "Inventory paused", A.InCombat() and "Your inventory will update after combat." or "Enable BagMarks in General to see your inventory."
    elseif #plan == 0 then
        empty = "Your bags are ready to organize"
        hint = A.Interaction:Hint() .. "\nMark an item in your bags to see its destination and quantity here."
    end
    self:ShowList(list, shown, empty, hint)
end
