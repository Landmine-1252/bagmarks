-- Translate Ellesmere's rendered slots and combined-stack views into the same
-- per-GUID item records used by Blizzard bags. Display grouping is not identity.
local _, A = ...
local Ellesmere = {}
A.Ellesmere = Ellesmere

-- Ellesmere reparents Blizzard's bank to a hidden frame. Its own bank
-- stays visible over an offline character too, but fades the live slots
-- to zero alpha. Check both on every transfer, including after a tab change.
function Ellesmere:BankWindow()
    local view = _G.EUI_BankFrame
    if not view or not A.API:WindowVisible(view) then return end
    if A.API:WindowVisible(view._scrollFrame) then return view end
end

-- EUI_Bags.RegisterItemOverlayIcon is Ellesmere's public integration point.
-- Its render data is temporary (the bank reuses one table), so keep only our
-- own copy of primitive slot metadata. Never write state or scripts onto EUI.
function Ellesmere:Paint(button, data)
    if not button or (button.IsForbidden and button:IsForbidden()) then return end
    local shown = A.Bags.views[button] or {}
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
    A.Bags.views[button] = shown
    A.Bags:Repainted(button)
end

function Ellesmere:Install()
    if not EUI_Bags or type(EUI_Bags.RegisterItemOverlayIcon) ~= "function" or self.registered == EUI_Bags then return end
    EUI_Bags.RegisterItemOverlayIcon(A.name, function(button, data) A.Contain(self.Paint, self, button, data) end)
    self.registered = EUI_Bags
end
