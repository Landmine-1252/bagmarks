-- Client API boundary: turn readable live slots into item records. Callers
-- track the GUID; bag/slot coordinates are only the item's current location.
local _, A = ...
local API = {}
A.API = API
local readableFields = { "itemID", "stackCount", "isLocked", "isBound", "hasNoValue", "hyperlink", "quality" }

function API:Initialize()
    self.available = C_Container and C_Container.GetContainerItemInfo
        and C_Container.GetContainerNumSlots and C_Item and C_Item.GetItemGUID
        and ItemLocation and ItemLocation.CreateFromBagAndSlot and true or false
end

function API:Location(bag, slot)
    return ItemLocation:CreateFromBagAndSlot(bag, slot)
end

function API:Read(bag, slot, allowCombat)
    -- Passive icons and explicit marking gestures need a live identity in combat.
    -- The second result flags unreadable data so a scan can distinguish it from an empty slot.
    if not self.available or (A.InCombat() and not allowCombat) or not A.Safe(bag) or not A.Safe(slot)
        or type(bag) ~= "number" or type(slot) ~= "number" then return nil, true end
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if not ok or not A.Safe(info) then return nil, true end
    if info == nil then return end -- The client reports an empty slot.
    if type(info) ~= "table" then return nil, true end
    for _, key in ipairs(readableFields) do
        if not A.Safe(info[key]) then return nil, true end
    end
    if type(info.itemID) ~= "number" or type(info.stackCount) ~= "number" or info.stackCount < 1 then return nil, true end
    local location = self:Location(bag, slot)
    -- An item ID identifies a type shared by many copies. Only a GUID can
    -- carry one selected copy's mark safely through sorting and movement.
    local guidOK, guid = pcall(C_Item.GetItemGUID, location)
    if not guidOK or not A.Safe(guid) or type(guid) ~= "string" or not guid:match("^Item%-") then return nil, true end
    -- Treat an unknown native busy flag as busy, so helpers do not act on it.
    return {
        guid = guid, bag = bag, slot = slot, location = location,
        itemID = info.itemID, count = info.stackCount, link = info.hyperlink,
        busy = info.isLocked ~= false, bound = info.isBound, noValue = info.hasNoValue,
        quality = info.quality,
    }
end

-- No legacy bank constants: -1 is Forever's keyring, not the Classic bank.
function API:BagIDs(includeBank)
    local ids, seen = {}, {}
    local function add(id)
        if type(id) == "number" and not seen[id] then
            ids[#ids + 1], seen[id] = id, true
        end
    end
    local enum = Enum and Enum.BagIndex
    if enum then
        add(enum.Backpack)
        for i = 1, 4 do add(enum["Bag_" .. i]) end
        add(enum.ReagentBag)
    end
    if includeBank and A.bankOpen and C_Bank and C_Bank.FetchPurchasedBankTabData and Enum.BankType then
        for _, bankType in ipairs({ Enum.BankType.Character, Enum.BankType.Account }) do
            local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabData, bankType)
            if ok and type(tabs) == "table" then
                for _, tab in ipairs(tabs) do add(tab.ID) end
            end
        end
    end
    return ids
end

-- A loading bag can report the same zero slots as an unequipped bag. At
-- opt-in, check the player's actual bag equipment independently of slot data.
function API:HasCarriedBag(bag)
    if bag == Enum.BagIndex.Backpack then return true end
    if not C_Container.ContainerIDToInventoryID or not GetInventoryItemID then return end
    local ok, slot = pcall(C_Container.ContainerIDToInventoryID, bag)
    if not ok or not A.Safe(slot) then return true end
    if type(slot) ~= "number" then return false end
    local read, id = pcall(GetInventoryItemID, "player", slot)
    if not read or not A.Safe(id) then return true end -- Keep the first readable contents as the baseline.
    return type(id) == "number" and id > 0
end

function API:CompleteBags(scope)
    for _, bag in ipairs(self:BagIDs(false)) do
        if scope[bag] == false or (not scope[bag] and self:HasCarriedBag(bag)) then return false end
    end
    return true
end

-- Server timestamps survive reloads and character changes. Never treat a
-- session-relative tick count as the age of another character's inventory.
function API:Now()
    local ok, stamp = pcall(GetServerTime)
    if ok and A.Safe(stamp) and type(stamp) == "number" and stamp > 0 and stamp < math.huge then return stamp end
end

function API:CursorBusy()
    local ok, kind = pcall(GetCursorInfo)
    return not ok or not A.Safe(kind) or kind ~= nil
end

