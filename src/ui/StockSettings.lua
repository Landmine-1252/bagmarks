-- One goal per character and item. The owner keeps that many in carried
-- bags. Other characters see the same goal as a request for missing units.
local _, A = ...
local S, UI = A.Settings, A.UI
local small = "GameFontHighlightSmall"

local function ownerName(guid)
    local row = A.db.roster[guid]
    if not row then return guid == A.Rules:PlayerGUID() and "This character" or "Unknown character" end
    return A.MailRoutes:DisplayName(row.address)
end

function S:Characters(skill)
    local choices = {}
    for guid, row in pairs(A.db.roster) do
        if not skill or row.crafts[skill] then choices[#choices + 1] = { guid = guid, address = row.address } end
    end
    table.sort(choices, function(a, b) return a.address < b.address end)
    return choices
end

local function age(row)
    local now = A.API:Now()
    if not now or not row or not row.seen or row.seen > now then return "Needs a login" end
    local delta = now - row.seen
    if delta < 60 then return "Just now" end
    if delta < 3600 then return math.floor(delta / 60) .. " min ago" end
    if delta < 86400 then return math.floor(delta / 3600) .. " hr ago" end
    local days = math.floor(delta / 86400)
    return days .. (days == 1 and " day ago" or " days ago")
end

local function offerSupply(data)
    if not A.CanAct() then return end
    A.Store:RefreshInventory()
    local plan = A.Stock:SupplyPlan(data.guid, data.itemID)
    if not plan then
        A.Print("No spare, unmarked copies are ready. Check stock, mail rules and free bag space.")
        S:Refresh()
        return
    end
    UI:Confirm("Supply " .. ownerName(data.guid), "Set aside " .. plan.count .. " x " .. S:RuleName(plan.id)
        .. " for " .. plan.address .. "?\n\nBagMarks will mark " .. #plan.items
        .. " stack(s) for Mail. Any split happens at the mailbox. Review your draft before clicking Send.",
        "Mark for Mail", function()
            if not A.Stock:Supply(plan) then A.Print("Stock or items changed. Review this target again.") end
            S:Refresh()
        end)
end

function S:CreateStock(panel)
    local w = self.width
    local list = self:MakeList(panel, 91, 7, 45, function() self:RefreshStock() end)
    self.stock = list
    self.stockSearch = self:Search(panel, 289, 0, 0, "Find an item or character", function()
        list.page = 1
        self:RefreshStock()
    end)
    list.filter = UI.MenuButton(panel, "All characters", 204, 299, 0, function(owner)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            local function option(guid, name)
                root:CreateRadio(name, function() return list.guid == guid end, function()
                    list.guid, list.page = guid, 1
                    self:RefreshStock()
                end)
            end
            option(nil, "All characters")
            local choices = self:Characters()
            if #choices > 10 then root:SetScrollMode(320) end
            for _, row in ipairs(choices) do option(row.guid, row.address) end
        end)
    end)
    list.add = UI.Primary(UI.Button(panel, "Add target", 141, w - 141, 0, function() self:OpenTarget(nil, list.guid) end))
    list.explain = UI.Caption(panel, "", 0, -35, w, small, "muted")
    UI.Label(panel, "Item", 49, -67, small)
    UI.Label(panel, "Character", 244, -67, small)
    UI.Label(panel, "In bags / Target", 402, -67, small)
    list.send = self:Check(panel, "supplyStock", "Mark new pickups to fill shortages on my other characters", 0, -459, w - 138,
        function() return A.char.supplyStock end, function(key, on) A.Stock:SetRouting(key, on) end)
    UI.Tip(list.send, "Supply other characters", "Mark unassigned new pickups for Mail on this character. Fill the largest known shortage first. Manual recipients and item rules take priority.")
    list.routes = UI.Button(panel, "Professions", 120, w - 120, -458, function() self:SelectTab("Professions") end)
    for _, row in ipairs(list.rows) do
        row.title:SetWidth(185)
        row.detail:SetWidth(185)
        row.owner = UI.Caption(row, "", 244, -4, 146, nil, "text")
        row.age = UI.Caption(row, "", 244, -21, 146, small, "muted")
        row.amount = UI.Caption(row, "", 402, -4, 132, nil, "text")
        row.need = UI.Caption(row, "", 402, -21, 132, small)
        row.track = UI.Line(row, 402, -39, 132, 3, "edge")
        row.transit = UI.Line(row, 402, -39, 132, 3, "sky")
        row.filled = UI.Line(row, 402, -39, 132, 3, "mint")
        row.transit:SetDrawLayer("ARTWORK", 1)
        row.filled:SetDrawLayer("ARTWORK", 2)
        row.action = UI.Button(row, "", 94, w - 105, -9, function()
            if row.data.supply then offerSupply(row.data) else self:OpenTarget(row.data.itemID, row.data.guid, true) end
        end)
        UI.Tip(row.action, "Stock target", function()
            if row.data and row.data.supply then return "Preview spare copies to mark for Mail. Click the row to edit the target." end
            return "Change the quantity or clear an incoming delivery."
        end)
    end
    list.click = function(data) self:OpenTarget(data.itemID, data.guid, true) end
    list.paint = function(row, data)
        local roster = A.db.roster[data.guid]
        local count, incoming = roster and roster.counts[data.itemID] or 0, roster and roster.incoming[data.itemID] or 0
        local need = A.Stock:Need(data.guid, data.itemID)
        row.title:SetText(self:RuleName(data.itemID))
        row.owner:SetText(ownerName(data.guid))
        row.age:SetText(age(roster))
        row.amount:SetText((roster and roster.seen and tostring(count) or "?") .. " / " .. data.goal)
        local here = data.guid == A.Rules:PlayerGUID()
        row.detail:SetText(incoming > 0 and (incoming .. " in transit") or (here and "This character" or "Other character"))
        row.need:SetText(not need and "Refresh on login" or need > 0 and ("Needs " .. need)
            or count > data.goal and (count - data.goal .. " spare") or incoming > 0 and "On the way" or "Stocked")
        row.need:SetTextColor(unpack(not need and UI.colors.muted or need > 0 and UI.colors.warning or UI.colors.mint))
        local function progress(line, amount)
            line:SetShown(need ~= nil and amount > 0)
            line:SetWidth(math.max(1, math.min(132, math.floor(132 * amount / data.goal + .5))))
        end
        progress(row.filled, count)
        progress(row.transit, count + incoming)
        row.track:SetShown(need ~= nil)
        if not here and need and need > 0 then
            list.outgoing = list.outgoing or A.Operations:Plan(A.inventory or {}, nil, A.db.autoSellJunk)
            data.supply = A.Stock:SupplyPlan(data.guid, data.itemID, list.outgoing)
        end
        row.action:SetText(data.supply and "Supply" or "Edit")
        row.action:SetEnabled(A.CanAct() and not A.Operations.job and true or false)
        row.tip = (roster and roster.address or data.guid) .. "\n" .. row.amount:GetText() .. " in bags   /   " .. incoming
            .. " in transit\n" .. row.need:GetText() .. "\n\nClick to edit this target."
    end
