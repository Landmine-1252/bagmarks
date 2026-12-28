-- Deliberately explicit Lua 5.1 WoW mock. Unknown UI methods fail loudly.
local M = { time = 0, timers = {}, frames = {}, bags = {}, attachments = {}, messages = {}, sold = {}, bindings = {} }
local Frame = {}
Frame.__index = Frame

local function newFrame(kind, name, parent, template)
    local f = setmetatable({ kind = kind, name = name, parent = parent, template = template, shown = true,
        scripts = {}, hooks = {}, width = 36, height = 36, enabled = true }, Frame)
    M.frames[#M.frames + 1] = f
    if name then _G[name] = f end
    if template == "UIPanelButtonTemplate" then f.caption = newFrame("FontString", nil, f) end
    if template == "UICheckButtonTemplate" then f.Text = newFrame("FontString", nil, f) end
    if template == "BasicFrameTemplateWithInset" then f.TitleText = newFrame("FontString", nil, f) end
    if template == "InputBoxInstructionsTemplate" then f.Instructions = newFrame("FontString", nil, f) end
    if template == "PanelTopTabButtonTemplate" then
        f.Text = newFrame("FontString", nil, f)
        for _, part in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }) do
            f[part] = newFrame("Texture", nil, f)
        end
    end
    if template == "UIPanelInputScrollFrameTemplate" then
        f.EditBox = newFrame("EditBox", nil, f)
        f.CharCount = newFrame("FontString", nil, f)
        f.EditBox.multiLine = true
    end
    return f
end
function Frame:GetName() return self.name end
function Frame:SetID(id) self.id = id end
function Frame:GetID() return self.id end
function Frame:SetSize(w, h) self.width, self.height = w, h end
function Frame:SetWidth(w) self.width = w end
function Frame:SetHeight(h) self.height = h end
function Frame:GetWidth()
    if self.anchored then return self.anchored:GetWidth() * self.anchored:GetEffectiveScale() / self:GetEffectiveScale() end
    return self.width
end
function Frame:GetHeight()
    if self.anchored then return self.anchored:GetHeight() * self.anchored:GetEffectiveScale() / self:GetEffectiveScale() end
    return self.height
