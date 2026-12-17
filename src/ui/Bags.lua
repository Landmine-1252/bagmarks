-- Adapt supported bag buttons without replacing their native frames/scripts.
-- overlays maps item button -> our input button; inputOwners is the reverse
-- lookup used by hover marking when our input button is the mouse focus.
-- views records what a replacement bag addon displays on one of its buttons:
-- bag, slot and itemID (all nil for an empty, offline or unreadable button),
-- total for a row that combines several stacks, and partial when that row can
-- hold only some of the matching stacks. host is an icon-sized frame the mark
-- follows instead of the button (Ellesmere's list rows). widget means the bag
-- addon draws the mark itself, in one of its icon corners (Baganator).
-- clicks counts marking clicks our input caught and those that reached the
-- item button instead (missed), for /bm debug.
local _, A = ...
local Bags = { overlays = {}, inputOwners = {}, views = {}, hooks = {}, combatSlots = setmetatable({}, { __mode = "k" }),
    clicks = { caught = 0, missed = 0 } }
A.Bags = Bags

-- Where a button points now. A bank tab button names its tab and slot, and
-- a container button its bag and slot.
function Bags:Location(button)
    if button.GetBankTabID and button.GetContainerSlotID then
        local tab = button:GetBankTabID()
        if A.Safe(tab) and tab ~= nil then return tab, button:GetContainerSlotID() end
    end
    if button.GetBagID and button.GetID then return button:GetBagID(), button:GetID() end
end

function Bags:Coordinates(button)
    local shown = self.views[button]
    if shown then return shown.bag, shown.slot end
    return self:Location(button)
end

function Bags:Read(button, forDisplay)
    local shown = self.views[button]
    if shown then return self:ReadView(button, shown, forDisplay) end
    local bag, slot = self:Coordinates(button)
    return A.API:Read(bag, slot, forDisplay)
end

function Bags:ReadView(button, shown, forDisplay)
    if shown.baganator then A.Baganator:Sync(button) end
    if not shown.itemID or (not A.API:IsCarriedBag(shown.bag) and not A.bankOpen) then return end
    -- A recycled button may have been reassigned before its next repaint.
    local bag, slot = self:Location(button)
    if not A.Safe(bag) or not A.Safe(slot) then return end
    if (button.GetBagID or button.GetBankTabID) and (bag ~= shown.bag or slot ~= shown.slot) then return end
    local item = A.API:Read(shown.bag, shown.slot, forDisplay)
    if not item or item.itemID ~= shown.itemID or (shown.link and item.link ~= shown.link)
        or (shown.guid and item.guid ~= shown.guid) then return end
    if shown.displayCount then
        shown.total = shown.displayCount > item.count and shown.displayCount or nil
    end
    return item
end

-- A combined row describes the bags only when its count matches the stacks.
-- A partial row may leave some of them to another row.
local function settled(shown, total)
    return total == shown.total or (shown.partial and total > shown.total)
end

function Bags:GroupState(button, item)
    local items = A.API:MatchingStacks(item, false)
    local state, same, total, review = nil, true, 0, false
    local hasLocked = item and A.Store:Get(item.guid) == "locked" or false
    for i, candidate in ipairs(items) do
        if A.char.review[candidate.guid] then review = true end
        if A.InCombat() then
            -- The inventory snapshot is frozen during combat. Keep a group
            -- icon only while every cached member still has its exact live
            -- identity and count; changed groups wait for reconciliation.
            local current = A.API:Read(candidate.bag, candidate.slot, true)
            if not current or current.guid ~= candidate.guid or current.count ~= candidate.count
                or current.link ~= candidate.link then same = false end
        end
        local mark = A.Store:Get(candidate.guid)
        if i == 1 then state = mark elseif state ~= mark then same = false end
        if mark == "locked" then hasLocked = true end
        total = total + candidate.count
    end
    -- Never paint a whole group Locked because just one of its GUIDs is locked.
    if not settled(self.views[button], total) then same = false end
    -- The uniform display mark and presence of any Locked member are separate:
    -- a mixed group may need a click guard without showing a whole-group lock.
    -- review reports a member the helpers skip until its mark is reapplied.
    return same and state or nil, hasLocked, #items, not same, review
end

function Bags:OpenGroup(button, item)
    local items = A.API:MatchingStacks(item, true)
    local total = 0
    for _, stack in ipairs(items) do total = total + stack.count end
    if #items == 0 or not settled(self.views[button], total) then
        A.Print("Those stacks are still updating. Reopen their menu when the bag settles.")
        return
    end
    -- A combined row has no single physical stack to preselect.
    A.UI:ItemMenu(button, item, items)
end

-- The mark a button shows. A combined row shows one only when all its stacks share it.
function Bags:MarkState(button, item)
    local shown = self.views[button]
    if shown and shown.total then
        local state, hasLocked, _, _, review = self:GroupState(button, item)
        return state, hasLocked, review
    end
    local state = item and A.Store:Get(item.guid)
    return state, state == "locked", item and A.char.review[item.guid] == true
end

-- A bag addon repainted one of its buttons and its view record is current.
function Bags:Repainted(button)
    if not A.IsEnabled() then return end
    if A.InCombat() then
        if self.overlays[button] then self:Update(button) end
        return -- Discovery attaches newly created slots after combat.
    end
    if self.views[button].itemID then self:Attach(button, true)
    elseif self.overlays[button] then self:Update(button) end
end

function Bags:RiskyContext()
    return A.Protection:RiskyContext()
end

function Bags:Click(overlay, mouseButton)
    if not A.IsEnabled() then return end
    local item = self:Read(overlay.owner, A.InCombat())
    local shown = self.views[overlay.owner]
    -- The marking gesture takes precedence over a lock guard so the player can
    -- clear a mark. All other captured clicks are warnings, never forwarded uses.
    if A.Interaction:Matches(mouseButton) then
        self.clicks.caught = self.clicks.caught + 1
        if item and shown and shown.total then self:OpenGroup(overlay.owner, item)
        elseif item then A.Interaction:Mark(overlay.owner, item)
        else A.Print("No readable item GUID is available for this slot. No mark was saved.") end
    elseif A.InCombat() then return
    elseif item and shown and shown.total then
        A.Print("This group includes a Locked stack. Use the BagMarks menu to choose an individual stack, or switch to an unmerged bag view.")
    elseif item and A.Store:Get(item.guid) == "locked" then
        A.Print("Locked. Clear its mark to transfer this item, or close the interaction to use or equip it.")
    end
end

-- The native split handler runs on the bag button itself. Capture the selected
-- click above the hovered slot. Prepare fixed mouse masks outside lockdown.
function Bags:CreateCombatInput()
    if self.combatDriver or A.InCombat() or not A.IsEnabled() then return end
    local driver = CreateFrame("Frame", nil, UIParent)
    driver:Hide()
    self.combatDriver, self.combatInputs = driver, {}
    for _, option in ipairs(A.Interaction.buttons) do
        local mouse = option[1]
        local input = CreateFrame("Button", nil, UIParent)
        input:Hide()
        input:EnableMouse(true)
        input:SetMouseMotionEnabled(false)
        input:RegisterForClicks("AnyUp")
        local pass = {}
        for _, other in ipairs(A.Interaction.buttons) do
            if other[1] ~= mouse then pass[#pass + 1] = other[1] end
        end
        input:SetPassThroughButtons(unpack(pass))
        input:SetScript("OnClick", function(frame, click)
            if A.InCombat() and frame.owner and frame.owner == self:CombatTarget() and A.Interaction:Matches(click) then
                self:Click(frame, click)
            end
        end)
        self.combatInputs[mouse] = input
    end
    driver:SetScript("OnUpdate", function() self:RefreshCombatInput() end)
end

function Bags:CombatTarget()
    local foci = GetMouseFoci and GetMouseFoci()
    local focus = A.Safe(foci) and type(foci) == "table" and foci[1]
    for _ = 1, 16 do
        if not A.Safe(focus) or not focus or (focus.IsForbidden and focus:IsForbidden())
            or not focus.IsVisible or not focus:IsVisible() then return end
        if focus == self.combatInput then
            focus = focus.owner
        elseif self.overlays[focus] or self.combatSlots[focus] or self.views[focus] then
            local shown = self.views[focus]
            if not shown or (shown.itemID and (not shown.host or shown.host:IsVisible())) then return focus end
            return
        else
            focus = focus.GetParent and focus:GetParent()
        end
    end
end

function Bags:RefreshCombatInput()
    local driver = self.combatDriver
    if not driver then return end
    local active = A.InCombat() and A.IsEnabled() and A.Interaction:ChordActive()
    if driver:IsShown() ~= active then driver:SetShown(active) end
    local owner = active and A.Interaction:Active() and self:CombatTarget()
    local input = owner and self.combatInputs[A.db.mouseButton] or nil
    if self.combatInput and self.combatInput ~= input then
        self.combatInput:Hide()
        self.combatInput.owner = nil
    end
    self.combatInput = input
    if input then
        local shown = self.views[owner]
        local host = shown and shown.host or owner
        if input.owner ~= owner or input:GetParent() ~= host then
            input.owner = owner
            input:SetParent(host)
            input:ClearAllPoints()
            input:SetAllPoints(owner)
            input:SetFrameLevel(math.max(owner:GetFrameLevel(), host:GetFrameLevel()) + 5)
        end
        if not input:IsShown() then input:Show() end
    end
end

function Bags:IconGeometry(button, size)
    local shown = self.views[button]
    local host = shown and shown.host or button
    if size == "full" or size == "medium" then
        -- Paint on the base button, below cooldowns and Ellesmere's text frame.
        -- A list row can be hundreds of pixels wide; its host covers only the icon.
        return button, shown and shown.host or button.icon or button.Icon or button
    end
    return host, host
end

function Bags:WatchIconHost(button, overlay, host)
    overlay.watchedHosts = overlay.watchedHosts or {}
    if overlay.watchedHosts[host] then return end
    overlay.watchedHosts[host] = true
    -- Full-size art is parented below this host so cooldowns remain on top.
    -- Mirror its visibility when Ellesmere hides the icon column or reuses rows.
    local function currentHost()
        local shown = self.views[button]
        return shown and shown.host == host
    end
    host:HookScript("OnHide", function() if currentHost() then overlay.icon:Hide() end end)
    host:HookScript("OnShow", function() if currentHost() then self:Update(button) end end)
end

function Bags:Layout(button, overlay)
    local shown = self.views[button]
    -- The input stays inside the item button's own frame tree. Bag windows are
    -- toplevel: the client raises one when it opens or is clicked, lifting all
    -- it contains above frames outside it, so an input under UIParent would
    -- end up below the button. EUI's host also inherits scroll clipping and
    -- hidden/offline-view visibility. Its list-row host covers the icon, not
    -- the full width of the row.
    local host = shown and shown.host or button
    if overlay:GetParent() ~= host then overlay:SetParent(host) end
    overlay:SetScale(button:GetEffectiveScale() / host:GetEffectiveScale())
    overlay:SetAllPoints(button)
    overlay:SetFrameStrata(button:GetFrameStrata())
    overlay:SetFrameLevel(math.max(button:GetFrameLevel(), host:GetFrameLevel()) + 5)
    local size = A.MarkSize()
    local iconHost, target = self:IconGeometry(button, size)
    if overlay.icon:GetParent() ~= iconHost then overlay.icon:SetParent(iconHost) end
    overlay.icon:SetScale(button:GetEffectiveScale() / iconHost:GetEffectiveScale())
    overlay.icon:ClearAllPoints()
    if size == "full" or size == "medium" then
        if size == "medium" then
            local extent = math.min(target:GetWidth(), target:GetHeight()) * target:GetEffectiveScale() / overlay.icon:GetEffectiveScale()
            local side = A.MediumMarkSize(extent)
            overlay.icon:SetSize(side, side)
            A.PlaceIcon(overlay.icon, target, 1)
        else
            overlay.icon:SetAllPoints(target)
        end
        -- Blizzard's icon is BORDER with counts in ARTWORK. Ellesmere paints
        -- its icon in ARTWORK but moves counts to a higher frame.
        overlay.icon:SetDrawLayer("ARTWORK", shown and shown.host and 1 or -1)
    else
        local iconSize = shown and shown.host and shown.host:GetWidth() < 28 and 12 or 14
        overlay.icon:SetSize(iconSize, iconSize)
        A.PlaceIcon(overlay.icon, iconHost, 3)
        overlay.icon:SetDrawLayer("OVERLAY", 7)
    end
    if shown and shown.host then self:WatchIconHost(button, overlay, shown.host) end
    -- Keep the applied layout separately from the saved preference. During
    -- combat, a new size waits for safe reparenting/anchoring after combat ends.
    overlay.iconSize, overlay.iconTarget, overlay.iconPosition = size, target, A.db.iconPosition
end

function Bags:Attach(button, force)
    if not A.IsEnabled() or not button or (button.IsForbidden and button:IsForbidden()) then return end
    local overlay = self.overlays[button]
    if A.InCombat() then
        self.combatSlots[button] = true
        if overlay then self:Update(button) end
        return -- New textures, scripts, and layout wait until combat ends.
    end
    if not overlay then
        -- Independent, insecure frames. Never replace Blizzard scripts or secure functions.
        overlay = CreateFrame("Button", nil, button)
        if not overlay.SetPassThroughButtons or not overlay.SetMouseMotionEnabled then
            overlay:Hide()
            return
        end
        overlay.owner = button
        overlay:EnableMouse(true)
        overlay:SetMouseMotionEnabled(false) -- Blizzard retains hover/highlight/tooltips.
        overlay:RegisterForClicks("AnyUp")
        -- The passive texture belongs to the item icon host, independently of
        -- this input button. Hiding click capture must not hide the mark.
        local shown = self.views[button]
        local iconHost = shown and shown.host or button
        overlay.icon = iconHost:CreateTexture(nil, "OVERLAY", nil, 7)
        overlay:SetScript("OnClick", function(self, mouse) Bags:Click(self, mouse) end)
        -- Ancestor hide/show dispatches these as well. Pooled buttons are refreshed on reuse.
        button:HookScript("OnHide", function() overlay.seenVisible = false; overlay:Hide(); overlay.icon:Hide() end)
        button:HookScript("OnShow", function() Bags:Update(button) end)
        button:HookScript("OnEnter", function()
            if Bags.combatDriver and Bags.combatDriver:IsShown() then Bags:RefreshCombatInput() end
        end)
        -- A marking click that reaches the item button missed our input.
        -- Nothing on screen shows that, so /bm debug counts it.
        button:HookScript("OnClick", function(_, mouse)
            if A.Interaction:Matches(mouse) then Bags.clicks.missed = Bags.clicks.missed + 1 end
        end)
        self.overlays[button] = overlay
        self.inputOwners[overlay] = button
        force = true
    end
    local bag, slot = self:Coordinates(button)
    if force or not overlay.seenVisible or overlay.bag ~= bag or overlay.slot ~= slot then self:Update(button) end
end

function Bags:Update(button)
    local overlay = self.overlays[button]
    if not overlay then return end
    local shown = self.views[button]
    if not A.IsEnabled() or not button:IsVisible() or (shown and shown.host and not shown.host:IsVisible()) then
        overlay:Hide(); overlay.icon:Hide()
        -- Baganator's corner keeps its mark until Baganator repaints the button.
        if shown and shown.widget and not A.IsEnabled() then A.Baganator:Repaint(button) end
        return
    end
    local inCombat = A.InCombat()
    local theme = A.db.theme
    if inCombat then
        overlay:Hide()
        -- A renderer can replace its icon host mid-combat. Hide the old texture
        -- until it can be reparented safely, rather than drawing on a stale row.
        local iconHost, target = self:IconGeometry(button, overlay.iconSize)
        if overlay.icon:GetParent() ~= iconHost or overlay.iconTarget ~= target then overlay.icon:Hide(); return end
        -- Switching to or from an outline can require new anchors. Keep the
        -- previous theme until the texture can adopt the requested geometry.
        if overlay.iconSize ~= A.MarkSize() and (A.Themes[theme].fullSize or A.Themes[overlay.iconTheme].fullSize) then
            theme = overlay.iconTheme
        end
    else
        self:Layout(button, overlay)
    end
    overlay.iconTheme = theme
    local item = self:Read(button, inCombat)
    local bag, slot = self:Coordinates(button)
    overlay.bag, overlay.slot, overlay.seenVisible = bag, slot, true
    if shown and not item then
        overlay.icon:Hide(); overlay:Hide()
        if shown.widget then A.Baganator:Repaint(button) end
        return
    end
    local state, hasLocked, review = self:MarkState(button, item)
    local visible = state ~= nil and A.db.overlays
    -- A changed stack keeps its Junk or Mail mark, but the helpers skip it
    -- until the player reapplies the mark. Locked protection still applies.
    local muted = review and state ~= "locked"
    if shown and shown.widget then
        overlay.icon:Hide()
        A.Baganator:Repaint(button, visible and state or nil, muted)
    else
        overlay.icon:SetShown(visible)
        if state then
            overlay.icon:SetAlpha(A.MarkAlpha(overlay.iconSize, theme) * (muted and .75 or 1))
            A.PaintIcon(overlay.icon, state, theme, muted)
        end
    end
    if inCombat then return end -- The separate combat receiver handles the marking shortcut.
    local marking = A.Interaction:Active()
    local guard = hasLocked and self:RiskyContext()
    -- Preserve ordinary modified left-click links/previews outside targeting.
    -- Native item holds still apply independently of this visual input guard.
    local modifiedLeft = (IsShiftKeyDown() or IsControlKeyDown()) and not (SpellIsTargeting and SpellIsTargeting())
    local blocked, passthrough = {}, {}
    if marking then blocked[A.db.mouseButton] = true end
    if guard then
        blocked.RightButton = true
        if not modifiedLeft then blocked.LeftButton = true end
    end
    for _, option in ipairs(A.Interaction.buttons) do
        if not blocked[option[1]] then passthrough[#passthrough + 1] = option[1] end
    end
    -- A visible mark does not imply click capture: every unblocked button goes
    -- straight to the native item frame through this overlay.
    overlay:SetPassThroughButtons(unpack(passthrough))
    overlay:SetShown(marking or guard or visible)
end

function Bags:Refresh()
    for button in pairs(self.overlays) do self:Update(button) end
    -- Baganator marks first painted in combat get their size and anchors now.
    if A.Baganator.deferred and not A.InCombat() then A.Baganator:Refresh() end
    self:RefreshCombatInput()
    -- Refresh the currently owned bag tooltip as well as the icon so a mark
    -- change is visible without requiring the mouse to leave and reenter.
    if GameTooltip and GameTooltip:IsShown() and not A.InCombat() then
        local owner = GameTooltip:GetOwner()
        if owner and self.overlays[owner] and GameTooltip.SetBagItem then
            local bag, slot = self:Coordinates(owner)
            if bag and slot then GameTooltip:SetBagItem(bag, slot) end
        end
    end
end

function Bags:Discover()
    if not A.CanAct() then return end
    if ContainerFrameUtil_EnumerateContainerFrames then
        for _, container in ContainerFrameUtil_EnumerateContainerFrames() do
            if container:IsShown() and container.EnumerateValidItems then
                for _, button in container:EnumerateValidItems() do self:Attach(button) end
            end
        end
    end
    local panel = BankFrame and BankFrame.BankPanel
    if panel and panel:IsShown() and panel.EnumerateValidItems then
        for button in panel:EnumerateValidItems() do self:Attach(button) end
    end
    -- Also discover buttons first painted during combat or first occupied
    -- when Baganator reuses an empty category button during a sort.
    for button, shown in pairs(self.views) do
        if button:IsVisible() then
            if shown.baganator and not shown.itemID and not self.overlays[button] then A.Baganator:Sync(button) end
            if shown.itemID then self:Attach(button) end
        end
    end
end

-- Another bag window's item tooltip: trust only its own item GUID, for a
-- stack this character carries or keeps in the open bank.
function Bags:TooltipItem(data)
    local guid = A.Safe(data) and type(data) == "table" and data.guid
    if not A.Safe(guid) or type(guid) ~= "string" or not A.inventory then return end
    return A.inventory[guid]
end

function Bags:Tooltip(tooltip, data)
    if not A.IsEnabled() then return end
    local owner = tooltip:GetOwner()
    local item, shown
    if owner and self.overlays[owner] then
        -- Combat icons repaint from the slot's live GUID. Describe that same
        -- readable identity so a visible mark keeps its explanation in combat.
        item, shown = self:Read(owner, true), self.views[owner]
    else
        item = self:TooltipItem(data)
    end
    if not item then return end
    local state = A.Store:Get(item.guid)
    -- Release an earlier context hold before an ordinary use/equip click, even
    -- with labels disabled. Metadata and consumable status are not prerequisites
    -- for normal gameplay; transfer/targeting contexts still hold Locked GUIDs.
    if state == "locked" and A.Protection.held[item.guid] and not self:RiskyContext() then A.Protection:SyncHolds() end
    if not A.db.tooltips then return end
    local keep = A.Stock:Target(item.itemID)
    if keep > 0 then tooltip:AddLine("BagMarks keeps " .. keep .. " in your bags.", 1, .82, .3) end
    if shown and shown.total then
        local hasLocked, count, mixed, review
        state, hasLocked, count, mixed, review = self:GroupState(owner, item)
        local label = A.IsMailMark(state) and A.MailRoutes:Tooltip(item.itemID, state, item.link, item.guid) or A.states[state]
        tooltip:AddLine("BagMarks: " .. (mixed and "Mixed marks" or label or "Normal")
            .. " (" .. count .. " stacks)", 1, .82, .3)
        tooltip:AddLine("Use your marking shortcut to choose stacks.", 1, 1, 1, true)
        if hasLocked then tooltip:AddLine("Includes a Locked stack. Clear its mark before transferring it.", 1, .72, .3, true) end
        if review then tooltip:AddLine("A stack here changed. Open its menu to review the mark.", 1, .72, .3, true) end
        return
    end
    if state then
        local color = A.Themes[A.db.theme][state]
        local label = A.IsMailMark(state) and A.MailRoutes:Tooltip(item.itemID, state, item.link, item.guid) or A.states[state]
        tooltip:AddLine("BagMarks: " .. label, color[1], color[2], color[3])
        if state == "locked" then
            tooltip:AddLine("Use and equip normally. Clear this mark to sell, mail, trade, or delete.", 1, .82, .5, true)
        elseif state == "junk" and not A.char.review[item.guid] then
            local detail = A.db.autoSellJunk and "Sells automatically at a merchant when eligible." or "Use /bm sell at a merchant to review this stack."
            if A.db.autoSellJunk and not A.InCombat() then
                local price = A.API:SellPrice(item)
                local guard = price and A.Insights:SaleHold(item, price)
                if guard then detail = "Manual review required for " .. A.Operations.holdReasons[guard] .. ". Use /bm sell." end
            end
            tooltip:AddLine(detail, 1, .82, .5, true)
        end
    end
    if A.char.review[item.guid] and (state or not A.char.marks[item.guid]) then
        tooltip:AddLine(state and ("Stack changed. Choose Keep " .. A.states[state] .. " mark or pick a new mark.")
            or "Stack changed. Open its menu to review it.", 1, .72, .3, true)
    end
end

function Bags:InstallHooks()
    self:CreateCombatInput()
    A.Ellesmere:Install()
    A.Baganator:Install()
    A.Bagnon:Install()
    A.BetterBags:Install()
    local function hook(key, object, method, callback)
        -- Loading another addon can retry installation. Register each post-hook
        -- once so repeated load events do not multiply updates or change handlers.
        if not self.hooks[key] and object and type(object[method]) == "function" then
            hooksecurefunc(object, method, callback)
            self.hooks[key] = true
        end
    end
    hook("bag-init", ContainerFrameItemButtonMixin, "Initialize", function(button) self:Attach(button, true) end)
    -- Several Blizzard containers can repaint in one frame. Share the bag
    -- event's queued refresh while keeping individual slot reuse synchronous.
    local function repaint() A.QueueRefresh() end
    hook("bag-update", ContainerFrameMixin, "UpdateItems", repaint)
    -- Blizzard creates its bag windows before BagMarks loads, and each keeps
    -- the UpdateItems it copied from ContainerFrameMixin then. Hook each one too.
    for _, window in ipairs(ContainerFrameContainer and ContainerFrameContainer.ContainerFrames or {}) do
        hook(window, window, "UpdateItems", repaint)
    end
    hook(ContainerFrameCombinedBags, ContainerFrameCombinedBags, "UpdateItems", repaint)
    hook("bank-item", BankPanelItemButtonMixin, "Refresh", function(button) self:Attach(button, true) end)
    if not self.hooks.tooltip and TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data) self:Tooltip(tooltip, data) end)
        self.hooks.tooltip = true
    end
end
