-- Use the corner widget to discover buttons. On clients with SetItemDetails,
-- draw through the regular bag overlay so other widgets can share the item.
-- Cached buttons have no live slot and show no marks.
local _, A = ...
local Adapter = {}
A.Baganator = Adapter

local function api()
    local addon = _G.Baganator
    return type(addon) == "table" and type(addon.API) == "table" and addon.API or nil
end

-- Baganator hides Blizzard's bank and registers both of its bank layouts
-- with the skin API. Cache only the window list. The selected character
-- and tab can change without closing the bank or sending a bag event.
function Adapter:BankWindow()
    local API = api()
    local skins = API and API.Skins
    if type(skins) ~= "table" or type(skins.GetAllFrames) ~= "function" then return end
    local ok, frames = pcall(skins.GetAllFrames)
    if not ok or not A.Safe(frames) or type(frames) ~= "table" then return end
    if self.skinFrames ~= frames or self.skinCount ~= #frames then
        self.skinFrames, self.skinCount, self.bankViews = frames, #frames, {}
        for _, entry in ipairs(frames) do
            if type(entry) == "table" and entry.regionType == "ButtonFrame" and type(entry.region) == "table"
                and type(entry.tags) == "table" and entry.tags[1] == "bank" then
                self.bankViews[#self.bankViews + 1] = entry.region
            end
        end
    end
    for _, view in ipairs(self.bankViews) do
        if view.liveBankActive == true and view.currentTab == view.Character
            and view.Character and view.Character.isLive == true and view.IsVisible and A.API:WindowVisible(view) then
            return view
        end
    end
end

local function placement()
    local size = A.MarkSize()
    return size == "full" and size or size .. ":" .. A.db.iconPosition
end

-- Everything that changes how a mark looks. "" means no mark.
local function key(state, muted)
    return state and (state .. (muted and ":muted:" or ":") .. A.db.theme .. ":" .. placement()) or ""
end

-- details is Baganator's cached copy of the slot. In a category view, one
-- button can combine identical stacks; its count then exceeds the live stack's.
-- Live bag buttons name their bag and bank buttons their bank tab. Cached
-- buttons name neither.
function Adapter:Record(button, details)
    local shown = A.Bags.views[button] or { partial = true, widget = true }
    A.Bags.views[button] = shown
    shown.bag, shown.slot, shown.itemID, shown.total = nil, nil, nil, nil
    shown.guid, shown.displayCount = nil, nil
    if not A.Safe(details) or type(details) ~= "table" then return shown end
    local bag, slot = A.Bags:Location(button)
    local itemID, count, guid = details.itemID, details.itemCount, details.guid
    if not A.Safe(guid) or not A.Safe(count) then return shown end
    if not A.Safe(bag) or not A.Safe(slot) or not A.Safe(itemID) or type(bag) ~= "number"
        or type(slot) ~= "number" or slot < 1 or type(itemID) ~= "number" then return shown end
    shown.bag, shown.slot, shown.itemID = bag, slot, itemID
    shown.guid = type(guid) == "string" and guid or nil
    shown.displayCount = type(count) == "number" and count or nil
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

-- Baganator stops at the first visible widget in each corner. Its item
-- setter still runs for every slot, including empty and recycled buttons.
local function itemUpdated(button, details)
    if not A.ready then return end
    if Adapter:Active() == false then details = nil end
    local shown = Adapter:Record(button, details)
    shown.widget, shown.baganator = false, true
    A.Bags:Repainted(button)
end

-- Category sorting can change the slot and cached details without calling
-- SetItemDetails or our corner widget. Rebind before painting or taking input.
function Adapter:Sync(button)
    if self:Active() == false then
        self:Record(button, nil)
    elseif not A.Safe(button.BGR) or button.BGR ~= nil then
        self:Record(button, button.BGR)
    end
end

function Adapter:Create(button)
    local frame = CreateFrame("Frame", nil, button)
    frame:SetSize(1, 1)
    frame.padding, frame.owner = 0, button
    if type(button.SetItemDetails) == "function" and type(hooksecurefunc) == "function" then
        self.observed = self.observed or setmetatable({}, { __mode = "k" })
        if not self.observed[button] then
            self.observed[button] = pcall(hooksecurefunc, button, "SetItemDetails", function(owner, details)
                A.Contain(itemUpdated, owner, details)
            end)
        end
        -- Let the next corner widget draw. The item hook owns our only mark.
        if self.observed[button] then
            -- Category views can rebuild widgets without resetting item details.
            if A.Safe(button.BGR) and button.BGR then A.Contain(itemUpdated, button, button.BGR) end
            return frame
        end
    end
    -- Older buttons only expose the corner callback. DaylightUI moves each
    -- widget into a holder above its own slot art, so the mark goes there.
    local mark = (A.DaylightUI:Shim() and frame or button):CreateTexture(nil, "OVERLAY", nil, 7)
    mark:Hide()
    frame:SetScript("OnShow", function() mark:Show() end)
    frame:SetScript("OnHide", function() mark:Hide() end)
    frame.mark = mark
    return frame
end

function Adapter:Paint(frame, button, state, muted)
    local mark, size, theme = frame.mark, A.MarkSize(), A.db.theme
    local width = button:GetWidth()
    local layout = placement() .. ":" .. width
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
                A.PlaceIcon(mark, button, size == "medium" and 1 or 3)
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
    if not frame.mark then
        if not A.Bags.views[button] then itemUpdated(button, details) end
        return false
    end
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