end

function S:RefreshStock()
    local list, entries = self.stock, {}
    list.outgoing = nil
    local query = self.stockSearch:GetText():lower()
    if list.guid and not A.db.roster[list.guid] then list.guid = nil end
    for guid, targets in pairs(A.db.targets) do
        if not list.guid or guid == list.guid then
            for id, goal in pairs(targets) do
                local name = self:RuleName(id)
                if (name .. " " .. ownerName(guid) .. " " .. id):lower():find(query, 1, true) then
                    entries[#entries + 1] = { guid = guid, itemID = id, goal = goal, name = name }
                end
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        if a.itemID ~= b.itemID then return a.itemID < b.itemID end
        return a.guid < b.guid
    end)
    list.filter:SetText(list.guid and ownerName(list.guid) or "All characters")
    list.explain:SetText("Carried bags only. Log in to each character to refresh counts. Supply pauses after seven days.")
    list.add:SetEnabled(A.CanAct() and A.Rules:PlayerGUID() ~= nil and not A.Operations.job and true or false)
    list.send:SetShown(A.IsFeatureEnabled("mail"))
    list.routes:SetShown(A.IsFeatureEnabled("mail"))
    local empty = not next(A.db.targets)
    self:ShowList(list, entries, empty and "How much do you want to keep?" or "No matching targets",
        empty and "Choose Add target or open an item's mark menu and choose Keep quantity."
        or "Try another item name or switch to All characters.")
    if self.targetFrame and self.targetFrame:IsVisible() then self:RefreshTarget() end
end

local function inputAmount()
    local text = S.targetCount:GetText()
    local count = text:match("^%d+$") and tonumber(text)
    if count and count > 0 and count <= A.Stock.max then return count end
end

