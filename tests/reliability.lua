-- Sales and mail batches share an NPC with repair, junk-seller and mail addons.
-- These cases cover their errors, cursor use and slow or locked confirmations,
-- plus the explanations given when a changed stack stays in the bags.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function openMerchant()
        MerchantFrame:Show()
        MerchantFrame.selectedTab = 1
        event("MERCHANT_SHOW")
    end
    local function closeMerchant()
        MerchantFrame:Hide()
        event("MERCHANT_CLOSED")
    end
    local function junk(count)
        for slot = 1, count do mark("Item-J" .. slot, 0, slot, "junk", { itemID = 100 + slot }) end
    end
    local function holdCursor()
        M.item("Item-Cursor", 1, 1)
        C_Container.PickupContainerItem(1, 1)
    end
    local function lastMessage() return M.messages[#M.messages] or "" end
    local function openSend()
        if A.char.recipient == "" then A.char.recipient = "Bankalt-Realm" end
        event("MAIL_SHOW")
        SendMailFrame:Show()
    end
    local function mailStack(slot, options)
        return mark("Item-Mail" .. slot, 0, slot, "mail", options)
    end

    test("an unrelated client error does not stop a running junk sale", function()
        A.SetOption("autoSellJunk", true); junk(3); openMerchant(); M.tick(.2)
        eq(#M.sold, 1)
        -- An auto-repair addon, a competing seller or a spell can report an error here.
        event("UI_ERROR_MESSAGE", 51, "You don't have enough money.")
        event("UI_ERROR_MESSAGE", 52, "Item is locked.")
        M.tick(2)
        eq(#M.sold, 3); eq(A.Operations.job, nil)
        assert(lastMessage():find("3 marked stack(s) sold.", 1, true), lastMessage())
    end)

    test("a merchant refusal of the pending sale still stops the queue at once", function()
        A.SetOption("autoSellJunk", true); junk(2)
        M.rejectSale = true; openMerchant(); M.tick(.2); eq(M.saleAttempts, 1)
        event("UI_ERROR_MESSAGE", 7, ERR_VENDOR_DOESNT_BUY)
        eq(A.Operations.job, nil)
        assert(lastMessage():find("refused the sale", 1, true), lastMessage())
        M.rejectSale = false; M.tick(3); eq(M.saleAttempts, 1); eq(#M.sold, 0)
        eq(A.Store:Get("Item-J1"), "junk"); eq(A.Store:Get("Item-J2"), "junk")
        -- Older clients pass only the message.
        closeMerchant(); M.rejectSale = true; openMerchant(); M.tick(.2)
        event("UI_ERROR_MESSAGE", ERR_VENDOR_DOESNT_BUY); eq(A.Operations.job, nil)
    end)

    test("a sale still in flight gets longer than the idle timeout, then stops", function()
        A.SetOption("autoSellJunk", true); junk(2)
        M.saleDelay = 3; openMerchant(); M.tick(.2)
        eq(#M.sold, 0); eq(M.bags[0][1].busy, true)
        M.tick(2.5); eq(#M.sold, 0); assert(A.Operations.job, "a locked stack is still in flight")
        M.tick(4); eq(#M.sold, 2); eq(A.Operations.job, nil)
        -- A server that never answers still ends the queue.
        closeMerchant(); junk(2); M.saleDelay = 100; openMerchant(); M.tick(.2); eq(M.saleAttempts, 3)
        M.tick(7); eq(A.Operations.job, nil); eq(M.saleAttempts, 3)
        assert(lastMessage():find("did not confirm", 1, true), lastMessage())
    end)

    test("a junk sale waits through a brief cursor hold by another seller", function()
        A.SetOption("autoSellJunk", true); junk(3); openMerchant(); M.tick(.2); eq(#M.sold, 1)
        holdCursor(); M.tick(1)
        eq(#M.sold, 1); assert(A.Operations.job, "the queue pauses instead of stopping")
        ClearCursor(); M.tick(1)
        eq(#M.sold, 3); eq(A.Operations.job, nil)
        -- A spell waiting for an item target pauses the queue the same way.
        closeMerchant(); junk(2); openMerchant(); M.tick(.2); eq(#M.sold, 4)
        M.targeting = true; M.tick(1); eq(#M.sold, 4)
        M.targeting = false; M.tick(1); eq(#M.sold, 5)
    end)

    test("automatic selling starts once a cursor held at opening is free", function()
        A.SetOption("autoSellJunk", true); junk(2)
        holdCursor(); openMerchant(); M.tick(1); eq(#M.sold, 0)
        ClearCursor(); M.tick(1); eq(#M.sold, 2)
        -- A hold that outlasts the short start window leaves the visit alone.
        closeMerchant(); junk(2); holdCursor(); openMerchant(); M.tick(6)
        ClearCursor(); M.tick(3); eq(#M.sold, 2); eq(A.Operations.job, nil)
    end)

    for _, readable in ipairs({ true, false }) do
        test("a pending sale cannot be confirmed by moving its stack to the cursor, readable " .. tostring(readable), function()
            A.SetOption("autoSellJunk", true); junk(2); M.rejectSale = true
            openMerchant(); M.tick(.2)
            C_Container.PickupContainerItem(0, 1)
            M.cursorLocationMissing = not readable
            event("CURSOR_CHANGED"); M.tick(.5)
            if A.Operations.job then eq(A.Operations.job.completed, 0) end
            ClearCursor(); event("CURSOR_CHANGED"); M.tick(3)
            eq(A.Operations.job, nil); eq(A.Operations.lastResult.completed, 0)
            eq(M.saleAttempts, 1); eq(#M.sold, 0); eq(M.bags[0][1].guid, "Item-J1")
        end)
    end

    for _, block in ipairs({ "cursor", "spell target" }) do
        test("Stop credits a completed sale if a " .. block .. " is active before confirmation", function()
            A.SetOption("autoSellJunk", true); junk(2); openMerchant(); M.tick(.2)
            if block == "cursor" then holdCursor() else M.targeting = true end
            A.Slash("stop"); M.tick(1)
            eq(#M.sold, 1); eq(A.Operations.lastResult.completed, 1)
            eq(A.Store:Get("Item-J1"), nil); eq(A.Store:Get("Item-J2"), "junk")
            if block == "cursor" then eq(A.Protection:CursorGUID(), "Item-Cursor") end
        end)

        test("/bm stop cancels a batch waiting on a " .. block, function()
            A.SetOption("autoSellJunk", true); junk(3); openMerchant(); M.tick(.2)
            if block == "cursor" then holdCursor() else M.targeting = true end
            M.tick(.4)
            eq(A.Operations.job.kind, "junk")
            A.Slash("stop")
            if block == "cursor" then ClearCursor() else M.targeting = false end
            M.tick(3)
            eq(M.saleAttempts, 1); eq(A.Operations.job, nil)
        end)
    end

    test("Stop cannot treat the pending stack on the cursor as sold", function()
        A.SetOption("autoSellJunk", true); junk(2); M.rejectSale = true
        openMerchant(); M.tick(.2)
        C_Container.PickupContainerItem(0, 1)
        A.Slash("stop"); M.tick(1)
        eq(A.Protection:CursorGUID(), "Item-J1")
        eq(A.Operations.lastResult.completed, 0); eq(A.Store:Get("Item-J1"), "junk")
        ClearCursor(); M.tick(1); eq(M.saleAttempts, 1)
    end)

    test("a manual batch reports stacks left for the next batch and why others stay", function()
        for slot = 1, 14 do mark("Item-J" .. slot, 0, slot, "junk", { itemID = 100 + slot }) end
        mark("Item-Changed", 0, 15, "junk", { itemID = 200 }); A.char.review["Item-Changed"] = true
        M.excludedBags[1] = true; mark("Item-Excluded", 1, 1, "junk", { itemID = 201 })
        openMerchant(); A.Operations:PreviewJunk()
        local body = A.UI.confirm.body:GetText()
        assert(body:find("2 more stack(s) can sell in your next batch.", 1, true), body)
        assert(body:find("1 changed since marked, 1 in a bag excluded from junk sales", 1, true), body)
        assert(body:find("Click Keep changed", 1, true), body)
        eq(A.UI.confirm.extra:IsShown(), true); eq(A.UI.confirm.extra:GetText(), "Keep changed")
        A.UI.confirm.accept:Fire("OnClick"); M.tick(5)
        eq(#M.sold, 12)
        assert(lastMessage():find("2 more can sell", 1, true), lastMessage())
        A.Operations:PreviewJunk(); A.UI.confirm.accept:Fire("OnClick"); M.tick(2)
        eq(#M.sold, 14)
        assert(not lastMessage():find("more can sell", 1, true), lastMessage())
    end)

    test("a preview of only changed stacks offers to keep their marks, then sells them", function()
        mark("Item-Changed", 0, 1, "junk"); A.char.review["Item-Changed"] = true
        openMerchant(); A.Operations:PreviewJunk()
        assert(A.UI.confirm:IsShown(), "changed stacks are offered")
        local body = A.UI.confirm.body:GetText()
        assert(body:find("1 Junk stack(s) changed", 1, true) and body:find("x1", 1, true), body)
        eq(A.UI.confirm.extra:IsShown(), false)
        A.UI.confirm.cancel:Fire("OnClick")
        eq(A.char.review["Item-Changed"], true, "Not now keeps the stack under review")
        A.Operations:PreviewJunk()
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.char.review["Item-Changed"], nil); eq(A.Store:Get("Item-Changed"), "junk")
        assert(A.UI.confirm:IsShown() and A.UI.confirm.body:GetText():find("Sell these marked stacks", 1, true), "the sale preview follows")
        A.UI.confirm.accept:Fire("OnClick"); M.tick(2)
        eq(#M.sold, 1)
    end)

    test("keeping changed Junk leaves later merges under review", function()
        junk(3)
        A.char.review["Item-J1"], A.char.review["Item-J2"] = true, true
        openMerchant(); A.Operations:PreviewJunk()
        M.bags[0][1].count = 2
        A.char.review["Item-J3"] = true
        A.UI.confirm.extra:Fire("OnClick")
        eq(A.char.review["Item-J1"], true)
        eq(A.char.review["Item-J2"], nil)
        eq(A.char.review["Item-J3"], true)
    end)

    test("Keep changed in a sale preview adds the changed stacks to the batch", function()
        mark("Item-Plain", 0, 1, "junk", { itemID = 300 })
        mark("Item-Changed", 0, 2, "junk", { itemID = 301 }); A.char.review["Item-Changed"] = true
        mark("Item-Mail", 0, 3, "mail", { itemID = 302 }); A.char.review["Item-Mail"] = true
        openMerchant(); A.Operations:PreviewJunk()
        A.UI.confirm.extra:Fire("OnClick")
        eq(A.char.review["Item-Changed"], nil); eq(A.char.review["Item-Mail"], true, "only Junk stacks are kept here")
        local body = A.UI.confirm.body:GetText()
        assert(body:find("Sell these marked stacks", 1, true) and not body:find("changed since marked", 1, true), body)
        eq(A.UI.confirm.extra:IsShown(), false)
        A.UI.confirm.accept:Fire("OnClick"); M.tick(3)
        eq(#M.sold, 2)
    end)

    test("confirming a preview while holding an item explains why nothing sold", function()
        junk(1); openMerchant(); A.Operations:PreviewJunk()
        holdCursor(); A.UI.confirm.accept:Fire("OnClick"); M.tick(1)
        eq(#M.sold, 0); assert(lastMessage():find("Sale not started", 1, true), lastMessage())
    end)

    test("attachments that stay locked in their bag slot confirm without a tooltip GUID", function()
        M.attachInPlace, M.missingTooltipGUID = true, true
        local first, second, third = mailStack(1), mailStack(2), mailStack(3)
        openSend(); M.tick(2)
        eq(M.attachments[1], first); eq(M.attachments[2], second); eq(M.attachments[3], third)
        eq(M.bags[0][1], first); eq(first.busy, true)
        eq(A.Operations.job, nil); eq(A.Mail.batchComplete, true)
        assert(lastMessage():find("3 stack(s) attached", 1, true), lastMessage())
    end)

    test("an unlocked stack left in its bag never confirms an attachment by item ID", function()
        M.missingTooltipGUID = true
        local first = mailStack(1)
        mailStack(2)
        openSend(); M.tick(0)
        -- The slot reports the expected item, but the selected stack is back, unlocked.
        M.attachments[1] = { itemID = first.itemID, count = first.count }
        M.bags[0][1] = first; first.busy = nil
        M.tick(3)
        eq(A.Operations.job, nil); eq(M.attachments[2], nil)
        assert(lastMessage():find("did not confirm", 1, true), lastMessage())
    end)

    test("unrelated errors at the mailbox do not stop attaching, but a refusal does", function()
        M.attachInPlace = true
        mailStack(1); mailStack(2); mailStack(3)
        openSend(); M.tick(0); eq(M.attachments[1] ~= nil, true)
        event("UI_ERROR_MESSAGE", 3, "Inventory is full.")
        M.tick(2); eq(M.attachments[3] ~= nil, true); eq(A.Operations.job, nil)
        ClickSendMailItemButton(3, true); ClickSendMailItemButton(2, true)
        M.bags[0][2].busy, M.bags[0][3].busy = nil, nil
        A.Operations:AttachMail(); eq(M.attachments[2] ~= nil, true)
        event("UI_ERROR_MESSAGE", 4, ERR_MAIL_BOUND_ITEM)
        eq(A.Operations.job, nil); assert(lastMessage():find("refused the attachment", 1, true), lastMessage())
    end)

    test("typing a new recipient after leaving a reply allows the attach command", function()
        A.db.autoAttachMail = false
        local stack = mailStack(1)
        openSend(); M.tick(0)
        -- Blizzard's Reply shows Send Mail, then fills its fields and sets reply mode.
        SendMailNameEditBox:SetText("Sender"); SendMailSubjectEditBox:SetText("Re: Order")
        SendMailFrame.sendMode = "reply"; event("MAIL_SEND_INFO_UPDATE"); M.tick(0)
        eq(A.Mail.reply, true)
        SendMailFrame:Hide(); SendMailFrame.sendMode = "send"; SendMailFrame:Show(); M.tick(0)
        A.Operations:AttachMail(); eq(next(M.attachments), nil)
        SendMailNameEditBox:SetText("Bankalt"); SendMailNameEditBox:Fire("OnTextChanged", true)
        A.Slash("attach"); M.tick(1)
        eq(M.attachments[1], stack); eq(SendMailSubjectEditBox:GetText(), "Re: Order")
    end)

    test("typing in an active reply keeps BagMarks out of the reply", function()
        A.db.autoAttachMail = false
        mailStack(1); openSend(); M.tick(0)
        SendMailFrame.sendMode = "reply"; event("MAIL_SEND_INFO_UPDATE"); M.tick(0)
        SendMailNameEditBox:SetText("Bankalt"); SendMailNameEditBox:Fire("OnTextChanged", true)
        eq(A.Mail.reply, true); A.Operations:AttachMail(); eq(next(M.attachments), nil)
    end)

    test("the mailbox explains changed Mail stacks once per visit", function()
        local ready = mailStack(1)
        mailStack(2); A.char.review["Item-Mail2"] = true
        openSend(); M.tick(1)
        eq(M.attachments[1], ready); eq(M.attachments[2], nil)
        local notices = 0
        for _, message in ipairs(M.messages) do
            if message:find("marked for mail changed", 1, true) then notices = notices + 1 end
        end
        eq(notices, 1)
        assert(lastMessage():find("attached for Bankalt", 1, true), lastMessage())
        ClickSendMailItemButton(1, true); A.Operations:AttachMail(); M.tick(1)
        notices = 0
        for _, message in ipairs(M.messages) do
            if message:find("marked for mail changed", 1, true) then notices = notices + 1 end
        end
        eq(notices, 1)
    end)

    test("outgoing marks that need review are muted, while Locked keeps its color", function()
        mark("Item-J", 0, 1, "junk"); mark("Item-L", 0, 2, "locked"); mark("Item-M", 0, 3, "mail")
        local buttons = { M.button(0, 1), M.button(0, 2), M.button(0, 3) }
        A.Bags:Discover()
        local icons = {}
        for i, button in ipairs(buttons) do icons[i] = A.Bags.overlays[button].icon end
        eq(icons[1].color[1], A.Themes.Colorful.junk[1]); eq(icons[1]:GetAlpha(), 1)
        for _, guid in ipairs({ "Item-J", "Item-L", "Item-M" }) do A.char.review[guid] = true end
        A.Refresh()
        assert(icons[1].color[1] < A.Themes.Colorful.junk[1] * .8, "junk is muted")
        assert(icons[3].color[3] < A.Themes.Colorful.mail[3] * .8, "mail is muted")
        eq(icons[1]:GetAlpha(), .75); eq(icons[1]:IsShown(), true)
        eq(icons[2].color[1], A.Themes.Colorful.locked[1]); eq(icons[2]:GetAlpha(), 1)
        -- Reapplying the mark is the review and restores the normal color.
        A.Store:Set(A.API:Read(0, 1), "junk")
        eq(icons[1].color[1], A.Themes.Colorful.junk[1]); eq(icons[1]:GetAlpha(), 1)
    end)

    test("diagnostics say why a marked stack is kept and how the last queue ended", function()
        A.char.recipient = "PrivateRecipient-PrivateRealm"
        mark("Item-PrivateChanged", 0, 1, "junk", { itemID = 301 }); A.char.review["Item-PrivateChanged"] = true
        mark("Item-PrivateReady", 0, 2, "junk", { itemID = 302 })
        mark("Item-PrivateMail", 0, 3, "mail", { itemID = 303 })
        local report = A.Diagnostics:Report()
        assert(report:find("LastQueue=none", 1, true))
        assert(report:find("Helper: kept, changed since marked", 1, true), report)
        assert(report:find("Helper: ready\n", 1, true), report)
        assert(report:find("Helper: ready; destination=assigned (Character override)", 1, true), report)
        assert(not report:find("Private", 1, true), "no names or GUIDs")
        M.rejectSale = true; openMerchant(); A.Operations:PreviewJunk(); A.UI.confirm.accept:Fire("OnClick"); M.tick(3)
        report = A.Diagnostics:Report()
        assert(report:find("LastQueue=junk, completed=0, result=The client did not confirm", 1, true), report)
    end)

    test("mail diagnostics distinguish quest, refundable and bound stacks", function()
        A.char.recipient = "Bankalt-Realm"
        for i, example in ipairs({ { "quest", "quest items" }, { "refundable", "refundable" }, { "bound", "bound or of unknown binding" } }) do
            local id = 310 + i
            mailStack(i, { itemID = id, [example[1]] = true })
            local report = A.Diagnostics:Report(id)
            assert(report:find("Helper: kept, " .. example[2] .. ";", 1, true), report)
        end
        eq(#A.Operations:CollectMail(), 0)
        mailStack(4, { itemID = 314 })
        local canRefund = C_Item.CanBeRefunded
        C_Item.CanBeRefunded = nil
        local report = A.Diagnostics:Report(314)
        local entries = A.Operations:CollectMail()
        C_Item.CanBeRefunded = canRefund
        assert(report:find("unavailable quest or refund status", 1, true), report); eq(#entries, 0)
    end)
end
