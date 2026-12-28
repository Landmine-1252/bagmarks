assert(_VERSION == "Lua 5.1", "Run the mocked suite with Lua 5.1")
local M = dofile("tests/mock.lua")
local A = {}
for line in io.lines("BagMarks.toc") do
    local script = line:match("^%s*([^#%s].-%.lua)%s*$")
    if script then assert(loadfile(script))("BagMarks", A) end
end
A.eventFrame:Fire("OnEvent", "ADDON_LOADED", "BagMarks")
M.tick(0)
assert(M.category and not A.Settings.frame, "Register with Blizzard Settings without building the settings window at login")
assert(not A.Hover.driver, "Create the pointer badge when marking mode is first used")
A.eventFrame:Fire("OnEvent", "ITEM_DATA_LOAD_RESULT", 2589, true)
local passed = 0
local function eq(actual, expected, message)
    assert(actual == expected, (message or "mismatch") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function test(name, fn)
    M.reset(A)
    local ok, err = pcall(fn)
    if not ok then io.stderr:write("FAIL: " .. name .. "\n" .. tostring(err) .. "\n"); os.exit(1) end
    passed = passed + 1
    print("PASS: " .. name)
end
local function mark(guid, bag, slot, state, options)
    local item = M.item(guid, bag, slot, options)
    assert(A.Store:Set(A.API:Read(bag, slot), state))
    return item
end
local function merchant()
    MerchantFrame:Show()
    MerchantFrame.selectedTab = 1
    A.merchantOpen = true
end
local function mail()
    SendMailFrame:Show()
    A.eventFrame:Fire("OnEvent", "MAIL_SHOW")
end
local function confirm()
    assert(A.UI.confirm and A.UI.confirm:IsShown(), "expected confirmation")
    A.UI.confirm.accept:Fire("OnClick")
end
local function contains(list, value)
    for _, entry in ipairs(list) do if entry == value then return true end end
    return false
end

local function paintEllesmere(button, total)
    local item = M.bags[button.bag] and M.bags[button.bag][button.slot]
    EUI_Bags.RunItemOverlays(button, { bag = button.bag, slot = button.slot,
        info = item and { itemID = item.itemID }, itemLink = item and item.link, _mergedCount = total })
end

test("clean login, defaults and Blizzard settings registration", function()
    eq(A.version, C_AddOns.GetAddOnMetadata("BagMarks", "Version"))
    eq(A.db.theme, "Colorful"); eq(A.db.modifier, "SHIFT"); eq(A.Bindings:Text(), "Unbound")
    eq(A.Interaction:Hint(), "Shift + Right Click: Open mark menu")
    eq(A.db.autoSellJunk, true); eq(A.db.autoDepositBank, true)
    eq(A.db.autoFillRecipient, true); eq(A.db.autoAttachMail, true)
    eq(A.char.supplyStock, false); eq(A.char.routeProfessions, false)
    eq(A.db.protectQuality, 3); eq(A.db.protectGold, 10); eq(A.db.protectBuyback, 30)
    eq(A.mode, false); eq(M.category.name, "BagMarks")
    eq(SLASH_BAGMARKS1, "/bagmarks"); eq(SLASH_BAGMARKS2, "/bm")
end)

test("opening each window processes only its matching marks on a fresh profile", function()
    local function event(name) A.eventFrame:Fire("OnEvent", name) end
    local keep = mark("Item-Keep", 0, 1, "locked")
    local junk = mark("Item-Junk", 0, 2, "junk", { itemID = 101 })
    local bank = mark("Item-Bank", 0, 3, "bank", { itemID = 102 })
    local letter = mark("Item-Mail", 0, 4, "mail", { itemID = 103 })
    A.char.recipient = "Bankalt-Realm"

    MerchantFrame:Show(); event("MERCHANT_SHOW"); M.tick(1)
    eq(#M.sold, 1); eq(M.sold[1], junk.guid); eq(A.Store:Get(junk.guid), nil)
    eq(#M.deposited, 0); eq(next(M.attachments), nil)
    MerchantFrame:Hide(); event("MERCHANT_CLOSED")

    BankFrame:Show(); event("BANKFRAME_OPENED"); M.tick(1)
    eq(#M.deposited, 1); eq(M.deposited[1], bank.guid); eq(A.Store:Get(bank.guid), nil)
    eq(next(M.attachments), nil)
    BankFrame:Hide(); event("BANKFRAME_CLOSED")

    event("MAIL_SHOW"); M.tick(.5); eq(next(M.attachments), nil)
    SendMailFrame:Show(); M.tick(1)
    eq(SendMailNameEditBox:GetText(), "Bankalt"); eq(M.attachments[1], letter)
    eq(M.attachments[2], nil); eq(A.Mail:SendPending(), false); eq(A.Store:Get(letter.guid), "mail")
    eq(M.bags[0][1], keep); eq(A.Store:Get(keep.guid), "locked"); eq(#M.used, 0)
    eq(A.Operations.sellButton, nil); eq(A.Operations.bankButton, nil); eq(A.Operations.mailButton, nil)
    assert(not A.UI.confirm or not A.UI.confirm:IsShown())
end)

test("unrelated item metadata and bag layout events do not read closed bags", function()
    M.item("Item-Carried", 0, 1)
    A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
    local reads = M.reads
    for i = 1, 10 do
        A.eventFrame:Fire("OnEvent", "ITEM_DATA_LOAD_RESULT", 50000 + i, true)
        A.eventFrame:Fire("OnEvent", "BAG_CONTAINER_UPDATE")
        M.tick(0)
    end
    eq(M.reads, reads)
end)

test("an inventory change takes priority over a pending layout update", function()
    M.item("Item-Loot", 0, 1)
    local reads = M.reads
    A.eventFrame:Fire("OnEvent", "BAG_OPEN", 0)
    for _ = 1, 5 do A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED") end
    A.eventFrame:Fire("OnEvent", "BAG_CONTAINER_UPDATE")
    M.tick(0)
    eq(M.reads - reads, 32)
    assert(A.inventory["Item-Loot"])
end)

test("a partial bag can finish loading from an item data event", function()
    local stack = M.item("Item-Loading", 0, 1, { secretID = M.secret })
    A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
    eq(A.inventory[stack.guid], nil)
    stack.secretID = nil
    A.eventFrame:Fire("OnEvent", "ITEM_DATA_LOAD_RESULT", stack.itemID, true); M.tick(0)
    assert(A.inventory[stack.guid])
end)

test("an idle merchant does not repaint helpers until its tab changes", function()
    MerchantFrame:Show()
    A.eventFrame:Fire("OnEvent", "MERCHANT_SHOW"); M.tick(0)
    A.eventFrame:Fire("OnUpdate", .3)
    local calls, refresh = 0, A.Operations.RefreshButtons
    A.Operations.RefreshButtons = function(ops)
        calls = calls + 1
        return refresh(ops)
    end
    for _ = 1, 10 do A.eventFrame:Fire("OnUpdate", .3) end
    eq(calls, 0)
    MerchantFrame.selectedTab = 2
    A.eventFrame:Fire("OnUpdate", .3)
    A.Operations.RefreshButtons = refresh
    eq(calls, 1)
    eq(A.API:MerchantReady(), false)
end)

test("all marks are mutually exclusive and clearable", function()
    local item = M.item("Item-A", 0, 1)
    for _, state in ipairs({ "locked", "junk", "mail", "disenchant" }) do
        assert(A.Store:Set(A.API:Read(0, 1), state)); eq(A.Store:Get(item.guid), state)
    end
    A.Store:Set(A.API:Read(0, 1), nil); eq(A.Store:Get(item.guid), nil)
end)

test("identical copies have independent marks", function()
    mark("Item-A", 0, 1, "locked")
    M.item("Item-B", 0, 2)
    eq(A.Store:Get("Item-B"), nil)
    mark("Item-C", 0, 3, "junk")
    eq(A.Store:Get("Item-A"), "locked"); eq(A.Store:Get("Item-C"), "junk")
end)

test("delete confirmation returns a Locked cursor item synchronously", function()
    local item = mark("Item-Keep", 0, 1, "locked")
    M.forcePickup(0, 1) -- Simulate a cursor path that bypassed the native hold.
    A.eventFrame:Fire("OnEvent", "DELETE_ITEM_CONFIRM", "Test item", 3, 1, 0, item.guid)
    eq(M.cursor, nil, "destroy guard must return the item before the event finishes")
    eq(M.bags[0][1], item); eq(M.clearCalls, 1)
    eq(A.Store:Get(item.guid), "locked")
end)

test("missing and secret identities never fall back to item IDs", function()
    M.item("Item-A", 0, 1, { secretID = M.secret }); eq(A.API:Read(0, 1), nil)
    local item = M.item("Item-B", 0, 2); item.guid = nil; eq(A.API:Read(0, 2), nil)
    item.guid = M.secret; eq(A.API:Read(0, 2), nil)
end)

test("marks follow GUID across bags, bank, and settings reload", function()
    local item = mark("Item-A", 0, 1, "locked")
    M.bags[0][1] = nil; M.bags[1] = { [4] = item }
    A.Store:RefreshInventory(); eq(A.Store:Get(A.API:Read(1, 4).guid), "locked")
    M.bags[1][4] = nil; M.bags[6] = { [2] = item }; A.bankOpen = true
    A.Store:RefreshInventory(); A.db.theme = "Classic"; A.db.angle = 115
    A.Store:Initialize()
    eq(A.Store:Get(A.API:Read(6, 2).guid), "locked"); eq(A.db.theme, "Classic"); eq(A.db.angle, 115)
    A.bankOpen = false; A.Store:RefreshInventory(); eq(A.char.observed["Item-A"].bag, 6)
end)

test("per-character data stays separate from account preferences", function()
    mark("Item-A", 0, 1, "locked"); A.db.theme = "Minimal"
    local first = BagMarksCharDB
    BagMarksCharDB = nil; A.Store:Initialize()
    eq(A.Store:Get("Item-A"), nil); eq(A.db.theme, "Minimal")
    BagMarksCharDB = first; A.Store:Initialize(); eq(A.Store:Get("Item-A"), "locked")
end)

test("split child is not silently locked and merged destination requires review", function()
    local source = mark("Item-A", 0, 1, "locked", { count = 10 })
    source.count = 6
    M.item("Item-B", 0, 2, { count = 4 })
    A.Store:RefreshInventory()
    eq(A.Store:Get("Item-A"), "locked"); eq(A.Store:Get("Item-B"), nil)
    eq(A.char.review["Item-B"], true)
    A.Store:Set(A.API:Read(0, 2), "junk")
    source.count = 4; M.bags[0][2].count = 6
    A.Store:RefreshInventory()
    eq(A.char.review["Item-B"], true); eq(A.Store:Eligible(A.API:Read(0, 2), "junk"), false)
    A.Store:Set(A.API:Read(0, 2), "junk"); eq(A.char.review["Item-B"], nil)
end)

test("a marked stack keeps its mark when loot or crafting adds to it", function()
    for slot, state in ipairs({ "junk", "mail", "locked", "disenchant" }) do
        mark("Item-" .. state, 0, slot, state, { count = 5, itemID = 200 + slot })
    end
    for slot = 1, 4 do M.bags[0][slot].count = 8 end
    A.Store:RefreshInventory()
    for slot, state in ipairs({ "junk", "mail", "locked", "disenchant" }) do
        eq(A.char.review["Item-" .. state], nil, state); eq(A.Store:Get("Item-" .. state), state)
    end
    assert(A.Store:Eligible(A.API:Read(0, 1), "junk"))
end)

test("a marked stack needs review when another stack of the item merges into it", function()
    local junk = mark("Item-J", 0, 1, "junk", { count = 5 })
    local plain = M.item("Item-P", 0, 2, { count = 4 }); A.Store:RefreshInventory()
    plain.count = 1; junk.count = 8; A.Store:RefreshInventory()
    eq(A.char.review["Item-J"], true)
    A.Store:Set(A.API:Read(0, 1), "junk"); M.bags[0][2] = nil; junk.count = 9; A.Store:RefreshInventory()
    eq(A.char.review["Item-J"], true, "a stack that vanished into it")
    -- Other items moving at the same time do not matter.
    A.Store:Set(A.API:Read(0, 1), "junk"); M.item("Item-Other", 0, 3, { count = 4, itemID = 300 }); A.Store:RefreshInventory()
    M.bags[0][3].count = 2; junk.count = 10; A.Store:RefreshInventory()
    eq(A.char.review["Item-J"], nil)
end)

test("stacks that share a mark keep it when a sort or drag merges them", function()
    for i, state in ipairs({ "junk", "mail", "bank" }) do
        local id = 700 + i
        local target = mark("Item-T" .. i, 0, i, state, { count = 12, itemID = id })
        mark("Item-S" .. i, 1, i, state, { count = 6, itemID = id })
        local last = mark("Item-L" .. i, 1, i + 10, state, { count = 9, itemID = id })
        -- One stack vanishes into the target, which then tops up from another.
        M.bags[1][i] = nil; target.count = 18; A.Store:RefreshInventory()
        eq(A.char.review["Item-T" .. i], nil, state .. " absorbed")
        target.count, last.count = 20, 7; A.Store:RefreshInventory()
        eq(A.char.review["Item-T" .. i], nil, state .. " topped up")
        assert(A.Store:Eligible(A.API:Read(0, i), state), state)
    end
    -- Units carried on the cursor between scans keep the mark of the stack they left.
    local target = mark("Item-CT", 0, 5, "mail", { count = 5, itemID = 710 })
    local source = mark("Item-CS", 0, 6, "mail", { count = 6, itemID = 710 })
    source.count = 3; M.cursor = { item = { guid = "Item-CS", itemID = 710, count = 3 }, bag = 0, slot = 6 }
    A.Store:RefreshInventory()
    M.cursor = nil; target.count = 8; A.Store:RefreshInventory()
    eq(A.char.review["Item-CT"], nil, "carried on the cursor")
end)

test("a merge still needs review when a source was unmarked, changed or marked differently", function()
    local target = mark("Item-T", 0, 1, "junk", { count = 5 })
    local matching = mark("Item-M", 0, 2, "junk", { count = 6 })
    local plain = M.item("Item-P", 0, 3, { count = 4 }); A.Store:RefreshInventory()
    -- An unmarked stack gave units in the same scan as a matching one.
    matching.count, plain.count, target.count = 4, 2, 9; A.Store:RefreshInventory()
    eq(A.char.review["Item-T"], true, "unmarked source")
    -- A matching stack that was waiting for review.
    A.Store:Set(A.API:Read(0, 1), "junk"); A.char.review["Item-M"] = true
    matching.count, target.count = 2, 11; A.Store:RefreshInventory()
    eq(A.char.review["Item-T"], true, "changed source")
    -- A stack with another mark.
    A.Store:Set(A.API:Read(0, 1), "junk"); A.Store:Set(A.API:Read(0, 2), "mail")
    matching.count, target.count = 1, 12; A.Store:RefreshInventory()
    eq(A.char.review["Item-T"], true, "other mark")
    -- During an inbox visit, a matching Mail stack doesn't account for all the units.
    local outgoing = mark("Item-O", 1, 1, "mail", { count = 5, itemID = 300 })
    local other = mark("Item-O2", 1, 2, "mail", { count = 5, itemID = 300 })
    A.mailOpen, A.Mail.received = true, true
    other.count, outgoing.count = 2, 8; A.Store:RefreshInventory()
    A.mailOpen, A.Mail.received = false, nil
    eq(A.char.review["Item-O"], true, "inbox visit")
end)

test("units split onto the cursor in one scan still need review when dropped in a marked stack", function()
    local junk = mark("Item-J", 0, 1, "junk", { count = 5 })
    local plain = M.item("Item-P", 0, 2, { count = 6 }); A.Store:RefreshInventory()
    plain.count = 3; M.cursor = { item = { guid = "Item-P", itemID = 100, count = 3 }, bag = 0, slot = 2 }
    A.Store:RefreshInventory(); eq(A.char.review["Item-J"], nil)
    M.cursor = nil; junk.count = 8; A.Store:RefreshInventory()
    eq(A.char.review["Item-J"], true)
    -- Once the cursor is empty, later loot joins the mark again.
    A.Store:Set(A.API:Read(0, 1), "junk"); junk.count = 9; A.Store:RefreshInventory()
    eq(A.char.review["Item-J"], nil)
end)

test("an outgoing stack needs review when mail taken from the inbox adds to it", function()
    local outgoing = mark("Item-M", 0, 1, "mail", { count = 5 })
    local junk = mark("Item-J", 0, 2, "junk", { count = 5, itemID = 300 })
    A.mailOpen, A.Mail.received = true, true
    outgoing.count, junk.count = 8, 8; A.Store:RefreshInventory()
    A.mailOpen, A.Mail.received = false, nil
    eq(A.char.review["Item-M"], true); eq(A.char.review["Item-J"], nil)
end)

test("units that overflow a full marked stack start a new stack with its mark", function()
    local junk = mark("Item-J", 0, 1, "junk", { count = 18 })
    -- Crafting fills the stack and spills into a new one in the same scan.
    junk.count = 20; local spill = M.item("Item-Spill", 0, 2, { count = 3 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Spill"), "junk"); eq(A.char.review["Item-Spill"], nil)
    assert(A.Store:Eligible(A.API:Read(0, 2), "junk"))
    -- One craft at a time: the next new stack follows the full ones.
    spill.count = 20; A.Store:RefreshInventory()
    M.item("Item-Next", 0, 3, { count = 1 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Next"), "junk")
    -- A Locked overflow is protected at once.
    mark("Item-L", 0, 4, "locked", { count = 20, itemID = 300 })
    M.item("Item-LSpill", 0, 5, { count = 2, itemID = 300 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-LSpill"), "locked"); eq(A.Store.lockedGUIDs["Item-LSpill"], true)
end)

test("a new stack takes no mark unless every earlier stack is full and shares it", function()
    -- A partial marked stack would have taken new units itself.
    mark("Item-Partial", 0, 1, "junk", { count = 12 })
    M.item("Item-A", 0, 2, { count = 3 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-A"), nil)
    -- Mixed marks leave the choice to the player.
    for id = 301, 306 do
        M.item("Item-Mail" .. id, 2, id - 300, { count = 20, itemID = id })
        M.item("Item-Plain" .. id, 2, id - 290, { count = 20, itemID = id })
    end
    A.Store:RefreshInventory()
    for id = 301, 306 do A.Store:Set(A.API:Read(2, id - 300), "mail") end
    for id = 301, 306 do M.item("Item-New" .. id, 2, id - 280, { count = 2, itemID = id }) end
    A.Store:RefreshInventory()
    for id = 301, 306 do eq(A.Store:Get("Item-New" .. id), nil, "mixed marks for item " .. id) end
    -- Each copy of gear is its own stack, so a new copy is not an overflow.
    mark("Item-Sword", 0, 6, "junk", { itemID = 400, maxStack = 1 })
    M.item("Item-Sword2", 0, 7, { itemID = 400, maxStack = 1 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Sword2"), nil)
    -- A stack waiting for review or a paused mark gives no mark.
    mark("Item-R", 0, 8, "junk", { count = 20, itemID = 500 }); A.char.review["Item-R"] = true
    M.item("Item-C", 0, 9, { count = 1, itemID = 500 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-C"), nil)
    mark("Item-D", 0, 10, "disenchant", { count = 20, itemID = 600 }); A.SetFeatureEnabled("disenchant", false)
    M.item("Item-E", 0, 11, { count = 1, itemID = 600 }); A.Store:RefreshInventory()
    A.SetFeatureEnabled("disenchant", true); eq(A.Store:Get("Item-E"), nil)
    -- Full stacks stored in the bank do not count as the stack that overflowed.
    A.bankOpen = true
    M.item("Item-Banked", 6, 1, { count = 20, itemID = 700 }); A.Store:RefreshInventory()
    A.Store:Set(A.API:Find("Item-Banked", true), "junk")
    M.item("Item-F", 0, 12, { count = 1, itemID = 700 }); A.Store:RefreshInventory()
    A.bankOpen = false; eq(A.Store:Get("Item-F"), nil)
    -- A bag that was still loading may hold stacks that are not new.
    mark("Item-G", 0, 13, "junk", { count = 20, itemID = 800 })
    A.char.ruleBaselines.junk = { [1] = true }
    M.item("Item-Loaded", 1, 1, { count = 1, itemID = 800 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Loaded"), nil); eq(A.char.ruleBaselines.junk, nil)
end)

test("an overflow follows item rules, splits, withdrawals and the mailbox", function()
    -- An item rule decides new copies, even when it keeps them unmarked here.
    mark("Item-J", 0, 1, "junk", { count = 20 })
    assert(A.Store:SetRuleMark({ id = 100 }, "locked"))
    M.item("Item-Ruled", 0, 2, { count = 1 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Ruled"), "locked")
    mark("Item-K", 0, 3, "junk", { count = 20, itemID = 300 })
    assert(A.Store:SetRuleMark({ id = 300 }, "mail"))
    assert(A.Store:SetRuleRecipient({ id = 300 }, A.MailRoutes:PlayerAddress()))
    M.item("Item-Kept", 0, 4, { count = 1, itemID = 300 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Kept"), nil)
    -- A split keeps its existing policy: no mark, and review.
    local full = mark("Item-Split", 0, 5, "junk", { count = 20, itemID = 400 })
    full.count = 15; M.item("Item-Child", 0, 6, { count = 5, itemID = 400 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Child"), nil); eq(A.char.review["Item-Child"], true)
    -- Units split from the bank, now or from the cursor earlier, are not new.
    mark("Item-Bagged", 0, 7, "junk", { count = 20, itemID = 500 })
    A.bankOpen = true
    local bank = M.item("Item-Bank", 6, 1, { count = 10, itemID = 500 }); A.Store:RefreshInventory()
    bank.count = 7; M.item("Item-Drawn", 0, 8, { count = 3, itemID = 500 }); A.Store:RefreshInventory()
    eq(A.Store:Get("Item-Drawn"), nil)
    bank.count = 5; M.cursor = { item = { guid = "Item-Bank", itemID = 500, count = 2 }, bag = 6, slot = 1 }
    A.Store:RefreshInventory()
    M.cursor = nil; M.item("Item-Dropped", 0, 9, { count = 2, itemID = 500 }); A.Store:RefreshInventory()
    A.bankOpen = false; eq(A.Store:Get("Item-Dropped"), nil)
    -- Mail taken from the inbox never gains an outgoing mark. Other marks still apply.
    mark("Item-Out", 0, 10, "mail", { count = 20, itemID = 600 })
    mark("Item-Sell", 0, 11, "junk", { count = 20, itemID = 700 })
    A.mailOpen, A.Mail.received = true, true
    M.item("Item-In1", 0, 12, { count = 1, itemID = 600 }); M.item("Item-In2", 0, 13, { count = 1, itemID = 700 })
    A.Store:RefreshInventory()
    A.mailOpen, A.Mail.received = false, nil
    eq(A.Store:Get("Item-In1"), nil); eq(A.Store:Get("Item-In2"), "junk")
end)

test("corrupt current settings and marks are sanitized", function()
    BagMarksDB = { schema = A.schema, theme = "wrong", enabled = "yes", angle = 0/0 }
    BagMarksCharDB = { schema = A.schema, recipient = "  Name|\n  ", observed = "broken",
        marks = { [123] = { state = "locked" }, ["Item-A"] = { state = "locked" }, ["Item-S"] = "locked", ["Item-X"] = { state = "bad" } } }
    A.Store:Initialize()
    eq(A.Store.freshStart, false)
    eq(A.db.theme, "Colorful"); eq(A.db.enabled, true); eq(A.db.angle, 220); eq(A.char.recipient, "Name")
    eq(A.Store:Get("Item-A"), "locked"); eq(A.Store:Get("Item-X"), nil); eq(A.Store:Get("Item-S"), nil); eq(A.char.marks[123], nil)
end)

test("unknown future schema is preserved and disables actions", function()
    BagMarksDB = { schema = 99, future = "keep" }; local original = BagMarksDB
    A.Store:Initialize()
    eq(A.readOnly, true); eq(BagMarksDB, original); eq(BagMarksDB.future, "keep"); eq(A.CanAct(), false)
end)

test("missing modern APIs disable item features without throwing", function()
    local original = C_Item.GetItemGUID
    C_Item.GetItemGUID = nil; A.API:Initialize(); eq(A.API.available, false)
    eq(A.API:Read(0, 1), nil)
    C_Item.GetItemGUID = original; A.API:Initialize()
end)

test("an incomplete quest flag keeps both Junk and Disenchant out of automatic actions", function()
    mark("Item-J", 0, 1, "junk"); mark("Item-D", 0, 2, "disenchant")
    local read = C_Container.GetContainerItemQuestInfo
    C_Container.GetContainerItemQuestInfo = function() return {} end
    local sell = A.Operations:Eligible(A.API:Read(0, 1), "junk")
    local attach = A.Operations:Eligible(A.API:Read(0, 2), "disenchant")
    C_Container.GetContainerItemQuestInfo = read
    eq(sell, false); eq(attach, false)
end)

test("theme changes repaint open bags and disabling icons removes overlays", function()
    mark("Item-A", 0, 1, "locked")
    local button = M.button(0, 1)
    A.Bags:Discover()
    local icon = A.Bags.overlays[button].icon
    eq(icon.color[2], .82)
    A.SetOption("theme", "Minimal"); eq(icon.color[2], .95)
    A.SetOption("theme", "Classic"); eq(icon.color[2], .78)
    A.SetOption("overlays", false); eq(icon:IsShown(), false)
    A.SetOption("overlays", true); eq(icon:IsShown(), true)
end)

test("Ellesmere painter discovers items outside Blizzard container pools", function()
    local eui = M.ellesmere()
    A.Bags:InstallHooks()
    assert(eui.itemOverlayIcons.BagMarks, "BagMarks must register with Ellesmere's item painter")
    local item = M.item("Item-EUI", 0, 1)
    local button = M.ellesmereButton(0, 1)
    local nativeClick = button.scripts.OnClick
    eui.RunItemOverlays(button, { bag = 0, slot = 1, info = { itemID = item.itemID }, itemLink = item.link })
    eq(#M.containers, 0)
    M.shift = true; A.eventFrame:Fire("OnEvent", "MODIFIER_STATE_CHANGED")
    local overlay = assert(A.Bags.overlays[button], "Ellesmere item must get a marking overlay")
    assert(overlay:IsVisible()); eq(overlay:GetParent(), button._textOverlay)
    overlay:Fire("OnClick", "RightButton")
    eq(M.menu.owner, button); M.menu.choices[1].callback()
    eq(A.Store:Get(item.guid), "locked"); assert(overlay.icon:IsShown())
    eq(button.scripts.OnClick, nativeClick); eq(M.nativeClicks, 0)
end)

test("Ellesmere registration handles late loading without replacing other painters", function()
    local eui = M.ellesmere()
    local other = function() end
    eui.itemOverlayIcons.OtherAddon = other
    A.eventFrame:Fire("OnEvent", "ADDON_LOADED", "EllesmereUIBags")
    A.Bags:InstallHooks(); A.Bags:InstallHooks()
    eq(eui.registrations, 1); eq(eui.itemOverlayIcons.OtherAddon, other)
    assert(eui.itemOverlayIcons.BagMarks)
end)

test("Ellesmere copies reused paint data and clears placeholder slots", function()
    local eui = M.ellesmere(); A.Bags:InstallHooks()
    local first = mark("Item-A", 0, 1, "locked")
    local second = mark("Item-B", 0, 2, "mail")
    local one, two = M.ellesmereButton(0, 1), M.ellesmereButton(0, 2)
    local data = { bag = 0, slot = 1, info = { itemID = first.itemID }, itemLink = first.link }
    eui.RunItemOverlays(one, data)
    data.slot, data.itemLink = 2, second.link
    eui.RunItemOverlays(two, data)
    eq(A.Bags:Read(one).guid, "Item-A"); eq(A.Bags:Read(two).guid, "Item-B")
    data.bag, data.slot, data.info = 0, 0, nil
    eui.RunItemOverlays(one, data)
    M.shift = true; A.Bags:Refresh()
    eq(A.Bags:Read(one), nil); eq(A.Bags.overlays[one]:IsShown(), false)
    eq(A.Bags:Read(two).guid, "Item-B"); assert(A.Bags.overlays[two].icon:IsShown())
end)

test("Ellesmere list icons stay on the icon host and inherit scale and visibility", function()
    local eui = M.ellesmere(); A.Bags:InstallHooks()
    eui:SetScale(.8)
    mark("Item-A", 0, 1, "junk")
    local row = M.ellesmereButton(0, 1, true); paintEllesmere(row)
    local overlay = A.Bags.overlays[row]
    eq(overlay:GetEffectiveScale(), row:GetEffectiveScale())
    eq(overlay.icon.point[2], row._textOverlay); eq(overlay.icon:GetWidth(), 12)
    eq(overlay.anchored, row)
    row:SetFrameLevel(50); row._textOverlay:SetFrameLevel(53); paintEllesmere(row)
    assert(overlay:GetFrameLevel() > row._textOverlay:GetFrameLevel())
    eui:Hide(); eq(overlay:IsVisible(), false)
    eui:Show(); assert(overlay:IsVisible())
    row._textOverlay:Hide(); eq(overlay:IsVisible(), false)
end)

test("Ellesmere marks, themes, tooltips and clearing update without a bag repaint", function()
    M.ellesmere(); A.Bags:InstallHooks()
    M.item("Item-A", 0, 1)
    local button = M.ellesmereButton(0, 1); paintEllesmere(button)
    local overlay = A.Bags.overlays[button]
    GameTooltip:SetOwner(button)
    for _, mark in ipairs({ { "locked", "Locked" }, { "junk", "Junk" }, { "mail", "Mail (No recipient set)" },
        { "disenchant", "Disenchant (No disenchanter set)" } }) do
        A.Store:Set(A.Bags:Read(button), mark[1])
        assert(overlay.icon:IsShown())
        GameTooltip:SetBagItem(0, 1); eq(GameTooltip.lines[1], "BagMarks: " .. mark[2])
    end
    A.SetOption("theme", "Minimal"); eq(overlay.icon.color[2], A.Themes.Minimal.disenchant[2])
    A.SetOption("overlays", false); eq(overlay.icon:IsShown(), false)
    A.SetOption("overlays", true); assert(overlay.icon:IsShown())
    A.Store:Set(A.Bags:Read(button), nil); eq(overlay.icon:IsShown(), false)
    GameTooltip:SetBagItem(0, 1); eq(#GameTooltip.lines, 0)
end)

test("Ellesmere honors custom mouse gestures, cycling, mode and cursor drops", function()
    M.ellesmere(); A.Bags:InstallHooks()
    M.item("Item-A", 0, 1); M.item("Item-B", 0, 2)
    local button = M.ellesmereButton(0, 1); paintEllesmere(button)
    local overlay = A.Bags.overlays[button]
    A.SetOption("mouseButton", "Button4"); A.SetOption("modifier", "ALT-SHIFT")
    A.SetOption("markingAction", "cycle")
    M.alt, M.shift = true, true; A.Bags:Refresh()
    assert(contains(overlay.passthrough, "RightButton")); eq(contains(overlay.passthrough, "Button4"), false)
    overlay:Fire("OnClick", "Button4"); eq(A.Store:Get("Item-A"), "locked")
    M.alt, M.shift = false, false; A.ToggleMode()
    overlay:Fire("OnClick", "Button4"); eq(A.Store:Get("Item-A"), "junk")
    A.ToggleMode(); assert(contains(overlay.passthrough, "Button4"))
    eq(A.Store:Get("Item-B"), nil)
    M.alt, M.shift = true, true
    M.cursor = { item = M.bags[0][2], bag = 0, slot = 2 }; A.Bags:Refresh()
    assert(contains(overlay.passthrough, "Button4")); eq(M.nativeClicks, 0)
end)

test("Ellesmere bank and reagent items use their live slot identities", function()
    M.ellesmere(); A.Bags:InstallHooks()
    M.item("Item-Bank", 6, 2); M.item("Item-Reagent", 5, 3)
    local bank, reagent = M.ellesmereButton(6, 2), M.ellesmereButton(5, 3)
    paintEllesmere(bank); paintEllesmere(reagent)
    eq(A.Bags:Read(bank), nil); eq(A.Bags:Read(reagent).guid, "Item-Reagent")
    A.bankOpen = true; paintEllesmere(bank)
    A.Store:Set(A.Bags:Read(bank), "locked"); assert(A.Bags.overlays[bank].icon:IsShown())
    A.bankOpen = false; A.Bags:Refresh()
    eq(A.Bags.overlays[bank]:IsShown(), false)
    eq(A.Store:Get("Item-Bank"), "locked")
end)

test("Ellesmere repaints in combat defer frame creation and resume afterwards", function()
    M.ellesmere(); A.Bags:InstallHooks()
    mark("Item-A", 0, 1, "locked"); M.item("Item-B", 0, 2)
    local one = M.ellesmereButton(0, 1); paintEllesmere(one)
    M.combat = true; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
    local two = M.ellesmereButton(0, 2); paintEllesmere(two)
    eq(A.Bags.overlays[one]:IsShown(), false); eq(A.Bags.overlays[two], nil)
    M.combat = false; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_ENABLED"); M.tick(0)
    assert(A.Bags.overlays[one].icon:IsShown()); assert(A.Bags.overlays[two])
end)

test("Ellesmere rejects stale or unreadable slot metadata", function()
    local eui = M.ellesmere(); A.Bags:InstallHooks()
    M.item("Item-A", 0, 1); M.item("Item-B", 0, 2, { itemID = 200 })
    local button = M.ellesmereButton(0, 1); paintEllesmere(button)
    button.slot = 2
    eq(A.Bags:Read(button), nil)
    paintEllesmere(button); eq(A.Bags:Read(button).guid, "Item-B")
    eui.RunItemOverlays(button, { bag = M.secret, slot = 2, info = { itemID = 200 } })
    eq(A.Bags:Read(button), nil); eq(A.Bags.overlays[button]:IsShown(), false)
    eui.RunItemOverlays(button, { bag = 0, slot = 2, info = M.secret })
    eq(A.Bags:Read(button), nil)
end)

test("Ellesmere grouped clicks choose a GUID even with cycle mode enabled", function()
    M.ellesmere(); A.Bags:InstallHooks()
    M.item("Item-A", 0, 1, { count = 5 }); M.item("Item-B", 0, 2, { count = 7 })
    A.Store:RefreshInventory()
    local button = M.ellesmereButton(0, 1); paintEllesmere(button, 12)
    A.SetOption("markingAction", "cycle"); M.shift = true; A.Bags:Refresh()
    local overlay = A.Bags.overlays[button]
    overlay:Fire("OnClick", "RightButton")
    eq(A.Store:Get("Item-A"), nil); eq(#M.menu.checks, 3)
    eq(M.menu.checks[1].selected(), false); eq(M.menu.checks[2].selected(), false)
    eq(M.menuButton(M.menu, "Lock").enabled(), false)
    M.menu.checks[3].callback(); M.menuButton(M.menu, "Lock").callback()
    eq(A.Store:Get("Item-A"), nil); eq(A.Store:Get("Item-B"), "locked")
    eq(overlay.icon:IsShown(), false, "mixed group must not appear fully Locked")
    GameTooltip:SetOwner(button); GameTooltip:SetBagItem(0, 1)
    assert(GameTooltip.lines[1]:find("Mixed marks")); assert(GameTooltip.lines[3]:find("Locked"))
    overlay:Fire("OnClick", "RightButton"); M.menu.checks[1].callback()
    M.menuButton(M.menu, "Lock").callback(); assert(overlay.icon:IsShown())
    overlay:Fire("OnClick", "RightButton")
    M.menuButton(M.menu, "Backpack, slot 2 (7) - Locked").choices[8].callback()
    eq(overlay.icon:IsShown(), false)
    eq(A.Store:Get("Item-A"), "locked"); eq(A.Store:Get("Item-B"), nil)
end)

test("Ellesmere grouped choices follow moved GUIDs and exclude variants and banks", function()
    M.ellesmere(); A.Bags:InstallHooks()
    local one = M.item("Item-A", 0, 1); M.item("Item-B", 1, 1)
    local variant = M.item("Item-Variant", 0, 2)
    variant.link = "|Hitem:100:variant|h[Variant]|h"
    M.item("Item-Bank", 6, 1); A.bankOpen = true; A.Store:RefreshInventory()
    local button = M.ellesmereButton(0, 1); paintEllesmere(button, 2)
    M.shift = true; A.Bags:Refresh(); A.Bags.overlays[button]:Fire("OnClick", "RightButton")
    eq(#M.menu.checks, 3)
    M.menu.checks[2].callback()
    M.bags[0][3], M.bags[0][1] = one, nil
    M.item("Item-Replacement", 0, 1)
    M.menuButton(M.menu, "Mark as Junk").callback()
    eq(A.Store:Get("Item-A"), "junk"); eq(A.Store:Get("Item-Replacement"), nil)
    eq(A.Store:Get("Item-Variant"), nil); eq(A.Store:Get("Item-Bank"), nil)
end)

test("Ellesmere grouped guards notice a Locked nonrepresentative stack", function()
    M.ellesmere(); A.Bags:InstallHooks()
    M.item("Item-A", 0, 1); mark("Item-B", 0, 2, "locked")
    local button = M.ellesmereButton(0, 1); paintEllesmere(button, 2)
    local overlay = A.Bags.overlays[button]
    A.mailOpen = true; A.Bags:Refresh()
    assert(overlay:IsShown()); eq(contains(overlay.passthrough, "RightButton"), false)
    overlay:Fire("OnClick", "RightButton"); assert(M.messages[#M.messages]:find("Locked stack"))
    A.mailOpen = false; A.Bags:Refresh(); assert(contains(overlay.passthrough, "RightButton"))
    A.Store:Set(A.API:Read(0, 1), "locked"); A.inventory = {}
    A.merchantOpen = true; A.Bags:Refresh()
    eq(contains(overlay.passthrough, "RightButton"), false, "live Locked GUID survives a missing group snapshot")
end)

test("Ellesmere selected marks feed sale and mail helpers without Locked copies", function()
    M.ellesmere(); A.Bags:InstallHooks()
    for i = 1, 3 do M.item("Item-" .. i, 0, i) end
    A.Store:RefreshInventory()
    local button = M.ellesmereButton(0, 1); paintEllesmere(button, 3)
    M.shift = true; A.Bags:Refresh()
    local overlay = A.Bags.overlays[button]
    overlay:Fire("OnClick", "RightButton")
    M.menu.checks[2].callback(); M.menuButton(M.menu, "Mark as Junk").callback()
    overlay:Fire("OnClick", "RightButton")
    M.menu.checks[3].callback(); M.menuButton(M.menu, "Lock").callback()
    overlay:Fire("OnClick", "RightButton")
    M.menu.checks[3].callback(); M.menuButton(M.menu, "Mark for Mail").callback()
    M.shift = false; merchant(); A.Operations:PreviewJunk(); confirm(); M.tick(1)
    eq(#M.sold, 1); eq(M.sold[1], "Item-1")
    A.char.recipient = "Bankalt-Realm"
    A.merchantOpen = false; MerchantFrame:Hide(); mail(); A.Operations:AttachMail(); M.tick(1)
    eq(M.attachments[1].guid, "Item-3"); eq(M.bags[0][2].guid, "Item-2")
    eq(A.Store:Get("Item-2"), "locked")
end)

test("Ellesmere grouped menus scroll and unchanged discovery does not poll GUIDs", function()
    M.ellesmere(); A.Bags:InstallHooks()
    for i = 1, 12 do M.item("Item-" .. i, 0, i) end
    A.Store:RefreshInventory()
    local button = M.ellesmereButton(0, 1); paintEllesmere(button, 12)
    local reads = M.reads
    for _ = 1, 20 do A.Bags:Discover() end
    eq(M.reads, reads)
    M.shift = true; A.Bags:Refresh(); A.Bags.overlays[button]:Fire("OnClick", "RightButton")
    local list = M.menuButton(M.menu, "Individual stacks (12)")
    eq(#list.checks, 12); assert(list.scrollHeight); eq(M.menu.scrollHeight, nil)
    M.menu.checks[1].callback()
    eq(list.checks[12].selected(), true)
    M.menuButton(M.menu, "Mark for Mail").callback()
    eq(A.Store:Get("Item-12"), "mail")
end)

test("an incomplete Ellesmere group waits for its missing stack before selecting all", function()
    M.ellesmere(); A.Bags:InstallHooks()
    M.item("Item-One", 0, 1)
    local second = M.item("Item-Two", 0, 2, { secretID = M.secret })
    local button = M.ellesmereButton(0, 1); paintEllesmere(button, 2)
    M.shift = true; A.Bags:Refresh()
    local overlay = A.Bags.overlays[button]
    overlay:Fire("OnClick", "RightButton")
    eq(M.menu, nil); assert(M.messages[#M.messages]:find("still updating", 1, true))
    second.secretID = nil
    overlay:Fire("OnClick", "RightButton"); eq(#M.menu.checks, 3)
end)

test("a settled single-stack menu avoids full scans and sees pending or combat pickups", function()
    M.item("Item-Individual", 0, 1)
    for i = 2, 32 do M.item("Item-Filler" .. i, 0, i, { itemID = i + 200 }) end
    A.Store:RefreshInventory()
    local button = M.button(0, 1)
    for _, inCombat in ipairs({ false, true }) do
        M.combat = inCombat
        local before = M.reads
        A.UI:ItemMenu(button, A.API:Read(0, 1, true))
        eq(M.reads - before, 1, "only the clicked stack needs to be read")
    end
    M.item("Item-Second", 1, 2)
    A.eventFrame:Fire("OnEvent", "BAG_UPDATE", 1)
    for _, wait in ipairs({ false, true }) do
        if wait then A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0) end
        A.UI:ItemMenu(button, A.API:Read(0, 1, true))
        eq(#M.menuButton(M.menu, "Choose stacks...").checks, 3)
    end
end)

for _, bagUI in ipairs({ "Blizzard", "Ellesmere" }) do
    test(bagUI .. " checkbox menu chooses two of five stacks and forgets its selection", function()
        A.SetOption("rememberItemTypes", true)
        for i = 1, 5 do M.item("Item-Cloth" .. i, 0, i, { itemID = 2589, count = i }) end
        local grouped = bagUI == "Ellesmere"
        local button
        if grouped then
            M.ellesmere(); A.Bags:InstallHooks()
            button = M.ellesmereButton(0, 2); paintEllesmere(button, 15)
        else
            button = M.button(0, 2); A.Bags:Discover()
        end
        M.shift = true; A.Bags:Refresh()
        local function open()
            A.Bags.overlays[button]:Fire("OnClick", "RightButton")
            return grouped and M.menu or M.menuButton(M.menu, "Choose stacks...")
        end
        local picker = open()
        eq(#picker.checks, 6); eq(picker.checks[1].selected(), false)
        eq(picker.checks[3].text, "Backpack, slot 2 (2) - Unmarked")
        eq(picker.checks[3].selected(), not grouped)
        if grouped then picker.checks[3].callback() end
        picker.checks[5].callback()
        M.bags[0][2], M.bags[0][3] = M.bags[0][3], M.bags[0][2]
        M.item("Item-Cloth6", 0, 6, { itemID = 2589, count = 6 })
        M.menuButton(picker, "Mark for Mail").callback()
        for i = 1, 6 do eq(A.Store:Get("Item-Cloth" .. i), (i == 2 or i == 4) and "mail" or nil) end
        eq(A.Rules:IDMark(2589), nil)
        if grouped then paintEllesmere(button, 21) end
        picker = open()
        eq(picker.checks[5].selected(), false); eq(picker.checks[3].selected(), not grouped)
        A.Store:SetRecipient("Tailor-Realm")
        mail(); M.tick(1)
        eq(M.attachments[1].guid, "Item-Cloth2"); eq(M.attachments[2].guid, "Item-Cloth4"); eq(M.attachments[3], nil)
    end)
end

test("Select all toggles eligible stacks and excludes Locked, paused and reviewed copies", function()
    M.item("Item-1", 0, 1); mark("Item-2", 0, 2, "locked"); mark("Item-3", 0, 3, "junk")
    M.item("Item-4", 0, 4); M.item("Item-5", 0, 5)
    A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0)
    A.SetFeatureEnabled("junk", false); A.char.review["Item-4"] = true
    A.UI:ItemMenu(M.button(0, 1), A.API:Read(0, 1))
    local picker = M.menuButton(M.menu, "Choose stacks...")
    eq(#picker.checks, 3)
    eq(M.menuButton(picker, "Backpack, slot 3 (1) - Junk (Feature off)").enabled, false)
    eq(#M.menuButton(picker, "Backpack, slot 4 (1) - Unmarked (Needs review)").choices, 7)
    local all = picker.checks[1]
    all.callback(); eq(all.selected(), true)
    all.callback(); eq(all.selected(), false); eq(M.menuButton(picker, "Mark for Mail").enabled(), false)
    all.callback(); M.menuButton(picker, "Mark for Mail").callback()
    eq(A.Store:Get("Item-1"), "mail"); eq(A.Store:Get("Item-2"), "locked")
    eq(A.char.marks["Item-3"].state, "junk"); eq(A.Store:Get("Item-4"), nil); eq(A.Store:Get("Item-5"), "mail")
end)

test("native bank pool and reused bag buttons read their current coordinates", function()
    mark("Item-A", 6, 2, "mail"); A.bankOpen = true; BankFrame:Show()
    local bankButton = M.button(6, 2, true)
    A.Bags:Discover(); assert(A.Bags.overlays[bankButton].icon:IsShown())
    local bagButton = M.button(0, 1)
    M.item("Item-B", 0, 1); mark("Item-C", 0, 2, "junk")
    A.Bags:Discover(); eq(A.Bags.overlays[bagButton].icon:IsShown(), false)
    bagButton.slot = 2; A.Bags:Discover(); eq(A.Bags.overlays[bagButton].icon:IsShown(), true)
end)

test("modifier and mode capture only intended clicks, with immediate restoration", function()
    M.item("Item-A", 0, 1)
    local button = M.button(0, 1); A.Bags:Discover()
    local overlay = A.Bags.overlays[button]
    eq(overlay:IsShown(), false)
    for _, keys in ipairs({
        { true, false, false }, { false, true, false }, { true, true, false },
        { true, false, true }, { false, true, true }, { true, true, true },
    }) do
        M.alt, M.ctrl, M.shift = unpack(keys)
        A.Bags:Refresh()
        eq(A.Interaction:Matches("RightButton"), false)
        eq(contains(overlay.passthrough, "RightButton"), true)
        overlay:Fire("OnClick", "RightButton"); eq(M.menu, nil)
    end
    M.alt, M.ctrl, M.shift = false, false, true; A.Bags:Refresh()
    eq(contains(overlay.passthrough, "LeftButton"), true); eq(contains(overlay.passthrough, "RightButton"), false)
    M.alt = true; A.Bags:Refresh(); eq(contains(overlay.passthrough, "RightButton"), true)
    M.alt, M.ctrl, M.shift = false, false, false; A.ToggleMode(); eq(contains(overlay.passthrough, "RightButton"), false)
    A.ToggleMode(); eq(contains(overlay.passthrough, "RightButton"), true)
    A.SetOption("modifier", "CTRL"); M.ctrl = true; A.Bags:Refresh()
    eq(contains(overlay.passthrough, "RightButton"), false)
end)

test("the default shortcut leaves a restricted or unavailable cursor to the game", function()
    M.shift = true
    local original = GetCursorInfo
    for _, readCursor in ipairs({ function() return M.secret end, function() error("cursor unavailable") end }) do
        GetCursorInfo = readCursor
        eq(A.Interaction:Matches("RightButton"), false)
        eq(A.Hover:Available(), false)
    end
    GetCursorInfo = original
    eq(A.Interaction:Matches("RightButton"), true)
end)

test("context selection follows GUID instead of a stale menu slot", function()
    local item = M.item("Item-A", 0, 1)
    local button = M.button(0, 1); A.Bags:Discover(); M.shift = true
    local overlay = A.Bags.overlays[button]
    A.Bags:Click(overlay, "RightButton")
    eq(M.menu.owner, button, "menu must survive release of the modifier")
    eq(M.menu.choices[8].selected(), true)
    M.bags[0][2] = item; M.item("Item-B", 0, 1)
    M.menu.choices[1].callback()
    eq(A.Store:Get("Item-A"), "locked"); eq(A.Store:Get("Item-B"), nil)
end)

test("tooltips show only the actual instance and obey the toggle", function()
    mark("Item-A", 0, 1, "locked"); M.item("Item-B", 0, 2)
    local button = M.button(0, 1); A.Bags:Discover(); GameTooltip:SetOwner(button)
    GameTooltip:SetBagItem(0, 1); eq(GameTooltip.lines[1], "BagMarks: Locked")
    button.slot = 2; GameTooltip:SetBagItem(0, 2); eq(#GameTooltip.lines, 0)
    button.slot = 1; A.SetOption("tooltips", false); GameTooltip:SetBagItem(0, 1); eq(#GameTooltip.lines, 0)
end)

test("locked click guards cover merchant, mail, trade and spell targets", function()
    mark("Item-A", 0, 1, "locked")
    local button = M.button(0, 1); A.Bags:Discover(); local overlay = A.Bags.overlays[button]
    eq(contains(overlay.passthrough, "LeftButton"), true)
    for _, context in ipairs({ "merchantOpen", "mailOpen", "tradeOpen" }) do
        A[context] = true; A.Bags:Refresh(); eq(contains(overlay.passthrough, "LeftButton"), false)
        A[context] = false
    end
    M.targeting = true; A.Bags:Refresh(); eq(contains(overlay.passthrough, "RightButton"), false)
    M.targeting = false; A.Bags:Refresh(); eq(contains(overlay.passthrough, "LeftButton"), true)
end)

test("sale requires confirmation and includes only explicit eligible Junk", function()
    merchant()
    mark("Item-L", 0, 1, "locked"); mark("Item-M", 0, 2, "mail"); mark("Item-J", 0, 3, "junk")
    M.item("Item-N", 0, 4)
    A.Operations:PreviewJunk(); eq(#M.sold, 0)
    confirm(); M.tick(1); eq(#M.sold, 1); eq(M.sold[1], "Item-J")
    assert(M.bags[0][1] and M.bags[0][2] and M.bags[0][4])
end)

test("native Sell All Junk click guard covers locked poor-quality items", function()
    merchant(); mark("Item-L", 0, 1, "locked", { quality = 0 })
    A.Operations:RefreshButtons(); eq(A.Operations.nativeJunkGuard:IsShown(), true)
    A.Store:Set(A.API:Read(0, 1), nil); eq(A.Operations.nativeJunkGuard:IsShown(), false)
end)

test("shift and control left clicks retain native linking and preview behavior", function()
    merchant(); mark("Item-L", 0, 1, "locked")
    local button = M.button(0, 1); A.Bags:Discover()
    M.shift = true; A.Bags:Refresh(); eq(contains(A.Bags.overlays[button].passthrough, "LeftButton"), true)
    M.shift = false; M.ctrl = true; A.Bags:Refresh(); eq(contains(A.Bags.overlays[button].passthrough, "LeftButton"), true)
    M.targeting = true; A.Bags:Refresh(); eq(contains(A.Bags.overlays[button].passthrough, "LeftButton"), false)
end)

test("stale sale preview cannot sell an item newly marked Locked", function()
    merchant(); mark("Item-J", 0, 1, "junk"); A.Operations:PreviewJunk()
    A.Store:Set(A.API:Read(0, 1), "locked"); confirm(); M.tick(1)
    eq(#M.sold, 0); eq(A.Operations.job, nil)
end)

test("sale preview follows moved GUID and never sells its replacement", function()
    merchant(); local item = mark("Item-J", 0, 1, "junk"); A.Operations:PreviewJunk()
    M.bags[0][2] = item; M.item("Item-L", 0, 1)
    A.Store:Set(A.API:Read(0, 1), "locked")
    confirm(); M.tick(1); eq(M.sold[1], "Item-J"); eq(M.bags[0][1].guid, "Item-L")
end)

test("stale stack count and price invalidate sales", function()
    merchant(); local item = mark("Item-J", 0, 1, "junk", { count = 4 })
    A.Operations:PreviewJunk(); item.count = 5; confirm(); eq(#M.sold, 0)
    A.Store:Set(A.API:Read(0, 1), "junk"); A.Operations:PreviewJunk()
    item.price = 200; confirm(); eq(#M.sold, 0)
end)

test("junk queue is capped at twelve stacks per confirmation", function()
    merchant()
    for i = 1, 15 do mark("Item-J" .. i, 0, i, "junk") end
    A.Operations:PreviewJunk(); confirm(); M.tick(3)
    eq(#M.sold, 12); assert(M.bags[0][13])
end)

test("junk excludes unsellable, quest, refundable, busy and uncached items", function()
    merchant()
    mark("Item-N", 0, 1, "junk", { itemID = 101, noValue = true })
    mark("Item-Q", 0, 2, "junk", { itemID = 102, quest = true })
    mark("Item-R", 0, 3, "junk", { itemID = 103, refundable = true })
    mark("Item-B", 0, 4, "junk", { itemID = 104, busy = true })
    mark("Item-U", 0, 5, "junk", { itemID = 105, uncached = true })
    A.Operations:PreviewJunk(); eq(A.UI.confirm:IsShown(), false); eq(#M.sold, 0)
end)

test("rejected sale stops on timeout without retrying", function()
    merchant(); mark("Item-J", 0, 1, "junk"); M.rejectSale = true
    A.Operations:PreviewJunk(); confirm(); M.tick(3)
    eq(A.Operations.job, nil); eq(A.Store:Get("Item-J"), "junk"); eq(#M.sold, 0)
end)

test("closing merchant invalidates an old preview", function()
    merchant(); mark("Item-J", 0, 1, "junk"); A.Operations:PreviewJunk()
    local callback = A.UI.confirm.callback
    A.eventFrame:Fire("OnEvent", "MERCHANT_CLOSED"); merchant(); callback(); M.tick(1)
    eq(#M.sold, 0)
end)

test("mail helper attaches only eligible Mail, keeps marks, and fills empty recipient", function()
    mail(); A.char.recipient = "Alt-Realm"
    mark("Item-L", 0, 1, "locked"); mark("Item-J", 0, 2, "junk")
    mark("Item-M", 0, 3, "mail"); mark("Item-B", 0, 4, "mail", { itemID = 102, bound = true })
    mark("Item-A", 0, 5, "mail", { itemID = 103, account = true })
    A.Operations:AttachMail(); M.tick(1)
    eq(M.attachments[1].guid, "Item-M"); eq(M.attachments[2], nil)
    eq(A.Store:Get("Item-M"), "mail"); eq(SendMailNameEditBox:GetText(), "Alt")
    M.bags[0][3] = M.attachments[1]; M.attachments[1] = nil
    A.Store:RefreshInventory(); eq(A.Store:Get("Item-M"), "mail")
end)

test("mail attachment limit preserves existing attachments and remaining marked items", function()
    mail(); SendMailNameEditBox:SetText("Chosen-Realm"); A.char.recipient = "Chosen-Realm"
    for i = 1, 11 do M.attachments[i] = { itemID = 99, count = 1 } end
    mark("Item-A", 0, 1, "mail"); mark("Item-B", 0, 2, "mail")
    A.Operations:AttachMail(); M.tick(1)
    eq(M.attachments[12].guid, "Item-A"); eq(M.bags[0][2].guid, "Item-B")
    eq(SendMailNameEditBox:GetText(), "Chosen-Realm")
end)

test("mail action rejection returns its cursor item and retains the mark", function()
    A.char.recipient = "Bankalt-Realm"
    mail(); mark("Item-M", 0, 1, "mail"); M.rejectMail = true
    A.Operations:AttachMail(); M.tick(1)
    eq(M.cursor, nil); eq(M.bags[0][1].guid, "Item-M"); eq(A.Store:Get("Item-M"), "mail")
end)

test("mail rechecks each queued state and stops before a newly Locked item", function()
    A.char.recipient = "Bankalt-Realm"
    mail(); mark("Item-A", 0, 1, "mail"); mark("Item-B", 0, 2, "mail")
    A.Operations:AttachMail(); A.Store:Set(A.API:Read(0, 2), "locked"); M.tick(1)
    eq(M.attachments[1].guid, "Item-A"); eq(M.attachments[2], nil); eq(M.bags[0][2].guid, "Item-B")
end)

test("helpers refuse a preexisting cursor and merchant buyback tab", function()
    merchant(); mark("Item-J", 0, 1, "junk"); MerchantFrame.selectedTab = 2
    A.Operations:PreviewJunk(); eq(A.UI.confirm:IsShown(), false)
    mail(); M.cursor = { item = {} }; A.Operations:AttachMail(); assert(M.cursor); eq(A.Operations.job, nil)
end)

test("key capture, modifiers, persistence, clear and restore", function()
    A.Bindings:StartCapture(); M.ctrl = true; M.shift = true
    A.Bindings.capture:Fire("OnKeyDown", "LCTRL"); eq(A.Bindings.capture:IsShown(), true)
    A.Bindings.capture:Fire("OnKeyDown", "B")
    eq(M.bindings["CTRL-SHIFT-B"], A.Bindings.action); eq(M.savedBindingSet, 1)
    eq(A.Bindings.capture:IsShown(), false)
    assert(A.Bindings:Apply({})); eq(A.Bindings:Text(), "Unbound")
    assert(A.Bindings:Restore()); eq(M.bindings["CTRL-SHIFT-B"], A.Bindings.action)
end)

test("existing keybindings and override bindings are never overwritten", function()
    assert(A.Bindings:Apply({ "F8" }))
    M.bindings.B = "OPENALLBAGS"
    eq(A.Bindings:Apply({ "B" }), false); eq(M.bindings.B, "OPENALLBAGS"); eq(M.bindings.F8, A.Bindings.action)
    M.overrides = { F9 = "SOME_ACTION" }
    eq(A.Bindings:Apply({ "F9" }), false); eq(M.bindings.F8, A.Bindings.action)
    M.overrides.B = A.Bindings.action
    eq(A.Bindings:Apply({ "B" }), false); eq(M.bindings.B, "OPENALLBAGS")
end)

test("restore refuses a conflicting shortcut or a different binding set", function()
    assert(A.Bindings:Apply({ "F8" })); assert(A.Bindings:Apply({ "F9" }))
    M.bindings.F8 = "SOME_ACTION"; eq(A.Bindings:Restore(), false); eq(M.bindings.F9, A.Bindings.action)
    M.bindingSet = 2; eq(A.Bindings:Restore(), false)
end)

test("failed SetBinding rolls back the previous shortcut", function()
    assert(A.Bindings:Apply({ "F8" })); M.failKey = "F9"
    eq(A.Bindings:Apply({ "F9" }), false); eq(M.bindings.F8, A.Bindings.action)
end)

test("combat stops operations and capture, while settings open and close safely", function()
    merchant(); mark("Item-A", 0, 1, "junk"); mark("Item-B", 0, 2, "junk")
    local button = M.button(0, 2); A.Bags:Discover()
    A.Bindings:StartCapture(); A.mode = true
    A.Operations:PreviewJunk(); confirm(); M.combat = true
    A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED"); M.tick(1)
    eq(#M.sold, 1); eq(A.Operations.job, nil); eq(A.mode, false)
    eq(A.Bindings.capture:IsShown(), false); eq(A.Bags.overlays[button]:IsShown(), false)
    A.Settings:Toggle(); eq(A.Settings.frame:IsShown(), true)
    A.Settings:Toggle(); eq(A.Settings.frame:IsShown(), false)
    eq(A.Bindings:Apply({ "F8" }), false)
    M.combat = false; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_ENABLED"); M.tick(0)
    assert(A.Bags.overlays[button]:IsShown())
end)

test("minimap drag persists radial angle and hide/show is immediate", function()
    local button = A.Minimap.button
    M.cursorX, M.cursorY = 100, 180
    button:Fire("OnDragStart"); A.Minimap.dragFrame:Fire("OnUpdate", .1); button:Fire("OnDragStop")
    eq(math.floor(A.db.angle + .5), 90); A.Store:Initialize(); eq(math.floor(A.db.angle + .5), 90)
    A.SetOption("minimap", false); eq(button:IsShown(), false)
    A.SetOption("minimap", true); eq(button:IsShown(), true)
end)

test("disabled addon and reset preserve marks and existing bindings", function()
    mark("Item-A", 0, 1, "locked"); A.db.theme = "Minimal"; A.Bindings:Apply({ "F8" })
    A.db.modifier, A.db.mouseButton = "ALT", "MiddleButton"
    A.SetOption("enabled", false); eq(A.CanAct(), false)
    A.Slash("reset"); eq(A.db.theme, "Minimal"); eq(A.db.modifier, "ALT")
    assert(A.UI.confirm.body:GetText():find("Default shortcut: Shift + Right Click", 1, true))
    assert(A.UI.confirm.body:GetText():find("Item rules keep their marks but are paused", 1, true))
    confirm()
    eq(A.db.rememberItemTypes, false)
    eq(A.db.theme, "Colorful"); eq(A.Store:Get("Item-A"), "locked"); eq(M.bindings.F8, A.Bindings.action)
    eq(A.db.modifier, "SHIFT"); eq(A.db.mouseButton, "RightButton")
end)

test("idle visible-bag discovery avoids repeated GUID queries", function()
    mark("Item-A", 0, 1, "junk"); M.button(0, 1); A.Bags:Discover()
    local reads = M.reads
    for _ = 1, 10 do A.Bags:Discover() end
    eq(M.reads, reads)
end)

for _, old in ipairs({ { schema = 1 }, { schema = A.schema - 1 }, {} }) do
    test("a save from an earlier version starts fresh, schema " .. tostring(old.schema), function()
        local account = { schema = old.schema, enabled = false, minimap = false, modifier = "SHIFT", theme = "Minimal",
            mailRoutes = { cloth = "Tailor-Realm" }, rules = { ids = { [100] = { mark = "junk" } } } }
        BagMarksDB = account
        BagMarksCharDB = { schema = old.schema, recipient = "Bankalt-Realm", marks = { ["Item-L"] = { state = "locked", itemID = 100 } } }
        M.messages = {}; A.eventFrame:Fire("OnEvent", "ADDON_LOADED", "BagMarks")
        assert(M.messages[1] and M.messages[1]:find("starts fresh", 1, true), M.messages[1])
        eq(A.Store.freshStart, true); eq(A.db.schema, A.schema); eq(A.char.schema, A.schema)
        eq(A.db.enabled, true); eq(A.db.minimap, true); eq(A.db.modifier, A.defaults.modifier); eq(A.db.theme, A.defaults.theme)
        eq(next(A.db.mailRoutes), nil); eq(A.Rules:HasMarks(), false); eq(A.char.recipient, ""); eq(A.Store:Get("Item-L"), nil)
        eq(BagMarksDB, A.db); eq(BagMarksCharDB, A.char)
        -- The next login reads the current save without another notice.
        A.Store:Initialize(); eq(A.Store.freshStart, false)
    end)
end

test("new options persist and invalid input preferences recover safely", function()
    A.db.modifier, A.db.mouseButton, A.db.markingAction, A.db.autoFillRecipient = "ALT-CTRL", "Button5", "cycle", false
    A.Store:Initialize()
    eq(A.db.modifier, "ALT-CTRL"); eq(A.db.mouseButton, "Button5"); eq(A.db.markingAction, "cycle")
    eq(A.db.autoFillRecipient, false)
    A.db.modifier, A.db.mouseButton, A.db.markingAction = "invalid", "invalid", "invalid"
    A.Store:Initialize()
    eq(A.db.modifier, "SHIFT"); eq(A.db.mouseButton, "RightButton"); eq(A.db.markingAction, "menu")
end)

test("upgrading keeps the old shortcut until the player restores just the mouse defaults", function()
    BagMarksDB = { schema = A.schema, modifier = "CTRL-SHIFT", theme = "Minimal",
        mailRoutes = { cloth = "Tailor-Realm" }, autoSellJunk = true }
    A.Store:Initialize()
    mark("Item-Keep", 0, 1, "locked")
    M.bindings.F8 = A.Bindings.action
    A.Settings:OpenPage("Marking")
    eq(A.Settings.modifier:GetText(), "Ctrl + Shift")
    M.shift = true
    eq(A.Interaction:Matches("RightButton"), false)
    M.ctrl = true
    eq(A.Interaction:Matches("RightButton"), true)
    A.SetOption("mouseButton", "Button4"); A.SetOption("markingAction", "cycle")
    local reset = A.Settings.mouseDefaults
    eq(reset:IsEnabled(), true)
    reset:Fire("OnClick")
    eq(reset:IsEnabled(), false)
    eq(A.Settings.interactionHint:GetText(), "Shift + Right Click: Open mark menu")
    M.ctrl = false
    eq(A.Interaction:Matches("RightButton"), true)
    eq(A.Interaction:Matches("LeftButton"), false)
    A.Store:Initialize()
    eq(A.db.modifier, "SHIFT"); eq(A.db.mouseButton, "RightButton"); eq(A.db.markingAction, "menu")
    eq(A.db.theme, "Minimal"); eq(A.db.autoSellJunk, true); eq(A.db.mailRoutes.cloth, "Tailor-Realm")
    eq(A.Store:Get("Item-Keep"), "locked"); eq(M.bindings.F8, A.Bindings.action)
end)

test("a saved Alt shortcut works after a reload", function()
    BagMarksDB = { schema = A.schema, modifier = "ALT", mouseButton = "RightButton", markingAction = "menu" }
    A.Store:Initialize()
    eq(A.db.modifier, "ALT")
    A.Settings:Toggle(); A.Settings:SelectTab("Marking")
    eq(A.Settings.modifier:GetText(), "Alt")
    M.item("Item-A", 0, 1); local button = M.button(0, 1); A.Bags:Discover()
    M.alt = true; A.Bags:Refresh()
    A.Bags.overlays[button]:Fire("OnClick", "RightButton"); eq(M.menu.owner, button)
    eq(A.Interaction:Hint(), "Alt + Right Click: Open mark menu")
end)

test("each mouse button captures only its selected exact modifier chord", function()
    M.item("Item-A", 0, 1)
    local button = M.button(0, 1); A.Bags:Discover()
    local overlay = A.Bags.overlays[button]
    eq(overlay.clicks[1], "AnyUp")
    for _, modifier in ipairs(A.Interaction.modifiers) do
        if modifier[1] ~= "MODE" then
            A.SetOption("modifier", modifier[1])
            M.alt = modifier[1]:find("ALT", 1, true) ~= nil
            M.ctrl = modifier[1]:find("CTRL", 1, true) ~= nil
            M.shift = modifier[1]:find("SHIFT", 1, true) ~= nil
            for _, selected in ipairs(A.Interaction.buttons) do
                A.SetOption("mouseButton", selected[1])
                eq(A.Interaction:Active(), true)
                for _, other in ipairs(A.Interaction.buttons) do
                    eq(contains(overlay.passthrough, other[1]), other[1] ~= selected[1])
                end
                M.menu = nil
                overlay:Fire("OnClick", selected[1])
                assert(M.menu and M.menu.choices[8].selected(), "configured click must open the menu")
            end
        end
    end
    A.SetOption("modifier", "ALT-CTRL"); M.alt, M.ctrl, M.shift = true, true, true
    A.Bags:Refresh(); eq(A.Interaction:Active(), false)
    eq(contains(overlay.passthrough, "Button5"), true)
end)

test("Marking Mode only leaves shortcuts alone until enabled", function()
    M.item("Item-A", 0, 1); local button = M.button(0, 1)
    A.SetOption("modifier", "MODE"); A.SetOption("mouseButton", "MiddleButton")
    eq(A.Interaction:Active(), false)
    M.ctrl = true; eq(A.Interaction:Active(), false)
    M.ctrl = false; A.ToggleMode()
    eq(A.Interaction:Matches("MiddleButton"), true)
    eq(contains(A.Bags.overlays[button].passthrough, "RightButton"), true)
    A.ToggleMode(); eq(A.Interaction:Active(), false)
    eq(contains(A.Bags.overlays[button].passthrough, "MiddleButton"), true)
end)

test("cycling locks first and rotates the selected instance through all marks", function()
    local item = M.item("Item-A", 0, 1)
    M.item("Item-B", 0, 2)
    local button = M.button(0, 1)
    A.SetOption("mouseButton", "Button4"); A.SetOption("markingAction", "cycle")
    M.shift = true; A.Bags:Refresh(); local overlay = A.Bags.overlays[button]
    M.menu = nil
    for _, state in ipairs({ "locked", "junk", "mail", "disenchant", "auction", "bank", "bankAlt", false }) do
        overlay:Fire("OnClick", "Button4")
        eq(A.Store:Get("Item-A"), state or nil); eq(A.Store:Get("Item-B"), nil)
        eq(item.held, nil, "mark cycling must not freeze normal item use")
        local junk = A.Operations:CollectJunk()
        eq(#junk, state == "junk" and 1 or 0, "only the explicit Junk step can enter a sale")
        if state == "junk" then eq(junk[1].guid, "Item-A") end
    end
    eq(M.menu, nil); eq(overlay.icon:IsShown(), false)
end)

test("cycling a changed stack opens a review menu without changing its state", function()
    local item = mark("Item-A", 0, 1, "locked", { count = 5 })
    local other = M.item("Item-B", 0, 2, { count = 2 }); A.Store:RefreshInventory()
    M.bags[0][2] = nil; item.count = other.count + 5; A.Store:RefreshInventory(); eq(A.char.review["Item-A"], true)
    local button = M.button(0, 1)
    A.SetOption("markingAction", "cycle"); M.shift = true; A.Bags:Refresh()
    A.Bags.overlays[button]:Fire("OnClick", "RightButton")
    eq(A.Store:Get("Item-A"), "locked"); eq(A.char.review["Item-A"], true)
    assert(M.menu); M.menu.choices[1].callback(); eq(A.char.review["Item-A"], nil)
end)

test("custom marking buttons do not remove the Locked item guards", function()
    merchant(); mark("Item-A", 0, 1, "locked")
    local button = M.button(0, 1)
    A.SetOption("mouseButton", "MiddleButton"); A.SetOption("markingAction", "cycle")
    A.Bags:Refresh(); local overlay = A.Bags.overlays[button]
    eq(contains(overlay.passthrough, "RightButton"), false)
    eq(contains(overlay.passthrough, "LeftButton"), false)
    overlay:Fire("OnClick", "RightButton"); eq(A.Store:Get("Item-A"), "locked")
    M.shift = true; A.Bags:Refresh()
    eq(contains(overlay.passthrough, "RightButton"), false)
    overlay:Fire("OnClick", "MiddleButton"); eq(A.Store:Get("Item-A"), "junk")
end)

test("marking does not consume the selected drop click when the cursor holds an item", function()
    M.item("Item-A", 0, 1); local button = M.button(0, 1)
    A.SetOption("mouseButton", "LeftButton"); A.SetOption("modifier", "NONE")
    M.cursor = { item = {} }; A.Bags:Refresh()
    eq(A.Interaction:Active(), false)
    eq(contains(A.Bags.overlays[button].passthrough, "LeftButton"), true)
end)

test("tabbed settings expose input choices and cancel hidden key capture", function()
    A.Settings:Toggle(); A.Settings:SelectTab("Marking")
    A.Settings.mouseButton:Fire("OnClick"); M.menu.choices[3].callback()
    eq(A.db.mouseButton, "MiddleButton")
    A.Settings.markingAction:Fire("OnClick"); M.menu.choices[2].callback()
    eq(A.db.markingAction, "cycle")
    A.Settings.modifier:Fire("OnClick"); M.menu.choices[4].callback()
    eq(A.db.modifier, "ALT-CTRL")
    assert(A.Settings.interactionHint:GetText():find("Cycle marks", 1, true))
    A.Bindings:StartCapture(); A.Settings:SelectTab("Appearance")
    eq(A.Bindings.capture:IsShown(), false)
    eq(A.Settings.panels.Marking:IsShown(), false); eq(A.Settings.panels.Appearance:IsShown(), true)
end)

test("recipient fills on opening Send Mail before attaching anything", function()
    A.char.recipient = "Bankalt-Realm"
    A.eventFrame:Fire("OnEvent", "MAIL_SHOW"); M.tick(0)
    eq(SendMailNameEditBox:GetText(), "")
    SendMailNameEditBox.focus = true; SendMailFrame:Show(); M.tick(0)
    eq(SendMailNameEditBox:GetText(), "Bankalt"); eq(SendMailNameEditBox.highlighted, true)
    eq(next(M.attachments), nil)
end)

test("automatic recipient fill preserves an existing name and replies", function()
    A.char.recipient = "Default-Realm"
    A.eventFrame:Fire("OnEvent", "MAIL_SHOW"); SendMailNameEditBox:SetText("Chosen-Realm")
    SendMailFrame:Show(); M.tick(0); eq(SendMailNameEditBox:GetText(), "Chosen-Realm")
    SendMailFrame:Hide(); SendMailNameEditBox:SetText(""); SendMailFrame.sendMode = "reply"
    SendMailFrame:Show(); M.tick(0); eq(SendMailNameEditBox:GetText(), "")
end)

test("recipient typing before deferred autofill and deliberate clearing are respected", function()
    A.char.recipient = "Default-Realm"
    A.eventFrame:Fire("OnEvent", "MAIL_SHOW"); SendMailFrame:Show()
    SendMailNameEditBox:SetText("Manual"); SendMailNameEditBox:Fire("OnTextChanged", true)
    M.tick(0); eq(SendMailNameEditBox:GetText(), "Manual")
    SendMailNameEditBox:SetText(""); SendMailNameEditBox:Fire("OnTextChanged", true)
    SendMailFrame:Hide(); SendMailFrame:Show(); M.tick(0)
    eq(SendMailNameEditBox:GetText(), "")
    mark("Item-M", 0, 1, "mail"); A.Operations:AttachMail(); M.tick(1)
    eq(SendMailNameEditBox:GetText(), ""); eq(M.attachments[1], nil)
end)

test("successful send starts a new default recipient after Blizzard resets the form", function()
    A.char.recipient = "Default-Realm"; mail()
    SendMailNameEditBox:SetText("Manual"); SendMailNameEditBox:Fire("OnTextChanged", true)
    A.eventFrame:Fire("OnEvent", "MAIL_SEND_SUCCESS")
    SendMailNameEditBox:SetText(""); SendMailNameEditBox.focus = true -- Blizzard's event handler may run after ours.
    M.tick(0); eq(SendMailNameEditBox:GetText(), "Default")
    A.eventFrame:Fire("OnEvent", "MAIL_SEND_SUCCESS")
    SendMailNameEditBox:SetText(""); SendMailNameEditBox:Fire("OnTextChanged", true)
    M.tick(0); eq(SendMailNameEditBox:GetText(), "")
end)

test("autofill can be disabled and queued fills cannot outlive the mailbox", function()
    A.char.recipient, A.db.autoFillRecipient = "Default-Realm", false
    A.eventFrame:Fire("OnEvent", "MAIL_SHOW"); SendMailFrame:Show(); M.tick(0)
    eq(SendMailNameEditBox:GetText(), "")
    A.SetOption("autoFillRecipient", true)
    A.eventFrame:Fire("OnEvent", "MAIL_CLOSED"); M.tick(0)
    eq(SendMailNameEditBox:GetText(), "")
    A.eventFrame:Fire("OnEvent", "MAIL_SHOW"); M.tick(0)
    eq(SendMailNameEditBox:GetText(), "Default")
end)

test("changing the default only fills an empty unedited compose field after editing ends", function()
    mail(); A.Settings:Toggle(); A.Settings:SelectTab("Mail")
    local field = A.Settings.recipient
    field.focus = true; field:SetText("Newdefault-Realm"); field:Fire("OnTextChanged", true)
    M.tick(0) -- An earlier OnShow callback must not use a partly edited default.
    eq(SendMailNameEditBox:GetText(), "")
    field:ClearFocus(); M.tick(0); eq(SendMailNameEditBox:GetText(), "Newdefault")
    field.focus = true; field:SetText("Another-Realm"); field:Fire("OnTextChanged", true)
    field:ClearFocus(); M.tick(0); eq(SendMailNameEditBox:GetText(), "Newdefault")
end)

test("sending during an attachment queue does not attach leftovers to the next draft", function()
    mail(); A.char.recipient = "Bankalt-Realm"
    mark("Item-A", 0, 1, "mail"); mark("Item-B", 0, 2, "mail")
    A.Operations:AttachMail(); eq(M.attachments[1].guid, "Item-A")
    A.eventFrame:Fire("OnEvent", "MAIL_SEND_SUCCESS")
    M.attachments = {}; SendMailNameEditBox:SetText(""); M.tick(1)
    eq(A.Operations.job, nil); eq(next(M.attachments), nil)
    eq(M.bags[0][2].guid, "Item-B"); eq(A.Store:Get("Item-B"), "mail")
    eq(SendMailNameEditBox:GetText(), "Bankalt")
end)

test("Ellesmere-style hidden buttons stay hidden through inventory and theme refreshes", function()
    -- EUI tracks the addon's Show/Hide intent separately from its closed flyout.
    local button = A.Minimap.button
    button:Hide(); button:SetAlpha(0)
    local shows, point = button.showCalls, button.point
    for _ = 1, 5 do A.eventFrame:Fire("OnEvent", "BAG_UPDATE_DELAYED"); M.tick(0) end
    A.CycleTheme(); A.ToggleMode()
    eq(button:IsShown(), false); eq(button.showCalls, shows); eq(button.point, point)
    eq(button.mouse, false, "transparent collected button must not cover the menu toggle")
end)

test("collected flyout button keeps its cell, size, and collector update script", function()
    local button = A.Minimap.button
    local flyout = CreateFrame("Frame", nil, UIParent)
    button:SetParent(flyout); button:SetSize(24, 24)
    button:ClearAllPoints(); button:SetPoint("TOPLEFT", flyout, "TOPLEFT", 4, -4)
    button:SetAlpha(1); button:Show()
    local update = function() end
    button:SetScript("OnUpdate", update)
    local point, angle = button.point, A.db.angle
    A.CycleTheme(); button:Fire("OnDragStart"); button:Fire("OnDragStop"); button:Hide()
    eq(button:GetParent(), flyout); eq(button.point, point); eq(button:GetWidth(), 24)
    eq(A.db.angle, angle); eq(button.scripts.OnUpdate, update)
    button:Show(); button:Fire("OnClick", "LeftButton")
    eq(A.Settings.frame:IsShown(), true)
    button:Fire("OnClick", "RightButton"); eq(A.mode, true)
    eq(button.point, point)
    flyout:Hide(); A.Refresh(); eq(button:IsVisible(), false)
end)

test("a collector row that retains Minimap parenting still owns the button layout", function()
    local button = A.Minimap.button
    button:ClearAllPoints(); button:SetPoint("TOPLEFT", Minimap, "BOTTOMLEFT", 40, -4)
    local point, angle = button.point, A.db.angle
    eq(A.Minimap:OwnsPlacement(), false)
    button:Fire("OnDragStart"); A.Refresh(); A.Minimap:Position()
    eq(button.point, point); eq(A.db.angle, angle); eq(A.Minimap.dragging, false)
end)

test("only explicit minimap visibility changes notify a collector", function()
    local button, shows = A.Minimap.button, 0
    hooksecurefunc(button, "Show", function(self)
        shows = shows + 1
        self:SetAlpha(0) -- EUI hides a grouped button on the map until its flyout opens.
    end)
    A.SetOption("minimap", false); A.SetOption("minimap", true)
    eq(shows, 1); eq(button.mouse, false)
    A.Refresh(); A.Refresh(); eq(shows, 1)
    button:SetAlpha(1); eq(button.mouse, true)
end)

test("combat and hide do not clear a collector's OnUpdate handler", function()
    local button = A.Minimap.button
    local update = function() end
    button:SetScript("OnUpdate", update)
    M.combat = true; A.eventFrame:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
    eq(button.scripts.OnUpdate, update)
    button:Hide(); eq(button.scripts.OnUpdate, update)
end)

test("standard AddOns menu callbacks operate even when the minimap button is hidden", function()
    A.SetOption("minimap", false)
    BagMarks_OnAddonCompartmentClick("BagMarks", "LeftButton"); eq(A.Settings.frame:IsShown(), true)
    BagMarks_OnAddonCompartmentClick("BagMarks", "RightButton"); eq(A.mode, true)
    BagMarks_OnAddonCompartmentEnter("BagMarks", UIParent); eq(GameTooltip:GetOwner(), UIParent)
    BagMarks_OnAddonCompartmentLeave(); eq(GameTooltip:IsShown(), false)
    eq(A.Minimap.button:IsShown(), false)
end)

dofile("tests/usable_locked.lua")(M, A, test, eq, mark)
dofile("tests/protection.lua")(M, A, test, eq, mark)
dofile("tests/hold_release.lua")(M, A, test, eq, mark)
dofile("tests/sort_cursor.lua")(M, A, test, eq, mark)
dofile("tests/reusable.lua")(M, A, test, eq, mark)
dofile("tests/mail_context.lua")(M, A, test, eq, mark)
dofile("tests/mail_compose.lua")(M, A, test, eq, mark)
dofile("tests/mail_characters.lua")(M, A, test, eq, mark)
dofile("tests/mail_routes.lua")(M, A, test, eq, mark)
dofile("tests/item_memory.lua")(M, A, test, eq, mark)
dofile("tests/suggestions.lua")(M, A, test, eq, mark)
dofile("tests/stack_selection.lua")(M, A, test, eq, mark)
dofile("tests/features.lua")(M, A, test, eq, mark)
dofile("tests/autosell.lua")(M, A, test, eq, mark)
dofile("tests/reliability.lua")(M, A, test, eq, mark)
dofile("tests/combat_icons.lua")(M, A, test, eq, mark)
dofile("tests/hover.lua")(M, A, test, eq, mark)
dofile("tests/icon_size.lua")(M, A, test, eq, mark)
dofile("tests/diagnostics.lua")(M, A, test, eq, mark)
dofile("tests/rules.lua")(M, A, test, eq, mark)
dofile("tests/auction.lua")(M, A, test, eq, mark)
dofile("tests/backup.lua")(M, A, test, eq, mark)
dofile("tests/quality_rules.lua")(M, A, test, eq, mark)
dofile("tests/keep_check.lua")(M, A, test, eq, mark)
dofile("tests/bank.lua")(M, A, test, eq, mark)
dofile("tests/bank_character.lua")(M, A, test, eq, mark)
dofile("tests/material_rules.lua")(M, A, test, eq, mark)
dofile("tests/priority_rules.lua")(M, A, test, eq, mark)
dofile("tests/profession_materials.lua")(M, A, test, eq, mark)
dofile("tests/guild_bank.lua")(M, A, test, eq, mark)
dofile("tests/bag_addons.lua")(M, A, test, eq, mark)
dofile("tests/bag_windows.lua")(M, A, test, eq, mark)
dofile("tests/stock.lua")(M, A, test, eq, mark)
dofile("tests/insights.lua")(M, A, test, eq, mark)
dofile("tests/inventory_ui.lua")(M, A, test, eq, mark)

print(string.format("%d mocked tests passed under %s. No in-game or taint testing was performed.", passed, _VERSION))
