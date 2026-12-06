-- Baganator arranges item icon overlays in four corners. Its public corner
-- widget API supplies each item button it creates, so BagMarks draws its mark
-- in the corner the player picks in Baganator's icon settings. Marking clicks
-- and the hover key work as they do on Blizzard bags. Offline views and other
-- characters' bags use cached buttons without a live slot and show no marks.
local _, A = ...
local Adapter = {}
A.Baganator = Adapter

local function api()
    local addon = _G.Baganator
    return type(addon) == "table" and type(addon.API) == "table" and addon.API or nil
end

-- Everything that changes how a mark looks. "" means no mark.
local function key(state, muted)
    return state and (state .. (muted and ":muted:" or ":") .. A.db.theme .. ":" .. A.MarkSize()) or ""
end

-- details is Baganator's cached copy of the slot. In a category view, one
-- button can combine identical stacks; its count then exceeds the live stack's.
-- Live bag buttons name their bag and bank buttons their bank tab. Cached
-- buttons name neither.
function Adapter:Record(button, details)
    local shown = A.Bags.views[button] or { partial = true, widget = true }
    A.Bags.views[button] = shown
    shown.bag, shown.slot, shown.itemID, shown.total = nil, nil, nil, nil
    if not A.Safe(details) or type(details) ~= "table" then return shown end
    local bag, slot = A.Bags:Location(button)
    local itemID, count = details.itemID, details.itemCount
    if not A.Safe(bag) or not A.Safe(slot) or not A.Safe(itemID) or type(bag) ~= "number"
        or type(slot) ~= "number" or slot < 1 or type(itemID) ~= "number" then return shown end
    shown.bag, shown.slot, shown.itemID = bag, slot, itemID
    local item = A.API:Read(bag, slot, true)
    if item and A.Safe(count) and type(count) == "number" and count > item.count then shown.total = count end
    return shown
end

function Adapter:Mark(button)
    if not A.IsEnabled() or not A.db.overlays then return end
    local state, _, review = A.Bags:MarkState(button, A.Bags:Read(button, true))
    return state, review and state ~= "locked"
end

-- Baganator decides which widget a corner shows, so a changed mark needs its
-- repaint. Ask once per change: when another widget comes first in the same
-- corner and is showing, Baganator does not call this one at all.
function Adapter:Repaint(button, state, muted)
    local shown, wanted = A.Bags.views[button], key(state, muted)
    if shown and shown.painted ~= wanted and shown.requested ~= wanted then
        shown.requested = wanted
        self:Refresh()
    end
end

function Adapter:Refresh()
    self.deferred = nil
    local API = api()
    if API and type(API.RequestItemButtonsRefresh) == "function" then API.RequestItemButtonsRefresh() end
end

-- Baganator anchors this frame in the chosen corner. Padding 0 puts its anchor
-- on the corner itself, and the mark is placed from there. The mark belongs to
-- the item button, layered as on Blizzard bags so medium and full marks stay
-- below the stack count, and shows while Baganator shows this frame.
function Adapter:Create(button)
    local frame = CreateFrame("Frame", nil, button)
    frame:SetSize(1, 1)
    frame.padding, frame.owner = 0, button
    local mark = button:CreateTexture(nil, "OVERLAY", nil, 7)
    mark:Hide()
    frame:SetScript("OnShow", function() mark:Show() end)
    frame:SetScript("OnHide", function() mark:Hide() end)
    frame.mark = mark
    return frame
end

function Adapter:Paint(frame, button, state, muted)
    local mark, size, theme = frame.mark, A.MarkSize(), A.db.theme
    local corner, width = frame:GetPoint(1), button:GetWidth()
    local layout = size .. ":" .. tostring(corner) .. ":" .. width
    if layout ~= frame.layout then
        -- Anchors and sizes change after combat, as for Blizzard bag marks.
        if A.InCombat() then
            self.deferred = true
        else
            frame.layout, frame.size = layout, size
            mark:ClearAllPoints()
            if size == "full" or size == "medium" then mark:SetDrawLayer("ARTWORK", -1) else mark:SetDrawLayer("OVERLAY", 7) end
            if size == "full" then
                mark:SetAllPoints(button)
            else
                local side = size == "medium" and A.MediumMarkSize(math.min(width, button:GetHeight())) or width < 28 and 12 or 14
                mark:SetSize(side, side)
                A.PlaceIcon(mark, frame, size == "medium" and 1 or 3, corner)
            end
        end
    end
    mark:SetAlpha(A.MarkAlpha(frame.size, theme) * (muted and .75 or 1))
    A.PaintIcon(mark, state, theme, muted)
end

-- Baganator calls this whenever it paints a button. Return whether to show the mark.
function Adapter:Show(frame, details)
    local button = frame.owner
    if not button or not A.ready then return false end
    local shown = self:Record(button, details)
    local state, muted = self:Mark(button)
    shown.painted, shown.requested = key(state, muted), nil
    A.Bags:Repainted(button)
    if not state then return false end
    self:Paint(frame, button, state, muted)
    return true
end

function Adapter:Install()
    local API = api()
    if self.registered ~= nil or not API or type(API.RegisterCornerWidget) ~= "function" then return end
    -- Baganator adds a new widget to its corners once, here first in the top
    -- right. The player can move or remove it in Baganator's icon settings.
    self.registered = pcall(API.RegisterCornerWidget, "BagMarks", "bagmarks",
        function(frame, details) return A.Contain(self.Show, self, frame, details) or false end,
        function(button) return A.Contain(self.Create, self, button) end,
        { corner = "top_right", priority = 1 })
end

-- Whether BagMarks has a place in Baganator's icon corners.
function Adapter:Active()
    local API = api()
    if not self.registered or not API or type(API.IsCornerWidgetActive) ~= "function" then return nil end
    local ok, active = pcall(API.IsCornerWidgetActive, "bagmarks")
    return ok and active or false
end
