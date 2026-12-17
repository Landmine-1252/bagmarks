-- Keeping the marks on changed stacks from the item menu, and checking which
-- rules decide an item in the Check an item window.
return function(M, A, test, eq, mark)
    local function event(name, ...) A.eventFrame:Fire("OnEvent", name, ...) end
    local function bagsChanged() event("BAG_UPDATE_DELAYED"); M.tick(0) end
    local function menuFor(bag, slot)
        A.UI:ItemMenu(M.button(bag, slot), A.API:Read(bag, slot))
        return M.menu
    end
    local function hasButton(menu, text)
        for _, child in ipairs(menu.children) do if child.text == text then return true end end
        return false
    end
    local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

    test("Keep mark accepts a changed stack, and one entry keeps every changed stack", function()
        mark("Item-A", 0, 1, "junk", { itemID = 300 }); A.char.review["Item-A"] = true
        mark("Item-B", 0, 2, "mail", { itemID = 301 }); A.char.review["Item-B"] = true
        mark("Item-C", 0, 3, "locked", { itemID = 302 })
        bagsChanged()
        local menu = menuFor(0, 1)
        eq(menu.title, "Stack changed. Review its mark.")
        local button = M.button(0, 1); A.Bags:Discover()
        GameTooltip:SetOwner(button); GameTooltip:SetBagItem(0, 1)
        assert(GameTooltip.lines[#GameTooltip.lines]:find("Keep Junk mark", 1, true))
        M.menuButton(menu, "Keep Junk mark").callback()
        eq(A.char.review["Item-A"], nil); eq(A.Store:Get("Item-A"), "junk"); eq(A.char.review["Item-B"], true)
        menu = menuFor(0, 2)
        eq(hasButton(menu, "Keep marks on all 1 changed stacks"), false, "one changed stack needs no second entry")
        A.char.review["Item-A"] = true
        menu = menuFor(0, 2)
        M.menu = menu
        M.combat = true
        M.menuButton(menu, "Keep marks on all 2 changed stacks").callback()
        eq(A.char.review["Item-A"], true, "combat waits")
        assert(M.messages[#M.messages]:find("after combat", 1, true))
        M.combat = false
        M.menuButton(menu, "Keep marks on all 2 changed stacks").callback()
        eq(A.char.review["Item-A"], nil); eq(A.char.review["Item-B"], nil)
        eq(A.Store:Get("Item-B"), "mail")
        assert(M.messages[#M.messages]:find("Kept the marks on 2 changed stack(s).", 1, true))
        menu = menuFor(0, 3)
        eq(hasButton(menu, "Keep Locked mark"), false, "an unchanged stack has no Keep entry")
    end)

    test("a stale Keep mark or marking menu cannot override a new lock", function()
        mark("Item-Keep", 0, 1, "junk")
        A.char.review["Item-Keep"] = true
        local menu = menuFor(0, 1)
        A.Store:Set(A.API:Read(0, 1), "locked")
        M.menuButton(menu, "Keep Junk mark").callback()
        eq(A.Store:Get("Item-Keep"), "locked")
        menu.choices[3].callback()
        eq(A.Store:Get("Item-Keep"), "locked")
    end)

    test("a changed stack whose mark is paused asks for a mark instead", function()
        mark("Item-A", 0, 1, "junk", { itemID = 300 }); A.char.review["Item-A"] = true
        A.SetFeatureEnabled("junk", false)
        local menu = menuFor(0, 1)
        eq(menu.title, "Stack changed. Reapply a mark to review.")
        eq(hasButton(menu, "Keep Junk mark"), false)
    end)

    test("Check an item names the deciding rule, the rules it beats, and the mail destination", function()
        M.playerName, M.playerGUID = "Main", "Player-1-Main"
        event("PLAYER_LOGIN"); M.tick(0)
        local sword = M.item("Item-Sword", 0, 1, { itemID = 500, quality = 4, class = 2, name = "Star Blade" })
        bagsChanged()
        assert(A.Store:SetRuleMark({ quality = "4+g" }, "locked"))
        assert(A.Store:SetRuleMark({ text = "Blade" }, "auction"))
        assert(A.Store:SetRuleMark({ id = 500 }, "mail"))
        assert(A.Store:SetRuleRecipient({ id = 500 }, "Banker"))
        local s = A.Settings
        s:OpenItemRoutes()
        s.ruleCheck:Fire("OnClick")
        eq(s.checkFrame:IsShown(), true); eq(s.checkItem:HasFocus(), true)
        eq(s.checkEdit:IsEnabled(), false)
        ChatEdit_InsertLink(sword.link)
        eq(s.checkItem:GetText(), sword.link, "Shift-clicking an item fills the focused field")
        local text = plain(s.checkResult:GetText())
        assert(text:find("Star Blade  (ID 500, Epic, gear)", 1, true), text)
        assert(text:find("New copies: Mail, from Item rule.", 1, true), text)
        assert(text:find('Also matches, but doesn\'t decide: Epic or better gear (Locked), Name contains "Blade" (Auction House).', 1, true), text)
        assert(text:find("Marked Mail goes to Banker (Item rule).", 1, true), text)
        eq(s.checkEdit:GetText(), "Edit rule")
        s.checkEdit:Fire("OnClick")
        eq(s.checkFrame:IsShown(), false); eq(s.ruleFrame:IsShown(), true); eq(s.originalKey, "a:id:500")
        s.ruleFrame:Hide()
        A.SetOption("rememberItemTypes", false)
        s:OpenRuleCheck("701")
        assert(s.checkResult:GetText():find("New copies: waiting for item information.", 1, true), "a quality rule waits for item data")
        eq(M.requestedItems[701], 1)
        M.item("Item-Rock", 0, 2, { itemID = 700, name = "Plain Rock" })
        s:OpenRuleCheck("700")
        text = s.checkResult:GetText()
        assert(text:find("New copies: no rule marks this item.", 1, true), text)
        eq(s.checkEdit:GetText(), "Add item rule")
        s.checkEdit:Fire("OnClick")
        eq(s.ruleFrame:IsShown(), true); eq(s.originalKey, nil); eq(s.ruleItem:GetText(), "700")
        s.ruleFrame:Hide()
        s:OpenRuleCheck("500")
        assert(s.checkResult:GetText():find("Item rules are paused in General.", 1, true))
        s.checkItem:SetText("hello")
        eq(s.checkResult:GetText(), "Enter an item ID or paste an item link."); eq(s.checkEdit:IsEnabled(), false)
        s.checkFrame:Hide()
    end)

    test("Shift-clicking an item fills the rule editor's item field", function()
        local s = A.Settings
        local item = M.item("Item-Linen", 0, 1, { itemID = 2589, name = "Linen Cloth" })
        s:OpenItemRoutes()
        s.addRule:Fire("OnClick")
        eq(s.ruleItem:HasFocus(), true)
        ChatEdit_InsertLink(item.link)
        eq(s.ruleItem:GetText(), item.link); eq(s:EditorKey(), "a:id:2589")
        s.ruleItem:ClearFocus()
        ChatEdit_InsertLink("|Hitem:6948|h[Hearthstone]|h")
        eq(s.ruleItem:GetText(), item.link, "an unfocused field is left alone")
        s.ruleFrame:Hide()
    end)
end
