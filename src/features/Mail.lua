-- Blizzard initializes the recipient, subject and reply mode when opening a
-- draft. Defer our work until those handlers finish.
local _, A = ...
local Mail = {}
A.Mail = Mail

function Mail:Available()
    if not A.IsEnabled() then return false end
    if A.IsFeatureEnabled("mail") then return true end
    for state, route in pairs(A.MailRoutes.specialists) do
        if A.IsFeatureEnabled(state) and A.db.mailRoutes[route] ~= nil then return true end
    end
    return false
end

local function fieldText(edit)
    local value = edit and edit:GetText()
    if A.Safe(value) and type(value) == "string" then return value end
end

local function hasAttachments()
    if not HasSendMailItem or not ATTACHMENTS_MAX_SEND then return true end
    for i = 1, ATTACHMENTS_MAX_SEND do
        local occupied = HasSendMailItem(i)
        if not A.Safe(occupied) or occupied then return true end
    end
    return false
end

local unreadable = {}
local function readAttachment(slot)
    local occupied = HasSendMailItem(slot)
    if not A.Safe(occupied) then return unreadable end
    if occupied then
        local name, id, _, count = GetSendMailItem(slot)
        local guid = C_TooltipInfo and A.Protection:TooltipGUID(C_TooltipInfo.GetSendMailItem, slot)
        -- An occupied slot can briefly have no readable item details.
        return A.Safe(id) and type(id) == "number" and id or true, guid,
            A.Safe(count) and type(count) == "number" and count > 0 and count or nil,
            A.Safe(name) and type(name) == "string" and name ~= "" and name or nil
    end
end

local function draftCopper()
    if MoneyInputFrame_GetCopper and SendMailMoney then
        local copper = MoneyInputFrame_GetCopper(SendMailMoney)
        if A.Safe(copper) then return copper end
        return unreadable
    end
end

