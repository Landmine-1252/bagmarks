-- BetterBags draws each slot with a Blizzard container button that takes the
-- clicks, over a second one that draws the art. The click button points at
-- the slot, so it works like a Blizzard bag slot. BetterBags announces every
-- full draw with its item/Updated message. A button that merges identical
-- stacks shows their total, so it is treated as a group. BetterBags hides
-- Blizzard's bank, and its Next design can stand in for the merchant window.
local _, A = ...
local Adapter = {}
A.BetterBags = Adapter

local function addon()
    local stub = _G.LibStub
    if stub == nil then return end
    local ok, ace = pcall(stub, "AceAddon-3.0", true)
    if not ok or type(ace) ~= "table" or type(ace.GetAddon) ~= "function" then return end
    local found, bags = pcall(ace.GetAddon, ace, "BetterBags", true)
    if found and type(bags) == "table" then return bags end
end

local function number(value)
    return A.Safe(value) and type(value) == "number" and value or nil
end

-- item is BetterBags' item object; item.button is its click button.
function Adapter:Paint(item)
    local button = type(item) == "table" and item.button
    if type(button) ~= "table" or type(button.IsVisible) ~= "function" or (button.IsForbidden and button:IsForbidden()) then return end
    local shown = A.Bags.views[button] or { partial = true }
    A.Bags.views[button] = shown
    shown.bag, shown.slot, shown.itemID, shown.link, shown.total = nil, nil, nil, nil, nil
    local data = item.currentData or item.staticData
    local info = A.Safe(data) and type(data) == "table" and not data.isItemEmpty and not item.isFreeSlot and data.itemInfo
    if A.Safe(info) and type(info) == "table" then
        local bag, slot, itemID = number(data.bagid), number(data.slotid), number(info.itemID)
        if bag and slot and slot > 0 and itemID then
            shown.bag, shown.slot, shown.itemID = bag, slot, itemID
            if A.Safe(info.itemLink) and type(info.itemLink) == "string" then shown.link = info.itemLink end
            local count, merged = number(info.currentItemCount), number(data.stackedCount)
            if count and merged and merged > count then shown.total = merged end
        end
    end
    A.Bags:Repainted(button)
end

-- A released button keeps no slot until BetterBags draws it again.
function Adapter:Clear(item)
    local button = type(item) == "table" and item.button
    local shown = button and A.Bags.views[button]
    if not shown then return end
    shown.bag, shown.slot, shown.itemID, shown.link, shown.total = nil, nil, nil, nil, nil
    A.Bags:Repainted(button)
end

-- BetterBags builds its message hub in OnInitialize, inside the same
-- ADDON_LOADED event that can reach BagMarks first. Register a frame later.
function Adapter:Install()
    if self.registered or self.waiting or not addon() then return end
    self.waiting = true
    C_Timer.After(0, function()
        self.waiting = nil
        if self.registered then return end
        local bags = addon()
        local ok, events = pcall(bags.GetModule, bags, "Events", true)
        if not ok or type(events) ~= "table" or type(events.RegisterMessage) ~= "function" then return end
        local updated = pcall(events.RegisterMessage, events, "item/Updated", function(_, item)
            if A.ready then A.Contain(self.Paint, self, item) end
        end)
        if not updated then return end
        pcall(events.RegisterMessage, events, "item/Clearing", function(_, item)
            if A.ready then A.Contain(self.Clear, self, item) end
        end)
        self.registered = true
        -- BetterBags skips the message for a slot that hasn't changed since
        -- its last draw, so slots drawn before now need one full redraw.
        local found, contexts = pcall(bags.GetModule, bags, "Context", true)
        if found and type(contexts) == "table" and type(contexts.New) == "function" then
            local made, ctx = pcall(contexts.New, contexts, "BagMarks")
            if made and ctx then pcall(events.SendMessage, events, ctx, "bags/Redraw", { buttons = true }) end
        end
    end)
end

local function liveFrame(panel)
    local frame = type(panel) == "table" and panel.frame
    if type(frame) == "table" and type(frame.IsVisible) == "function" and A.API:WindowVisible(frame) then return frame end
end

-- The bank window while the character bank is in view. An account bank
-- tab shows a different bank.
function Adapter:BankWindow()
    local bags = addon()
    local bank = bags and bags.atBank == true and type(bags.Bags) == "table" and bags.Bags.Bank
    if type(bank) ~= "table" then return end
    local tab, first = number(bank.bankTab), Enum and Enum.BagIndex and number(Enum.BagIndex.AccountBankTab_1)
    if tab and first and tab >= first then return end
    return liveFrame(bank)
end

-- The Next design's vendor window on its Buy tab. While TradeSkillMaster's
-- vendor window stands in for it, it is aside and not the vendor in view.
function Adapter:VendorWindow()
    local bags = addon()
    local vendor = bags and bags.Vendor
    if type(vendor) ~= "table" or vendor.off or vendor.aside or vendor.atMerchant ~= true or vendor.tab ~= 1 then return end
    return liveFrame(vendor)
end
