-- A single queue serves manual sales, automatic sales, and mail attachments.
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
    value = "without a sell price", bound = "bound or of unknown binding", unbankable = "not allowed in your bank",
}
local holdOrder = { "review", "excluded", "busy", "quest", "refundable", "unknown", "value", "bound", "unbankable" }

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
        A.Print(count .. " Bank stack(s) changed since you marked them and stayed in your bags. Choose Keep mark in a dimmed stack's menu to deposit it.")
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

-- Both sale paths capture exact GUIDs once, then use the same per-item checks.
-- Automatic sales can process all captured candidates; manual previews show 12.
-- skipped counts every marked stack left out; held groups them by reason and
-- more counts eligible stacks beyond the limit, for the player's next batch.
function Ops:CollectJunk(limit)
    local preview, skipped, total, held, more = {}, 0, 0, {}, 0
    if not A.CanAct() or not A.IsFeatureEnabled("junk") then return preview, skipped, total, held, more end
    for _, item in ipairs(ordered(carriedItems())) do
        if A.Store:Get(item.guid) == "junk" then
            local blocker, price = self:Blocker(item, "junk")
            if blocker then
                held[blocker] = (held[blocker] or 0) + 1
                skipped = skipped + 1
            elseif limit and #preview >= limit then
                more, skipped = more + 1, skipped + 1
            else
                preview[#preview + 1] = { guid = item.guid, count = item.count, itemID = item.itemID,
                    state = "junk", link = item.link, price = price }
                total = total + price * item.count
            end
        end
    end
    return preview, skipped, total, held, more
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
    local ticket = { deadline = GetTime() + .2 + settleWait }
    self.autoSalePending = ticket
    -- Merchant frame setup and initial inventory events may follow MERCHANT_SHOW.
    -- A cancelled visit can never reuse this callback at a different merchant.
    local function start()
        if self.autoSalePending ~= ticket then return end
        self.autoSalePending = nil
        if not A.db.autoSellJunk or self.job or (A.UI.confirm and A.UI.confirm:IsShown()) then return end
        local waiting = GetTime() < ticket.deadline
        local function retry()
            self.autoSalePending = ticket
            C_Timer.After(.2, start)
        end
        local ready, transient = A.API:MerchantReady()
        if not ready then
            -- Another seller or the player can briefly hold an item as the
            -- merchant opens. Retry this visit's start for a short time only.
            if transient and waiting then retry()
            elseif transient then
                A.Print("Automatic junk sale skipped: your cursor or a spell stayed busy. Click Sell Marked Junk to sell.")
            end
            return
        end
        local entries, _, _, held = self:CollectJunk()
        -- Let another seller finish first. A stack it locked but did not sell
        -- is still marked and sells here once the sweep settles.
        if waiting and competingSale() then retry(); return end
        self:ReviewNotice("junk", held.review)
        if #entries == 0 then return end
        self.job = { kind = "junk", automatic = true, entries = entries, index = 1, completed = 0 }
        self:Step()
    end
    C_Timer.After(.2, start)
end

