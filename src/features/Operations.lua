-- A single queue serves sales, bank deposits and mail attachments.
-- Each job snapshots GUIDs, issues one request, then polls before advancing.
-- Cancellation never clears marks, so unfinished items remain available later.
local _, A = ...
local Ops = { notices = {} }
A.Operations = Ops

-- Seconds a junk queue waits for a held cursor or spell target to clear, and
-- for an unanswered request. A stack still busy in its bag is in flight, so
-- the server gets longer to answer before the queue gives up.
local blockedWait, confirmWait, inFlightWait = 2, 2, 6

-- Seconds an automatic sale waits as a merchant opens for another seller's
-- sweep to settle. Its in-flight sales lock stacks, possibly marked ones.
local settleWait = 5

-- Client refusals of the request each queue sends. Repairs, spells, loot and
-- other addons raise unrelated errors at the same NPC. Those must not stop a
-- queue; its own confirmation and timeout still catch any other failure.
local refusals = {
    junk = { "ERR_VENDOR_DOESNT_BUY", "ERR_VENDOR_NOT_INTERESTED", "ERR_VENDOR_HATES_YOU",
        "ERR_VENDOR_TOO_FAR", "ERR_TOO_MUCH_GOLD" },
    mail = { "ERR_MAIL_BOUND_ITEM", "ERR_MAIL_CONJURED_ITEM", "ERR_MAIL_QUEST_ITEM", "ERR_MAIL_BAG",
        "ERR_MAIL_WRAPPED_COD", "ERR_MAIL_LIMITED_DURATION_ITEM" },
    bank = { "ERR_BANK_FULL", "ERR_BAG_FULL" },
}

-- Why a marked stack stays in the bags, in the order previews list them.
Ops.holdReasons = {
    review = "changed since marked", excluded = "in a bag excluded from junk sales", busy = "busy",
    quest = "quest items", refundable = "refundable", unknown = "with unavailable quest or refund status",
    value = "without a sell price", bound = "bound or of unknown binding", unbankable = "not allowed in this character's bank",
    keep = "kept for your stock target", stocked = "recipient already stocked", stale = "recipient needs a fresh bag scan",
    ambiguous = "uncertain destination", draft = "draft still loading", space = "need a free bag slot to split",
    quality = "protected quality", valuable = "high vendor value", buyback = "recently bought back",
    loading = "waiting for bags to load", uncertain = "choose a mark or clear review",
    identity = "waiting for character information", route = "no active destination", loop = "mail loop",
}
local holdOrder = { "review", "excluded", "busy", "quest", "refundable", "unknown", "value", "bound", "unbankable",
    "keep", "stocked", "stale", "ambiguous", "draft", "space", "loading", "quality", "valuable", "buyback", "identity", "route", "loop" }

local function carriedItems()
    -- Reconcile before collecting or revalidating a batch. The usual scan
    -- already contains just carried bags. Never use bank slots for an action.
    A.Store:RefreshInventory()
    if A.bankOpen then return A.API:Scan(false) end
    return A.inventory
end