local function captureSubmission()
    if not A.API:ComposeOpen() or not HasSendMailItem or not GetSendMailItem or not ATTACHMENTS_MAX_SEND then return end
    local sent = { slots = {}, byGUID = {}, to = fieldText(SendMailNameEditBox), subject = fieldText(SendMailSubjectEditBox),
        body = fieldText(SendMailBodyEditBox), copper = draftCopper() }
    if not Mail.subjectEdited and A.Safe(SendMailFrame.previousItem) and sent.subject == SendMailFrame.previousItem then
        sent.generatedSubject = sent.subject
    end
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local id, guid, count, name = readAttachment(slot)
        if id then
            local marked = Mail.attached and Mail.attached[slot]
            local job = A.Operations.job
            if job and job.kind == "mail" and job.attachment == slot then marked = job.pending or marked end
            local bagGUID = marked and marked.itemID == id and marked.count == count and marked.guid
            local item = { id = id, count = count, name = name, guid = guid or bagGUID }
            -- Send can beat the final poll. Only a live GUID match can
            -- complete a routed batch early, never a partial or one-time draft.
            if guid and guid == bagGUID and job and job.kind == "mail" and job.pending == marked
                and job.attachment == slot and not marked.oneOff
                and (job.index == #job.entries or job.completed + 1 == ATTACHMENTS_MAX_SEND) then
                sent.lastConfirmed = true
            end
            -- Only learn from our own attachments. Preserve a qualified
            -- destination when the draft displays its shortened name.
            if bagGUID and bagGUID == item.guid and marked.state == "mail" then
                item.entry = marked
                item.recipient = A.MailRoutes:MatchesToField(sent.to, Mail.batchRecipient) and Mail.batchRecipient or sent.to
            end
            sent.slots[slot] = item
            if item.guid then sent.byGUID[item.guid] = item end
        end
    end
    return sent
end

local function reportSentItems(sent)
    if not next(sent.slots) then return end
    local byItem, ordered = {}, {}
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local item = sent.slots[slot]
        if item and item.id ~= unreadable then
            local id = type(item.id) == "number" and item.id
            local name = item.name or (id and "Item " .. id) or "Unidentified item"
            -- Gear with the same base ID can have different named variants.
            local key = id and (id .. "/" .. name) or item.name or item
            local total = byItem[key]
            if not total then
                total = { name = name, count = 0 }
                byItem[key] = total
                ordered[#ordered + 1] = total
            end
            total.count = total.count and item.count and total.count + item.count
        end
    end
    if #ordered == 0 then return end
    local parts = {}
    for i, total in ipairs(ordered) do
        parts[i] = total.name .. (total.count and " x" .. total.count or " (quantity unavailable)")
    end
    local destination = sent.to and sent.to ~= "" and " to " .. sent.to or ""
    A.Print("Mailed " .. table.concat(parts, ", ") .. destination .. ".")
end

local function unchangedField(edit, sent, generated)
    if not edit then return true end
    local text = fieldText(edit)
    return text ~= nil and (text == "" or text == sent or (A.Safe(generated) and text == generated))
end

local function reconcileSentSlots(sent)
    local remaining, exactSlot = {}, nil
    local wholeDraft = not sent.edited and SendMailFrame.sendMode ~= "reply"
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local id, guid, count = readAttachment(slot)
        -- The client can shift surviving attachments down when a slot clears.
        local old = sent.byGUID[guid] or sent.slots[slot]
        if old and id and (id == old.id or type(id) ~= "number" or type(old.id) ~= "number")
            and (not guid or not old.guid or guid == old.guid)
            and (not count or not old.count or count == old.count) then
            remaining[slot] = old
            if guid and guid == old.guid and not old.removalRequested then exactSlot = slot end
            if id == unreadable or old.id == unreadable then wholeDraft = false end
        elseif id then
            wholeDraft = false
        end
    end
    sent.slots = remaining
    if not next(remaining) then return true end
    local elapsed = GetTime() - sent.successTime
    if elapsed < .6 then return false end
    -- A repaint can never release a native attachment. Clear the submitted
    -- envelope once, and leave any subsequently composed letter intact.
    local copper = draftCopper()
    if wholeDraft and not sent.clearRequested and type(ClearSendMail) == "function"
        and unchangedField(SendMailNameEditBox, sent.to) and unchangedField(SendMailBodyEditBox, sent.body)
        and unchangedField(SendMailSubjectEditBox, sent.subject, SendMailFrame.previousItem)
        and copper ~= unreadable and (copper == nil or copper == 0 or copper == sent.copper) then
        sent.clearRequested = true
        pcall(ClearSendMail)
    elseif exactSlot and type(ClickSendMailItemButton) == "function" and not A.API:CursorBusy() then
        sent.slots[exactSlot].removalRequested = true
        Mail.removingSentSlot = true
        pcall(ClickSendMailItemButton, exactSlot, true)
        Mail.removingSentSlot = nil
    elseif elapsed >= 3 then
        if not sent.warned then
            sent.warned = true
            A.Print("The mailbox still lists an item that was sent. Close and reopen the mailbox to clear it.")
        end
        return false, true
    end
    return false
end

local function repaintAfterSend(request, sent)
    -- Another mail UI may already have placed items in the new draft.
    if hasAttachments() then
        request.attach = nil
    elseif not Mail.subjectEdited and sent.generatedSubject == fieldText(SendMailSubjectEditBox) then
        SendMailFrame.previousItem = sent.generatedSubject
    end
    local subject = Mail.subjectEdited and (sent.editedSubject or fieldText(SendMailSubjectEditBox))
    if Mail.subjectEdited then SendMailFrame.previousItem = nil end
    if SendMailFrame_Update then SendMailFrame_Update() end
    if subject and subject ~= fieldText(SendMailSubjectEditBox) then
        SendMailSubjectEditBox:SetText(subject)
        SendMailFrame.previousItem = nil
    end
end

function Mail:AddressMatches(recipient)
    return A.MailRoutes:MatchesToField(fieldText(SendMailNameEditBox), recipient)
end

function Mail:SendPending()
    return self.sending or self.settling ~= nil
end

local function hasDestinations()
    local routes, specialist = A.db.mailRoutes, {}
    for state, route in pairs(A.MailRoutes.specialists) do
        specialist[route] = true
        if A.IsFeatureEnabled(state) and routes[route] then return true end
    end
    if A.IsFeatureEnabled("mail") then
        if A.char.routeProfessions or A.char.supplyStock then return true end
        if next(A.db.targets) then
            for _, mark in pairs(A.char.marks) do if mark.supply then return true end end
        end
        if A.char.recipient ~= "" or A.Rules:HasRecipients() then return true end
        for key in pairs(routes) do if not specialist[key] then return true end end
    end
    return false
end

function Mail:NeedsSetup()
    return fieldText(SendMailNameEditBox) == "" and not hasDestinations()
end

local function matchesSlot(entry, id, guid, count)
    return entry and entry.guid == guid and entry.itemID == id and entry.count == count
end

-- Stop can beat the next poll. Remember the last pickup only if the
-- attachment itself confirms the exact stack that left the cursor.
function Mail:RememberStoppedAttachment(job)
    local slot = job.attachment
    if not slot or not job.pending or not A.API:ComposeOpen() or self:SendPending() then return end
    if matchesSlot(job.pending, readAttachment(slot)) then
        self.attached = self.attached or {}
        self.attached[slot] = job.pending
    end
end

-- A one-time destination normally requires an empty draft. An explicit
-- retry can continue it if every occupied slot still belongs to that batch.
local function sameOneTimeDraft(recipient)
    if not Mail.attached or not A.MailRoutes:SameRecipient(recipient, Mail.batchRecipient) then return false end
    local found = false
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local id, guid, count = readAttachment(slot)
        if id then
            local entry = Mail.attached[slot]
            if not matchesSlot(entry, id, guid, count) or not entry.oneOff
                or not A.MailRoutes:SameRecipient(recipient, entry.to) then return false end
            found = true
        end
    end
    return found
end

function Mail:PlanDraft(manual)
    if not self:Available() or self:SendPending() or A.Settings:EditingMailRoute() or self.reply or SendMailFrame.sendMode == "reply" then return end
    local edit = SendMailNameEditBox
    local current = fieldText(edit)
    if not current or (current == "" and not hasDestinations()) then return end
    local occupied = hasAttachments()
    local replaceIdle = self.idleRecipient and current == self.idleRecipient and not occupied
        and A.db.autoFillRecipient
    if current:find("%S") and not replaceIdle then
        -- A player may change To with the previous batch still in the envelope.
        local typed = self.typedRecipient == current
        if self.batchRecipient and occupied then
            if not self:AddressMatches(self.batchRecipient) then return end
            current = self.batchRecipient
        end
        self.recipientHandled = true
        local oneTime
        if manual and typed and A.IsFeatureEnabled("mail") then
            oneTime = A.MailRoutes:OneTimeRecipient(current)
            if occupied and oneTime and not sameOneTimeDraft(oneTime) then oneTime = nil end
        end
        return A.Operations:CollectMail(current, oneTime)
    end
    if (self.recipientHandled and not replaceIdle) or not A.db.autoFillRecipient or occupied then return end
    local entries, recipient = A.Operations:CollectMail()
    if not recipient and A.IsFeatureEnabled("mail") then recipient = A.MailRoutes:Fallback() end
    if recipient then
        self.recipientHandled = true
        local display = A.MailRoutes:DisplayName(recipient)
        self.idleRecipient = #entries == 0 and display or nil
        edit:SetText(display)
        if edit:HasFocus() then edit:HighlightText() end
    end
    return entries, recipient
end

local function attachmentSubject()
    if not GetSendMailItem or not HasSendMailItem or not ATTACHMENTS_MAX_SEND then return end
    for slot = 1, ATTACHMENTS_MAX_SEND do
        local occupied = HasSendMailItem(slot)
        if not A.Safe(occupied) then return end
        if occupied then
            local name, itemID, _, count = GetSendMailItem(slot)
            if not A.Safe(name) or not A.Safe(itemID) or not A.Safe(count) then return end
            local awaitingName = type(name) ~= "string" or name == ""
            if awaitingName then name = type(itemID) == "number" and "Item " .. itemID or "Items" end
            if type(count) == "number" and count > 1 then name = name .. " (" .. count .. ")" end
            return name, awaitingName
        end
    end
    return ""
end

local function fillSubject()
    local edit = SendMailSubjectEditBox
    local current = fieldText(edit)
    if Mail.subjectEdited or not current then return end
    if current ~= Mail.provisionalSubject and current:find("%S") then
        Mail.provisionalSubject = nil
        return
    end
    local title, awaitingName = attachmentSubject()
    if not title then return end
    if current ~= title then
        edit:SetText(title)
        -- Blizzard uses previousItem to update or clear its own generated title
        -- as attachments change. Use the actual text after the edit box's limit.
        SendMailFrame.previousItem = edit:GetText()
    end
    Mail.provisionalSubject = awaitingName and edit:GetText() or nil
end

function Mail:QueueDraftUpdate(opening)
    if not A.mailOpen or not self:Available() or not SendMailFrame or not SendMailFrame:IsVisible() then return end
    local request = self.pending or {}
    if opening and A.CanAct() and A.db.autoAttachMail then request.attach = true end
    if self.pending and not (request.waitingForSender or request.waitingForSlots or request.waitingForEditor) then return end
    request.waitingForSender, request.waitingForSlots, request.waitingForEditor = nil, nil, nil
    self.pending = request
    local function update()
        if self.pending ~= request then return end
        self.pending = nil
        if self.sending or not self:Available() or not A.API:ComposeOpen() then return end
        -- Returning from Inbox can reset sendMode to "send" while the same
        -- reply recipient and subject are still in the form.
        if SendMailFrame.sendMode == "reply" then self.reply = true end
        if self.settling then
            -- Native clears can synchronously fire MAIL_SEND_INFO_UPDATE.
            self.pending = request
            local settled, waitForEvent = reconcileSentSlots(self.settling)
            if self.pending ~= request then return end
            if not settled then
                if waitForEvent then request.waitingForSlots = true else C_Timer.After(.2, update) end
                return
            end
            local sent = self.settling
            self.settling = nil
            self.manualDraft = sent.edited
            repaintAfterSend(request, sent)
            self.pending = nil
        end
        if self.reply then return end
        fillSubject()
        if self.manualDraft then return end
        if A.Settings:EditingMailRoute() then
            -- A focus change or closing the rule editor will wake this same draft.
            request.waitingForEditor = true
            self.pending = request
            return
        end
        if (request.attach or (A.db.autoFillRecipient and not self.recipientHandled))
            and hasDestinations() and not A.MailRoutes:PlayerAddress() then
            -- Resume this opening when the client supplies the sender. No item
            -- has been picked up, and a new or closed draft discards the request.
            request.waitingForSender = true
            self.pending = request
            return
        end
        if request.attach and not self.attachAttempted and A.db.autoAttachMail then
            -- Let a pickup finish without stealing the cursor or adding
            -- anything to a letter the player filled during the wait.
            if request.cursorDeadline and hasAttachments() then return end
            if A.API:CursorBusy() then
                request.cursorDeadline = request.cursorDeadline or GetTime() + 2
                if GetTime() < request.cursorDeadline then
                    self.pending = request
                    C_Timer.After(.15, update)
                end
                return
            end
            A.Operations:AttachMail(true)
        elseif not self.recipientHandled and A.db.autoFillRecipient then
            self:PlanDraft()
        end
    end
    C_Timer.After(0, update)
end

function Mail:NewDraft(opening)
    self:ResetDraft()
    self:QueueDraftUpdate(opening)
end

function Mail:ResetDraft()
    self.pending, self.provisionalSubject, self.reply = nil, nil, nil
    self.sending, self.submission, self.attached, self.settling = nil, nil, nil, nil
    self.manualDraft, self.typedRecipient = nil, nil
    self.batchRecipient, self.batchComplete, self.continueAfterSend, self.idleRecipient = nil, nil, nil, nil
    self.recipientHandled, self.subjectEdited, self.attachAttempted = false, false, false
end

function Mail:Close()
    self:ResetDraft()
    self.sentGUIDs, self.received = nil, nil
end

local function batchIncludes(state)
    local job = A.Operations.job
    if not job or job.kind ~= "mail" then return false end
    for i = job.index, #job.entries do
        if job.entries[i].state == state then return true end
    end
    return false
end

function Mail:Pause(state)
    -- New drafts resolve the current features. Only an already captured batch
    -- containing the paused mark needs stopping while the other feature runs.
    if state and self:Available() and not batchIncludes(state) then return end
    A.Operations:Cancel(nil, "mail")
    local pending = self:SendPending()
    if pending and self:Available() then
        -- A surviving mail feature still needs to finish acknowledging a send.
        self.continueAfterSend = nil
        local sent = self.settling or self.submission
        if sent then sent.edited = true end
        return
    end
    self:ResetDraft()
    -- A preference change leaves the player in charge of the current envelope.
    self.manualDraft = A.mailOpen or nil
    if pending and SendMailFrame and SendMailFrame:IsVisible() and SendMailFrame_CanSend then SendMailFrame_CanSend() end
end

function Mail:Sent()
    if not self:Available() then return end
    local sent, continue = self.submission, self.continueAfterSend
    if self.settling and not sent then return end
    self:ResetDraft()
    if not sent and A.API:ComposeOpen() then sent = { slots = {}, byGUID = {} } end
    if sent then
        reportSentItems(sent)
        if sent.edited then continue = false end
        self.subjectEdited = sent.editedSubject ~= nil
        self.sentGUIDs = self.sentGUIDs or {}
        for _, item in pairs(sent.slots) do
            A.Stock:Sent(item.recipient or sent.to, item.id, item.count)
            if item.guid then
                self.sentGUIDs[item.guid] = true
                if item.entry then A.Suggestions:Record(sent, item.entry, item.recipient) end
                -- The server accepted the letter, so this stack has left for good.
                A.Store:Forget(item.guid)
            end
        end
        A.Suggestions:Notify(sent)
        sent.successTime = GetTime()
        self.settling = sent
        if SendMailMailButton then SendMailMailButton:SetEnabled(false) end
    end
    self:QueueDraftUpdate(continue)
end

function Mail:InstallHooks()
    if self.hooked or not SendMailFrame or not SendMailNameEditBox or not SendMailSubjectEditBox then return end
    self.hooked = true
    local function stopAttaching()
        if self.pending then self.pending.attach = nil end
        if A.Operations.job and A.Operations.job.kind == "mail" then A.Operations:Cancel() end
    end
    -- The controller footer invokes OnClick directly, even on a disabled button.
    local guardedPrompt
    local function guardControllerSend()
        if not self:Available() then return end
        local footer = SendMailFrame.gamepadFooter
        if not SendMailMailButton or not GAMEPAD_FACE_LEFT or not SEND_LABEL
            or not footer or not footer.GetPromptedBindingToDisplayForKey then return end
        local prompt = footer:GetPromptedBindingToDisplayForKey(GAMEPAD_FACE_LEFT)
        if prompt and prompt ~= guardedPrompt and prompt.AddCondition and prompt.GetFooterBindingLabel
            and prompt:GetFooterBindingLabel() == SEND_LABEL then
            prompt:AddCondition(function() return not self:Available() or SendMailMailButton:IsEnabled() end)
            guardedPrompt = prompt
        end
    end
    local function composeShown()
        if not A.IsEnabled() then return end
        guardControllerSend()
        if not A.mailOpen and A.API:MailInteractionActive() == true then self:OpenMailbox()
        else self:QueueDraftUpdate(true) end
    end
    local function draftEdited()
        local sent = self.settling or self.submission
        if sent then sent.edited = true end
        return sent
    end
    if SendMailMailButton then
        SendMailMailButton:HookScript("PreClick", function()
            if self:Available() and not self:SendPending() then self.submission = captureSubmission() end
        end)
        SendMailMailButton:HookScript("OnEnable", function(button)
            if self:Available() and self:SendPending() then button:SetEnabled(false) end
        end)
    end
    if type(SendMailFrame.FocusGamepad) == "function" then hooksecurefunc(SendMailFrame, "FocusGamepad", guardControllerSend) end
    -- Blizzard's inbox and mail addons take attachments through these calls.
    -- Stacks arriving after one this visit are mail this character received.
    for _, take in ipairs({ "TakeInboxItem", "AutoLootMailItem" }) do
        if type(_G[take]) == "function" then hooksecurefunc(_G, take, function() self.received = true end) end
    end
    SendMailFrame:HookScript("OnShow", composeShown)
    SendMailFrame:HookScript("OnHide", function()
        self.pending = nil
        stopAttaching()
    end)
    -- Stop on the player's Send click, even while the server reply is pending.
    if type(SendMailFrame_SendMail) == "function" then
        hooksecurefunc(_G, "SendMailFrame_SendMail", function()
            if not self:Available() or not A.API:ComposeOpen() or self:SendPending() then return end
            self.submission = self.submission or captureSubmission()
            self.sending = true
            if SendMailMailButton then SendMailMailButton:SetEnabled(false) end
            local complete = self.batchComplete or (self.submission and self.submission.lastConfirmed)
            self.continueAfterSend = complete and self:AddressMatches(self.batchRecipient) and not self.reply
            stopAttaching()
        end)
    end
    -- Removing a stack from a prepared letter is an edit. Do not pick it up
    -- again in a follow-up letter unless the player starts another batch.
    if type(ClickSendMailItemButton) == "function" then
        hooksecurefunc(_G, "ClickSendMailItemButton", function(slot, remove)
            if not self:Available() or self.removingSentSlot then return end
            draftEdited()
            if A.Safe(slot) and type(slot) == "number" then
                if self.attached then self.attached[slot] = nil end
                if self.settling and self.settling.slots[slot] then
                    local occupied = HasSendMailItem(slot)
                    if A.Safe(occupied) and not occupied then self.settling.slots[slot] = nil end
                end
            else
                self.attached = nil
            end
            if self.settling and self.pending then self.pending.attach = nil end
            if not self.batchRecipient or not A.Safe(slot) or type(slot) ~= "number" then return end
            local job = A.Operations.job
            if not remove and job and job.kind == "mail" and slot == job.attachment then return end
            local occupied = HasSendMailItem(slot)
            if not A.Safe(occupied) or not occupied then
                self.batchComplete = false
                stopAttaching()
            end
        end)
    end
    local function recipientEdited(text)
        draftEdited()
        self.typedRecipient = text
        -- Returning from Inbox leaves an abandoned reply's fields behind. A name
        -- the player types on the ordinary Send Mail tab starts a new letter, so
        -- /bm attach works again. Automation still waits for a new draft.
        if SendMailFrame.sendMode ~= "reply" then self.reply = nil end
        self.recipientHandled, self.idleRecipient, self.batchComplete = true, nil, false
        if self.pending and self.pending.attach then self.attachAttempted = true end
        stopAttaching()
    end
    SendMailNameEditBox:HookScript("OnTextChanged", function(edit, userInput)
        if userInput and self:Available() then recipientEdited(fieldText(edit)) end
    end)
    -- Blizzard completes names with SetText, which clears the userInput flag.
    -- Recognize only the native suggestion selected for this recipient field.
    if AutoCompleteBox and type(AutoCompleteButton_OnClick) == "function" then
        local function rememberSuggestion(button, context)
            if not A.mailOpen or AutoCompleteBox.parent ~= SendMailNameEditBox or not self:Available() then return end
            local info = button and button.nameInfo
            if not A.Safe(info) or type(info) ~= "table" or not A.Safe(info.name) or type(info.name) ~= "string" then return end
            local expected = info.name
            if Ambiguate then expected = Ambiguate(expected, context) end
            local text = fieldText(SendMailNameEditBox)
            if text and A.Safe(expected) and text == expected and self.typedRecipient ~= text then recipientEdited(text) end
        end
        local function accepted(button) rememberSuggestion(button, "none") end
        -- Enter invokes the named function. Mouse clicks run the XML-bound script.
        hooksecurefunc(_G, "AutoCompleteButton_OnClick", accepted)
        for i = 1, AUTOCOMPLETE_MAX_BUTTONS or 0 do
            local button = _G["AutoCompleteButton" .. i]
            if button then button:HookScript("OnClick", accepted) end
        end
        SendMailNameEditBox:HookScript("OnChar", function(edit)
            if AutoCompleteBox:IsShown() then rememberSuggestion(AutoCompleteButton1, edit.autoCompleteContext or "all") end
        end)
    end
    SendMailSubjectEditBox:HookScript("OnTextChanged", function(edit, userInput)
        if userInput and self:Available() then
            local sent = draftEdited()
            if sent then sent.editedSubject = fieldText(edit) end
            self.subjectEdited, self.provisionalSubject = true, nil
        end
    end)
    if SendMailBodyEditBox then
        SendMailBodyEditBox:HookScript("OnTextChanged", function(_, userInput) if userInput and self:Available() then draftEdited() end end)
    end
    if SendMailFrame:IsVisible() then composeShown() end
end
