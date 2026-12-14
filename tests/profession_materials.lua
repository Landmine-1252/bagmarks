-- Materials a character's crafting professions use stay with it instead of
-- being marked for Mail, unless an item rule names a recipient.
return function(M, A, test, eq)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end
    -- Skill line IDs from Forever build 1.60.1.70959.
    local leatherworking, tailoring, mining, firstAid = 165, 197, 186, 129
    local fineThread, linen, copperOre = 2321, 2589, 2770
    local function login(professions)
        M.professions = professions
        M.playerName, M.playerGUID = "Main", "Player-1-Main"
        event("PLAYER_LOGIN"); M.tick(0)
        M.bags[0] = {}; bagsChanged()
    end
    -- The first scan after turning on a material records the bags as they are.
    local function route(key, to)
        A.Store:SetMailRoute(key, to)
        A.Store:SetMaterialMark(key, true)
        bagsChanged()
    end
    local function loot(slot, itemID, subclass)
        local item = M.item("Item-Loot" .. slot, 0, slot, { itemID = itemID, class = 7, subclass = subclass })
        bagsChanged()
        return item
    end

    test("a leatherworker keeps Fine Thread but still mails Linen to the tailor", function()
        login({ leatherworking, mining })
        route("cloth", "Tailor")
        local thread = loot(1, fineThread, 5)
        local cloth = loot(2, linen, 5)
        eq(A.Store:Get(thread.guid), nil); eq(A.Store:Get(cloth.guid), "mail")
        eq(A.MailRoutes:UsedBy(fineThread), "Leatherworking"); eq(A.MailRoutes:UsedBy(linen), nil)
        A.Settings:OpenRuleCheck(tostring(fineThread))
        assert(A.Settings.checkResult:GetText():find("This character's Leatherworking uses this material.", 1, true))
        A.Settings.checkFrame:Hide()
        assert(A.Diagnostics:Report():find("keepProfessionMaterials=true; professions=Leatherworking", 1, true))
    end)

    test("with two crafting professions, the first alphabetically is named", function()
        login({ tailoring, leatherworking })
        eq(A.MailRoutes:UsedBy(fineThread), "Leatherworking"); eq(A.MailRoutes:UsedBy(linen), "Tailoring")
    end)

    test("an item rule recipient still sends a material the character uses", function()
        login({ leatherworking })
        route("cloth", "Tailor")
        assert(A.Store:SetRuleRecipient({ id = fineThread }, "Tailor"))
        local thread = loot(1, fineThread, 5)
        eq(A.Store:Get(thread.guid), "mail")
        eq(A.MailRoutes:Resolve(fineThread, "mail"), "Tailor-Realm")
    end)

    test("an item rule mark still marks a material the character uses", function()
        login({ leatherworking })
        route("cloth", "Tailor")
        assert(A.Store:SetRuleMark({ id = fineThread }, "mail"))
        local thread = loot(1, fineThread, 5)
        eq(A.Store:Get(thread.guid), "mail")
    end)

    test("turning the setting off marks every routed material again", function()
        login({ leatherworking })
        route("cloth", "Tailor")
        A.Settings:Toggle(); A.Settings:SelectTab("Mail")
        local check = A.Settings.checks.keepProfessionMaterials
        eq(check:GetChecked(), true); check:SetChecked(false); check:Fire("OnClick")
        A.Settings.frame:Hide()
        eq(A.db.keepProfessionMaterials, false)
        local thread = loot(1, fineThread, 5)
        eq(A.Store:Get(thread.guid), "mail")
    end)

    test("First Aid and Mining don't keep materials", function()
        login({ mining, nil, firstAid })
        eq(next(A.char.professions), nil)
        route("cloth", "Tailor"); route("metal", "Smith")
        local thread = loot(1, fineThread, 5)
        local ore = loot(2, copperOre, 7)
        eq(A.Store:Get(thread.guid), "mail"); eq(A.Store:Get(ore.guid), "mail")
    end)

    test("professions are saved, kept while unreadable, and follow changes", function()
        login({ leatherworking })
        M.professionInfoMissing = true
        event("SKILL_LINES_CHANGED")
        eq(A.char.professions[leatherworking], true)
        A.Store:Initialize()
        eq(A.char.professions[leatherworking], true)
        local getProfessions = GetProfessions
        GetProfessions = function() return M.secret end
        event("SKILL_LINES_CHANGED")
        GetProfessions = getProfessions
        eq(A.char.professions[leatherworking], true)
        BagMarksCharDB.professions = { [leatherworking] = true, [firstAid] = true, [999] = true, bad = "yes" }
        A.Store:Initialize()
        eq(A.char.professions[leatherworking], true); eq(A.char.professions[firstAid], nil)
        eq(A.char.professions[999], nil); eq(A.char.professions.bad, nil)
        M.professionInfoMissing = nil
        M.professions = { tailoring }
        event("SKILL_LINES_CHANGED")
        eq(A.char.professions[leatherworking], nil); eq(A.char.professions[tailoring], true)
        M.professions = {}
        event("SKILL_LINES_CHANGED")
        eq(next(A.char.professions), nil)
    end)
end
