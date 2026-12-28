-- Player Bank deposits in this character's own bank. Bank Character mails
-- stacks to another character. The two must never be confused.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function field(key)
        for _, edit in ipairs(A.Settings.addressFields) do
            if edit.key == key then return edit end
        end
        error("Missing address field " .. key)
    end

    test("Player Bank and Bank Character have distinct names, icons and colors in every theme", function()
        eq(A.states.bank, "Player Bank"); eq(A.states.bankAlt, "Bank Character")
        local own, alt = UIParent:CreateTexture(), UIParent:CreateTexture()
        for _, theme in ipairs(A.themeOrder) do
            A.PaintIcon(own, "bank", theme); A.PaintIcon(alt, "bankAlt", theme)
            local palette, difference = A.Themes[theme], 0
            for channel = 1, 3 do difference = difference + math.abs(own.color[channel] - alt.color[channel]) end
            assert(palette.texture or own.texture ~= alt.texture, theme)
            assert(difference > .1, theme)
        end
        local stack = mark("Item-Store", 0, 1, "bankAlt")
        local button = M.button(0, 1); A.Bags:Discover()
        GameTooltip:SetOwner(button); GameTooltip:SetBagItem(0, 1)
        eq(GameTooltip.lines[1], "BagMarks: Bank Character (No bank character set)")
        A.Store:SetMailRoute("bankCharacter", "Keeper")
        GameTooltip:SetBagItem(0, 1); eq(GameTooltip.lines[1], "BagMarks: Bank Character (Mail to Keeper)")
        A.UI:ItemMenu(button, A.API:Read(0, 1))
        eq(M.menu.choices[6].text, "Mark for Player Bank (deposit)"); eq(M.menu.choices[6].selected(), false)
        eq(M.menu.choices[7].text, "Mark for Bank Character (mail)"); eq(M.menu.choices[7].selected(), true)
        M.menu.choices[6].callback(); eq(A.Store:Get(stack.guid), "bank")
    end)

    test("the bank takes only Player Bank stacks and mail takes only Bank Character stacks", function()
        A.Store:SetMailRoute("bank", "Default"); A.Store:SetMailRoute("bankCharacter", "Keeper")
        local own = mark("Item-Own", 0, 1, "bank", { itemID = 100 })
        local alt = mark("Item-Alt", 0, 2, "bankAlt", { itemID = 101 })
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(1)
        eq(SendMailNameEditBox:GetText(), "Keeper"); eq(M.attachments[1], alt); eq(M.attachments[2], nil)
        eq(A.Store:Get(own.guid), "bank")
        A.Mail:Close(); SendMailFrame:Hide(); M.attachments = {}; SendMailNameEditBox:SetText("")
        event("MAIL_CLOSED"); alt.busy, alt.locked = nil, nil
        local entries = A.Operations:CollectBank()
        eq(#entries, 1); eq(entries[1].guid, own.guid)
    end)

    test("without a bank character, its stacks stay in the bags instead of using the default recipient", function()
        A.Store:SetMailRoute("bank", "Default"); A.Store:SetRecipient("Override")
        mark("Item-Alt", 0, 1, "bankAlt")
        eq(A.MailRoutes:Resolve(100, "bankAlt"), nil)
        eq(#A.Operations:CollectMail(), 0); eq(#A.Operations:CollectBank(), 0)
    end)

    test("the Mail tab saves a bank character even when only that mark is on", function()
        for _, state in ipairs(A.markOrder) do A.SetFeatureEnabled(state, state == "bankAlt") end
        eq(A.Mail:Available(), false)
        local s = A.Settings; s:Toggle(); s:SelectTab("Mail")
        local keeper = field("bankCharacter")
        eq(keeper:IsVisible(), true); eq(s.auctionRow:IsVisible(), false); eq(s.guildRow:IsVisible(), false)
        keeper:SetFocus(); keeper:SetText("Keeper"); keeper:Fire("OnEnterPressed")
        eq(A.db.mailRoutes.bankCharacter, "Keeper-Realm"); eq(A.Mail:Available(), true)
        s.frame:Hide()
        A.Store:Initialize(); eq(A.db.mailRoutes.bankCharacter, "Keeper-Realm")
        A.SetFeatureEnabled("bankAlt", false); eq(A.MailFeaturesEnabled(), false)
    end)

    test("the Mail page fits every specialist row and the mailbox options in the window", function()
        local s = A.Settings; s:Toggle(); s:SelectTab("Mail")
        local function y(frame) local point = { frame:GetPoint() }; return point[#point] end
        local bottom = y(s.panels.Mail) + y(s.mailMain) + y(s.mailboxOptions) - s.mailboxOptions:GetHeight()
        assert(bottom > -s.frame:GetHeight() + 9, "mailbox options leave the window at " .. bottom)
        s.frame:Hide()
    end)

    test("Bank Character stacks are held at a merchant", function()
        local stack = mark("Item-Alt", 0, 1, "bankAlt", { quality = 0 })
        A.SetOption("autoSellJunk", true)
        MerchantFrame:Show(); MerchantFrame.selectedTab = 1; event("MERCHANT_SHOW"); M.tick(1)
        eq(stack.held, true); eq(#M.sold, 0)
    end)

    test("a 2.0.0 save keeps its Bank marks and rules and gains the new mark", function()
        local stack = mark("Item-Old", 0, 1, "bank")
        A.Store:SetTypeRule(4000, "bank")
        A.db.features.bankAlt = nil
        A.Store:Initialize()
        eq(A.IsFeatureEnabled("bankAlt"), true)
        eq(A.Store:Get(stack.guid), "bank"); eq(A.Rules:IDMark(4000), "bank")
    end)

    test("a Bank Character rule marks new copies and the bank character keeps its own", function()
        M.bags[0] = {}; event("BAG_UPDATE_DELAYED"); M.tick(0)
        A.Store:SetMailRoute("bankCharacter", "Keeper")
        A.Store:SetTypeRule(4000, "bankAlt")
        local fresh = M.item("Item-New", 0, 1, { itemID = 4000 }); event("BAG_UPDATE_DELAYED"); M.tick(0)
        eq(A.Store:Get(fresh.guid), "bankAlt"); eq(#A.Operations:CollectMail(), 1)
        M.playerName = "Keeper"
        eq(A.MailRoutes:Tooltip(4000, "bankAlt"), "Bank Character (Keep on this character)")
        eq(#A.Operations:CollectMail(), 0)
    end)

    test("a shared Bank Character rule leaves the bank character's own copies unmarked", function()
        M.bags[0] = {}; event("BAG_UPDATE_DELAYED"); M.tick(0)
        A.Store:SetMailRoute("bankCharacter", "Keeper")
        A.Store:SetTypeRule(4000, "bankAlt")
        M.playerName = "Keeper"
        local fresh = M.item("Item-Arrived", 0, 1, { itemID = 4000 }); event("BAG_UPDATE_DELAYED"); M.tick(0)
        eq(A.Store:Get(fresh.guid), nil); eq(A.char.review[fresh.guid], nil)
        eq(#A.Store:RuleCandidates("a:id:4000"), 0)
        assert(table.concat(A.Settings:RuleCheckLines(4000), "\n"):find("This character keeps them", 1, true))
    end)

    test("every listed rule shows its tooltip, with or without a recipient", function()
        local store = A.Store
        store:SetRuleMark({ quality = "4+" }, "locked"); store:SetRuleMark({ text = "Cloth" }, "mail")
        store:SetRuleMark({ category = "herbs" }, "bankAlt"); store:SetTypeRule(4000, "junk")
        store:SetRuleRecipient({ text = "Scroll" }, "Mage")
        A.Settings:OpenItemRoutes()
        local shown = 0
        for _, row in ipairs(A.Settings.ruleRows) do
            if row:IsShown() then
                GameTooltip.lines = {}; row:Fire("OnEnter"); shown = shown + 1
                assert(GameTooltip.lines[1] and GameTooltip.lines[1]:find("New copies", 1, true), row.key)
            end
        end
        eq(shown, 5); A.Settings.frame:Hide()
    end)

    test("replacing a rule's recipient with a mark keeps its place and its off switch", function()
        local store, s = A.Store, A.Settings
        store:SetTypeRule(4001, "junk"); store:SetRuleRecipient({ id = 4000 }, "Mage"); store:SetTypeRule(4002, "junk")
        store:MoveRulePriority("a:id:4000", -1)
        store:SetRuleEnabled("a:id:4000", false)
        local place = A.Rules:Position("a:id:4000"); eq(place, 1)
        s:OpenItemRoutes(4000)
        s.editMark = "locked"; s.ruleRecipient:SetText(""); s.ruleSave:Fire("OnClick")
        local rule = A.Rules:Get("a:id:4000")
        eq(rule.mark, "locked"); eq(rule.to, nil); eq(rule.off, true); eq(A.Rules:Position("a:id:4000"), place)
        s.frame:Hide()
    end)
end
