-- Translate Ellesmere's rendered slots and combined-stack views into the same
-- per-GUID item records used by Blizzard bags. Display grouping is not identity.
local _, A = ...
local Ellesmere = { slots = {} }
A.Ellesmere = Ellesmere

-- EUI_Bags.RegisterItemOverlayIcon is Ellesmere's public integration point.
-- Its render data is temporary (the bank reuses one table), so keep only our
-- own copy of primitive slot metadata. Never write state or scripts onto EUI.
function Ellesmere:Paint(button, data)
    if not button or (button.IsForbidden and button:IsForbidden()) then return end
    local shown = self.slots[button] or {}
    shown.host = button._textOverlay or button
    shown.bag, shown.slot, shown.itemID, shown.link, shown.total = nil, nil, nil, nil, nil
    if A.Safe(data) and type(data) == "table" and A.Safe(data.info) and type(data.info) == "table" then
        local bag, slot, itemID = data.bag, data.slot, data.info.itemID
        if A.Safe(bag) and A.Safe(slot) and A.Safe(itemID)
            and type(bag) == "number" and type(slot) == "number" and slot > 0 and type(itemID) == "number" then
            shown.bag, shown.slot, shown.itemID = bag, slot, itemID
            if A.Safe(data.itemLink) and type(data.itemLink) == "string" then shown.link = data.itemLink end
            if A.Safe(data._mergedCount) and type(data._mergedCount) == "number" then
                shown.total = data._mergedCount
            end
        end
    end
    self.slots[button] = shown
    if not A.IsEnabled() then return end
    if A.InCombat() then
        if A.Bags.overlays[button] then A.Bags:Update(button) end
        return -- Discovery attaches newly created slots after combat.
    end
    if shown.itemID then A.Bags:Attach(button, true)
    elseif A.Bags.overlays[button] then A.Bags:Update(button) end
end

function Ellesmere:Read(button, forDisplay)
    local shown = self.slots[button]
    if not shown or not shown.itemID or (not A.API:IsCarriedBag(shown.bag) and not A.bankOpen) then return end
    -- A recycled button may have been reassigned before its next painter call.
    local bag = button.GetBagID and button:GetBagID()
    local slot = button.GetID and button:GetID()
    if not A.Safe(bag) or not A.Safe(slot) then return end
    if button.GetBagID and bag ~= shown.bag or button.GetID and slot ~= shown.slot then return end
    local item = A.API:Read(shown.bag, shown.slot, forDisplay)
    if item and item.itemID == shown.itemID and (not shown.link or item.link == shown.link) then return item end
end

function Ellesmere:GroupState(button, item)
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
    if total ~= self.slots[button].total then same = false end
    -- The uniform display mark and presence of any Locked member are separate:
    -- a mixed group may need a click guard without showing a whole-group lock.
    -- review reports a member the helpers skip until its mark is reapplied.
    return same and state or nil, hasLocked, #items, not same, review
end

function Ellesmere:OpenGroup(button, item)
    local items = A.API:MatchingStacks(item, true)
    local total = 0
    for _, stack in ipairs(items) do total = total + stack.count end
    if #items == 0 or total ~= self.slots[button].total then
        A.Print("Those stacks are still updating. Reopen their menu when the bag settles.")
        return
    end
    -- A combined row has no single physical stack to preselect.
    A.UI:ItemMenu(button, item, items)
end

function Ellesmere:Discover()
    for button, shown in pairs(self.slots) do
        if shown.itemID and button:IsVisible() then A.Bags:Attach(button) end
    end
end

function Ellesmere:Install()
    if not EUI_Bags or type(EUI_Bags.RegisterItemOverlayIcon) ~= "function" or self.registered == EUI_Bags then return end
    EUI_Bags.RegisterItemOverlayIcon(A.name, function(button, data) self:Paint(button, data) end)
    self.registered = EUI_Bags
end
