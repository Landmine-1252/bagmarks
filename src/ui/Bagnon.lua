-- Bagnon has no item plugin API. Its bag and bank buttons are Blizzard
-- container item buttons (the parent frame's ID is the bag, the button's ID
-- the slot), and its base Item.Update runs whenever it paints one. Guild bank,
-- void storage and offline views show saved data rather than a live slot, so
-- they get no marks.
local _, A = ...
local Bagnon = {}
A.Bagnon = Bagnon

local liveFrames = { inventory = true, bank = true }

function Bagnon:Paint(button)
    local ok, frame = pcall(button.GetFrameID, button)
    if not ok or not liveFrames[frame] then return end
    local shown = A.Bags.views[button] or {}
    A.Bags.views[button] = shown
    shown.bag, shown.slot, shown.itemID = nil, nil, nil
    -- This runs inside Bagnon's own paint loop, so an unexpected button must not raise.
    local readable, cached = pcall(button.IsCached, button)
    local info = button.info
    if readable and not cached and type(info) == "table" and A.Safe(info.itemID) and type(info.itemID) == "number" then
        local bag, slot = button:GetBag(), button:GetID()
        if A.Safe(bag) and A.Safe(slot) and type(bag) == "number" and type(slot) == "number" and slot > 0 then
            shown.bag, shown.slot, shown.itemID = bag, slot, info.itemID
        end
    end
    A.Bags:Repainted(button)
end

-- Bagnon parks Blizzard's bank under a hidden frame and shows its own. Its
-- bank frame exists once first opened. It can show another character's
-- saved bank, so only the player's own live bank counts.
function Bagnon:BankWindow()
    local addon = _G.Bagnon
    local frames = type(addon) == "table" and addon.Frames
    if type(frames) ~= "table" or type(frames.Get) ~= "function" then return end
    local ok, view = pcall(frames.Get, frames, "bank")
    if not ok or type(view) ~= "table" or type(view.IsVisible) ~= "function" or not A.API:WindowVisible(view) then return end
    local read, cached = pcall(view.IsCached, view)
    local found, owner = pcall(view.GetOwner, view)
    if read and not cached and found and type(owner) == "table" and not owner.offline then return view end
end

function Bagnon:Install()
    local addon = _G.Bagnon
    if self.hooked or type(addon) ~= "table" or type(addon.Item) ~= "table" or type(addon.Item.Update) ~= "function" then return end
    -- Bag and bank buttons call the base class's Update through Bagnon's Super,
    -- so the hook also reaches buttons created before BagMarks loaded.
    hooksecurefunc(addon.Item, "Update", function(button) A.Contain(self.Paint, self, button) end)
    self.hooked = true
end