local function ordered(items)
    -- Stable bag/slot order keeps previews and attachment batches predictable.
    local list = {}
    for _, item in pairs(items) do list[#list + 1] = item end
    table.sort(list, function(a, b) return a.bag == b.bag and a.slot < b.slot or a.bag < b.bag end)
    return list
end

local function heldSummary(held)
    local parts = {}
    for _, reason in ipairs(holdOrder) do
        if held[reason] then parts[#parts + 1] = held[reason] .. " " .. Ops.holdReasons[reason] end
    end
    return table.concat(parts, ", ")
end

-- Return why a helper must leave this marked stack alone, or nil and the
-- junk unit price. Every automated path and the diagnostics share these checks.
function Ops:Blocker(item, state)
    if not item then return "missing" end
    if not A.Store:Eligible(item, state) then
        if A.char.review[item.guid] and A.Store:Get(item.guid) == state then return "review" end
        if item.busy then return "busy" end
        return "mark"
    end
    if state == "bank" then
        -- Anything the character bank accepts may go there, bound or not.
        if A.API:BankAllows(item) == false then return "unbankable" end
        return
    elseif state == "junk" then
        if not A.API:BagAllowsJunkSale(item.bag) then return "excluded" end
    elseif not A.IsMailMark(state) then return "mark"
    elseif not A.API:HasMailableBinding(item) then return "bound" end
    local quest = A.API:IsQuest(item)
    if quest then return "quest" end
    local refundable = A.API:Refundable(item)
    if refundable then return "refundable" end
    if quest == nil or refundable == nil then return "unknown" end
    if state == "junk" then
        local price = A.API:SellPrice(item)
        if not price then return "value" end
        return nil, price
    end
end

function Ops:Eligible(item, state)
    -- A mark alone is insufficient: busy, changed, quest, refundable, and
    -- otherwise ineligible items must also stay out of every automated path.
    local blocker, price = self:Blocker(item, state)
    if blocker then return false end
    return true, price
end

-- Once per merchant or mailbox visit, explain why changed stacks kept their
-- outgoing mark but stayed behind. Keeping the mark is the player's review.
function Ops:ReviewNotice(kind, count)
    if not count or count < 1 or self.notices[kind] then return end
    self.notices[kind] = true
    if kind == "junk" then
        A.Print(count .. " Junk stack(s) changed since you marked them and stayed in your bags. Choose Keep mark in a dimmed stack's menu to sell it.")
    elseif kind == "bank" then
        A.Print(count .. " Player Bank stack(s) changed since you marked them and stayed in your bags. Choose Keep mark in a dimmed stack's menu to deposit it.")
    else
        A.Print(count .. " stack(s) marked for mail changed since you marked them and stayed in your bags. Choose Keep mark in a dimmed stack's menu to send it.")
    end
end

-- Offer to keep the Junk marks on changed stacks, then preview the sale again.
local function changedJunkText(list)
    local lines = { #list .. " Junk stack(s) changed because another stack of the same item merged into them:", "" }
    for i = 1, math.min(#list, 8) do
        lines[#lines + 1] = (list[i].link or ("Item " .. list[i].itemID)) .. " x" .. list[i].count
    end
    if #list > 8 then lines[#lines + 1] = "and " .. (#list - 8) .. " more" end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Keep their Junk marks to sell them with the rest?"
    return table.concat(lines, "\n")
end

function Ops:NewVisit(kind)
    self.notices[kind] = nil
end

-- One plan powers the overview and each helper. Allocate each available
-- unit once in bag order. Count Locked and unmarked copies toward the local
-- reserve. Never rely on a disputed stack or one already leaving the bags.
local function availableUnits(items)
    local totals = {}
    for guid, item in pairs(items) do
        if A.API:IsCarriedBag(item.bag) and not A.char.review[guid] and (not item.busy or A.Protection.held[guid])
            and not (A.Mail.sentGUIDs and A.Mail.sentGUIDs[guid]) then
            totals[item.itemID] = (totals[item.itemID] or 0) + item.count
        end
    end
    return totals
end

local function allowance(item, state, budget, incoming, to)
    local id = item.itemID
    if next(A.db.targets) and not A.Rules:PlayerGUID() then return 0, "identity" end
    local amount = math.min(item.count, (budget[id] or 0) - A.Stock:Target(id))
    if amount <= 0 then return 0, "keep" end
    if state == "mail" and to then
        local mark = A.char.marks[item.guid]
        if mark.limit then amount = math.min(amount, mark.limit) end
        local cap, reason = A.Stock:Allowance(to, id)
        if cap then
            local guid = A.Stock:Owner(to)
            local planned = guid and incoming[guid]
            amount = math.min(amount, cap - (planned and planned[id] or 0))
            if amount <= 0 then return 0, reason end
        end
    end
    return amount
end

-- Prefer a complete equivalent stack over a split. Preserve the chosen
-- destination, variant and whether this was a manual mark. A one-time
-- Supply request always stays on the particular stacks the player approved.
local function preferWhole(rows, index, amount)
    local row = rows[index]
    local saved = A.char.marks[row.guid]
    if saved.supply then return end
    for i = index + 1, #rows do
        local other = rows[i]
        if not other.held and other.whole == amount and other.itemID == row.itemID and other.link == row.link
            and other.state == row.state and other.price == row.price and other.guard == row.guard
            and other.to == row.to and other.oneOff == row.oneOff then
            local mark = A.char.marks[other.guid]
            if not mark.supply and mark.manual == saved.manual and mark.smart == saved.smart then
                rows[index], rows[i] = other, row
                return other
            end
        end
    end
end

-- An opening sale can wait several seconds for another seller. Follow a
-- moved stack, but never expand the visit to new marks or different contents.
local function openingJunk(opening, item)
    local old = opening[item.guid]
    return old and old.record == A.char.marks[item.guid] and old.itemID == item.itemID
        and old.count == item.count and old.link == item.link
end

function Ops:Plan(items, kind, automatic, toField, oneTimeRecipient, opening)
    local rows = {}
    for _, item in ipairs(ordered(items)) do
        local guid, id = item.guid, item.itemID
        local state = A.Store:Get(guid)
        local destination = A.IsMailMark(state) and "mail" or state
        -- When marks compete for a reserve, assign the spare units once in
        -- the same order as Overview, even if another helper runs first.
        if not kind and not state and not A.char.marks[guid] and A.char.review[guid] and A.API:IsCarriedBag(item.bag) then
            -- Give an unmarked split a way out of review from the Held list.
            rows[#rows + 1] = { guid = guid, itemID = id, item = item, held = "uncertain", count = 0, whole = item.count }
        elseif state and A.API:IsCarriedBag(item.bag) and (not kind or destination == kind or A.Stock:Target(id) > 0)
            and (not opening or state ~= "junk" or openingJunk(opening, item))
            and not (A.Mail.sentGUIDs and A.Mail.sentGUIDs[guid]) then
            local checked = item
            if destination ~= kind and A.Protection.held[guid] then
                checked = setmetatable({ busy = false }, { __index = item })
            end
            local held, price = self:Blocker(checked, state)
            local row = { guid = guid, itemID = id, link = item.link, whole = item.count, state = state,
                kind = destination, price = price, item = item, record = A.char.marks[guid] }
            if destination == "mail" then
                local to, label, _, unassigned = A.MailRoutes:Resolve(id, state, item.link, guid)
                if not to and unassigned and state == "mail" and oneTimeRecipient then
                    to, row.oneOff = oneTimeRecipient, true
                end
                row.to, row.label = to, label
                if not to or (toField and not A.MailRoutes:MatchesToField(toField, to)) then held = held or "route" end
                local saved = A.char.marks[guid]
                if not held and (saved.supply or saved.smart) and A.MailRoutes:LoopPath(id, item.link, nil, to) then held = "loop" end
            elseif destination == "locked" then held = "locked"
            elseif not held and state == "junk" then
                row.guard = A.Insights:SaleHold(item, price)
                if automatic or (kind ~= "junk" and A.db.autoSellJunk) then held = row.guard end
            end
            row.held, row.count = held, 0
            rows[#rows + 1] = row
        end
    end
    local budget, incoming, space, swapped = availableUnits(items), {}, {}, false
    for index, row in ipairs(rows) do
        if not row.held then
            local id = row.itemID
            local amount, held = allowance(row.item, row.state, budget, incoming, row.to)
            if not held and amount < row.whole then
                local whole = preferWhole(rows, index, amount)
                if whole then
                    row, swapped = whole, true
                elseif A.Store.incompleteCarried then
                    held = "loading"
                else
                    local which = row.state == "junk" and "junk" or "other"
                    if space[which] == nil then space[which] = A.API:SplitSlot(row.state) ~= nil end
                    if not space[which] or not row.link then held = "space" end
                end
            end
            row.held = held
            if not held then
                row.count = amount
                budget[id] = budget[id] - amount
                if row.state == "mail" and next(A.db.targets) then
                    local owner = A.Stock:Owner(row.to)
                    if owner then
                        local planned = incoming[owner] or {}
                        planned[id] = (planned[id] or 0) + amount
                        incoming[owner] = planned
                    end
                end
            end
        end
    end
    if swapped then
        table.sort(rows, function(a, b)
            return a.item.bag == b.item.bag and a.item.slot < b.item.slot or a.item.bag < b.item.bag
        end)
    end
    if kind then
        local matching = {}
        for _, row in ipairs(rows) do
            if row.kind == kind then matching[#matching + 1] = row end
        end
        return matching
    end
    return rows
end

function Ops:CollectJunk(limit, automatic, opening)
    local preview, skipped, total, held, more = {}, 0, 0, {}, 0
    local waitingForPrice = false
    if not A.CanAct() or not A.IsFeatureEnabled("junk") then return preview, skipped, total, held, more end
    for _, row in ipairs(self:Plan(carriedItems(), "junk", automatic, nil, nil, opening)) do
        if row.held then
            if row.held == "value" and row.item.noValue == false then waitingForPrice = true end
            held[row.held] = (held[row.held] or 0) + 1
            skipped = skipped + 1
        elseif limit and #preview >= limit then
            more, skipped = more + 1, skipped + 1
        else
            preview[#preview + 1] = row
            total = total + row.price * row.count
        end
    end
    return preview, skipped, total, held, more, waitingForPrice
end

function Ops:CancelAutomatic(kind)
    if kind == "junk" then self.autoSalePending = nil
    elseif kind == "bank" then self.autoDepositPending = nil
    elseif A.Mail.pending then A.Mail.pending.attach = nil end
    if self.job and self.job.kind == kind and self.job.automatic then self:Cancel(nil, kind) end
end

-- Another seller is mid-sweep while a carried stack is locked by something other
-- than a BagMarks hold. Collecting then would skip the marked stacks it locked.
local function competingSale()
    for guid, item in pairs(A.inventory or {}) do
        if item.busy and not A.Protection.held[guid] and A.API:IsCarriedBag(item.bag) then return true end
    end
    return false
end

function Ops:AutoSellJunk()
    if not A.CanAct() or not A.IsFeatureEnabled("junk") or not A.db.autoSellJunk or self.job or self.autoSalePending then return end
    -- MERCHANT_SHOW has already reconciled the live bags. Include busy
    -- copies in case a competing seller releases them before we start.
    local opening = {}
    for guid, item in pairs(A.inventory or {}) do
        if A.API:IsCarriedBag(item.bag) and A.Store:Get(guid) == "junk" then
            opening[guid] = { record = A.char.marks[guid], itemID = item.itemID, count = item.count, link = item.link }
        end
    end
    if not next(opening) then return end
    local ticket = { deadline = GetTime() + .2 + settleWait, loadingUntil = GetTime() + 1 }
    self.autoSalePending = ticket
    -- Merchant frame setup and initial inventory events may follow MERCHANT_SHOW.
    -- A cancelled visit can never reuse this callback at a different merchant.
    local function start()
        if self.autoSalePending ~= ticket then return end
        self.autoSalePending = nil
        if not A.db.autoSellJunk or self.job or (A.UI.confirm and A.UI.confirm:IsShown()) then return end
        local waiting = GetTime() < ticket.deadline
        local loading = GetTime() < ticket.loadingUntil
        local function retry()
            self.autoSalePending = ticket
            C_Timer.After(.2, start)
        end
        local ready, transient = A.API:MerchantReady()
        if not ready then
            -- Another seller or the player can briefly hold an item as the
            -- merchant opens. Retry this visit's start for a short time only.
            local tab = MerchantFrame and MerchantFrame.selectedTab
            if loading and A.CanAct() and A.merchantOpen and (not tab or tab == 1) then retry()
            elseif transient and waiting then retry()
            elseif transient then
                A.Print("Automatic junk sale skipped because your cursor or a spell stayed busy. Reopen the merchant or use /bm sell.")
            end
            return
        end
        local entries, _, _, held, _, waitingForPrice = self:CollectJunk(nil, true, opening)
        if loading and (waitingForPrice or held.unknown or held.loading) then retry(); return end
        -- Let another seller finish first. A stack it locked but did not sell
        -- is still marked and sells here once the sweep settles.
        if waiting and competingSale() then retry(); return end
        self:ReviewNotice("junk", held.review)
        local guards = (held.quality or 0) + (held.valuable or 0) + (held.buyback or 0)
        if guards > 0 then
            A.Print("Held " .. guards .. " protected Junk stack(s). Use /bm sell to review them.")
        end
        if held.space then A.Print("Free a bag slot to split the excess Junk.") end
        if #entries == 0 then return end
        self.job = { kind = "junk", automatic = true, entries = entries, index = 1, completed = 0 }
        self:Step()
    end
    C_Timer.After(.2, start)
end

-- Another addon can hide Blizzard's merchant window and show its own instead.
-- Say why once per session, when that leaves sellable Junk in the bags.
function Ops:CheckMerchantWindow()
    if self.windowNotice or not A.merchantOpen or A.API:MerchantWindow() or self.job then return end
    if #self:CollectJunk(1) == 0 then return end
    self.windowNotice = true
    A.Print("Another addon has hidden Blizzard's merchant window, so BagMarks can't sell your Junk. Switch to Blizzard's window to sell it.")
end

function Ops:PreviewJunk()
    if not A.IsFeatureEnabled("junk") then return end
    if not A.API:MerchantReady() then A.Print("Open the merchant's Buy tab with an empty cursor, outside combat."); return end
    if self.job then return end
    self.autoSalePending = nil -- A deliberate preview takes priority over a delayed auto-sale.
    local preview, _, total, held, more = self:CollectJunk(12)
    local kept = heldSummary(held)
    local changed = held.review and A.Store:ChangedStacks("junk", true) or {}
    local function keepChanged()
        if A.Store:KeepChanged(changed) then self:PreviewJunk() end
    end
    if #preview == 0 then
        if #changed > 0 then
            A.UI:Confirm("BagMarks: Changed stacks", changedJunkText(changed), "Keep marks", keepChanged, "Not now")
            return
        end
        A.Print("No eligible marked junk." .. (kept ~= "" and (" Kept in your bags: " .. kept .. ".")
            or " Check bag sale exclusions, stack changes, busy items and vendor eligibility."))
        return
    end
    local lines = { "Sell these marked stacks? (Up to 12 per batch.)", "" }
    for _, item in ipairs(preview) do
        lines[#lines + 1] = (item.link or ("Item " .. item.itemID)) .. " x" .. item.count
            .. (item.count < item.whole and (" (keep " .. (item.whole - item.count) .. ")") or "")
            .. (item.guard and ("  |cffffbe67Review: " .. self.holdReasons[item.guard] .. "|r") or "")
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Estimated total: " .. A.API:CoinText(total)
    if more > 0 then lines[#lines + 1] = more .. " more stack(s) can sell in your next batch." end
    if kept ~= "" then lines[#lines + 1] = "Kept in your bags: " .. kept .. "." end
    if held.review then lines[#lines + 1] = "Click Keep changed to sell changed stacks too." end
    -- Context generation prevents confirming a preview at a different merchant.
    local generation = self.generation or 0
    A.UI:Confirm("BagMarks: Review Junk", table.concat(lines, "\n"), "Sell " .. #preview .. " stack(s)", function()
        if generation ~= (self.generation or 0) or self.job then return end
        if not A.API:MerchantReady() then
            A.Print("Sale not started. Open the merchant's Buy tab with an empty cursor, outside combat, then try again.")
            return
        end
        self.job = { kind = "junk", entries = preview, index = 1, completed = 0 }
        self:Step()
    end, nil, held.review and { "Keep changed", keepChanged } or nil)
end

-- Carried stacks marked Bank that can go to the character bank now, in bag
-- order, and how many stay behind for each reason.
function Ops:CollectBank()
    local entries, held = {}, {}
    if not A.CanAct() or not A.IsFeatureEnabled("bank") then return entries, held end
    for _, row in ipairs(self:Plan(carriedItems(), "bank")) do
        if row.held then held[row.held] = (held[row.held] or 0) + 1
        else entries[#entries + 1] = row end
    end
    return entries, held
end

-- Start a deposit of every eligible Bank stack. Only a deliberate request
-- explains why nothing could go.
function Ops:StartDeposit(automatic)
    self.autoDepositPending = nil
    local entries, held = self:CollectBank()
    self:ReviewNotice("bank", held.review)
    if automatic and held.space then A.Print("Free a bag slot to split the excess for your bank.") end
    if #entries == 0 then
        local kept = heldSummary(held)
        if not automatic and kept ~= "" then
            A.Print("No marked stacks can go to your bank now. Kept in your bags: " .. kept .. ".")
        end
        return
    end
    self.job = { kind = "bank", automatic = automatic, entries = entries, index = 1, completed = 0 }
    self:Step()
end

-- Move every eligible Bank stack into the character bank. The automatic
-- start waits a moment for the bank frame, once per visit.
function Ops:DepositBank(automatic)
    if not A.IsFeatureEnabled("bank") or self.job then return end
    if not automatic then
        if not A.API:BankReady() then A.Print("Open your bank with an empty cursor, outside combat."); return end
        self:StartDeposit(false)
        return
    end
    if not A.CanAct() or not A.db.autoDepositBank or self.autoDepositPending then return end
    local ticket = { deadline = GetTime() + .2 + blockedWait }
    self.autoDepositPending = ticket
    -- A closed bank or a later visit can never reuse this callback.
    local function start()
        if self.autoDepositPending ~= ticket then return end
        self.autoDepositPending = nil
        if not A.db.autoDepositBank or self.job then return end
        -- The event can precede both the replacement bank view and the
        -- client's permission to deposit. Only the opening request can wait.
        if not A.API:BankReady() then
            if A.CanAct() and A.bankOpen and not (A.merchantOpen or A.mailOpen or A.tradeOpen or A.auctionOpen)
                and GetTime() < ticket.deadline then
                self.autoDepositPending = ticket
                C_Timer.After(.2, start)
            end
            return
        end
        self:StartDeposit(true)
    end
    C_Timer.After(.2, start)
end

-- Pick the first deliverable stack in bag order when starting a fresh letter.
-- All subsequent entries must resolve to that same character.
function Ops:CollectMail(toField, oneTimeRecipient)
    local entries, unassigned, recipient, review = {}, {}, nil, 0
    self.mailReviewHeld, self.mailHeld = nil, nil
    if not A.CanAct() or not A.Mail:Available() then return entries end
    local held = {}
    for _, row in ipairs(self:Plan(carriedItems(), "mail", false, toField, oneTimeRecipient)) do
        if row.held then
            if row.held == "review" then review = review + 1 end
            held[row.held] = (held[row.held] or 0) + 1
        elseif row.oneOff then unassigned[#unassigned + 1] = row
        else
            recipient = recipient or A.MailRoutes:Qualify(row.to)
            if A.MailRoutes:SameRecipient(row.to, recipient) then entries[#entries + 1] = row end
        end
    end
    self.mailHeld = held
    self.mailReviewHeld = review
    if #entries == 0 and #unassigned > 0 then return unassigned, oneTimeRecipient end
    return entries, recipient
end

function Ops:AttachMail(automatic)
    if not A.Mail:Available() then return end
    if self.job or A.Mail:SendPending() or not A.API:MailReady() or A.Mail.reply or SendMailFrame.sendMode == "reply" then
        if not automatic then A.Print("Wait for any batch to finish. Open a new Send Mail draft with an empty cursor outside combat.") end
        return
    end
    if A.Settings:EditingMailRoute() then
        if not automatic then A.Print("Finish editing the recipient before attaching marked items.") end
        return
    end
    A.Mail.attachAttempted = true
    if A.Mail:NeedsSetup() then
        local hint = "Type a recipient in the To field and use /bm attach, or set a default in /bm under Mail."
        if not automatic then A.Print(hint); return end
        for guid, item in pairs(A.inventory or {}) do
            if A.API:IsCarriedBag(item.bag) and A.Store:Get(guid) == "mail" then A.Print(hint); break end
        end
        return
    end
    self.autoSalePending = nil
    if not A.API:FreeAttachment() then
        if not automatic then A.Print("All mail attachment slots are occupied.") end
        return
    end
    self.mailReviewHeld, self.mailHeld = nil, nil
    local entries, recipient = A.Mail:PlanDraft(not automatic)
    local review = self.mailReviewHeld
    local kept = self.mailHeld and heldSummary(self.mailHeld) or ""
    if automatic and self.mailHeld and self.mailHeld.space then A.Print("Free a bag slot to split the excess for mail.") end
    if not entries or #entries == 0 then
        if not automatic then
            A.Print("No eligible marked stacks for this draft. Check the To field and your recipients in the Mail tab."
                .. (kept ~= "" and (" Kept in your bags: " .. kept .. ".") or "")
                .. (review and review > 0 and (" " .. review .. " changed stack(s) need their mark reapplied.") or ""))
            if review and review > 0 then self.notices.mail = true end
        else
            self:ReviewNotice("mail", review)
        end
        return
    end
    self:ReviewNotice("mail", review)
    A.Mail.batchRecipient, A.Mail.batchComplete = recipient, false
    self.job = { kind = "mail", automatic = automatic, entries = entries, index = 1, completed = 0, recipient = recipient }
    self:Step()
end

function Ops:Cancel(message, kind)
    if self.stopped and (not kind or self.stopped.kind == kind) then self.stopped = nil end
    local job = self.job
    local active = job and (not kind or job.kind == kind)
    if active then
        self.job = nil
        if job.split and job.split.placed then
            -- An interrupted split has no authorization to act on its child.
            local split = job.split
            if split.cursor and split.cursor ~= split.source and not A.char.marks[split.cursor] then
                A.char.review[split.cursor] = true
            end
        end
        A.QueueRefresh(true)
    end
    if not kind or kind == "junk" then
        self.autoSalePending = nil
        -- A sale confirmation from a previous visit must never sell at this merchant.
        self.generation = (self.generation or 0) + 1
        A.UI:CloseConfirmation()
    end
    if (not kind or kind == "mail") and A.Mail.pending then A.Mail.pending.attach = nil end
    if not kind or kind == "bank" then self.autoDepositPending = nil end
    self:RefreshButtons()
    if active and message then
        -- Kept for /bm debug. Messages are generic and never name a recipient.
        self.lastResult = { kind = job.kind, completed = job.completed, result = message }
        A.Print(message)
    end
end

-- Stop a queue only when the client refuses the kind of request it just sent.
function Ops:ClientError(errorType, message)
    local job = self.job
    if not job or not job.pending then return end
    if not A.Safe(message) or type(message) ~= "string" then message = errorType end
    if not A.Safe(message) or type(message) ~= "string" then return end
    for _, name in ipairs(refusals[job.kind] or {}) do
        local text = _G[name]
        if type(text) == "string" and text == message then
            local request = job.kind == "junk" and "sale" or job.kind == "bank" and "deposit" or "attachment"
            self:Cancel("The client refused the " .. request
                .. " (" .. message:gsub("[%s%.]+$", "") .. "). Remaining markings were kept.")
            return
        end
    end
end

function Ops:Finish()
    local job = self.job
    self.job = nil
    if job then A.QueueRefresh(true) end
    self:RefreshButtons()
    if not job then return end
    self.lastResult = { kind = job.kind, completed = job.completed,
        result = "finished" .. (job.skipped and (", skipped " .. job.skipped) or "") }
    if job.kind == "mail" then
        A.Mail.batchComplete = not job.entries[1].oneOff
        A.Print(job.completed .. " stack(s) attached for " .. A.MailRoutes:DisplayName(job.recipient) .. ". Review the draft, then click Send.")
    elseif job.kind == "bank" then
        local skipped = job.skipped and (" Skipped " .. job.skipped .. " moved or busy stack(s).") or ""
        A.Print(job.completed .. " stack(s) moved to this character's bank." .. skipped)
    else
        A.Suggestions:Notify(job)
        local skipped = job.skipped and (" Skipped " .. job.skipped .. " moved or busy stack(s).") or ""
        local remaining = ""
        if not job.automatic then
            -- The manual preview caps a batch at 12, so say when more can sell.
            local more = #(self:CollectJunk())
            if more > 0 then remaining = " " .. more .. " more can sell. Use /bm sell to review them." end
        end
        A.Print(job.completed .. " marked stack(s) sold." .. skipped .. remaining)
    end
end

local function draftMatches(job)
    return not A.Mail:SendPending() and not A.Mail.reply and SendMailFrame.sendMode ~= "reply"
        and A.Mail:AddressMatches(job.recipient) and (not job.automatic or A.db.autoAttachMail)
end

local function routeMatches(entry, recipient)
    local to, _, _, noRecipient = A.MailRoutes:Resolve(entry.itemID, entry.state, entry.link, entry.guid)
    if entry.oneOff then
        return entry.state == "mail" and noRecipient
            and A.MailRoutes:SameRecipient(A.MailRoutes:OneTimeRecipient(recipient), recipient)
    end
    local saved = A.char.marks[entry.guid]
    if to and saved and (saved.smart or saved.supply) and A.MailRoutes:LoopPath(entry.itemID, entry.link, nil, to) then return false end
    return A.MailRoutes:SameRecipient(to, recipient)
end

-- The second result marks a junk queue that only needs to wait: the cursor
-- holds an item or a spell awaits its target. Anything else stops the queue.
local function jobReady(job, holdingSplit)
    if job.kind == "mail" then
        return A.Mail:Available() and A.API:MailReady(holdingSplit) and draftMatches(job)
    end
    if job.kind == "bank" then
        if not A.IsFeatureEnabled("bank") or (job.automatic and not A.db.autoDepositBank) then return false end
        return A.API:BankReady(holdingSplit)
    end
    if not A.IsFeatureEnabled("junk") or (job.automatic and not A.db.autoSellJunk) then return false end
    return A.API:MerchantReady(holdingSplit)
end

local function attachStack(job, item, entry)
    local ok = pcall(C_Container.PickupContainerItem, item.bag, item.slot)
    -- Pickup can fire callbacks that change the draft, cancel the batch, or
    -- replace the cursor with another copy of the very same item type.
    if ok and Ops.job == job and A.API:ComposeOpen() and draftMatches(job)
        and A.Store:Eligible(item, entry.state) and routeMatches(entry, job.recipient)
        and A.API:FreeAttachment() == job.attachment and A.Protection:CursorGUID() == entry.guid then
        ok = pcall(ClickSendMailItemButton, job.attachment)
    else
        ok = false
    end
    if CursorHasItem() then
        if A.Protection:CursorGUID() == entry.guid then pcall(ClearCursor) end
        return false
    end
    return ok
end

-- Recheck a briefly blocked sale or deposit step. No request is sent while
-- waiting, and a block that outlasts the wait stops the queue as before.
function Ops:Wait(job)
    if job.kind == "mail" then return false end
    job.blockedSince = job.blockedSince or GetTime()
    if GetTime() - job.blockedSince >= blockedWait then return false end
    self:RefreshButtons()
    C_Timer.After(.15, function()
        if self.job == job and not job.pending then self:Step() end
    end)
    return true
end

-- Split into a real bag slot first. Only use the resulting GUID after
-- verifying both halves. Never use a cursor item directly for sale or mail.
function Ops:CheckSplit(job)
    if self.job ~= job or not job.split then return end
    local split = job.split
    if not jobReady(job) then
        self:Cancel("Split interrupted. Check both stacks before trying again.")
        return
    end
    local items, scope = A.API:Scan(false)
    local child
    for _, copy in pairs(items) do
        if copy.bag == split.bag and copy.slot == split.slot then child = copy; break end
    end
    local parent = items[split.source]
    local waiting = not child or not parent or child.busy or parent.busy or not A.API:CompleteBags(scope)
    if waiting and GetTime() - split.started < confirmWait then
        C_Timer.After(.1, function() self:CheckSplit(job) end)
        return
    end
    if waiting or not A.Store:AdoptSplit(split, parent, child) then
        self:Cancel("Could not verify both halves of the split. Review your bags before trying again.")
        return
    end
    local entry = job.entries[job.index]
    entry.guid, entry.whole, entry.record = child.guid, child.count, A.char.marks[child.guid]
    job.split = nil
    self:Step()
end

function Ops:Split(job, item, entry, items)
    if A.Store.incompleteCarried then
        self:Cancel("Wait for all bags to load before splitting a stack.")
        return
    end
    local bag, slot = A.API:SplitSlot(entry.state)
    if not bag or not item.link then
        self:Cancel("Free a regular bag slot to split this stack, then try again.")
        return
    end
    local known = {}
    for _, records in ipairs({ items, A.char.observed, A.char.marks, A.char.review }) do
        for guid in pairs(records) do known[guid] = true end
    end
    local split = { bag = bag, slot = slot, source = item.guid, record = A.char.marks[item.guid],
        before = known, id = item.itemID, link = item.link, amount = entry.count,
        remain = item.count - entry.count, started = GetTime() }
    job.split = split
    A.char.pendingSplits[item.itemID] = true
    local ok = pcall(C_Container.SplitContainerItem, item.bag, item.slot, entry.count)
    local cursor = A.Protection:CursorGUID()
    -- Some clients expose the source location on the split cursor. Others
    -- expose a new item. Reject a different existing stack even if identical.
    local ours = ok and cursor and cursor == item.guid
    if ok and cursor and not known[cursor] then
        local read, loc = pcall(C_Cursor and C_Cursor.GetCursorItem)
        if read and A.Safe(loc) and loc then
            local got, link = pcall(C_Item.GetItemLink, loc)
            local counted, count = pcall(C_Item.GetStackCount, loc)
            ours = got and A.Safe(link) and link == item.link and counted and A.Safe(count) and count == entry.count
        end
    end
    split.cursor = cursor
    local occupied, unknown = A.API:Read(bag, slot)
    if ours and self.job == job and jobReady(job, true) and not occupied and not unknown
        and A.char.marks[item.guid] == split.record and A.Protection:CursorGUID() == cursor then
        split.placed = true
        ok = pcall(C_Container.PickupContainerItem, bag, slot)
    else ok = false end
    if not ok or A.API:CursorBusy() then
        split.placed = nil
        if ours and A.Protection:CursorGUID() == cursor then pcall(ClearCursor) end
        if self.job == job then self:Cancel("Split stopped. Check your bags and cursor before trying again.") end
        return
    end
    self:RefreshButtons()
    C_Timer.After(.1, function() self:CheckSplit(job) end)
end

function Ops:Step()
    local job = self.job
    if not job then return end
    self.stopped = nil
    local ready, transient = jobReady(job)
    if not ready then
        if not (transient and self:Wait(job)) then self:Cancel("Operation stopped. Remaining markings were kept.") end
        return
    end
    job.blockedSince = nil
    if job.kind == "mail" then
        job.attachment = A.API:FreeAttachment()
        if not job.attachment then self:Finish(); return end
    end
    local entry = job.entries[job.index]
    if not entry then self:Finish(); return end
    local items = carriedItems()
    local item = items[entry.guid]
    -- Another seller can claim a captured stack while the previous sale settles,
    -- and the player can bank or remark one during a deposit. Skip its GUID.
    -- Never use a replacement at the captured bag slot.
    local function skipped()
        if job.kind == "junk" then return A.Store:Get(entry.guid) == "junk" and (not item or item.busy) end
        return job.kind == "bank" and (not item or item.busy or A.Store:Get(entry.guid) ~= "bank")
    end
    while skipped() do
        job.skipped = (job.skipped or 0) + 1
        job.index = job.index + 1
        entry = job.entries[job.index]
        if not entry then self:Finish(); return end
        item = items[entry.guid]
    end
    -- Revalidate identity, mark, size and eligibility immediately before every action.
    local eligible, price = self:Eligible(item, entry.state)
    if not eligible or A.char.marks[entry.guid] ~= entry.record or item.itemID ~= entry.itemID
        or item.count ~= entry.whole or item.link ~= entry.link
        or (job.kind == "mail" and not routeMatches(entry, job.recipient))
        or (job.kind == "junk" and (price ~= entry.price or (job.automatic and A.Insights:SaleHold(item, price, entry.originalCount))))
        or allowance(item, entry.state, availableUnits(items), {}, job.recipient) < entry.count then
        self:Cancel("An item changed or is unavailable. Review the remaining marked items and try again.")
        return
    end
    if item.count > entry.count then
        entry.originalCount = item.count
        self:Split(job, item, entry, items)
        return
    end
    -- Record the in-flight item before calling APIs that can fire events
    -- synchronously. A successful call still needs the checks in Poll below.
    job.pending = entry
    job.sourceBag = item.bag
    job.started = GetTime()
    local ok
    if job.kind == "junk" then
        ok = pcall(C_Container.UseContainerItem, item.bag, item.slot)
    elseif job.kind == "bank" then
        ok = pcall(C_Container.UseContainerItem, item.bag, item.slot, nil, Enum.BankType.Character)
    else
        ok = attachStack(job, item, entry)
    end
    if self.job ~= job then self:RefreshButtons(); return end
    if not ok then
        local message = job.kind == "mail" and "Attachment stopped. Check the draft and your cursor before trying again."
            or job.kind == "bank" and "The client refused the deposit. Remaining markings were kept."
            or "The client refused the sale. Remaining markings were kept."
        self:Cancel(message)
        return
    end
    self:RefreshButtons()
    -- Most mail slots are readable within a frame or two. Slow confirmations
    -- fall back to the regular interval without issuing another pickup.
    self:SchedulePoll(job, job.kind == "mail" and .03 or nil)
end

function Ops:SchedulePoll(job, delay)
    C_Timer.After(delay or .15, function()
        -- Table identity separates this job from a cancelled/replaced queue.
        -- The old timer may still run, but it cannot advance the new job.
        if self.job == job then self:Poll() end
    end)
end

local function stackLeftBags(job, items, scope)
    if items[job.pending.guid] or not scope[job.sourceBag] or not A.API:CompleteBags(scope) then return false end
    -- A sort may have moved the stack. An unreadable carried slot cannot
    -- confirm that the sale or attachment went through.
    for _, complete in pairs(scope) do if not complete then return false end end
    return true
end

-- A held cursor or spell target blocks new requests. It cannot undo an
-- earlier one, so keep checking where that stack went.
local function canConfirm(job)
    local ready, transient = jobReady(job)
    return ready or transient
end

local function transferStatus(job)
    local items, scope = A.API:Scan(job.kind == "bank")
    local current = items[job.pending.guid]
    -- A deposit can also merge the whole stack into a bank stack.
    local complete = (job.kind == "bank" and current ~= nil and A.API:CharacterBankBags()[current.bag])
        or stackLeftBags(job, items, scope)
    if complete and CursorHasItem() then
        local cursorGUID = A.Protection:CursorGUID()
        -- An unreadable cursor could still be holding the pending stack.
        if not cursorGUID or cursorGUID == job.pending.guid then
            return false, current, cursorGUID == job.pending.guid
        end
    end
    return complete, current
end

local function recordTransfer(job)
    local entry = job.pending
    if A.char.marks[entry.guid] ~= entry.record then return end
    if job.kind == "junk" then A.Suggestions:Record(job, entry) end
    A.Store:Forget(entry.guid)
end

-- Stop issuing requests immediately. A sale or deposit sent before Stop
-- may already have succeeded, or the server may still hold that stack.
function Ops:Stop()
    local job = self.job
    local waiting = self.autoSalePending or self.autoDepositPending or (A.Mail.pending and A.Mail.pending.attach)
        or A.Mail.continueAfterSend or A.Mail.batchComplete
    self.autoSalePending, self.autoDepositPending = nil, nil
    if A.Mail.pending then A.Mail.pending.attach = nil end
    A.Mail.continueAfterSend, A.Mail.batchComplete = nil, nil
    if not job then
        A.Print(waiting and "Stopped. Remaining marks were kept." or "No batch is running.")
        return
    end
    if job.kind == "mail" then A.Mail:RememberStoppedAttachment(job) end
    self:Cancel("Stopped. Remaining marks were kept.", job.kind)
    if job.kind == "mail" or not job.pending then return end
    self.stopped = job
    local result = self.lastResult
    local function confirm()
        if self.stopped ~= job then return end
        self.stopped = nil
        if not canConfirm(job) then return end
        local complete, current = transferStatus(job)
        if complete then
            recordTransfer(job)
            result.completed = result.completed + 1
            A.QueueRefresh(true)
        elseif current and current.busy and GetTime() - job.started < inFlightWait then
            self.stopped = job
            C_Timer.After(.15, confirm)
        end
    end
    confirm()
end

function Ops:Poll()
    local job = self.job
    if not job or not job.pending then return end
    if not canConfirm(job) then
        self:Cancel("Operation stopped. Remaining markings were kept."); return
    end
    local current, complete
    if job.kind == "mail" then
        local _, itemID, _, count = GetSendMailItem(job.attachment)
        local matches = A.Safe(itemID) and A.Safe(count) and itemID == job.pending.itemID and count == job.pending.count
        local guid = matches and C_TooltipInfo and A.Protection:TooltipGUID(C_TooltipInfo.GetSendMailItem, job.attachment)
        complete = guid and guid == job.pending.guid
        if not complete then
            local items, scope = A.API:Scan(false)
            current = items[job.pending.guid]
            -- Without a tooltip GUID, require the exact stack from the cursor
            -- to have left the bags or stayed locked in place.
            if matches and not guid then
                complete = stackLeftBags(job, items, scope) or (current ~= nil and current.busy == true)
            end
        end
        if complete then
            A.Mail.attached = A.Mail.attached or {}
            A.Mail.attached[job.attachment] = job.pending
            A.Mail:QueueDraftUpdate()
        end
    else
        local onCursor
        complete, current, onCursor = transferStatus(job)
        if onCursor then
            self:Cancel((job.kind == "bank" and "Deposit" or "Sale") .. " stopped. The stack is on your cursor.")
            return
        end
    end
    if complete then
        -- Attached Mail keeps its mark until the letter is sent: removing an
        -- attachment or a failed send must not lose it. A confirmed sale is final.
        -- A banked stack is ready to take out again without its mark.
        if job.kind ~= "mail" then recordTransfer(job) end
        job.completed = job.completed + 1
        job.pending = nil
        job.index = job.index + 1
        self:Step()
        return
    end
    local limit = current and current.busy and inFlightWait or confirmWait
    if GetTime() - job.started > limit then
        self:Cancel("The client did not confirm the action. Check the item, then try again.")
    else self:SchedulePoll(job) end
end

function Ops:RefreshButtons()
    A.Settings:RefreshBagAction()
    if self.nativeJunkGuard then
        local block = false
        if A.CanAct() and A.merchantOpen and (A.IsFeatureEnabled("locked") or A.ReservedFeaturesEnabled()) and MerchantSellAllJunkButton:IsVisible() then
            local carried = {}
            for _, id in ipairs(A.API:BagIDs(false)) do carried[id] = true end
            for guid, item in pairs(A.inventory or {}) do
                if carried[item.bag] and item.quality == 0 and A.Protection:GuardsMark(A.Store:Get(guid))
                    and A.API:BagAllowsJunkSale(item.bag) ~= false then
                    block = true
                    break
                end
            end
        end
        self.nativeJunkGuard:SetShown(block)
    end
end

function Ops:InstallJunkGuard()
    if A.InCombat() or not A.IsEnabled() then return end
    if MerchantSellAllJunkButton and not self.nativeJunkGuard and (A.IsFeatureEnabled("locked") or A.ReservedFeaturesEnabled()) then
        -- This separate button intercepts clicks only while our guard is shown.
        -- It does not replace Blizzard's handler or veto other addons' sales.
        -- The merchant window is toplevel and rises when clicked, so the guard
        -- must sit inside it to stay above Blizzard's button.
        local guard = CreateFrame("Button", nil, MerchantSellAllJunkButton)
        guard:SetAllPoints(MerchantSellAllJunkButton)
        guard:SetFrameLevel(MerchantSellAllJunkButton:GetFrameLevel() + 5)
        guard:EnableMouse(true)
        guard:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        guard:SetScript("OnClick", function()
            A.Print("Sell All Junk includes a protected item. Review its BagMarks mark before selling.")
        end)
        A.UI.Tip(guard, "Protected item", "Sell All Junk includes an item you marked to keep, mail or bank. Review its mark before selling.")
        MerchantSellAllJunkButton:HookScript("OnHide", function() guard:Hide() end)
        self.nativeJunkGuard = guard
    end
    self:RefreshButtons()
end
