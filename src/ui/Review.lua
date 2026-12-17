-- Approve suggestions together or open the existing editor for one. Cleanup
-- observations live in a separate list and can never be approved as rules.
local _, A = ...
local UI, S = A.UI, A.Settings
local small = "GameFontHighlightSmall"

local function plural(n, noun)
    return n .. " " .. noun .. (n == 1 and "" or "s")
end

function S:OpenReview(mode)
    self:OpenPage("Review")
    if self.review then
        self.review.mode, self.review.page, self.review.selected = mode, 1, {}
        self:Refresh()
    end
end

local function description(data)
    if data.state == "junk" then return "Mark as Junk", "Sold in separate batches" end
    if data.state == "mail" then
        return "Mail to " .. A.MailRoutes:DisplayName(data.to), data.oneOff and "Save this recipient" or "Follow mail settings"
    end
    return data.reason, plural(data.count, "unit") .. " in " .. plural(#data.stacks, "stack")
end

local function toggle(row)
    local list, data = S.review, row.data
    if not data or list.mode ~= "rules" then return end
    list.selected[data] = not list.selected[data] or nil
    S:RefreshReview()
end

local function dismiss(data)
    if data.history then A.Insights:Dismiss(data)
    elseif A.Suggestions:ForItem(data.itemID) == data then A.Suggestions:Dismiss(data.itemID) end
    S:Refresh()
end

local function cleanupActions(data, row)
    if not A.CanAct() then return end
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(S:RuleName(data.itemID) .. "  x" .. data.count)
        for _, state in ipairs(A.markOrder) do
            if A.IsFeatureEnabled(state) then
                root:CreateButton("Mark " .. plural(#data.stacks, "stack") .. " as " .. A.states[state] .. "...", function()
                    UI:Confirm("Review cleanup", "Mark " .. plural(#data.stacks, "unmarked stack") .. " of "
                        .. S:RuleName(data.itemID) .. " as " .. A.states[state] .. "?\n\n"
                        .. "This affects " .. plural(data.count, "unit") .. " in your bags. No rule will be created."
                        .. (state == "junk" and A.db.autoSellJunk and "\n\nAutomatic selling is on. Eligible Junk sells at your next merchant." or ""),
                        "Mark stacks", function()
                            if not A.CanAct() or A.Operations.job then return end
                            A.Store:RefreshInventory()
                            for _, fresh in ipairs(A.Insights:Cleanup()) do
                                if fresh.history == data.history and fresh.count == data.count and #fresh.stacks == #data.stacks then
                                    local ok, reason = A.Store:SetStacks(data.stacks, state)
                                    if not ok then A.Print(reason) end
                                    return
                                end
                            end
                            A.Print("Those items changed. Review your cleanup list again.")
                            S:Refresh()
                        end)
                end)
            end
        end
        root:CreateButton("Keep quantity...", function() S:OpenTarget(data.itemID) end)
        root:CreateButton("Item rule...", function() S:OpenItemRoutes(data.itemID) end)
    end)
end

local function approve()
    local selected, lines, owner = {}, {}, A.Rules:PlayerGUID()
    if not A.CanAct() or not owner or S.review.mode ~= "rules" then return end
    for _, row in ipairs(A.Suggestions:List()) do
        if S.review.selected[row] then
            local action, detail = description(row)
            selected[#selected + 1] = row
            lines[#lines + 1] = S:RuleName(row.itemID) .. "   /   " .. action
            if row.to then lines[#lines + 1] = "    " .. detail end
        end
    end
    if #selected == 0 then return end
    local auto = A.db.autoSellJunk
    local summary = "Save " .. plural(#selected, "rule") .. " for this character? Existing stacks keep their marks.\n\n"
        .. table.concat(lines, "\n")
        .. (auto and "\n\nAutomatic selling is on. Eligible Junk sells at your next merchant." or "")
    UI:Confirm("Approve item rules", summary, "Save " .. plural(#selected, "rule"), function()
        if auto == A.db.autoSellJunk and A.Store:ApproveSuggestions(selected, owner) then
            A.Print("Saved " .. plural(#selected, "character rule") .. ". Manage them in Item rules.")
        else A.Print("Your suggestions or settings changed. Review the list before saving.") end
        S:Refresh()
    end)
end

function S:CreateReview(panel)
    local w = self.width
    local list = self:MakeList(panel, 95, 7, 45, function() self:RefreshReview() end)
    list.mode, list.selected = "rules", {}
    self.review = list
    list.rules = UI.Button(panel, "Rule suggestions", 176, 0, 0, function() self:OpenReview("rules") end)
    list.cleanup = UI.Button(panel, "Cleanup", 142, 182, 0, function() self:OpenReview("cleanup") end)
    list.selectAll = UI.Button(panel, "Select all", 128, w - 128, 0, function()
        local selectAll = list.chosen < #list.entries
        list.selected = {}
        if selectAll then for _, row in ipairs(list.entries) do list.selected[row] = true end end
        self:RefreshReview()
    end)
    list.tracking = self:Check(panel, "trackCleanup", "Track bag counts", w - 158, 0, 158,
        function() return A.char.trackCleanup end, function(_, on)
            A.char.trackCleanup = on
            if not on then A.char.cleanup = {} end
            self:RefreshReview()
        end)
    UI.Tip(list.tracking, "Cleanup history", "Compare your bag counts over time. Turning this off clears this character's history.")
    list.summary = UI.Caption(panel, "", 0, -39, w, small, "muted")
    UI.Label(panel, "Item", 77, -71, small)
    list.heading = UI.Label(panel, "", 290, -71, small)
    list.approve = UI.Primary(UI.Button(panel, "", 170, w - 170, -461, approve))
    list.manage = UI.Button(panel, "Item rules", 128, w - 128, -461, function() S:OpenItemRoutes() end)
    list.note = UI.Caption(panel, "", 0, -465, w - 180, small, "muted")
    for _, row in ipairs(list.rows) do
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(24, 24)
        row.check:SetPoint("TOPLEFT", 5, -9)
        row.check:SetScript("OnClick", function() toggle(row) end)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("TOPLEFT", 36, -6)
        for _, label in ipairs({ row.title, row.detail }) do
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 77, label == row.title and -4 or -21)
            label:SetWidth(201)
        end
        row.action = UI.Caption(row, "", 290, -4, 189, nil, "accent")
        row.source = UI.Caption(row, "", 290, -21, 189, small, "muted")
        row.edit = UI.Button(row, "Edit", 65, w - 165, -9, function(button)
            if row.data then
                if row.data.history then cleanupActions(row.data, button)
                else self:EditSuggestion(row.data) end
            end
        end)
        row.dismiss = UI.Button(row, "Dismiss", 82, w - 93, -9, function() if row.data then dismiss(row.data) end end)
        UI.Tip(row.dismiss, "Dismiss", "Forget these observations. A new pattern can suggest this item again.")
    end
    list.click = function(data, row)
        if data.history then cleanupActions(data, row) else toggle(row) end
    end
    list.paint = function(row, data)
        local cleanup = data.history ~= nil
        row.check:SetShown(not cleanup)
        row.check:SetChecked(list.selected[data] == true)
        row.fill:SetColorTexture(unpack(list.selected[data] and UI.colors.active or UI.colors.panel))
        row.title:SetText(self:RuleName(data.itemID))
        row.detail:SetText(cleanup and "Unmarked" or ("Item " .. data.itemID))
        local action, source = description(data)
        row.action:SetText(action)
        row.source:SetText(source)
        row.action:SetTextColor(unpack(cleanup and UI.colors.text or data.state == "junk" and UI.colors.warning or UI.colors.sky))
        row.edit:SetText(cleanup and "Mark" or "Edit")
        row.tip = action .. "\n" .. source .. "\nItem " .. data.itemID .. "\n\n"
            .. (cleanup and "Review these stacks before marking them." or "Click to select. Edit opens the full rule.")
    end
end

function S:RefreshReview(suggestions)
    local list = self.review
    local rules = list.mode == "rules"
    suggestions = suggestions or self:RefreshSuggestions()
    local cleanup = A.Insights:Cleanup()
    UI.Select(list.rules, rules)
    UI.Select(list.cleanup, not rules)
    list.rules:SetText("Rule suggestions (" .. #suggestions .. ")")
    list.cleanup:SetText("Cleanup (" .. #cleanup .. ")")
    list.tracking:SetShown(not rules)
    list.tracking:SetChecked(A.char.trackCleanup)
    list.heading:SetText(rules and "New copies" or "Why review")
    list.selectAll:SetShown(rules)
    list.approve:SetShown(rules)
    list.manage:SetShown(not rules)
    list.summary:SetText(rules and "Choose the rules to save. They apply only to future pickups on this character."
        or "Based on bag counts. An unchanged count can still mean you used and replaced items.")
    local entries = rules and suggestions or cleanup
    list.entries = entries
    local chosen, valid = 0, {}
    for _, data in ipairs(entries) do
        if list.selected[data] then chosen, valid[data] = chosen + 1, true end
    end
    list.chosen, list.selected = chosen, valid
    list.selectAll:SetEnabled(#entries > 0)
    list.selectAll:SetText(chosen > 0 and chosen == #entries and "Clear selection" or "Select all")
    list.approve:SetEnabled(A.CanAct() and chosen > 0 and true or false)
    list.approve:SetText(chosen > 0 and ("Review " .. chosen .. " selected") or "Review selected")
    list.note:SetText(rules and (chosen .. " selected   /   " .. (A.db.autoSellJunk and "Automatic selling on" or "Manual sale preview"))
        or "Dismiss to start watching an item again from today.")
    local title = rules and "No rules waiting for review" or "No cleanup needed"
    local hint = rules and "Mark an item by hand and sell it twice, or mail it twice to the same recipient."
        or "Look here after two weeks of steady counts or when items pile up across stacks."
    if rules and (not A.char.suggestRules or not A.db.rememberItemTypes) then
        title, hint = "Rule suggestions paused", "Enable suggestions in Item rules and apply saved rules in General."
    elseif not rules and not A.char.trackCleanup then
        title, hint = "Cleanup history off", "Turn on Track bag counts above to start watching this character."
    elseif not A.IsEnabled() or (not rules and A.InCombat()) then
        title, hint = "Review paused", "Enable BagMarks and leave combat to review these items."
    end
    self:ShowList(list, entries, title, hint)
end
