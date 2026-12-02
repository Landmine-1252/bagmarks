-- Backups: export and import of account settings, item rules and mail
-- recipients through the Backup page, and rejection of damaged text.
return function(M, A, test, eq)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end
    local saves = {}
    local function login(playerName, fresh)
        if not M.playerGUID then saves = {} else saves[M.playerName] = BagMarksCharDB end
        local account = not fresh and BagMarksDB or nil
        M.reset(A)
        M.playerName, M.playerGUID = playerName, "Player-1-" .. playerName
        BagMarksDB, BagMarksCharDB = account, not fresh and saves[playerName] or nil
        A.Store:Initialize()
        event("PLAYER_LOGIN"); M.tick(0)
        M.bags[0] = M.bags[0] or {}; bagsChanged()
    end
    local function page()
        local s = A.Settings
        s:SelectTab("Backup")
        s.frame:Show()
        return s
    end
    local function paste(text)
        local s = page()
        s.backupText:SetText(text)
        s.backupImport:Fire("OnClick")
        return s
    end
    local function export()
        local s = page()
        s.backupExport:Fire("OnClick")
        return s.backupText:GetText()
    end
    local function configure()
        A.SetOption("theme", A.themeOrder[2]); A.SetOption("modifier", "ALT"); A.SetOption("autoSellJunk", true)
        A.SetOption("iconPosition", "BOTTOMLEFT"); A.db.angle = 123.456
        A.SetFeatureEnabled("auction", false)
        assert(A.Store:SetRuleMark({ id = 2589 }, "junk"))
        assert(A.Store:SetRuleMark({ text = 'Scroll "of" \\ Ünity' }, "locked"))
        assert(A.Store:SetRuleRecipient({ text = "Linen" }, "Tailor"))
        assert(A.Store:SetRuleMark({ id = 6948 }, "locked", "character"))
        assert(A.Store:SetMailRoute("cloth", "Clothier"))
        A.SetOption("recipient", "Banker")
        A.Store:SetAutoMarkMaterials(true)
    end

    test("export and import restore settings, rules and recipients exactly", function()
        login("Main")
        configure()
        local text = export()
        eq(text:sub(1, 11), "BagMarks:1:")
        eq(A.Settings.backupText:HasFocus(), true); eq(A.Settings.backupText.highlighted, true)
        eq(export(), text, "the same settings give the same text")
        login("Main", true)
        eq(A.db.theme, "Colorful"); eq(A.db.rules.ids[2589], nil)
        local s = paste(text)
        assert(A.UI.confirm:IsShown(), "import asks first")
        local summary = A.UI.confirm.body:GetText()
        assert(summary:find("3 item rules for all characters, 1 rule for this character and 2 mail recipients.", 1, true), summary)
        A.UI.confirm.accept:Fire("OnClick")
        eq(s.backupStatus:GetText(), "Backup imported."); eq(s.backupText:GetText(), "")
        assert(BagMarksDB == A.db and BagMarksDB.rules.ids[2589], "the import is saved")
        eq(A.db.theme, A.themeOrder[2]); eq(A.db.modifier, "ALT"); eq(A.db.autoSellJunk, true)
        eq(A.db.iconPosition, "BOTTOMLEFT"); eq(A.db.angle, 123.456)
        eq(A.IsFeatureEnabled("auction"), false); eq(A.IsFeatureEnabled("junk"), true)
        eq(A.Rules:IDMark(2589), "junk"); eq(A.Rules:IDMark(6948, "character"), "locked")
        eq(A.db.rules.names['scroll "of" \\ Ünity'].text, 'Scroll "of" \\ Ünity')
        eq(A.db.rules.names.linen.to, "Tailor-Realm"); eq(A.db.mailRoutes.cloth, "Clothier-Realm")
        eq(A.char.recipient, "Banker"); eq(A.char.autoMarkMaterials, true)
        eq(export(), text, "an imported backup exports unchanged")
    end)

    test("another character keeps its own mail preferences and marks only new pickups", function()
        login("Main")
        configure()
        local text = export()
        login("Alt", true)
        A.SetOption("recipient", "Mule")
        local old = M.item("Item-OldLinen", 0, 1, { itemID = 2589, name = "Linen Cloth" })
        local locked = M.item("Item-Locked", 0, 2, { itemID = 4306, name = "Silk Cloth" })
        bagsChanged()
        assert(A.Store:Set(A.API:Read(0, 2), "locked"))
        A.db.knownCharacters["Friend-Realm"] = true
        M.bags[1] = {}; bagsChanged()
        M.loadingBags[1] = true
        local loading = M.item("Item-LoadingLinen", 1, 1, { itemID = 2589, name = "Linen Cloth" })
        bagsChanged()
        paste(text)
        assert(A.UI.confirm.body:GetText():find("This character keeps its own default recipient", 1, true))
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.char.recipient, "Mule"); eq(A.char.autoMarkMaterials, false)
        eq(A.db.characterRules["Player-1-Main"].ids[6948].mark, "locked")
        eq(A.Rules:IDMark(6948, "character"), nil, "Main's character rules stay Main's")
        eq(A.db.knownCharacters["Main-Realm"], true); eq(A.db.knownCharacters["Alt-Realm"], true)
        eq(A.db.knownCharacters["Friend-Realm"], true, "characters this account knew stay known")
        bagsChanged()
        M.loadingBags[1] = nil; bagsChanged()
        eq(A.Store:Get(old.guid), nil, "a stack already in the bags is not marked by an imported rule")
        eq(A.Store:Get(loading.guid), nil, "nor is one in a bag that was still loading")
        eq(A.Store:Get(locked.guid), "locked", "marks are kept")
        local fresh = M.item("Item-NewLinen", 0, 3, { itemID = 2589, name = "Linen Cloth" })
        bagsChanged()
        eq(A.Store:Get(fresh.guid), "junk")
    end)

    test("cancelling an import or importing in combat changes nothing", function()
        login("Main")
        A.Store:SetRuleMark({ id = 2589 }, "junk")
        local text = export()
        A.Store:SetRuleMark({ id = 2589 }, "locked")
        paste(text)
        A.UI.confirm.cancel:Fire("OnClick")
        eq(A.Rules:IDMark(2589), "locked")
        M.combat = true
        local s = paste(text)
        eq(A.UI.confirm:IsShown(), false)
        eq(s.backupStatus:GetText(), "You can import a backup after combat.")
        eq(A.Store:Import(A.Backup:Read(text)), false)
        M.combat = false
        paste(text)
        M.combat = true
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.Rules:IDMark(2589), "locked", "combat that starts during the confirmation blocks the import")
        eq(s.backupStatus:GetText(), "You can import a backup after combat.")
    end)

    test("damaged, foreign and newer backups are rejected with a reason", function()
        login("Main")
        A.Store:SetRuleMark({ id = 2589 }, "junk")
        local text = export()
        local body = text:sub(12)
        local function rejected(input, reason)
            local s = paste(input)
            eq(A.UI.confirm and A.UI.confirm:IsShown() or false, false, input:sub(1, 40))
            assert(s.backupStatus:GetText():find(reason, 1, true), s.backupStatus:GetText())
        end
        rejected("   ", "Paste a BagMarks backup")
        rejected("hello", "not a BagMarks backup")
        rejected(text:sub(1, -2), "incomplete or damaged")
        rejected(text .. "}", "incomplete or damaged")
        rejected(text .. ",1", "incomplete or damaged")
        rejected("BagMarks:1:{\"account\":os.exit(1),\"schema\":11}", "incomplete or damaged")
        rejected("BagMarks:1:" .. string.rep("{1:", 300) .. "1" .. string.rep("}", 300), "incomplete or damaged")
        rejected("BagMarks:1:{\"account\":{},\"schema\":11,\"schema\":11}", "incomplete or damaged")
        rejected("BagMarks:1:\"text\"", "incomplete or damaged")
        rejected("BagMarks:2:" .. body, "newer version")
        rejected("BagMarks:1:" .. body:gsub('"schema":11', '"schema":12'), "newer version")
        rejected("BagMarks:1:" .. body:gsub('"schema":11', '"schema":10'), "earlier version")
        eq(A.Rules:IDMark(2589), "junk")
        -- Line breaks added by a text editor or chat window are ignored.
        local wrapped = text:gsub("(" .. string.rep(".", 30) .. ")", "%1\r\n")
        paste("\n  " .. wrapped .. "  \n")
        assert(A.UI.confirm:IsShown(), "a wrapped backup still imports")
        A.UI.confirm.cancel:Fire("OnClick")
    end)

    test("imported values are checked like a save", function()
        login("Main")
        local text = A.Backup.prefix .. "1:" .. A.Backup.Encode({ schema = A.schema, account = {
            theme = "Bogus", modifier = "HYPER", enabled = "yes", angle = 725, features = { junk = false },
            mailRoutes = { cloth = "Tailor|cffff0000", nowhere = "Someone" },
            rules = { ids = { [2589] = { mark = "explode" }, [-4] = { mark = "junk" }, [6948] = { mark = "locked", to = "" } },
                names = { { text = "  Linen  ", mark = "mail" }, { text = "***", mark = "junk" } } },
            characterRules = { ["Player-1-Main"] = { ids = { [1] = { mark = "junk" } } }, Hacker = { ids = { [2] = { mark = "junk" } } } },
        } })
        paste(text)
        A.UI.confirm.accept:Fire("OnClick")
        eq(A.db.theme, A.defaults.theme); eq(A.db.modifier, A.defaults.modifier); eq(A.db.enabled, true)
        eq(A.db.angle, 5); eq(A.IsFeatureEnabled("junk"), false); eq(A.IsFeatureEnabled("mail"), true)
        eq(A.db.mailRoutes.cloth, "Tailorcffff0000"); eq(A.db.mailRoutes.nowhere, nil)
        eq(A.db.rules.ids[2589], nil); eq(A.db.rules.ids[-4], nil); eq(A.db.rules.ids[6948].mark, "locked")
        eq(A.db.rules.names.linen.text, "Linen"); eq(A.db.rules.names["***"], nil)
        eq(A.Rules:IDMark(1, "character"), "junk"); eq(A.db.characterRules.Hacker, nil)
    end)

    test("strings survive encoding, and the page and slash command follow read-only state", function()
        local value = { 'quote " slash \\ pipe | bell \7 newline \n', 1.5, -2, 1e300, true, false, { [3] = "x", y = {} } }
        local decoded = A.Backup.Decode(A.Backup.Encode(value))
        for i = 1, 6 do eq(decoded[i], value[i]) end
        eq(decoded[7][3], "x"); eq(type(decoded[7].y), "table")
        assert(not A.Backup.Encode(value):find("[%c|]"), "encoded text has no control characters or pipes")
        login("Main")
        A.Settings.frame:Hide()
        A.Slash("backup")
        eq(A.Settings.frame:IsShown(), true); eq(A.Settings.selectedTab, "Backup")
        eq(A.Settings.backupImport:IsEnabled(), true)
        A.readOnly = true
        A.Settings:Refresh()
        eq(A.Settings.backupExport:IsEnabled(), false); eq(A.Settings.backupImport:IsEnabled(), false)
        eq(A.Backup:Export(), nil)
        A.readOnly = false
    end)
end