function API:Scan(includeBank, forMark)
    -- Only a complete bag can confirm that an unseen GUID has left. Keep
    -- readable items from a partially loaded bag available to callers.
    local items, scope = {}, {}
    if not self.available or (A.InCombat() and not forMark) then return items, scope end
    for _, bag in ipairs(self:BagIDs(includeBank)) do
        local ok, count = pcall(C_Container.GetContainerNumSlots, bag)
        if not ok or not A.Safe(count) or type(count) ~= "number" or count < 0 then
            scope[bag] = false
        elseif count > 0 then
            scope[bag] = true
            for slot = 1, count do
                local item, unreadable = self:Read(bag, slot, forMark)
                if unreadable then scope[bag] = false end
                if item then items[item.guid] = item end
            end
        end
    end
    return items, scope
end

local carriedBags
function API:IsCarriedBag(bag)
    if not carriedBags then
        local bags = self:BagIDs(false)
        if #bags == 0 then return false end
        carriedBags = {}
        for _, id in ipairs(bags) do carriedBags[id] = true end
    end
    return carriedBags[bag] == true
end

function API:SameStackGroup(item, candidate)
    return item.link ~= nil and candidate.itemID == item.itemID and candidate.link == item.link
        and (candidate.bag == item.bag or (self:IsCarriedBag(item.bag) and self:IsCarriedBag(candidate.bag)))
end

