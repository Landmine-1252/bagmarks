-- Check an item: which rule marks its new copies, which other rules match
-- it, and where its Mail goes. The window reads state only.
local _, A = ...
local S, UI = A.Settings, A.UI
local othersShown = 4

function S:CreateRuleCheck()
    local f = UI.Window("BagMarksRuleCheck", "Check an item", 480, 360, nil, "FULLSCREEN")
    UI.Label(f, "Enter an item ID or Shift + left-click a bag item.", 16, -36, "GameFontHighlightSmall")
    local field = UI.Input(f, 16, -56, 300, "Item ID or item link")
    field:SetMaxLetters(300)
    field:HookScript("OnTextChanged", function() self:RefreshRuleCheck() end)
    field:SetScript("OnEnterPressed", function() field:ClearFocus() end)
    field:SetScript("OnEscapePressed", function() f:Hide() end)
    self.checkFrame, self.checkItem = f, field
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -96)
    scroll:SetSize(428, 214)
    self.checkScroll = scroll
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(425, 214)
    scroll:SetScrollChild(content)
    self.checkContent = content
    self.checkResult = UI.Label(content, "", 0, 0)
    self.checkResult:SetWidth(425)
    self.checkResult:SetJustifyV("TOP")
    self.checkEdit = UI.Button(f, "Edit rule", 140, 16, -322, function()
        local key, id = self.checkKey, self.checkID
        if not id or A.readOnly then return end
        f:Hide()
        self:OpenItemRoutes()
        if key then self:EditRule(key) else self:EditItemRule(id) end
    end)
    UI.Button(f, "Close", 100, 364, -322, function() f:Hide() end)
    f:HookScript("OnHide", function() field:ClearFocus() end)
end

function S:OpenRuleCheck(text)
    self.requestedRuleItems = self.requestedRuleItems or {}
    if not self.checkFrame then self:CreateRuleCheck() end
    self.checkFrame:Show()
    self.checkFrame:Raise()
    self.checkItem:SetText(text or "")
    self:RefreshRuleCheck()
    if not text then self.checkItem:SetFocus() end
end

local function loopText(path)
    local names = {}
    for i, address in ipairs(path) do names[i] = A.MailRoutes:DisplayName(address) end
    return table.concat(names, " > ")
end

