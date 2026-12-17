-- Observations are per character. A stable bag count is a reason to review
-- an item, never permission to dispose of it.
local _, A = ...
local Insights = { idle = 14 * 86400 }
A.Insights = Insights

local function valid(n)
    return type(n) == "number" and n > 0 and n <= 9999999999 and n % 1 == 0
end

function Insights:Read(char, saved)
    char.trackCleanup, char.cleanup, char.buybacks = saved.trackCleanup ~= false, {}, {}
    if char.trackCleanup and type(saved.cleanup) == "table" then
        for id, row in pairs(saved.cleanup) do
            if A.Rules:ValidID(id) and type(row) == "table" and valid(row.count) and valid(row.changed)
                and valid(row.seen) and row.seen >= row.changed then
                char.cleanup[id] = { count = row.count, changed = row.changed, seen = row.seen,
                    increases = valid(row.increases) and row.increases or 0,
                    days = valid(row.days) and row.days or 1 }
            end
        end
    end
    if type(saved.buybacks) == "table" then
        for key, stamp in pairs(saved.buybacks) do
            if valid(stamp) and (A.Rules:ValidID(key) or (type(key) == "string" and key:match("^Item%-"))) then
                char.buybacks[key] = stamp
            end
        end
    end
    self.buybackSlots = nil
end

function Insights:Observe(totals, now)
    for key, stamp in pairs(A.char.buybacks) do
        if now - stamp >= 86400 or stamp > now then A.char.buybacks[key] = nil end
    end
    if not A.char.trackCleanup then return end
    local history = A.char.cleanup
    for id in pairs(history) do if not totals[id] then history[id] = nil end end
    for id, count in pairs(totals) do
        local row = history[id]
        if not row or now < row.seen or count < row.count then
            history[id] = { count = count, changed = now, seen = now, increases = 0, days = 1 }
        else
            if math.floor(now / 86400) > math.floor(row.seen / 86400) then row.days = row.days + 1 end
            row.seen = now
            if count > row.count then
                row.increases, row.changed, row.count = row.increases + 1, now, count
                row.days = 1
            end
        end
    end
end

function Insights:Cleanup()
    local now, groups, list = A.API:Now(), {}, {}
    if not A.CanAct() or not A.char.trackCleanup or not now or A.Store.incompleteInventory then return list end
    for guid, item in pairs(A.inventory or {}) do
        local id = item.itemID
        if A.API:IsCarriedBag(item.bag) and A.char.cleanup[id] then
            local group = groups[id] or { itemID = id, count = 0, link = item.link, stacks = {} }
            groups[id] = group
            if A.char.marks[guid] or A.char.review[guid] or item.busy or not item.link or item.link ~= group.link
                or A.Stock:Target(id) > 0 or A.MailRoutes:UsedBy(id) then
                group.blocked = true
            end
            group.count = group.count + item.count
            group.stacks[#group.stacks + 1] = item
        end
    end
    for id, group in pairs(groups) do
        local row = A.char.cleanup[id]
        local idle = row.days >= 3 and now - row.changed >= self.idle
        local grows = row.increases >= 3 and #group.stacks >= 2
        if not group.blocked and group.count == row.count and (idle or grows) then
            for _, item in ipairs(group.stacks) do
                if A.API:IsQuest(item) ~= false or A.API:Refundable(item) ~= false then group.blocked = true end
            end
            if not group.blocked then
                group.reason = idle and ("Same count for " .. math.floor((now - row.changed) / 86400) .. " days")
                    or ("Grew " .. row.increases .. " times without a drop")
                group.history = row
                list[#list + 1] = group
            end
        end
    end
    table.sort(list, function(a, b)
        if #a.stacks ~= #b.stacks then return #a.stacks > #b.stacks end
        return a.itemID < b.itemID
    end)
    return list
end

function Insights:Dismiss(group)
    if not A.readOnly and group and A.char.cleanup[group.itemID] == group.history then
        A.char.cleanup[group.itemID] = nil
        A.Settings:Refresh()
    end
end

-- BuybackItem is a post-hook. Remember the slots before a purchase shifts
-- the list. Protect the item type too, since a return can merge into a stack.
function Insights:IndexBuyback()
    local slots = {}
    if A.IsEnabled() and A.merchantOpen and type(GetNumBuybackItems) == "function" then
        local ok, count = pcall(GetNumBuybackItems)
        if ok and A.Safe(count) and type(count) == "number" then
            for index = 1, count do
                local read, id = pcall(C_MerchantFrame and C_MerchantFrame.GetBuybackItemID, index)
                local guid = C_TooltipInfo and A.Protection:TooltipGUID(C_TooltipInfo.GetBuybackItem, index)
                slots[index] = { guid = guid, id = read and A.Safe(id) and A.Rules:ValidID(id) and id or nil }
            end
        end
    end
    self.buybackSlots = slots
end

function Insights:WatchBuyback()
    if self.watching or type(hooksecurefunc) ~= "function" or type(BuybackItem) ~= "function" then return end
    self.watching = true
    hooksecurefunc(_G, "BuybackItem", function(index)
        if not A.IsEnabled() or not A.merchantOpen or not A.Safe(index) then return end
        local slot, now = self.buybackSlots and self.buybackSlots[index], A.API:Now()
        if slot and now then
            if slot.guid then A.char.buybacks[slot.guid] = now end
            if slot.id then A.char.buybacks[slot.id] = now end
        end
        self:IndexBuyback()
    end)
end

function Insights:SaleHold(item, price, originalCount)
    local db = A.db
    if db.protectBuyback > 0 then
        local stamp = math.max(A.char.buybacks[item.guid] or 0, A.char.buybacks[item.itemID] or 0)
        local now = A.API:Now()
        if stamp > 0 and (not now or now - stamp < db.protectBuyback * 60) then return "buyback" end
    end
    if db.protectQuality > 0 then
        local quality = item.quality
        if type(quality) ~= "number" or quality < 0 or quality >= db.protectQuality then return "quality" end
    end
    if db.protectGold > 0 and price * (originalCount or item.count) >= db.protectGold * 10000 then return "valuable" end
end
