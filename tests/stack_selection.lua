return function(M, A, test, eq)
    local function cloth(n, bag, slot)
        return M.item("Item-Cloth" .. n, bag or 0, slot or n, { itemID = 2589, count = 10 + n, class = 7, subclass = 5 })
    end
    local function capture(bag, slot)
        local rows = {}
        for _, item in ipairs(A.API:MatchingStacks(A.API:Read(bag, slot), true)) do
            rows[#rows + 1] = A.Store:CaptureStack(item)
        end
        return rows
    end

    test("two of five cloth stacks follow a sort and alone attach after a sixth arrives", function()
        for i = 1, 5 do cloth(i) end
        local rows = capture(0, 2)
        eq(#rows, 5)
        M.bags[0][2], M.bags[0][3] = M.bags[0][3], M.bags[0][2]
        cloth(6)
        local scans, refreshes = 0, 0
        local scan, refresh = A.API.Scan, A.Refresh
        A.API.Scan = function(...) scans = scans + 1; return scan(...) end
        A.Refresh = function(...) refreshes = refreshes + 1; return refresh(...) end
        local applied = A.Store:SetStacks({ rows[2], rows[4] }, "mail")
        A.API.Scan, A.Refresh = scan, refresh
        eq(applied, true); eq(scans, 1); eq(refreshes, 1)
        eq(A.char.itemRules[2589], nil)
        A.Store:SetRecipient("Tailor-Realm")
        A.eventFrame:Fire("OnEvent", "MAIL_SHOW"); SendMailFrame:Show(); M.tick(1)
        eq(M.attachments[1].guid, rows[2].guid); eq(M.attachments[2].guid, rows[4].guid)
        eq(M.attachments[3], nil)
        for _, i in ipairs({ 1, 3, 5, 6 }) do eq(A.Store:Get("Item-Cloth" .. i), nil) end
    end)

    test("matching stacks exclude other variants and each bank tab has a separate scope", function()
        A.bankOpen = true
        cloth(1, 1, 3); cloth(2, 0, 2)
        cloth(3, 0, 1).link = "|Hitem:2589:1|h[Variant]|h"
        cloth(4, 6, 2); cloth(5, 6, 4); cloth(6, 15, 1)
        local carried = capture(1, 3)
        eq(#carried, 2); eq(carried[1].guid, "Item-Cloth2"); eq(carried[2].guid, "Item-Cloth1")
        local bank = capture(6, 4)
        eq(#bank, 2); eq(bank[1].guid, "Item-Cloth4"); eq(bank[2].guid, "Item-Cloth5")
        eq(#capture(15, 1), 1)
        assert(A.Store:SetStacks(bank, "locked"))
        eq(A.Store:Get("Item-Cloth4"), "locked"); eq(A.Store:Get("Item-Cloth6"), nil)
        eq(A.Store:Get("Item-Cloth1"), nil)
    end)

    for _, change in ipairs({
        { "split", function() M.bags[0][2].count = 6; cloth(3).count = 6 end },
        { "merge", function() M.bags[0][1].count = 23; M.bags[0][2] = nil end },
        { "slot replacement", function() cloth(3, 0, 2) end },
        { "bank move", function() A.bankOpen = true; M.bags[6] = { M.bags[0][2] }; M.bags[0][2] = nil end },
        { "item variation", function() M.bags[0][2].link = "|Hitem:2589:5|h[Variant]|h" end },
        { "changed mark", function() A.Store:Set(A.API:Read(0, 2), "locked") end },
        { "pending review", function() A.char.review["Item-Cloth2"] = true end },
    }) do
        test("captured selection is invalid after " .. change[1], function()
            cloth(1); cloth(2)
            local selected = capture(0, 1)
            change[2]()
            local applied, reason = A.Store:SetStacks(selected, "mail")
            eq(applied, false); assert(reason:find("Review", 1, true))
            eq(A.Store:Get("Item-Cloth1"), nil)
            eq(A.Store:Get("Item-Cloth3"), nil)
        end)
    end

    test("locked, paused, busy and unreviewed stacks explain their exclusion", function()
        for i = 1, 5 do cloth(i) end
        A.Store:Set(A.API:Read(0, 2), "locked")
        A.Store:Set(A.API:Read(0, 3), "junk")
        A.SetFeatureEnabled("junk", false)
        M.bags[0][4].busy = true
        A.char.review["Item-Cloth5"] = true
        local rows = capture(0, 1)
        eq(rows[1].blocked, nil); eq(rows[2].blocked, "Locked"); eq(rows[3].blocked, "Feature off")
        eq(rows[4].blocked, "Busy"); eq(rows[5].blocked, "Needs review")
        eq(A.Store:SetStacks(rows, "mail"), false); eq(A.Store:Get("Item-Cloth1"), nil)
        eq(A.char.marks["Item-Cloth3"].state, "junk")
    end)

    test("current stack changes and clearing coexist with an existing item rule", function()
        cloth(1); cloth(2); cloth(3)
        A.Store:SetTypeRule(2589, "disenchant")
        local rows = capture(0, 1)
        assert(A.Store:SetStacks({ rows[1], rows[2] }, "mail"))
        cloth(4)
        A.Store:RefreshInventory()
        local current = capture(0, 1)
        assert(A.Store:SetStacks({ current[1], current[2] }, nil))
        eq(A.char.itemRules[2589], "disenchant")
        eq(A.Store:Get("Item-Cloth1"), nil); eq(A.Store:Get("Item-Cloth3"), nil)
        eq(A.Store:Get("Item-Cloth4"), "disenchant")
    end)
end
