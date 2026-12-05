-- Item rules can send Mail to the guild bank character set in Mail. Rules
-- save a link to the guild bank, so they follow a change of its name.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function openDraft()
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(3)
    end
    local function field(key)
        for _, edit in ipairs(A.Settings.addressFields) do
            if edit.key == key then return edit end
        end
        error("Missing address field " .. key)
    end
    local token = A.MailRoutes.guildToken

    test("the Mail tab saves a guild bank and a rule's Choose menu offers it", function()
        local s = A.Settings
        s:Toggle(); s:SelectTab("Mail")
        local guild = field("guildBank")
        eq(guild:IsVisible(), true); eq(guild.Instructions:GetText(), "Guild bank character")
        s:OpenItemRoutes(2589)
        s.ruleChoose:Fire("OnClick")
        eq(M.menu.titles[1], "Set a guild bank in Mail to send there")
        s.ruleFrame:Hide()
        guild:SetFocus(); guild:SetText("Vault Keeper"); guild:Fire("OnEnterPressed")
        eq(A.db.mailRoutes.guildBank, "Vault Keeper-Realm")
        s:OpenItemRoutes(2589)
        s.ruleChoose:Fire("OnClick")
        eq(M.menu.choices[1].text, "Guild bank (Vault Keeper)")
        M.menu.choices[1].callback()
        eq(s.ruleRecipient:GetText(), "Guild bank")
        s.ruleSave:Fire("OnClick")
        eq(A.Rules:IDRecipient(2589), token)
        s:OpenItemRoutes(2589); eq(s.ruleRecipient:GetText(), "Guild bank")
        s.ruleSave:Fire("OnClick"); eq(A.Rules:IDRecipient(2589), token)
        s.frame:Hide()
    end)

    test("guild bank rules follow the guild bank's name and wait while none is set", function()
        assert(A.Store:SetRuleRecipient({ text = "Linen" }, "guild bank"))
        eq(A.Rules:IDRecipient(2589), nil)
        local linen = mark("Item-GuildLinen", 0, 1, "mail", { itemID = 2589, class = 7, subclass = 5, name = "Linen Cloth" })
        eq(A.MailRoutes:Resolve(2589, "mail"), nil)
        eq(select(2, A.MailRoutes:Resolve(2589, "mail")), "No guild bank set")
        A.Store:SetMailRoute("bank", "Banker")
        eq(A.MailRoutes:Resolve(2589, "mail"), nil) -- The account default doesn't replace the guild bank.
        A.Store:SetMailRoute("guildBank", "Vault Keeper")
        eq(A.MailRoutes:Tooltip(2589, "mail"), 'Mail to Vault Keeper (Name contains "Linen", guild bank)')
        openDraft()
        eq(SendMailNameEditBox:GetText(), "Vault Keeper"); eq(M.attachments[1], linen)
        A.Mail:Close(); SendMailFrame:Hide(); M.attachments = {}; SendMailNameEditBox:SetText("")
        A.Store:SetMailRoute("guildBank", "New Keeper")
        eq(A.MailRoutes:Resolve(2589, "mail"), "New Keeper-Realm")
        A.Store:Initialize()
        eq(A.Rules:Get(A.Rules:KeyFor({ text = "Linen" })).to, token)
        eq(A.MailRoutes:Resolve(2589, "mail"), "New Keeper-Realm")
    end)

    test("the guild bank character keeps what guild bank rules send", function()
        M.playerName = "Vault Keeper"; event("PLAYER_LOGIN")
        A.Store:SetMailRoute("guildBank", "Vault Keeper")
        assert(A.Store:SetRuleRecipient({ id = 2589 }, token))
        eq(select(2, A.MailRoutes:Resolve(2589, "mail")), "Keep on this character")
    end)

    test("material marking leaves an item alone while its guild bank rule has no guild bank", function()
        M.playerName, M.playerGUID = "Main", "Player-1-Main"
        event("PLAYER_LOGIN"); M.tick(0)
        A.Store:SetMailRoute("cloth", "Tailor"); A.Store:SetMaterialMark("cloth", true)
        assert(A.Store:SetRuleRecipient({ id = 2589 }, token))
        M.item("Item-RuleLinen", 0, 1, { itemID = 2589, class = 7, subclass = 5 })
        eq(A.MailRoutes:ShouldMarkMaterial(2589), false)
        A.Store:SetMailRoute("guildBank", "Vault Keeper")
        eq(A.MailRoutes:ShouldMarkMaterial(2589), true)
    end)
end
