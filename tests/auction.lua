-- The Auction House mark reserves stacks to sell, and can mail them to an
-- auction alt in the same way Disenchant goes to the disenchanter.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end

    test("an Auction House mark shows a dollar sign and says where the stack goes", function()
        mark("Item-AH", 0, 1, "auction")
        local button = M.button(0, 1); A.Bags:Discover()
        local overlay = A.Bags.overlays[button]
        assert(overlay.icon.texture:find("\\Media\\Auction.tga", 1, true), overlay.icon.texture)
        eq(overlay.icon.color[2], A.Themes.Colorful.auction[2])
        GameTooltip:SetOwner(button); GameTooltip:SetBagItem(0, 1)
        eq(GameTooltip.lines[1], "BagMarks: Auction House (No auction alt set)")
        A.SetOption("theme", "Postage")
        assert(overlay.icon.texture:find("PostageAuction.tga", 1, true), overlay.icon.texture)
        A.Store:SetMailRoute("auctioneer", "Seller")
        GameTooltip:SetBagItem(0, 1); eq(GameTooltip.lines[1], "BagMarks: Auction House (Mail to Seller)")
        A.UI:ItemMenu(button, A.API:Read(0, 1))
        eq(M.menu.choices[5].text, "Mark for Auction House"); eq(M.menu.choices[5].selected(), true)
    end)

    test("Auction House stacks are reserved at a merchant and never sold as junk", function()
        local ah = mark("Item-AH", 0, 1, "auction", { quality = 0 })
        A.SetOption("autoSellJunk", true)
        MerchantFrame:Show(); MerchantFrame.selectedTab = 1; event("MERCHANT_SHOW"); M.tick(1)
        eq(ah.held, true); eq(#M.sold, 0)
        A.Operations:RefreshButtons(); eq(A.Operations.nativeJunkGuard:IsShown(), true)
    end)

    test("the auction alt receives Auction House stacks even with Mail turned off", function()
        A.SetFeatureEnabled("mail", false); A.SetFeatureEnabled("disenchant", false)
        local ah = mark("Item-AH", 0, 1, "auction", { itemID = 3000 })
        eq(A.Mail:Available(), false)
        local s = A.Settings; s:Toggle(); s:SelectTab("Mail")
        local field
        for _, candidate in ipairs(s.addressFields) do if candidate.key == "auctioneer" then field = candidate end end
        eq(field:IsVisible(), true); eq(s.disenchanterRow:IsVisible(), false); eq(s.mageRow:IsVisible(), false)
        field:SetFocus(); field:SetText("Seller"); field:Fire("OnEnterPressed")
        eq(A.db.mailRoutes.auctioneer, "Seller-Realm"); eq(A.Mail:Available(), true)
        s.frame:Hide()
        event("MAIL_SHOW"); SendMailFrame:Show(); M.tick(1)
        eq(M.attachments[1], ah); eq(SendMailNameEditBox:GetText(), "Seller")
        A.SetFeatureEnabled("auction", false); A.SetFeatureEnabled("bankAlt", false); s:Toggle(); eq(s.tabs.Mail:IsVisible(), false)
    end)

    test("an Auction House rule marks new copies, and the auction alt keeps its own", function()
        M.bags[0] = {}; bagsChanged()
        A.Store:SetMailRoute("auctioneer", "Seller")
        A.Store:SetTypeRule(4000, "auction")
        local fresh = M.item("Item-New", 0, 1, { itemID = 4000 }); bagsChanged()
        eq(A.Store:Get(fresh.guid), "auction")
        eq(#A.Operations:CollectMail(), 1)
        M.playerName = "Seller"
        eq(A.MailRoutes:Tooltip(4000, "auction"), "Auction House (Keep on this character)")
        eq(#A.Operations:CollectMail(), 0)
        local s = A.Settings; s:OpenItemRoutes()
        eq(s.ruleRows[1].mark:GetText(), "Auction House"); eq(s.ruleRows[1].address:GetText(), "Keep on this character")
    end)
end