-- The lines describing how BagMarks treats new copies of an item.
function S:RuleCheckLines(id, link)
    local Rules = A.Rules
    local name = Rules:ItemName(id, link) or self:RuleName(id)
    local facts = { "ID " .. id }
    local quality = Rules:ItemQuality(id, link)
    if quality and Rules.qualities[quality] then
        facts[#facts + 1] = "|cff" .. Rules.qualityColors[quality] .. Rules.qualities[quality] .. "|r"
    end
    if Rules:IsGear(id) then facts[#facts + 1] = "gear" end
    local category = Rules:Category(Rules:ItemCategory(id))
    if category then facts[#facts + 1] = category.label:lower() end
    local lines = { name .. "  (" .. table.concat(facts, ", ") .. ")", "" }
    local rule, key, pending = Rules:Find(id, link, "mark")
    self.checkKey = key
    if pending then
        lines[#lines + 1] = "New copies: waiting for item information."
    elseif rule then
        local status = ""
        if not A.db.rememberItemTypes then status = " Item rules are paused in General."
        elseif not A.IsFeatureEnabled(rule.mark) then status = " " .. A.states[rule.mark] .. " is turned off in General."
        elseif rule.mark == "bankAlt" and A.MailRoutes:KeepsHere(id, link, "bankAlt") then status = " This character keeps them." end
        lines[#lines + 1] = "New copies: " .. A.states[rule.mark] .. ", from " .. Rules:Label(key) .. "." .. status
    else
        local material, craft, source
        if A.Store:MarksMaterials() then material, craft, source = A.MailRoutes:ShouldMarkMaterial(id, link) end
        if source == "stock" then lines[#lines + 1] = "New copies can fill a stock target by Mail."
        elseif source == "craft" then lines[#lines + 1] = "Profession routing marks new copies for Mail."
        elseif material then lines[#lines + 1] = "New copies: Mail, from your material settings."
        elseif craft then lines[#lines + 1] = "New copies: not marked. This character's " .. craft .. " uses this material."
        else lines[#lines + 1] = "New copies: no rule marks this item." end
    end
    local keep = A.Stock:Target(id)
    if keep > 0 then lines[#lines + 1] = "BagMarks keeps " .. keep .. " in your bags across sales, mail and deposits." end
    local others = {}
    Rules:Each(function(otherKey, other)
        if other.mark and otherKey ~= key and Rules:Matches(otherKey, id, link) then
            others[#others + 1] = Rules:Label(otherKey) .. " (" .. A.states[other.mark] .. (other.off and ", turned off" or "") .. ")"
        end
    end)
    if #others > 0 then
        table.sort(others)
        local shown = {}
        for i = 1, math.min(#others, othersShown) do shown[i] = others[i] end
        local more = #others > othersShown and (" and " .. (#others - othersShown) .. " more") or ""
        lines[#lines + 1] = (rule and "Also matches, but doesn't decide: " or "Also matches: ") .. table.concat(shown, ", ") .. more .. "."
        lines[#lines + 1] = "Rules are checked from the top of the list. The first turned-on rule that matches decides."
    end
    if A.IsFeatureEnabled("mail") then
        lines[#lines + 1] = ""
        local to, reason = A.MailRoutes:Resolve(id, "mail", link)
        if to then lines[#lines + 1] = "Marked Mail goes to " .. A.MailRoutes:DisplayName(to) .. " (" .. reason .. ")."
        else lines[#lines + 1] = "Marked Mail stays in your bags: " .. reason .. "." end
        if to then
            local count, held = A.Stock:Allowance(to, id)
            if count == 0 then lines[#lines + 1] = "Mail held. " .. A.Operations.holdReasons[held] .. "."
            elseif count then lines[#lines + 1] = "Up to " .. count .. " more needed for that stock target." end
        end
        local path = A.MailRoutes:AnyLoop(id, link)
        if path then lines[#lines + 1] = "Mail loop: " .. loopText(path) .. ". Change one of these recipients." end
    end
    return lines
end

function S:RefreshRuleCheck()
    if not self.checkFrame then return end
    local text = self.checkItem:GetText()
    local id = self.ItemIDFrom(text)
    self.checkID, self.checkKey = id, nil
    if id then
        local link = text:find("|Hitem:", 1, true) and text or nil
        self.checkResult:SetText(table.concat(self:RuleCheckLines(id, link), "\n"))
    else
        self.checkResult:SetText(text:find("%S") and "Enter an item ID or paste an item link." or "")
    end
    self.checkContent:SetHeight(math.max(214, self.checkResult:GetStringHeight() + 4))
    self.checkScroll:SetVerticalScroll(0)
    self.checkEdit:SetText(self.checkKey and "Edit rule" or "Add item rule")
    self.checkEdit:SetEnabled(id ~= nil and not A.readOnly and A.AnyFeatureEnabled() and true or false)
end

-- Shift-clicking an item while a BagMarks item field has focus fills in its link.
function S:InsertLink(link)
    if not A.Safe(link) or type(link) ~= "string" or not link:find("|Hitem:", 1, true) then return end
    for _, field in ipairs({ self.checkItem or false, self.ruleItem or false, self.targetItem or false }) do
        if field and field:IsVisible() and field:HasFocus() and field:IsEnabled() then
            field:SetText(link)
            return true
        end
    end
end

if type(hooksecurefunc) == "function" then
    if type(ChatEdit_InsertLink) == "function" then
        hooksecurefunc(_G, "ChatEdit_InsertLink", function(link) S:InsertLink(link) end)
    end
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.InsertLink) == "function" then
        hooksecurefunc(ChatFrameUtil, "InsertLink", function(link) S:InsertLink(link) end)
    end
end