local function targetPreview()
    local f, count = S.targetFrame, inputAmount()
    local id, row = S.ItemIDFrom(S.targetItem:GetText()), A.db.roster[f.guid]
    local ready = A.CanAct() and f.guid and not A.Operations.job and id and count
    f.rule:SetEnabled(ready and true or false)
    f.save:SetEnabled(ready and true or false)
    local text = "Only the excess can leave these bags with BagMarks."
    if S.targetCount:GetText() ~= "" and not count then
        text = "Enter a whole number from 1 to 99,999."
    elseif id and count and A.Stock:Need(f.guid, id) ~= nil then
        local bags = row.counts[id] or 0
        local short = count - bags - (row.incoming[id] or 0)
        if bags > count then text = ("Keep %d in bags. Up to %d can leave."):format(count, bags - count)
        elseif short > 0 then text = ("Keep all %d in bags. Still needs %d."):format(bags, short)
        else text = "Target covered. All copies in bags stay here." end
    elseif id and count then text = "Log in to this character to refresh the count." end
    f.status:SetText(text)
    f.status:SetTextColor(unpack((count or S.targetCount:GetText() == "") and UI.colors.muted or UI.colors.warning))
end

local function saveTarget(editRule)
    local f = S.targetFrame
    local id, count = S.ItemIDFrom(S.targetItem:GetText()), inputAmount()
    if not id or not count then
        f.status:SetText("Enter an item ID and a whole number from 1 to 99,999.")
        return
    end
    if not A.Stock:SetTarget(f.guid, id, count) then
        f.status:SetText("Wait for the current operation or combat to finish.")
        return
    end
    f:Hide()
    S.stock.page = 1
    if editRule == true and f.guid == A.Rules:PlayerGUID() then
        S:OpenItemRoutes()
        S:EditRule("c:id:" .. id)
        return
    end
    S:Refresh()
end

function S:CreateTarget()
    local shade = CreateFrame("Frame", nil, self.frame)
    shade:SetAllPoints(self.frame)
    shade:SetFrameLevel(self.frame:GetFrameLevel() + 16)
    shade:EnableMouse(true)
    local dim = shade:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints(shade)
    dim:SetColorTexture(.02, .03, .04, .78)
    shade:Hide()
    local f = UI.Window("BagMarksStockTarget", "Stock target", 482, 356, shade)
    f:SetFrameLevel(shade:GetFrameLevel() + 1)
    self.targetFrame = f
    UI.Label(f, "Item ID or link", 20, -42, "GameFontNormal")
    self.targetItem = UI.Input(f, 20, -62, 313, "Shift + left-click an item or enter its ID")
    self.targetItem:SetMaxLetters(300)
    f.pick = UI.MenuButton(f, "In bags", 119, 343, -62, function(owner)
        local choices, seen = {}, {}
        for _, item in pairs(A.inventory or {}) do
            local id = item.itemID
            if A.API:IsCarriedBag(item.bag) and not seen[id] then
                choices[#choices + 1] = { name = self:RuleName(id), id = id }
                seen[id] = true
            end
        end
        table.sort(choices, function(a, b) return a.name < b.name end)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(#choices == 0 and "No items in your bags" or "Choose an item")
            if #choices > 10 then root:SetScrollMode(320) end
            for _, item in ipairs(choices) do
                root:CreateButton(item.name, function()
                    self.targetItem:SetText(tostring(item.id))
                    self.targetCount:SetFocus()
                end)
            end
        end)
    end)
    f.itemName = UI.Caption(f, "", 20, -93, 442, small, "accent")
    UI.Label(f, "Character", 20, -122, "GameFontNormal")
    UI.Label(f, "Keep in bags", 343, -122, "GameFontNormal")
    f.owner = UI.MenuButton(f, "", 313, 20, -143, function(owner)
        local choices = self:Characters()
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle("Log in to add more characters")
            if #choices > 10 then root:SetScrollMode(320) end
            for _, row in ipairs(choices) do
                root:CreateRadio(row.address, function() return f.guid == row.guid end, function()
                    f.guid = row.guid
                    self:RefreshTarget(true)
                end)
            end
        end)
    end)
    self.targetCount = UI.Input(f, 343, -143, 119, "Quantity")
    self.targetCount:SetMaxLetters(5)
    f.info = UI.Panel(f, 20, -185, 442, 72)
    f.counts = UI.Caption(f.info, "", 12, -11, 279, nil, "text")
    f.status = UI.Caption(f.info, "", 12, -40, 418, small, "muted")
    f.clear = UI.Button(f.info, "Clear transit", 119, 311, -7, function()
        local guid, id = f.guid, self.ItemIDFrom(self.targetItem:GetText())
        local row = A.db.roster[guid]
        if row and row.incoming[id] then
            local amount = row.incoming[id]
            UI:Confirm("Clear incoming stock?", "Stop counting the " .. amount .. " units sent to " .. row.address
                .. "? This allows another character to supply them again.", "Clear transit", function()
                if not A.readOnly and row == A.db.roster[guid] and row.incoming[id] == amount then row.incoming[id] = nil end
                self:Refresh()
            end)
        end
    end)
    f.rule = UI.Button(f, "Save and set rule", 144, 20, -267, function() saveTarget(true) end)
    UI.Tip(f.rule, "Save and set rule", "Save the quantity, then choose how to handle new copies on this character. You can apply that rule to unmarked items you already have.")
    f.help = UI.Caption(f, "", 173, -272, 289, small, "muted")
    f.remove = UI.Button(f, "Remove target", 119, 20, -311, function()
        local id, guid = self.ItemIDFrom(self.targetItem:GetText()), f.guid
        if not id or not guid then return end
        local amount = A.Stock:Target(id, guid)
        UI:Confirm("Remove stock target?", "Stop keeping " .. amount .. " x " .. self:RuleName(id) .. " on "
            .. ownerName(guid) .. "? Marked items can leave the bags on the next visit.", "Remove", function()
            if A.Stock:Target(id, guid) == amount and A.Stock:SetTarget(guid, id, 0) then f:Hide() end
        end)
    end)
    UI.Button(f, "Cancel", 88, 241, -311, function() f:Hide() end)
    f.save = UI.Primary(UI.Button(f, "Save target", 123, 339, -311, saveTarget))
    self.targetItem:HookScript("OnTextChanged", function() self:RefreshTarget(true) end)
    self.targetCount:HookScript("OnTextChanged", targetPreview)
    self.targetItem:SetScript("OnEnterPressed", function() self.targetCount:SetFocus() end)
    self.targetCount:SetScript("OnEnterPressed", saveTarget)
    for _, field in ipairs({ self.targetItem, self.targetCount }) do
        field:SetScript("OnEscapePressed", function() f:Hide() end)
        field:SetScript("OnTabPressed", function()
            if self.targetItem:IsEnabled() and field == self.targetCount then self.targetItem:SetFocus()
            else self.targetCount:SetFocus() end
        end)
    end
    f:HookScript("OnHide", function()
        self.targetItem:ClearFocus()
        self.targetCount:ClearFocus()
        shade:Hide()
        A.Mail:QueueDraftUpdate()
    end)