-- Group previews share an index until the inventory snapshot changes. Explicit
-- choices read the live inventory and sort physical stacks in bag/slot order.
local groupIndexes = setmetatable({}, { __mode = "k" })
function API:MatchingStacks(item, fresh, ordered)
    local matches = {}
    if not item or type(item.link) ~= "string" or item.link == "" then return matches end
    local candidates
    if fresh then
        candidates = self:Scan(not self:IsCarriedBag(item.bag), true)
    elseif A.inventory then
        local byItemID = groupIndexes[A.inventory]
        if not byItemID then
            byItemID = {}
            groupIndexes[A.inventory] = byItemID
            for _, copy in pairs(A.inventory) do
                local family = byItemID[copy.itemID]
                if not family then family = {}; byItemID[copy.itemID] = family end
                family[#family + 1] = copy
            end
        end
        candidates = byItemID[item.itemID]
    end
    if candidates then
        for _, copy in pairs(candidates) do
            if self:SameStackGroup(item, copy) then matches[#matches + 1] = copy end
        end
    end
    if fresh or ordered then
        table.sort(matches, function(a, b) return a.bag == b.bag and a.slot < b.slot or a.bag < b.bag end)
    end
    return matches
end

function API:Find(guid, includeBank, forMark, hint)
    -- Menus and queues can outlive a bag sort. Resolve the GUID again instead
    -- of trusting the location captured when the user started the action.
    if hint and hint.guid == guid then
        for _, bag in ipairs(self:BagIDs(includeBank)) do
            if bag == hint.bag then
                local current = self:Read(bag, hint.slot, forMark)
                if current and current.guid == guid then return current end
                break
            end
        end
    end
    local items = self:Scan(includeBank, forMark)
    return items[guid]
end

function API:IsReusable(location)
    -- Diagnostic classification only; it never gates ordinary use/equipping.
    -- Read the live item's link and require cached data, a use effect and the
    -- client's explicit nonconsumable result. Unknown/secret data is unclassified.
    if not C_Item or type(C_Item.GetItemLink) ~= "function" or type(C_Item.GetItemInfo) ~= "function"
        or type(C_Item.GetItemSpell) ~= "function" or type(C_Item.IsConsumableItem) ~= "function" then return false end
    local linkOK, link = pcall(C_Item.GetItemLink, location)
    if not linkOK or not A.Safe(link) or type(link) ~= "string" or link == "" then return false end
    local infoOK, name = pcall(C_Item.GetItemInfo, link)
    if not infoOK or not A.Safe(name) or type(name) ~= "string" or name == "" then return false end
    local spellOK, spellName, spellID = pcall(C_Item.GetItemSpell, link)
    if not spellOK or not A.Safe(spellName) or not A.Safe(spellID)
        or type(spellName) ~= "string" or spellName == "" or type(spellID) ~= "number" or spellID <= 0 then return false end
    local consumableOK, consumable = pcall(C_Item.IsConsumableItem, link)
    return consumableOK and A.Safe(consumable) and consumable == false
end

function API:MailInteractionActive()
    -- A closed frame is not proof that mailing has ended. Ask the client;
    -- nil means unknown and must never be treated as permission to release a hold.
    local kind = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo
    if not A.Safe(kind) or type(kind) ~= "number" or not C_PlayerInteractionManager
        or type(C_PlayerInteractionManager.IsInteractingWithNpcOfType) ~= "function" then return end
    local ok, active = pcall(C_PlayerInteractionManager.IsInteractingWithNpcOfType, kind)
    if ok and A.Safe(active) and type(active) == "boolean" then return active end
end

-- Unknown quest/refund status excludes an item from automated sale or mail.
function API:IsQuest(item)
    if not C_Container.GetContainerItemQuestInfo then return end
    local ok, info = pcall(C_Container.GetContainerItemQuestInfo, item.bag, item.slot)
    if not ok or not A.Safe(info) or type(info) ~= "table" then return end
    if not A.Safe(info.isQuestItem) or not A.Safe(info.questID) then return end
    if info.questID ~= nil then return true end
    if type(info.isQuestItem) == "boolean" then return info.isQuestItem end
end

function API:Refundable(item)
    if not C_Item.CanBeRefunded then return end
    local ok, result = pcall(C_Item.CanBeRefunded, item.location)
    if ok and A.Safe(result) and type(result) == "boolean" then return result end
end

function API:SellPrice(item)
    if item.noValue ~= false or not C_Item.GetItemInfo then return end
    -- The eleventh return is the unit vendor price in copper. Sale previews
    -- multiply it by stack count; the queue also checks it again before selling.
    local ok, name, _, _, _, _, _, _, _, _, _, price = pcall(C_Item.GetItemInfo, item.link or item.itemID)
    if ok and A.Safe(name) and A.Safe(price) and name and type(price) == "number" and price > 0 then
        return price
    end
end

-- A missing coin texture must never prevent the inventory or a sale preview
-- from rendering. All callers pass an already validated amount in copper.
function API:CoinText(copper)
    local formatCoins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString
    if type(formatCoins) == "function" then
        local ok, text = pcall(formatCoins, copper)
        if ok and A.Safe(text) and type(text) == "string" and text ~= "" then return text end
    end
    local gold, silver, coins = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if coins > 0 or #parts == 0 then parts[#parts + 1] = coins .. "c" end
    return table.concat(parts, " ")
end

-- The most units one stack of this item holds, or nil while unknown.
function API:MaxStack(item)
    if not C_Item then return end
    if type(C_Item.GetItemMaxStackSizeByID) == "function" then
        local ok, size = pcall(C_Item.GetItemMaxStackSizeByID, item.itemID)
        if ok and A.Safe(size) and type(size) == "number" and size > 0 then return size end
    end
    if type(C_Item.GetItemInfo) ~= "function" then return end
    -- The eighth return is the item's stack size.
    local ok, name, _, _, _, _, _, _, size = pcall(C_Item.GetItemInfo, item.link or item.itemID)
    if ok and A.Safe(name) and A.Safe(size) and name and type(size) == "number" and size > 0 then return size end
end

-- Match the backpack and equipped-bag exclusions used by Blizzard's Sell All Junk.
function API:BagAllowsJunkSale(bag)
    if not Enum or not Enum.BagIndex then return end
    local ok, excluded
    if bag == Enum.BagIndex.Backpack then
        ok, excluded = pcall(C_Container.GetBackpackSellJunkDisabled)
    elseif Enum.BagSlotFlags then
        ok, excluded = pcall(C_Container.GetBagSlotFlag, bag, Enum.BagSlotFlags.ExcludeJunkSell)
    end
    if ok and A.Safe(excluded) and type(excluded) == "boolean" then return not excluded end
end

function API:HasMailableBinding(item)
    if item.bound ~= false or not C_Item.IsBound or not C_Item.IsItemBindToAccount then return false end
    local ok, bound = pcall(C_Item.IsBound, item.location)
    local accountOK, account = pcall(C_Item.IsItemBindToAccount, item.link or item.itemID)
    return ok and accountOK and A.Safe(bound) and A.Safe(account) and bound == false and account == false
end

-- A replacement window can leave the original shown under a hidden parent.
function API:WindowVisible(frame)
    if not frame or not frame:IsVisible() then return false end
    local alpha = (frame.GetEffectiveAlpha or frame.GetAlpha)(frame)
    return A.Safe(alpha) and type(alpha) == "number" and alpha > 0
end

-- The vendor window the player sees, and its name. DaylightUI and BetterBags
-- keep Blizzard's merchant window shown but out of sight behind their own
-- vendor window, which is what Blizzard's bag code checks before a sale.
-- Any other hidden merchant window is unknown, and BagMarks doesn't sell.
function API:MerchantWindow()
    if not MerchantFrame then return end
    if self:WindowVisible(MerchantFrame) then return MerchantFrame, "Blizzard" end
    if not MerchantFrame:IsShown() then return end
    local view = A.DaylightUI:VendorWindow()
    if view then return view, "DaylightUI" end
    view = A.BetterBags:VendorWindow()
    if view then return view, "BetterBags" end
end

function API:MerchantReady(holdingSplit)
    -- UseContainerItem sells only in the intended merchant context. The Buy
    -- tab and empty cursor prevent this queue from becoming a different action.
    if not (A.CanAct() and A.merchantOpen and self:MerchantWindow()
        and MerchantFrame.selectedTab == 1) then return false end
    -- The second result marks a short-lived block: the player or another
    -- seller holding an item, or a spell waiting for its item target.
    if (not holdingSplit and self:CursorBusy()) or (SpellIsTargeting and SpellIsTargeting()) then return false, true end
    return true
end

-- The live bank window the player sees, and its name. Bag addons that show
-- their own bank hide Blizzard's under a hidden parent.
function API:BankWindow()
    if not A.bankOpen then return end
    if self:WindowVisible(BankFrame) then return BankFrame, "Blizzard" end
    for _, adapter in ipairs({ "Ellesmere", "Baganator", "Bagnon", "BetterBags", "DaylightUI" }) do
        local view = A[adapter]:BankWindow()
        if view then return view, adapter == "Ellesmere" and "EllesmereUI" or adapter end
    end
end

-- With the bank open, UseContainerItem and a bank type deposit a carried stack
-- there, as a right click does. Anywhere else it would use or equip the item,
-- so every other interaction window must be closed.
function API:BankReady(holdingSplit)
    if not (A.CanAct() and self:BankWindow() and Enum and Enum.BankType
        and C_Bank and type(C_Bank.CanUseBank) == "function") then return false end
    if A.merchantOpen or A.mailOpen or A.tradeOpen or A.auctionOpen then return false end
    local ok, usable = pcall(C_Bank.CanUseBank, Enum.BankType.Character)
    if not ok or not A.Safe(usable) or usable ~= true then return false end
    -- The second result marks a short-lived block, as for the merchant.
    if (not holdingSplit and self:CursorBusy()) or (SpellIsTargeting and SpellIsTargeting()) then return false, true end
    return true
end

-- The character bank's purchased tabs, as a set of bag IDs.
function API:CharacterBankBags()
    local bags = {}
    if not (C_Bank and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType) then return bags end
    local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
    if ok and A.Safe(tabs) and type(tabs) == "table" then
        for _, tab in ipairs(tabs) do
            if type(tab) == "table" and A.Safe(tab.ID) and type(tab.ID) == "number" then bags[tab.ID] = true end
        end
    end
    return bags
end

-- Whether the character bank accepts this stack, or nil while unknown.
function API:BankAllows(item)
    if not (C_Bank and type(C_Bank.IsItemAllowedInBankType) == "function" and Enum and Enum.BankType) then return end
    local ok, allowed = pcall(C_Bank.IsItemAllowedInBankType, Enum.BankType.Character, item.location)
    if ok and A.Safe(allowed) and type(allowed) == "boolean" then return allowed end
end

function API:ComposeOpen()
    return A.CanAct() and A.mailOpen and SendMailFrame and SendMailFrame:IsVisible()
        and self:MailInteractionActive() ~= false
end

function API:MailReady(holdingSplit)
    return self:ComposeOpen() and (holdingSplit or not self:CursorBusy()) and type(GetSendMailItem) == "function"
        and type(ClickSendMailItemButton) == "function"
        and type(HasSendMailItem) == "function" and type(ATTACHMENTS_MAX_SEND) == "number"
end

function API:FreeAttachment()
    if not HasSendMailItem or not ATTACHMENTS_MAX_SEND then return end
    for i = 1, ATTACHMENTS_MAX_SEND do
        local occupied = HasSendMailItem(i)
        if A.Safe(occupied) and not occupied then return i end
    end
end

-- Split only into an ordinary carried bag with a verified empty slot. A
-- specialty bag can reject the item in spite of reporting free space.
function API:SplitSlot(state)
    if type(C_Container.SplitContainerItem) ~= "function" or type(C_Container.PickupContainerItem) ~= "function" then return end
    for _, bag in ipairs(self:BagIDs(false)) do
        local read, free, family = pcall(C_Container.GetContainerNumFreeSlots, bag)
        if read and A.Safe(free) and A.Safe(family) and type(free) == "number" and free > 0
            and (bag == Enum.BagIndex.Backpack or family == 0)
            and (state ~= "junk" or self:BagAllowsJunkSale(bag)) then
            local ok, size = pcall(C_Container.GetContainerNumSlots, bag)
            if ok and A.Safe(size) and type(size) == "number" then
                for slot = 1, size do
                    local item, unreadable = self:Read(bag, slot)
                    if not item and not unreadable then return bag, slot end
                end
            end
        end
    end
end