-- Sales need Blizzard's merchant window, which also holds the Sell Marked Junk
-- button. Another addon can hide it and show its own vendor window instead.
-- Say why once per session, when that leaves sellable Junk in the bags.
function Ops:CheckMerchantWindow()
    if self.windowNotice or not A.merchantOpen or (MerchantFrame and MerchantFrame:IsShown()) or self.job then return end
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
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Estimated total: " .. GetCoinTextureString(total)
    if more > 0 then lines[#lines + 1] = more .. " more stack(s) can sell in your next batch." end
    if kept ~= "" then lines[#lines + 1] = "Kept in your bags: " .. kept .. "." end
    if held.review then lines[#lines + 1] = "Click Keep changed to sell changed stacks too." end
    -- Context generation prevents confirming a preview at a different merchant.
    local generation = self.generation or 0
    A.UI:Confirm("BagMarks: Sell Marked Junk", table.concat(lines, "\n"), "Sell " .. #preview .. " stack(s)", function()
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
    for _, item in ipairs(ordered(carriedItems())) do
        if A.Store:Get(item.guid) == "bank" then
            local blocker = self:Blocker(item, "bank")
            if blocker then held[blocker] = (held[blocker] or 0) + 1
            else
                entries[#entries + 1] = { guid = item.guid, count = item.count, itemID = item.itemID,
                    state = "bank", link = item.link }
            end
        end
    end
    return entries, held
end

-- Start a deposit of every eligible Bank stack. Only a deliberate request
-- explains why nothing could go.
function Ops:StartDeposit(automatic)
    self.autoDepositPending = nil
    local entries, held = self:CollectBank()
    self:ReviewNotice("bank", held.review)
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
        local ready, transient = A.API:BankReady()
        if not ready then
            if transient and GetTime() < ticket.deadline then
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
    self.mailReviewHeld = nil
    if not A.CanAct() or not A.Mail:Available() then return entries end
    for _, item in ipairs(ordered(carriedItems())) do
        local state = A.Store:Get(item.guid)
        if A.IsMailMark(state) and not (A.Mail.sentGUIDs and A.Mail.sentGUIDs[item.guid]) then
            local blocker = self:Blocker(item, state)
            if blocker == "review" then review = review + 1 end
            if not blocker then
                local to, _, _, noRecipient = A.MailRoutes:Resolve(item.itemID, state, item.link)
                if to and (not toField or A.MailRoutes:MatchesToField(toField, to)) then
                    -- Pin the saved address for this batch even when To shows a bare name.
                    recipient = recipient or A.MailRoutes:Qualify(to)
                    if A.MailRoutes:SameRecipient(to, recipient) then
                        entries[#entries + 1] = { guid = item.guid, count = item.count, itemID = item.itemID,
                            link = item.link, state = state }
                    end
                elseif oneTimeRecipient and state == "mail" and noRecipient then
                    unassigned[#unassigned + 1] = { guid = item.guid, count = item.count, itemID = item.itemID,
                        link = item.link, state = state, oneOff = true }
                end
            end
        end
    end
    self.mailReviewHeld = review
    if #entries == 0 and #unassigned > 0 then return unassigned, oneTimeRecipient end
    return entries, recipient
end

function Ops:AttachMail(automatic)
    if not A.Mail:Available() or A.Mail:SendPending() then return end
    if A.Settings:EditingMailRoute() then
        if not automatic then A.Print("Finish editing the recipient before attaching marked items.") end
        return
    end
    A.Mail.attachAttempted = true
    if not A.API:MailReady() then
        if not automatic then A.Print("Open Send Mail with an empty cursor, outside combat.") end
        return
    end
    if self.job then return end
    self.autoSalePending = nil
    if not A.API:FreeAttachment() then
        if not automatic then A.Print("All mail attachment slots are occupied.") end
        return
    end
    self.mailReviewHeld = nil
    local entries, recipient = A.Mail:PlanDraft(not automatic)
    local review = self.mailReviewHeld
    if not entries or #entries == 0 then
        if not automatic then
            A.Print("No eligible marked stacks for this draft. Check the To field and your recipients in the Mail tab."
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
    local job = self.job
    local active = job and (not kind or job.kind == kind)
    if active then self.job = nil end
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
    self:RefreshButtons()
    if not job then return end
    self.lastResult = { kind = job.kind, completed = job.completed,
        result = "finished" .. (job.skipped and (", skipped " .. job.skipped) or "") }
    if job.kind == "mail" then
        A.Mail.batchComplete = not job.entries[1].oneOff
        A.Print(job.completed .. " stack(s) attached for " .. A.MailRoutes:DisplayName(job.recipient) .. ". Review the draft, then click Send.")
    elseif job.kind == "bank" then
        local skipped = job.skipped and (" Skipped " .. job.skipped .. " moved or busy stack(s).") or ""
        A.Print(job.completed .. " marked stack(s) moved to your bank." .. skipped)
    else
        A.Suggestions:Notify(job)
        local skipped = job.skipped and (" Skipped " .. job.skipped .. " moved or busy stack(s).") or ""
        local remaining = ""
        if not job.automatic then
            -- The manual preview caps a batch at 12, so say when more can sell.
            local more = #(self:CollectJunk())
            if more > 0 then remaining = " " .. more .. " more can sell: click Sell Marked Junk to review them." end
        end
        A.Print(job.completed .. " marked stack(s) sold." .. skipped .. remaining)
    end
end

local function draftMatches(job)
    return not A.Mail:SendPending() and not A.Mail.reply and SendMailFrame.sendMode ~= "reply"
        and A.Mail:AddressMatches(job.recipient) and (not job.automatic or A.db.autoAttachMail)
end

local function routeMatches(entry, recipient)
    local to, _, _, noRecipient = A.MailRoutes:Resolve(entry.itemID, entry.state, entry.link)
    if entry.oneOff then
        return entry.state == "mail" and noRecipient
            and A.MailRoutes:SameRecipient(A.MailRoutes:OneTimeRecipient(recipient), recipient)
    end
    return A.MailRoutes:SameRecipient(to, recipient)
end

-- The second result marks a junk queue that only needs to wait: the cursor
-- holds an item or a spell awaits its target. Anything else stops the queue.
local function jobReady(job)
    if job.kind == "mail" then
        return A.Mail:Available() and A.API:MailReady() and draftMatches(job)
    end
    if job.kind == "bank" then
        if not A.IsFeatureEnabled("bank") or (job.automatic and not A.db.autoDepositBank) then return false end
        return A.API:BankReady()
    end
    if not A.IsFeatureEnabled("junk") or (job.automatic and not A.db.autoSellJunk) then return false end
    return A.API:MerchantReady()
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

function Ops:Step()
    local job = self.job
    if not job then return end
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
    if not eligible or item.itemID ~= entry.itemID or item.count ~= entry.count or item.link ~= entry.link
        or (job.kind == "mail" and not routeMatches(entry, job.recipient))
        or (job.kind == "junk" and price ~= entry.price) then
        self:Cancel("An item changed or is unavailable. Review the remaining marked items and try again.")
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
    self:SchedulePoll(job)
end

function Ops:SchedulePoll(job)
    C_Timer.After(.15, function()
        -- Table identity separates this job from a cancelled/replaced queue.
        -- The old timer may still run, but it cannot advance the new job.
        if self.job == job then self:Poll() end
    end)
end

local function stackLeftBags(job, items, scope)
    if items[job.pending.guid] or not scope[job.sourceBag] then return false end
    -- A sort may have moved the stack. An unreadable carried slot cannot
    -- confirm that the sale or attachment went through.
    for _, complete in pairs(scope) do if not complete then return false end end
    return true
end

function Ops:Poll()
    local job = self.job
    if not job or not job.pending then return end
    local ready, transient = jobReady(job)
    -- A briefly held cursor cannot undo a request already sent. Keep confirming
    -- it; the next step waits until the merchant is ready again.
    if not ready and not transient then
        self:Cancel("Operation stopped. Remaining markings were kept."); return
    end
    -- A deposit is confirmed by the stack arriving in the character bank.
    local items, scope = A.API:Scan(job.kind == "bank")
    local current = items[job.pending.guid]
    local complete
    if job.kind == "mail" then
        local _, itemID, _, count = GetSendMailItem(job.attachment)
        if A.Safe(itemID) and A.Safe(count) and itemID == job.pending.itemID and count == job.pending.count then
            -- An attached stack can still occupy a locked bag slot. Prefer its
            -- actual attachment GUID. Without one, accept the stack leaving the
            -- bags or staying locked in place; the cursor held this exact GUID
            -- when the attachment slot was clicked.
            local guid = C_TooltipInfo and A.Protection:TooltipGUID(C_TooltipInfo.GetSendMailItem, job.attachment)
            if guid then complete = guid == job.pending.guid
            else complete = stackLeftBags(job, items, scope) or (current ~= nil and current.busy == true) end
        end
        if complete then
            A.Mail.attached = A.Mail.attached or {}
            A.Mail.attached[job.attachment] = job.pending
            A.Mail:QueueDraftUpdate()
        end
    else
        -- A deposit can also merge the whole stack into a bank stack.
        complete = (job.kind == "bank" and current ~= nil and A.API:CharacterBankBags()[current.bag])
            or stackLeftBags(job, items, scope)
        if complete and CursorHasItem() then
            local cursorGUID = A.Protection:CursorGUID()
            if cursorGUID == job.pending.guid then
                self:Cancel((job.kind == "bank" and "Deposit" or "Sale") .. " stopped. The stack is on your cursor.")
                return
            end
            -- An unreadable cursor could still be holding the pending stack.
            complete = cursorGUID ~= nil
        end
    end
    if complete then
        -- Attached Mail keeps its mark until the letter is sent: removing an
        -- attachment or a failed send must not lose it. A confirmed sale is final.
        -- A banked stack is ready to take out again without its mark.
        if job.kind == "junk" then A.Suggestions:Record(job, job.pending) end
        if job.kind ~= "mail" then A.Store:Forget(job.pending.guid) end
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
    if self.sellButton then
        local automatic = self.job and self.job.kind == "junk" and self.job.automatic
        self.sellButton:SetText(automatic and "Stop Selling" or "Sell Marked Junk")
        local show = A.IsEnabled() and A.IsFeatureEnabled("junk") and A.merchantOpen == true
        self.sellButton:SetShown(show)
        self.sellButton:SetEnabled(show and (automatic or (not self.job and A.API:MerchantReady())) and true or false)
    end
    if self.mailButton then
        local show = A.mailOpen == true and A.Mail:Available()
        local setup = show and A.Mail:NeedsSetup()
        self.mailButton:SetText(setup and "Set up mail" or "Attach Marked Items")
        self.mailButton:SetShown(show)
        self.mailButton:SetEnabled(show and not self.job and not A.Mail:SendPending() and (setup or A.API:MailReady()) and true or false)
    end
    if self.bankButton then
        local automatic = self.job and self.job.kind == "bank" and self.job.automatic
        self.bankButton:SetText(automatic and "Stop Depositing" or "Deposit Marked Items")
        local show = A.IsEnabled() and A.IsFeatureEnabled("bank") and A.bankOpen == true
        self.bankButton:SetShown(show)
        self.bankButton:SetEnabled(show and (automatic or (not self.job and A.API:BankReady())) and true or false)
    end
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

function Ops:CreateButtons()
    if A.InCombat() or not A.IsEnabled() then return end
    if MerchantFrame and not self.sellButton and A.IsFeatureEnabled("junk") then
        self.sellButton = A.UI.Button(MerchantFrame, "Sell Marked Junk", 150, 0, 0, function()
            if self.job and self.job.kind == "junk" and self.job.automatic then
                self:Cancel("Automatic sale stopped. Remaining markings were kept.")
            else self:PreviewJunk() end
        end)
        self.sellButton:ClearAllPoints()
        self.sellButton:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 14, -3)
        A.UI.Tip(self.sellButton, "Sell Marked Junk", "List up to 12 Junk stacks and their value, then confirm to sell them. During an automatic sale, this button stops it.")
    end
    if SendMailFrame and not self.mailButton and A.Mail:Available() then
        self.mailButton = A.UI.Button(SendMailFrame, "Attach Marked Items", 160, 0, 0, function()
            if not A.Mail:Available() then return end
            if A.Mail:NeedsSetup() then
                A.Settings:Create()
                A.Settings.frame:Show()
                A.Settings:SelectTab("Mail")
            else self:AttachMail() end
        end)
        self.mailButton:ClearAllPoints()
        self.mailButton:SetPoint("TOPLEFT", SendMailFrame, "BOTTOMLEFT", 14, -3)
        A.UI.Tip(self.mailButton, "Marked mail", function()
            if A.Mail:NeedsSetup() then return "Choose a default recipient or assign materials to your characters." end
            return "Attach marked stacks for the recipient. On a new letter, type a name to send unassigned Mail stacks there once."
        end)
    end
    if BankFrame and not self.bankButton and A.IsFeatureEnabled("bank") then
        self.bankButton = A.UI.Button(BankFrame, "Deposit Marked Items", 160, 0, 0, function()
            if self.job and self.job.kind == "bank" and self.job.automatic then
                self:Cancel("Deposit stopped. Remaining markings were kept.")
            else self:DepositBank() end
        end)
        self.bankButton:ClearAllPoints()
        self.bankButton:SetPoint("TOPLEFT", BankFrame, "BOTTOMLEFT", 14, -3)
        A.UI.Tip(self.bankButton, "Deposit Marked Items", "Move stacks marked Bank from your bags to your character bank. Their marks clear once they arrive, so you can take them out freely.")
    end
    if MerchantSellAllJunkButton and not self.nativeJunkGuard and (A.IsFeatureEnabled("locked") or A.ReservedFeaturesEnabled()) then
        -- This separate button intercepts clicks only while our guard is shown.
        -- It does not replace Blizzard's handler or veto other addons' sales.
        local guard = CreateFrame("Button", nil, UIParent)
        guard:SetAllPoints(MerchantSellAllJunkButton)
        guard:SetFrameStrata(MerchantSellAllJunkButton:GetFrameStrata())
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