end

function S:RefreshTarget(load)
    local f, id = self.targetFrame, self.ItemIDFrom(self.targetItem:GetText())
    local row = A.db.roster[f.guid]
    local goal = id and A.Stock:Target(id, f.guid) or 0
    f.owner:SetText(row and row.address or ownerName(f.guid))
    f.itemName:SetText(id and self:RuleName(id) or "Choose an item from your bags or enter its ID.")
    f.counts:SetText(id and row and row.seen and ((row.counts[id] or 0) .. " in bags   /   " .. (row.incoming[id] or 0) .. " in transit") or "No count available")
    f.clear:SetShown(id and row and row.incoming[id] and true or false)
    local own = f.guid == A.Rules:PlayerGUID()
    f.rule:SetShown(own)
    f.help:ClearAllPoints()
    f.help:SetPoint("TOPLEFT", own and 173 or 20, -272)
    f.help:SetWidth(own and 289 or 442)
    f.help:SetText(not own and "Use Supply on the Stock page to help fill this target."
        or "Choose where the excess goes next.")
    f.remove:SetShown(goal > 0)
    if load then self.targetCount:SetText(goal > 0 and tostring(goal) or "") end
    targetPreview()
end

function S:OpenTarget(id, guid, edit)
    if not A.CanAct() or not A.Rules:PlayerGUID() then return end
    self:OpenPage("Stock")
    if not self.targetFrame then self:CreateTarget() end
    local f = self.targetFrame
    f.guid = guid or A.Rules:PlayerGUID()
    f:GetParent():Show()
    f:Show()
    self.targetItem:SetEnabled(not edit)
    f.pick:SetEnabled(not edit)
    f.owner:SetEnabled(not edit)
    self.targetItem:SetText(id and tostring(id) or "")
    self:RefreshTarget(true)
    if id then self.targetCount:SetFocus(); self.targetCount:HighlightText()
    else self.targetItem:SetFocus() end
end