end
function Frame:SetPoint(...) self.point = { ... } end
function Frame:GetPoint() if self.point then return unpack(self.point) end end
function Frame:GetNumPoints() return self.point and 1 or 0 end
function Frame:ClearAllPoints() self.point, self.anchored = nil, nil end
function Frame:SetAllPoints(target) self.anchored = target or self.parent end
function Frame:GetCenter() return 100, 100 end
function Frame:GetEffectiveScale() return (self.scale or 1) * (self.parent and self.parent:GetEffectiveScale() or 1) end
function Frame:SetScale(scale) self.scale = scale end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:GetFrameStrata() return self.strata or (self.parent and self.parent:GetFrameStrata()) or "MEDIUM" end
-- Like the client, a frame keeps its level relative to its parent: raising a
-- window raises everything inside it, but nothing parented elsewhere.
function Frame:SetFrameLevel(l) self.levelOffset = l - (self.parent and self.parent:GetFrameLevel() or 0) end
function Frame:SetAlpha(alpha) self.alpha = alpha end
function Frame:GetAlpha() return self.alpha or 1 end
function Frame:GetEffectiveAlpha() return self:GetAlpha() * (self.parent and self.parent:GetEffectiveAlpha() or 1) end
function Frame:GetFrameLevel() return (self.parent and self.parent:GetFrameLevel() or 0) + (self.levelOffset or 1) end
function Frame:SetToplevel(value) self.toplevel = value end
function Frame:SetClampedToScreen(value) self.clamped = value end
function Frame:SetMovable(value) self.movable = value end
function Frame:EnableMouse(value) self.mouse = value end
function Frame:EnableMouseWheel(value) self.wheel = value end
function Frame:EnableKeyboard(value) self.keyboard = value end
function Frame:SetPropagateKeyboardInput(value) self.propagateKeyboard = value end
function Frame:SetMouseMotionEnabled(value) self.motion = value end
function Frame:SetPassThroughButtons(...) self.passthrough = { ... } end
function Frame:RegisterForClicks(...) self.clicks = { ... } end
function Frame:RegisterForDrag(...) self.drags = { ... } end
function Frame:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
-- Like the client, SetScript replaces the handler and removes earlier hooks.
function Frame:SetScript(event, fn) self.scripts[event], self.hooks[event] = fn, nil end
function Frame:HookScript(event, fn)
    self.hooks[event] = self.hooks[event] or {}
    self.hooks[event][#self.hooks[event] + 1] = fn
end
function Frame:Fire(event, ...)
    if self.scripts[event] then self.scripts[event](self, ...) end
    for _, fn in ipairs(self.hooks[event] or {}) do fn(self, ...) end
end
function Frame:Show()
    self.showCalls = (self.showCalls or 0) + 1
    if not self.shown then self.shown = true; self:Fire("OnShow") end
end
function Frame:Hide()
    if self.shown then self.shown = false; self:Fire("OnHide") end
end
function Frame:SetShown(value) if value then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Frame:GetParent() return self.parent end
function Frame:SetParent(parent) self.parent = parent end
function Frame:IsForbidden() return false end
function Frame:SetEnabled(value)
    if self.enabled ~= value then self.enabled = value; self:Fire(value and "OnEnable" or "OnDisable") end
end
function Frame:IsEnabled() return self.enabled end
function Frame:Raise() self.raised = true end
function Frame:SetBackdrop(value) self.backdrop = value end
function Frame:SetBackdropColor(...) self.background = { ... } end
function Frame:SetBackdropBorderColor(...) self.borderColor = { ... } end
function Frame:SetTextColor(...) self.textColor = { ... } end
function Frame:SetTextInsets(...) self.insets = { ... } end
function Frame:SetFontObject(value) self.font = value end
function Frame:SetFontString(value) self.caption = value end
function Frame:GetFontString() return self.caption end
function Frame:SetWordWrap(value) self.wordWrap = value end
function Frame:SetTexCoord(...) self.uv = { ... } end
function Frame:SetChecked(value) self.checked = value end
function Frame:GetChecked() return self.checked end
function Frame:SetText(value)
    self.text = value
    if self.caption then self.caption:SetText(value) end
    if self.kind == "EditBox" then self:Fire("OnTextChanged", false) end
end
-- Like the client, an empty label or button has nil text. Only an edit box returns "".
function Frame:GetText()
    if self.kind == "EditBox" then return self.text or "" end
    return self.text ~= "" and self.text or nil
end
function Frame:GetStringHeight() return 15 * select(2, (self:GetText() or ""):gsub("\n", "")) + 15 end
function Frame:SetJustifyH(value) self.justifyH = value end
function Frame:SetJustifyV(value) self.justifyV = value end
function Frame:SetTexture(value) self.texture = value end
function Frame:SetDrawLayer(layer, sublevel) self.layer, self.sublevel = layer, sublevel or 0 end
function Frame:GetDrawLayer() return self.layer, self.sublevel end
function Frame:SetVertexColor(...) self.color = { ... } end
function Frame:SetColorTexture(...) self.color = { ... } end
function CreateColor(...) return { ... } end
function Frame:SetGradient(...) self.gradient = { ... } end
function Frame:SetDesaturated(value) self.desaturated = value end
function Frame:SetHighlightTexture(value) self.highlight = value end
function Frame:LockHighlight() self.highlightLocked = true end
function Frame:UnlockHighlight() self.highlightLocked = false end
function Frame:SetHitRectInsets(...) self.hitRectInsets = { ... } end
function Frame:SetAtlas(atlas) self.atlas = atlas end
function Frame:SetAutoFocus(value) self.autoFocus = value end
function Frame:SetMaxLetters(value) self.maxLetters = value end
function Frame:HasFocus() return self.focus end
function Frame:ClearFocus()
    local focused = self.focus
    self.focus = false
    if M.keyboardFocus == self then M.keyboardFocus = nil end
    if focused then self:Fire("OnEditFocusLost") end
end
function Frame:SetFocus()
    if M.keyboardFocus and M.keyboardFocus ~= self then M.keyboardFocus:ClearFocus() end
    self.focus, M.keyboardFocus = true, self
    self:Fire("OnEditFocusGained")
end
function Frame:HighlightText() self.highlighted = true end
function Frame:StartMoving() self.moving = true end
function Frame:StopMovingOrSizing() self.moving = false end
function Frame:SetScrollChild(child) self.scrollChild = child end
function Frame:SetVerticalScroll(value) self.verticalScroll = value end
function Frame:CreateTexture(name, layer, _, sublevel)
    local texture = newFrame("Texture", name, self)
    texture:SetDrawLayer(layer or "ARTWORK", sublevel)
    return texture
end
function Frame:CreateFontString(name, layer)
    local text = newFrame("FontString", name, self)
    text:SetDrawLayer(layer or "OVERLAY")
    return text
end
function Frame:SetOwner(owner) self.owner, self.tooltipData = owner, nil end
function Frame:GetOwner() return self.owner end
function Frame:AddLine(text) self.lines = self.lines or {}; self.lines[#self.lines + 1] = text end
-- Item tooltip data names the exact stack by GUID, as Blizzard's bag getter does.
function Frame:SetBagItem(bag, slot)
    local item = M.bags[bag] and M.bags[bag][slot]
    self.lines, self.tooltipData = {}, { type = 0, guid = item and item.guid }
    for _, callback in ipairs(M.tooltipCallbacks) do callback(self, self.tooltipData) end
    return item ~= nil
end
function Frame:GetPrimaryTooltipData() return self.tooltipData end

CreateFrame = newFrame
function PanelTemplates_TabResize(tab, _, width) tab:SetWidth(width) end
function PanelTemplates_SetTab(frame, id)
    frame.selectedTab = id
    for i = 1, frame.numTabs do
        local tab = frame.Tabs[i]
        tab:SetEnabled(i ~= id)
        for _, part in ipairs({ "Left", "Middle", "Right" }) do
            tab[part]:SetShown(i ~= id)
            tab[part .. "Active"]:SetShown(i == id)
        end
    end
end
UIParent = newFrame("Frame", "UIParent")
UIParent:SetSize(1280, 720)
Minimap = newFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
GameTooltip = newFrame("GameTooltip", "GameTooltip", UIParent)
GameTooltip:Hide()
MerchantFrame = newFrame("Frame", "MerchantFrame", UIParent)
MerchantFrame.selectedTab = 1
MerchantFrameTab1 = newFrame("Button", "MerchantFrameTab1", MerchantFrame)
MerchantFrame:Hide()
MerchantSellAllJunkButton = newFrame("Button", "MerchantSellAllJunkButton", MerchantFrame)
MailFrameTab2 = newFrame("Button", "MailFrameTab2", UIParent)
SendMailFrame = newFrame("Frame", "SendMailFrame", UIParent)
function SendMailFrame:FocusGamepad() end
SendMailFrame:Hide()
SendMailNameEditBox = newFrame("EditBox", "SendMailNameEditBox", SendMailFrame)
-- The native suggestions use SetText even when the player selects a name.
-- Enter looks up the named function. XML binds mouse clicks to the original.
AutoCompleteBox = newFrame("Frame", "AutoCompleteBox", UIParent)
AutoCompleteBox:Hide()
AUTOCOMPLETE_MAX_BUTTONS = 2
function AutoCompleteButton_OnClick(button)
    AutoCompleteBox:Hide()
    AutoCompleteBox.parent:SetText(button.nameInfo.name)
end
for i = 1, AUTOCOMPLETE_MAX_BUTTONS do
    local button = newFrame("Button", "AutoCompleteButton" .. i, AutoCompleteBox)
    button:SetScript("OnClick", AutoCompleteButton_OnClick)
end
SendMailNameEditBox:SetScript("OnEnterPressed", function()
    AutoCompleteButton_OnClick(_G["AutoCompleteButton" .. AutoCompleteBox.selectedIndex])
end)
SendMailNameEditBox:SetScript("OnChar", function(edit)
    if AutoCompleteBox:IsShown() and AutoCompleteBox.parent == edit then edit:SetText(AutoCompleteButton1.nameInfo.name) end
end)
SendMailSubjectEditBox = newFrame("EditBox", "SendMailSubjectEditBox", SendMailFrame)
SendMailBodyEditBox = newFrame("EditBox", "SendMailBodyEditBox", SendMailFrame)
SendMailMailButton = newFrame("Button", "SendMailMailButton", SendMailFrame)
BankFrame = newFrame("Frame", "BankFrame", UIParent)
BankFrame.BankPanel = newFrame("Frame", nil, BankFrame)
BankFrame:Hide()
UISpecialFrames, SlashCmdList = {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) M.messages[#M.messages + 1] = message end }
Enum = { BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5,
        CharacterBankTab_1 = 6, AccountBankTab_1 = 12 },
    ItemClass = { Weapon = 2, Armor = 4, Tradegoods = 7, Recipe = 9 },
    BagSlotFlags = { ExcludeJunkSell = 64 },
    BankType = { Character = 0, Account = 2 }, TooltipDataType = { Item = 0 },
    PlayerInteractionType = { MailInfo = 17 } }
C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(kind)
    assert(kind == Enum.PlayerInteractionType.MailInfo)
    M.mailQueries = (M.mailQueries or 0) + 1
    -- Tests can override the server state independently of BagMarks' event flag.
    if M.mailActive ~= nil then return M.mailActive end
    return M.A and M.A.mailOpen == true or false
end }
C_Bank = {
    FetchPurchasedBankTabData = function(bankType) return { { ID = bankType == 0 and 6 or 15 } } end,
    CanUseBank = function(bankType) return M.A.bankOpen and M.bankUsable ~= false end,
    IsItemAllowedInBankType = function(bankType, location)
        local i = M.bags[location.bag] and M.bags[location.bag][location.slot]
        return not (i and i.unbankable)
    end,
}
C_AddOns = { GetAddOnMetadata = function(name, key)
    for line in io.lines(name .. ".toc") do
        local value = line:match("^## " .. key .. ": (.+)$")
        if value then return value end
    end
end }
-- M.addons lists installed addons as { name, loaded }.
M.addons = {}
function C_AddOns.GetNumAddOns() return #M.addons end
function C_AddOns.GetAddOnInfo(index) return M.addons[index].name end
function C_AddOns.IsAddOnLoaded(index) return M.addons[index].loaded end
C_MerchantFrame = { SellAllJunkItems = function() if M.bulkSale then M.bulkSale() end end }
function C_MerchantFrame.GetBuybackItemID(index)
    return M.buyback[index] and M.buyback[index].itemID
end
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
local function at(bag, slot) return M.bags[bag] and M.bags[bag][slot] end
function GetInventoryItemID(unit, slot)
    assert(unit == "player")
    return M.bags[slot - 19] and 4498 or nil
end
C_Container = {
    ContainerIDToInventoryID = function(bag) return 19 + bag end,
    GetBackpackSellJunkDisabled = function() return M.excludedBags[0] or false end,
    GetBagSlotFlag = function(bag, flag)
        assert(bag ~= 0 and flag == Enum.BagSlotFlags.ExcludeJunkSell)
        return M.excludedBags[bag] or false
    end,
    GetContainerNumSlots = function(bag) return M.bags[bag] and not (M.loadingBags and M.loadingBags[bag]) and 32 or 0 end,
    GetContainerNumFreeSlots = function(bag)
        local count = C_Container.GetContainerNumSlots(bag)
        for _ in pairs(M.bags[bag] or {}) do count = count - 1 end
        return count, M.families[bag] or 0
    end,
    GetContainerItemInfo = function(bag, slot)
        M.reads = (M.reads or 0) + 1
        local i = at(bag, slot)
        if not i then return end
        return { itemID = i.secretID or i.itemID, stackCount = i.count, isLocked = i.busy or i.held or false,
            isBound = i.bound or false, hasNoValue = i.noValue or false, hyperlink = i.link, quality = i.quality or 1 }
    end,
    GetContainerItemQuestInfo = function(bag, slot) return { isQuestItem = at(bag, slot).quest or false } end,
    UseContainerItem = function(bag, slot, unit, bankType)
        -- Count every invocation so cancellation tests also catch accidental
        -- uses after the merchant closes. Ordinary use has its own result list.
        M.saleAttempts = (M.saleAttempts or 0) + 1
        local i = assert(at(bag, slot), "using empty slot")
        if M.A.merchantOpen then
            if M.rejectSale then return end
        end
        if i.busy or i.held then return end
        if bankType ~= nil then
            assert(M.A.bankOpen and not M.A.merchantOpen and not M.A.mailOpen, "deposit away from the bank")
            assert(bankType == Enum.BankType.Character, "deposit into the wrong bank")
            M.depositAttempts = (M.depositAttempts or 0) + 1
            if M.rejectDeposit then return end
            if M.bankFull then
                M.A.eventFrame:Fire("OnEvent", "UI_ERROR_MESSAGE", 1, ERR_BANK_FULL)
                return
            end
            local function deposit()
                if M.bags[bag][slot] ~= i then return end
                M.bags[6] = M.bags[6] or {}
                -- With mergeDeposits, the client fills a partial bank stack of
                -- the same item first, and the bag update arrives a frame later.
                for _, stored in pairs(M.bags[6]) do
                    if M.mergeDeposits and stored.itemID == i.itemID and stored.count + i.count <= (stored.maxStack or 20) then
                        M.bags[bag][slot], stored.count, i.busy = nil, stored.count + i.count, nil
                        M.deposited[#M.deposited + 1] = i.guid
                        C_Timer.After(0, function() M.A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED") end)
                        return
                    end
                end
                for target = 1, 32 do
                    if not M.bags[6][target] then
                        M.bags[bag][slot], M.bags[6][target], i.busy = nil, i, nil
                        M.deposited[#M.deposited + 1] = i.guid
                        return
                    end
                end
            end
            if M.depositDelay then i.busy = true; C_Timer.After(M.depositDelay, deposit) else deposit() end
            return
        end
        if not M.A.merchantOpen then
            assert(not M.A.mailOpen and not M.A.tradeOpen and not M.targeting, "unsafe ordinary use")
            M.used[#M.used + 1] = i.guid
            if i.equipSlot then
                local previous = M.equipped[i.equipSlot]
                M.equipped[i.equipSlot], M.bags[bag][slot] = i, previous
                return
            end
            if i.consumable then
                i.count = i.count - 1
                if i.count == 0 then M.bags[bag][slot] = nil end
            end
            return
        end
        assert(M.A.Store:Get(i.guid) == "junk", "non-junk sale")
        if M.saleDelay then
            -- The client locks a stack while the server answers its sale.
            i.busy = true
            C_Timer.After(M.saleDelay, function()
                if M.bags[bag][slot] == i then M.bags[bag][slot], i.busy = nil, nil; M.sold[#M.sold + 1] = i.guid end
            end)
            return
        end
        M.sold[#M.sold + 1] = i.guid
        M.bags[bag][slot] = nil
    end,
    SplitContainerItem = function(bag, slot, count)
        assert(not M.cursor)
        local source = assert(at(bag, slot))
        assert(not source.busy and not source.held and count > 0 and count < source.count)
        M.splits = M.splits + 1
        if M.rejectSplit then return end
        local child = {}
        for key, value in pairs(source) do child[key] = value end
        child.guid, child.count = "Item-Split-" .. M.splits, count
        source.count = source.count - count
        M.cursor = { item = child, bag = bag, slot = slot, split = source }
        if M.afterSplit then M.afterSplit(source, child) end
    end,
    PickupContainerItem = function(bag, slot)
        if M.cursor and M.cursor.split then
            assert(not at(bag, slot))
            if M.rejectPlacement then return end
            M.bags[bag][slot], M.cursor = M.cursor.item, nil
            if M.afterPlace then M.afterPlace(M.bags[bag][slot]) end
            return
        end
        assert(not M.cursor, "nonempty cursor")
        local i = at(bag, slot)
        if not i or i.busy or i.held then return end
        M.cursor = { item = i, bag = bag, slot = slot }
        M.bags[bag][slot] = nil
    end,
}
local function locatedItem(location)
    if location.cursor then return M.cursor and M.cursor.item end
    if location.equipmentSlot then return M.equipped[location.equipmentSlot] end
    return at(location.bag, location.slot)
end
C_Cursor = { GetCursorItem = function()
    if M.cursor and not M.cursorLocationMissing then return { cursor = true } end
end }
InputUtil = { IsGamepadUIEnabled = function() return M.gamepad or false end }
C_Item = {
    GetStackCount = function(location) return locatedItem(location).count end,
    GetItemNameByID = function(id)
        local item = M.info and M.info[id]
        return item and not item.uncached and (item.secretName or item.name) or nil
    end,
    GetItemIconByID = function(id) return M.info[id] and M.info[id].texture end,
    GetItemQualityByID = function(info)
        local item = M.info[info]
        if item and not item.uncached then return item.quality or 1 end
    end,
    RequestLoadItemDataByID = function(id) M.requestedItems[id] = (M.requestedItems[id] or 0) + 1 end,
    GetItemInfoInstant = function(id)
        local item = M.info[id]
        if item and not item.missingClass then
            return id, "Type", "Subtype", "", 1, item.class or 15, item.subclass or 0
        end
    end,
    GetItemGUID = function(location)
        local item = locatedItem(location)
        return item and item.guid
    end,
    GetItemLink = function(location)
        local item = locatedItem(location)
        return item and (item.secretLink or item.link)
    end,
    GetItemSpell = function(link)
        local i = M.info[link]
        if i and not i.uncached and i.spellID then return "Test use effect", i.spellID end
    end,
    IsConsumableItem = function(link)
        local i = M.info[link]
        if i then return i.consumable or false end
    end,
    DoesItemExist = function(location) return locatedItem(location) ~= nil end,
    GetItemLocation = function(guid)
        if M.locationFailure then error("location unavailable") end
        if M.secretLocation then return M.secret end
        for slot, item in pairs(M.equipped or {}) do
            if item.guid == guid then return { equipmentSlot = slot } end
        end
        for bag, items in pairs(M.bags) do
            if bag < 6 or M.A.bankOpen then
                for slot, item in pairs(items) do
                    if item.guid == guid then return { bag = bag, slot = slot } end
                end
            end
        end
    end,
    IsLocked = function(location)
        local i = locatedItem(location)
        if M.secretLock then return M.secret end
        return i and (i.held or i.busy) or false
    end,
    LockItem = function(location)
        M.lockCalls = M.lockCalls + 1
        if M.failLock then error("hold refused") end
        if M.rejectLock then return end
        local i = assert(locatedItem(location), "holding absent item")
        i.held = true
        if M.reentrantLocks then M.A.eventFrame:Fire("OnEvent", "ITEM_LOCK_CHANGED", location.bag, location.slot) end
    end,
    UnlockItemByGUID = function(guid)
        M.unlockCalls[#M.unlockCalls + 1] = guid
        if M.failUnlock then error("release refused") end
        local location = C_Item.GetItemLocation(guid)
        if location and not M.rejectUnlock then locatedItem(location).held = nil end
        if M.reentrantLocks then M.A.eventFrame:Fire("OnEvent", "ITEM_LOCK_CHANGED") end
    end,
    UnlockItem = function(location)
        local item = assert(locatedItem(location), "unlocking absent item")
        M.locationUnlockCalls = (M.locationUnlockCalls or 0) + 1
        -- Keep a single call log for both supported native release paths.
        M.unlockCalls[#M.unlockCalls + 1] = item.guid
        if M.failUnlock then error("release refused") end
        if not M.rejectUnlock then item.held = nil end
        if M.reentrantLocks then M.A.eventFrame:Fire("OnEvent", "ITEM_LOCK_CHANGED") end
    end,
    CanBeRefunded = function(location) return at(location.bag, location.slot).refundable or false end,
    IsBound = function(location) return at(location.bag, location.slot).bound or false end,
    IsItemBindToAccount = function(link) return M.info[link] and M.info[link].account or false end,
    GetItemInfo = function(link)
        local i = M.info[link]
        if not i or i.uncached then return end
        return i.secretName or "Test item", i.link, 1, 1, 1, "Misc", "Misc", i.maxStack or 20, "", 1, i.price or 100
    end,
}
M.secret = {}
function issecretvalue(value) return value == M.secret end
function UnitFullName(unit)
    assert(unit == "player")
    local name = M.playerName or "Sender"
    local first, surname = name:match("^(%S+) (.+)$")
    return first or name, M.playerSurname or surname
end
UnitNameUnmodified = UnitFullName
function RegionalUniqueNamesEnabled() return M.regionalNames == true end
-- Opt-in: tests of character rules give each character its own GUID.
function UnitGUID(unit) if unit == "player" then return M.playerGUID end end
-- M.professions lists skill line IDs: two primaries, then First Aid, Fishing
-- and Cooking, with nil for a missing one. M.professionInfoMissing models
-- profession data that hasn't loaded.
function GetProfessions()
    local known = M.professions
    return known[1] and 1, known[2] and 2, known[3] and 3, known[4] and 4, known[5] and 5
end
function GetProfessionInfo(index)
    if M.professionInfoMissing then return end
    local skill = M.professions[index]
    return "Profession " .. tostring(skill), 136243, 1, 300, 1, 0, skill
end
NameUtil = { GetUnmodifiedUnitFullName = function(unit)
    local first, surname = UnitNameUnmodified(unit)
    return surname and (first .. " " .. surname) or first
end }
function GetNormalizedRealmName() return M.realm or "Realm" end
function InCombatLockdown() return M.combat or false end
function IsAltKeyDown() return M.alt or false end
function IsControlKeyDown() return M.ctrl or false end
function IsShiftKeyDown() return M.shift or false end
function SpellIsTargeting() return M.targeting or false end
function SpellCanTargetItem() return M.targeting and not M.groundTarget or false end
function SpellCanTargetItemID() return M.targeting and not M.groundTarget or false end
function GetCursorInfo() if M.cursor then return M.cursorKind or "item" end end
function CursorHasItem() return M.cursor ~= nil end
function ClearCursor()
    M.clearCalls = (M.clearCalls or 0) + 1
    if M.failClear then error("cursor clear rejected") end
    if M.keepCursor then return end
    if M.cursor and M.cursor.split then
        M.cursor.split.count = M.cursor.split.count + M.cursor.item.count
        M.cursor = nil
    elseif M.cursor then M.bags[M.cursor.bag][M.cursor.slot] = M.cursor.item; M.cursor = nil end
    if M.reentrantCursor then M.A.eventFrame:Fire("OnEvent", "CURSOR_CHANGED") end
end

-- These test helpers model paths that bypass an item hold. They do not call any
-- addon logic, so event handling must independently identify the exact GUID.
function M.forcePickup(bag, slot)
    assert(not M.cursor, "nonempty cursor")
    M.cursor = { item = assert(at(bag, slot)), bag = bag, slot = slot }
    M.bags[bag][slot] = nil
end
function M.returnToBags(item)
    M.bags[0] = M.bags[0] or {}
    for slot = 1, 32 do
        if not M.bags[0][slot] then M.bags[0][slot] = item; return true end
    end
    return false
end

ATTACHMENTS_MAX_SEND = 12
ERR_VENDOR_DOESNT_BUY = "The merchant doesn't want that item."
ERR_BANK_FULL = "Your bank is full"
ERR_MAIL_BOUND_ITEM = "You can't mail soulbound items."
function HasSendMailItem(index) return M.attachments[index] ~= nil end
function GetSendMailItem(index)
    local i = M.attachments[index]
    if i and not i.missingMailDetails then
        local name = i.name or "Test item"
        if i.uncached then name = nil end
        return name, i.itemID, 1, i.count, 1
    end
end
function SendMailFrame_CanSend()
    SendMailMailButton:SetEnabled(SendMailNameEditBox:GetText() ~= "" and SendMailSubjectEditBox:GetText() ~= "")
end
function SendMailFrame_Update()
    -- The buttons retain their last paint even when the server-side slots clear.
    M.mailIcons = {}
    local title
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local name, id, _, count = GetSendMailItem(slot)
        M.mailIcons[slot] = id
        if name and not title then title = count > 1 and (name .. " (" .. count .. ")") or name end
    end
    local subject = SendMailSubjectEditBox:GetText()
    if subject == SendMailFrame.previousItem or (title and subject == "") then
        SendMailSubjectEditBox:SetText(title or "")
        SendMailFrame.previousItem = title or ""
    end
    if not next(M.mailIcons) then SendMailFrame.previousItem = "" end
    SendMailFrame_CanSend()
end
function ClearSendMail()
    M.clearDraftCalls = M.clearDraftCalls + 1
    if M.rejectClearDraft then return end
    for slot, item in pairs(M.attachments) do
        if not (item.guid and M.delivered[item.guid]) then M.returnToBags(item) end
        M.attachments[slot] = nil
    end
    SendMailNameEditBox:SetText(""); SendMailSubjectEditBox:SetText(""); SendMailBodyEditBox:SetText("")
    M.A.eventFrame:Fire("OnEvent", "MAIL_SEND_INFO_UPDATE")
end
function ClickSendMailItemButton(index, clear)
    if clear then
        M.removals[#M.removals + 1] = index
        if M.failRemoval then error("removal refused") end
        if M.rejectRemoval then return end
        local item = M.attachments[index]
        if item and (M.delivered[item.guid] or M.returnToBags(item)) then M.attachments[index] = nil end
        if M.reentrantMail then M.A.eventFrame:Fire("OnEvent", "MAIL_SEND_INFO_UPDATE") end
        return
    end
    if M.rejectMail then return end
    assert(not M.attachments[index], "occupied attachment")
    local mark = M.A.Store:Get(M.cursor.item.guid)
    assert(M.A.IsMailMark(mark), "non-mail attachment")
    M.attachments[index] = M.cursor.item
    if M.attachInPlace then
        -- The client can keep an attached stack in its bag slot, locked.
        M.cursor.item.busy = true
        M.bags[M.cursor.bag][M.cursor.slot] = M.cursor.item
    end
    M.cursor = nil
end
function TakeInboxItem(index, attachment) M.takenMail = { index, attachment } end
function AutoLootMailItem(index) M.takenMail = { index } end
function CloseMail()
    M.closeMailCalls = M.closeMailCalls + 1
    if M.failCloseMail then error("mail close refused") end
    for index, item in pairs(M.attachments) do
        if M.returnToBags(item) then M.attachments[index] = nil end
    end
    SendMailFrame:Hide()
    M.A.eventFrame:Fire("OnEvent", "MAIL_CLOSED")
end
MAX_TRADE_ITEMS = 7
function CancelTrade()
    M.cancelTradeCalls = M.cancelTradeCalls + 1
    if M.failCancelTrade then error("trade cancellation refused") end
    for _, item in pairs(M.tradeItems) do M.returnToBags(item) end
    M.tradeItems = {}
    M.A.eventFrame:Fire("OnEvent", "TRADE_CLOSED")
end
local function tooltip(item)
    if M.secretTooltip then return M.secret end
    if item then return { guid = M.secretTooltipGUID and M.secret or (not M.missingTooltipGUID and item.guid or nil) } end
end
C_TooltipInfo = {
    GetSendMailItem = function(index) return tooltip(M.attachments[index]) end,
    GetTradePlayerItem = function(index) return tooltip(M.tradeItems[index]) end,
    GetBuybackItem = function(index) return tooltip(M.buyback[index]) end,
}
function GetNumBuybackItems() return #M.buyback end
function GetBuybackItemInfo(index)
    local i = M.buyback[index]
    if i then return "Test item", 1, M.secretPrice and M.secret or i.price or 100, i.count, 1 end
end
function GetMoney() return M.money end
function BuybackItem(index)
    M.buybacks[#M.buybacks + 1] = M.buyback[index].guid
    if M.failBuyback then error("buyback refused") end
    if M.rejectBuyback then return end
    local item = M.buyback[index]
    local _, _, price = GetBuybackItemInfo(index)
    assert(M.money >= price, "cannot afford buyback")
    if M.returnToBags(item) then
        M.money = M.money - price
        table.remove(M.buyback, index)
        if M.reentrantBuyback then M.A.eventFrame:Fire("OnEvent", "MERCHANT_UPDATE") end
    end
end
function SendMail() error("BagMarks must never send mail") end
function SendMailFrame_SendMail() assert(M.playerSending, "Send requires a player click") end
function DeleteCursorItem() error("BagMarks must never destroy an item") end
function GetTime() return M.time end
function GetServerTime() return (M.epoch or 1700000000) + math.floor(M.time) end
C_CurrencyInfo = { GetCoinTextureString = function(value) return value .. " copper" end }
function GetCursorPosition() return M.cursorX or 180, M.cursorY or 100 end
function GetMouseFoci() return M.mouseFoci or {} end
function GetCurrentKeyBoardFocus() return M.keyboardFocus end
function GetBindingKey(action)
    local keys = {}
    for key, value in pairs(M.bindings) do if value == action then keys[#keys + 1] = key end end
    table.sort(keys)
    return unpack(keys)
end
function GetBindingAction(key, overrides) return overrides and M.overrides and M.overrides[key] or M.bindings[key] or "" end
function GetBindingText(key) return key end
function GetCurrentBindingSet() return M.bindingSet or 1 end
function SetBinding(key, action)
    assert(not M.combat, "binding change in combat")
    if M.failKey == key then return false end
    M.bindings[key] = action
    return true
end
function SaveBindings(set) M.savedBindingSet = set end
-- The client reports errors without raising them; tests fail on any.
function geterrorhandler() return function(err) error(err, 0) end end
C_Timer = { After = function(delay, callback) M.timers[#M.timers + 1] = { at = M.time + delay, callback = callback } end }
Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
    RegisterAddOnCategory = function(category) M.category = category end,
}
local function menuDescription(owner)
    local root = { choices = {}, checks = {}, children = {}, titles = {}, owner = owner }
    function root:CreateTitle(text) self.title = text; self.titles[#self.titles + 1] = text end
    function root:SetScrollMode(height) self.scrollHeight = height end
    function root:CreateRadio(text, selected, callback)
        local option = { text = text, selected = selected, callback = callback }
        function option:AddInitializer(fn) self.initializer = fn end
        self.choices[#self.choices + 1] = option
        return option
    end
    function root:SetEnabled(value) self.enabled = value end
    function root:CreateCheckbox(text, selected, callback)
        local check = menuDescription(self.owner)
        check.text, check.selected, check.callback = text, selected, callback
        self.checks[#self.checks + 1] = check
        return check
    end
    function root:CreateButton(text, callback)
        local child = menuDescription(self.owner)
        child.text, child.callback = text, callback
        self.children[#self.children + 1] = child
        return child
    end
    return root
end
MenuUtil = { CreateContextMenu = function(owner, generator)
    local root = menuDescription(owner)
    generator(owner, root)
    M.menu = root
end }
function M.menuButton(menu, text)
    for _, child in ipairs(menu.children) do if child.text == text then return child end end
    error("Missing menu button: " .. text)
end
M.tooltipCallbacks = {}
function ChatEdit_InsertLink() return false end
TooltipDataProcessor = { AddTooltipPostCall = function(_, callback) M.tooltipCallbacks[#M.tooltipCallbacks + 1] = callback end }
function hooksecurefunc(object, method, callback)
    local original = object[method]
    object[method] = function(...)
        local result = { original(...) }
        callback(...)
        return unpack(result)
    end
end
ContainerFrameItemButtonMixin = { Initialize = function(button, _, bag, slot) button.bag, button.slot = bag, slot end }
ContainerFrameMixin = { UpdateItems = function() end }
-- Blizzard creates its bag windows at UI load, before any addon, and each
-- copies ContainerFrameMixin's functions then.
ContainerFrameContainer = newFrame("Frame", "ContainerFrameContainer", UIParent)
ContainerFrameContainer.ContainerFrames = {}
for i = 1, 2 do
    local window = newFrame("Frame", "ContainerFrame" .. i, ContainerFrameContainer)
    window.UpdateItems = ContainerFrameMixin.UpdateItems
    ContainerFrameContainer.ContainerFrames[i] = window
end
ContainerFrameCombinedBags = newFrame("Frame", "ContainerFrameCombinedBags", UIParent)
ContainerFrameCombinedBags.UpdateItems = ContainerFrameMixin.UpdateItems
ContainerFrameSettingsManager = { IsUsingCombinedBags = function() return M.combinedBags == true end }
BankPanelItemButtonMixin = { Refresh = function() end }
M.containers, M.bankButtons = {}, {}
function ContainerFrameUtil_EnumerateContainerFrames() return ipairs(M.containers) end
function BankFrame.BankPanel:EnumerateValidItems() return next, M.bankButtons, nil end

function M.tick(seconds)
    local target, safety = M.time + (seconds or 1), 0
    while true do
        table.sort(M.timers, function(a, b) return a.at < b.at end)
        if not M.timers[1] or M.timers[1].at > target then break end
        local timer = table.remove(M.timers, 1)
        M.time = timer.at
        timer.callback()
        safety = safety + 1
        assert(safety < 1000, "timer loop")
    end
    M.time = target
end

function M.item(guid, bag, slot, options)
    local i = options or {}
    i.guid, i.itemID, i.count = guid, i.itemID or 100, i.count or 1
    i.link = "|Hitem:" .. i.itemID .. "|h[" .. (i.name or "Test item") .. "]|h"
    M.bags[bag] = M.bags[bag] or {}
    M.bags[bag][slot] = i
    M.info[i.link] = i
    M.info[i.itemID] = i
    return i
end

function M.button(bag, slot, bank)
    local button = newFrame("ItemButton", nil, bank and BankFrame.BankPanel or UIParent)
    button.bag, button.slot = bag, slot
    if bank then
        function button:GetBankTabID() return self.bag end
        function button:GetContainerSlotID() return self.slot end
        M.bankButtons[button] = true
    else
        function button:GetBagID() return self.bag end
        function button:GetID() return self.slot end
        local container = newFrame("Frame", nil, UIParent)
        function container:EnumerateValidItems() return ipairs({ button }) end
        M.containers[#M.containers + 1] = container
    end
    return button
end

-- Ellesmere's public painter, not Blizzard's global container pool. Its bank
-- renderer reuses data tables and its list rows have a separate icon-sized host.
function M.ellesmere()
    EUI_Bags = newFrame("Frame", "EUI_Bags", UIParent)
    EUI_Bags.itemOverlayIcons, EUI_Bags.registrations = {}, 0
    function EUI_Bags.RegisterItemOverlayIcon(name, callback)
        EUI_Bags.registrations = EUI_Bags.registrations + 1
        EUI_Bags.itemOverlayIcons[name] = callback
    end
    function EUI_Bags.RunItemOverlays(button, data)
        for _, callback in pairs(EUI_Bags.itemOverlayIcons) do callback(button, data) end
    end
    return EUI_Bags
end

function M.ellesmereButton(bag, slot, list)
    local button = newFrame("ItemButton", nil, EUI_Bags)
    button.bag, button.slot = bag, slot
    function button:GetBagID() return self.bag end
    function button:GetID() return self.slot end
    if list then button:SetSize(400, 24) end
    button._textOverlay = newFrame("Frame", nil, button)
    button._textOverlay:SetSize(list and 20 or 36, list and 20 or 36)
    button._textOverlay:SetFrameLevel(button:GetFrameLevel() + 3)
    button:SetScript("OnClick", function() M.nativeClicks = (M.nativeClicks or 0) + 1 end)
    return button
end

-- Another bag addon's item tooltip: its owner and the data the client gives it.
function M.showTooltip(owner, data)
    GameTooltip:SetOwner(owner)
    GameTooltip.lines, GameTooltip.tooltipData = {}, data
    for _, callback in ipairs(M.tooltipCallbacks) do callback(GameTooltip, data) end
    GameTooltip:Show()
end

-- Baganator's public corner widget API. Like Baganator, painting a button hides
-- every widget, then shows the first in each corner whose callback returns true.
function M.baganator()
    Baganator = { API = {} }
    local api = Baganator.API
    api.widgets, api.refreshes = {}, 0
    api.corners = { top_left = { "junk" }, top_right = {}, bottom_left = {}, bottom_right = {} }
    function api.RegisterCornerWidget(label, id, onUpdate, onInit, position)
        assert(label and id and onUpdate and onInit and not api.widgets[id])
        api.widgets[id] = { label = label, onUpdate = onUpdate, onInit = onInit }
        if position then table.insert(api.corners[position.corner], position.priority, id) end
    end
    function api.IsCornerWidgetActive(id)
        for _, list in pairs(api.corners) do
            for _, entry in ipairs(list) do if entry == id then return true end end
        end
        return false
    end
    -- Requests in one frame share a single repaint, as in Baganator.
    function api.RequestItemButtonsRefresh()
        if api.queued then return end
        api.queued, api.refreshes = true, api.refreshes + 1
        C_Timer.After(0, function() api.queued = false end)
    end
    return api
end

-- Every item button has the base GetBagID, which names no bag unless one is
-- set. Live bag buttons use Blizzard's container template, whose bag is the
-- parent's ID; live bank buttons name their bank tab. kind is "bag" (the
-- default), "bank" or "cached" (offline and other characters).
function M.baganatorButton(bag, slot, kind)
    local parent = newFrame("Frame", nil, UIParent)
    parent:SetID(bag)
    local button = newFrame("ItemButton", nil, parent)
    button:SetID(slot)
    function button:GetBagID() return self.bagID end
    if kind == "bank" then
        function button:GetBankTabID() return self.bankTab end
        function button:GetContainerSlotID() return self.containerSlot end
        button.bankTab, button.containerSlot = bag, slot
    elseif kind ~= "cached" then
        function button:GetBagID() return self.bagID or self:GetParent():GetID() end
    end
    button.cornerPlugins = {}
    return button
end

function M.baganatorPaint(button, count)
    local api = Baganator.API
    local item = M.bags[button:GetParent():GetID()] and M.bags[button:GetParent():GetID()][button:GetID()]
    local details = { itemID = item and item.itemID, itemLink = item and item.link, itemCount = count or item and item.count }
    for corner, list in pairs(api.corners) do
        for _, id in ipairs(list) do
            local setup = api.widgets[id]
            if setup and not button.cornerPlugins[id] then
                local widget = setup.onInit(button)
                button.cornerPlugins[id] = widget
                widget:SetParent(button)
                widget:ClearAllPoints()
                widget:SetPoint((corner:upper():gsub("_", "")), button, 2 * (widget.padding or 1), 0)
            end
        end
    end
    if button.SetItemDetails then return button:SetItemDetails(details) end
    M.baganatorWidgets(button, details)
end

function M.baganatorWidgets(button, details)
    local api = Baganator.API
    for _, widget in pairs(button.cornerPlugins) do widget:Hide() end
    if not details.itemID then return end
    for _, list in pairs(api.corners) do
        for _, id in ipairs(list) do
            local widget = button.cornerPlugins[id]
            if widget and api.widgets[id].onUpdate(widget, details) then widget:Show(); break end
        end
    end
end

-- Bagnon copies class methods onto each button. Its bag and bank buttons reach
-- the base Item.Update through ContainerItem's Super call, looked up each time.
function M.bagnon()
    local Item, ContainerItem = {}, {}
    function Item.Update(button, info)
        button.info = info or {}
        button.hasItem = button.info.itemID and true
    end
    function ContainerItem.Update(button, ...) Bagnon.Item.Update(button, ...) end
    Bagnon = { Item = Item, ContainerItem = ContainerItem }
    return Bagnon
end

function M.bagnonButton(bag, slot, frameID)
    local proxy = newFrame("Frame", nil, UIParent)
    proxy:SetID(bag)
    local button = newFrame("ItemButton", nil, proxy)
    button.bag, button.frame, button.Update = bag, { id = frameID or "inventory" }, Bagnon.ContainerItem.Update
    button:SetID(slot)
    function button:GetBagID() return self:GetParent():GetID() end
    function button:GetBag() return self.bag end
    function button:GetFrameID() return self.frame.id end
    function button:IsCached() return self.frame.offline == true end
    return button
end

function M.bagnonUpdate(button)
    local item = M.bags[button.bag] and M.bags[button.bag][button:GetID()]
    button:Update(item and { itemID = item.itemID, stackCount = item.count, hyperlink = item.link } or {})
end

-- BetterBags is an AceAddon found through LibStub. Its Events module passes a
-- context before each message's own arguments. Each slot has a click button
-- from Blizzard's container template over a separate decoration.
function M.betterBags()
    local handlers = {}
    local events = { handlers = handlers, sent = {} }
    function events:RegisterMessage(name, callback)
        handlers[name] = handlers[name] or {}
        handlers[name][#handlers[name] + 1] = callback
    end
    function events:SendMessage(ctx, name, ...)
        assert(type(ctx) == "table" and ctx.context, "BetterBags messages need a context")
        self.sent[#self.sent + 1] = { name = name, args = { ... } }
        for _, callback in ipairs(handlers[name] or {}) do callback(ctx, ...) end
    end
    local contexts = { New = function(_, name) return { context = name } end }
    local addon = { Bags = {}, modules = { Events = events, Context = contexts } }
    function addon:GetModule(name) return self.modules[name] end
    local ace = { GetAddon = function(_, name) if name == "BetterBags" then return addon end end }
    LibStub = function(name) if name == "AceAddon-3.0" then return ace end end
    return addon, events
end

function M.betterBagsItem(bag, slot)
    local frame = newFrame("Frame", nil, UIParent)
    local holder = newFrame("Frame", nil, frame)
    holder:SetID(bag)
    local button = newFrame("ItemButton", nil, holder)
    button:SetID(slot)
    function button:GetBagID() return self.bagID or self:GetParent():GetID() end
    button:SetScript("OnClick", function() M.nativeClicks = (M.nativeClicks or 0) + 1 end)
    return { frame = frame, button = button, slotkey = bag .. "_" .. slot }
end

-- A full draw of item. merged is the total of identical stacks shown on it.
function M.betterBagsDraw(item, merged)
    local bag, slot = item.button:GetBagID(), item.button:GetID()
    local stack = M.bags[bag] and M.bags[bag][slot]
    item.currentData = { bagid = bag, slotid = slot, slotkey = item.slotkey, isItemEmpty = stack == nil,
        stackedCount = merged or stack and stack.count,
        itemInfo = stack and { itemID = stack.itemID, itemLink = stack.link, currentItemCount = stack.count } or {} }
    local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")
    local events = addon:GetModule("Events")
    events:SendMessage({ context = "draw" }, "item/Updated", item, {})
end

-- DaylightUI answers Baganator's widget calls with its own table. Each slot
-- is a Blizzard container button in a holder named by the bag. Widgets go in
-- a box above the slot art.
function M.daylight()
    local api = M.baganator()
    Baganator.DaylightUI = true
    return api
end

function M.daylightPaint(button)
    local box = button.daylightBox or newFrame("Frame", nil, button)
    button.daylightBox = box
    box:SetFrameLevel(button:GetFrameLevel() + 2)
    local item = M.bags[button:GetParent():GetID()] and M.bags[button:GetParent():GetID()][button:GetID()]
    local api = Baganator.API
    for _, list in pairs(api.corners) do
        for _, id in ipairs(list) do
            local setup = api.widgets[id]
            if setup and not button.cornerPlugins[id] then
                local widget = setup.onInit(button)
                button.cornerPlugins[id] = widget
                widget:SetParent(box)
                widget:Hide()
            end
        end
    end
    local details = item and { itemID = item.itemID, itemLink = item.link, itemCount = item.count,
        bagID = button:GetParent():GetID(), slotID = button:GetID() }
    for _, widget in pairs(button.cornerPlugins) do widget:Hide() end
    if not details then return end
    for _, list in pairs(api.corners) do
        for _, id in ipairs(list) do
            local widget = button.cornerPlugins[id]
            if widget and api.widgets[id].onUpdate(widget, details) then widget:Show(); break end
        end
    end
end

-- Exercise the same deliberate retry as the player.
function M.attachMarked()
    M.A.Slash("attach")
end

function M.reset(A)
    M.loadingBags = {}
    M.epoch, A.Insights.reindex = nil, nil
    M.families, M.splits, M.rejectSplit, M.rejectPlacement, M.afterSplit, M.afterPlace = {}, 0, nil, nil, nil, nil
    M.playerName, M.playerSurname, M.regionalNames, M.realm, M.playerGUID = nil, nil, nil, nil, nil
    M.requestedItems = {}
    M.A, M.bags, M.info, M.attachments, M.messages, M.sold, M.timers = A, {}, {}, {}, {}, {}, {}
    M.equipped, M.excludedBags = {}, {}
    M.professions, M.professionInfoMissing = {}, nil
    M.time, M.bindings, M.overrides, M.bindingSet, M.savedBindingSet = 0, {}, nil, 1, nil
    M.cursor, M.rejectSale, M.rejectMail, M.combat, M.alt, M.ctrl, M.shift, M.targeting, M.failKey = nil, nil, nil, false, false, false, false, false, nil
    M.containers, M.bankButtons, M.reads = {}, {}, 0
    M.addons, M.combinedBags = {}, nil
    M.mouseFoci, M.keyboardFocus = {}, nil
    M.saleAttempts = 0
    M.used, M.groundTarget = {}, false
    M.mailActive, M.mailQueries = nil, 0
    M.mailIcons = {}
    M.clearDraftCalls, M.delivered, M.rejectClearDraft = 0, {}, false
    M.cursorLocationMissing, M.cursorKind, M.gamepad, M.failClear, M.keepCursor, M.clearCalls = nil, nil, false, false, false, 0
    M.lockCalls, M.unlockCalls, M.reentrantLocks, M.reentrantCursor = 0, {}, false, false
    M.locationFailure, M.secretLocation, M.secretLock, M.failLock, M.rejectLock, M.failUnlock = false, false, false, false, false, false
    M.rejectUnlock, M.locationUnlockCalls = false, 0
    M.removals, M.closeMailCalls, M.failRemoval, M.rejectRemoval, M.failCloseMail, M.reentrantMail = {}, 0, false, false, false, false
    M.tradeItems, M.cancelTradeCalls, M.failCancelTrade = {}, 0, false
    M.secretTooltip, M.secretTooltipGUID, M.missingTooltipGUID = false, false, false
    M.buyback, M.buybacks, M.money, M.secretPrice, M.failBuyback, M.rejectBuyback, M.reentrantBuyback = {}, {}, 10000, false, false, false, false
    M.bulkSale = nil
    M.deposited, M.depositAttempts, M.depositDelay, M.rejectDeposit, M.bankFull, M.bankUsable = {}, 0, nil, nil, nil, nil
    M.mergeDeposits = nil
    for key, value in pairs(A.Protection) do
        if type(value) ~= "function" then A.Protection[key] = nil end
    end
    A.Protection.held = {}
    BagMarksDB, BagMarksCharDB = nil, nil
    A.Store:Initialize()
    A.mode, A.merchantOpen, A.mailOpen, A.bankOpen, A.tradeOpen, A.pendingRefresh = false, false, false, false, false, false
    A.auctionOpen = false
    A.Mail:Close()
    A.Bags.overlays, A.Bags.inputOwners, A.Bags.clicks = {}, {}, { caught = 0, missed = 0 }
    A.Bags:RefreshCombatInput()
    A.Hover:Refresh()
    EUI_Bags, EUI_BankFrame = nil, nil
    BankFrame:SetParent(UIParent)
    A.Bags.views, A.Ellesmere.registered = {}, nil
    Baganator, Bagnon, LibStub, DaylightUINpc, DaylightUIBank = nil, nil, nil, nil, nil
    A.Baganator.registered, A.Baganator.deferred, A.Bagnon.hooked = nil, nil, nil
    A.BetterBags.registered, A.BetterBags.waiting = nil, nil
    MerchantFrame:SetParent(UIParent); MerchantFrame:SetAlpha(1)
    GameTooltip:Hide()
    GameTooltip.owner, GameTooltip.tooltipData, GameTooltip.lines = nil, nil, nil
    M.nativeClicks, M.menu = 0, nil
    A.inventory = {}
    A.Operations:Cancel()
    A.Operations.notices, A.Operations.lastResult, A.Operations.windowNotice = {}, nil, nil
    M.saleDelay, M.attachInPlace = nil, false
    A.Bindings.history = {}
    A.Settings.bindingAction = A.Bindings.action
    A.Bindings:StopCapture()
    A.Settings:Create()
    A.Settings.frame:Hide()
    if A.Settings.ruleFrame then A.Settings.ruleFrame:Hide() end
    A.Settings.rulesQueued, A.Settings.requestedRuleItems = nil, {}
    if A.Settings.clearRuleFilters then A.Settings.clearRuleFilters:Fire("OnClick") end
    A.Settings:SelectTab("General")
    if A.Diagnostics.frame then A.Diagnostics.frame:Hide() end
    MerchantFrame:Hide(); SendMailFrame:Hide(); BankFrame:Hide()
    MerchantFrame.selectedTab = 1
    SendMailNameEditBox:SetText("")
    SendMailSubjectEditBox:SetText("")
    SendMailBodyEditBox:SetText(""); SendMailMailButton:SetEnabled(false)
    SendMailFrame.previousItem = nil
    SendMailFrame.sendMode, SendMailNameEditBox.focus, SendMailNameEditBox.highlighted = nil, false, false
    local mini = A.Minimap
    mini:StopDrag()
    mini.justDragged, mini.placement, mini.shownPreference = false, nil, nil
    mini.button.Show, mini.button.Hide = nil, nil
    mini.button:SetParent(Minimap)
    mini.button:SetSize(31, 31)
    mini.button:ClearAllPoints()
    mini.button:SetAlpha(1)
    mini.button:SetScript("OnUpdate", nil)
    mini:Position()
    mini:Refresh()
end

return M
