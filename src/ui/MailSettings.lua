local _, A = ...
local S, UI = A.Settings, A.UI

local function saved(key)
    return key == "recipient" and A.char.recipient or A.db.mailRoutes[key]
end

local function save(key, text)
    if key == "recipient" then A.Store:SetRecipient(text) else A.Store:SetMailRoute(key, text) end
end

local function knownRecipients()
    local choices, byName = {}, {}
    local regional = RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()
    for address in pairs(A.db.knownCharacters) do
        local name = A.MailRoutes:DisplayName(address)
        if name ~= "" and (not regional or name:find(" ", 1, true)) then
            local key = name:lower()
            local current = byName[key]
            local localAddress = A.MailRoutes:Qualify(name)
            if not current or address == localAddress or (current ~= localAddress and address < current) then byName[key] = address end
        end
    end
    for _, address in pairs(byName) do choices[#choices + 1] = address end
    table.sort(choices, function(a, b) return A.MailRoutes:DisplayName(a):lower() < A.MailRoutes:DisplayName(b):lower() end)
    return choices
end

-- withGuild offers the guild bank first, for item rules.
function S:ChooseButton(parent, x, y, current, selectAddress, withGuild)
    return UI.Button(parent, "Choose", 68, x, y, function(owner)
        MenuUtil.CreateContextMenu(owner, function(_, root)
            if withGuild then
                local token, guild = A.MailRoutes.guildToken, A.db.mailRoutes.guildBank
                if guild then
                    local function selected() return A.MailRoutes:MatchesToField(current(), token) end
                    root:CreateRadio("Guild bank (" .. A.MailRoutes:DisplayName(guild) .. ")", selected,
                        function() selectAddress(token) end)
                else
                    root:CreateTitle("Set a guild bank in Mail to send there")
                end
            end
            local choices = knownRecipients()
            root:CreateTitle(#choices == 0 and "Log in to a character to add its full name" or "Your characters")
            if #choices > 10 then root:SetScrollMode(300) end
            for _, address in ipairs(choices) do
                local name = A.MailRoutes:DisplayName(address)
                local function selected() return A.MailRoutes:MatchesToField(name, current()) end
                root:CreateRadio(name, selected, function() selectAddress(selected() and current() or address) end)
            end
        end)
    end)
end

function S:EditingRecipient()
    if self.ruleRecipient and self.ruleRecipient:HasFocus() then return self.ruleRecipient end
    for _, field in ipairs(self.addressFields or {}) do if field:HasFocus() then return field end end
end

function S:EditingMailRoute()
    -- Item rules commit on Save. Other recipients commit when focus leaves the field.
    return (self.ruleFrame and self.ruleFrame:IsVisible()) or (self.targetFrame and self.targetFrame:IsVisible())
        or self:EditingRecipient()
end

local function addAddress(settings, page, key, label, texture, y, tip, hint)
    local w = settings.width
    local icon = page:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 1, y - 4)
    icon:SetTexture("Interface\\Icons\\" .. texture)
    UI.Label(page, label, 26, y - 6)
    -- The last 34 pixels hold the material rows' Mark new checkboxes.
    local field = UI.Input(page, 164, y, w - 276, hint or "Use default recipient")
    field:SetFontObject("GameFontHighlight")
    field:SetMaxLetters(100)
    field.key = key
    local fields = page.fields
    fields[#fields + 1] = field
    settings.addressFields[#settings.addressFields + 1] = field
    local index = #fields
    field:SetScript("OnEnterPressed", function() field:ClearFocus() end)
    field:SetScript("OnEscapePressed", function()
        field:SetText(A.MailRoutes:DisplayName(saved(key)))
        field:ClearFocus()
    end)
    field:SetScript("OnTabPressed", function()
        local step = IsShiftKeyDown() and -1 or 1
        for offset = 1, #fields do
            local nextField = fields[(index - 1 + offset * step) % #fields + 1]
            if nextField:IsVisible() then nextField:SetFocus(); break end
        end
    end)
    field:HookScript("OnEditFocusLost", function()
        if field:GetText() ~= A.MailRoutes:DisplayName(saved(key)) then save(key, field:GetText()) end
        settings:RefreshRecipient()
        A.Mail:QueueDraftUpdate()
    end)
    UI.Tip(field, label, tip)
    field.choose = settings:ChooseButton(page, w - 102, y - 1, function() return saved(key) end, function(address)
        field:SetText(A.MailRoutes:DisplayName(address))
        save(key, address)
        field:ClearFocus()
        settings:RefreshRecipient()
        A.Mail:QueueDraftUpdate()
    end)
    return field
end

function S:CreateMailPanel()
    local w, parent = self.width, self.panels.Mail
    self.recipeBack = UI.Button(parent, "Recipients", 122, 0, 0, function() self:ShowMailRecipes(false) end)
    UI.Select(self.recipeBack, true)
    self.recipeButton = UI.Button(parent, "Profession recipes", 146, 128, 0, function() self:ShowMailRecipes(true) end)
    self.professionLink = UI.Button(parent, "Professions", 124, w - 247, 0, function() self:SelectTab("Professions") end)
    self.mailRulesButton = UI.Button(parent, "Item rules", 116, w - 116, 0, function() self:OpenItemRoutes() end)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(w, 480)
    panel:SetPoint("TOPLEFT", 0, -36)
    panel.fields = {}
    self.mailMain = panel
    self.addressFields = {}
    local regular = CreateFrame("Frame", nil, panel)
    regular:SetAllPoints(panel)
    regular.fields = panel.fields
    self.mailRegular = regular
    UI.Label(regular, "Default recipient", 0, -5, "GameFontNormal")
    addAddress(self, regular, "bank", "Account default", "INV_Misc_Coin_01", -28,
        "Receives Mail items without an item or category recipient. Each character can set its own default below.",
        "Default for Mail items")
    self.recipient = addAddress(self, regular, "recipient", "Character override", "INV_Letter_15", -57,
        "Replaces the account default for mail from this character. Leave both defaults blank to keep unmatched items in your bags.",
        "Use account default")
    UI.Line(regular, 0, -90, w)
    UI.Label(regular, "Crafting materials", 0, -100, "GameFontNormal")
    local keep = self:Check(regular, "keepProfessionMaterials", "Keep materials this character's professions use",
        150, -94, w - 250)
    keep.Text:SetFontObject("GameFontHighlightSmall")
    UI.Tip(keep, "Keep materials your professions use", "Don't mark new materials for Mail when one of this character's "
        .. "crafting professions uses them: Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking or Tailoring. "
        .. "For example, Fine Thread stays with your leatherworker instead of going to your tailor. "
        .. "An item rule with a recipient still sends it.")
    UI.Caption(regular, "Mark new", w - 68, -100, 68, "GameFontHighlightSmall", "muted", "RIGHT")
    self.materialChecks = {}
    for i, material in ipairs(A.MailRoutes.materials) do
        local y = -120 - (i - 1) * 28
        addAddress(self, regular, material.key, material.label, material.icon, y,
            material.tip or ("Receives " .. material.label:lower() .. " marked for Mail."))
        -- Each material is marked for Mail on its own, on this character only.
        local check = self:Check(regular, "materialMarks:" .. material.key, "", w - 29, y, 25,
            function() return A.Store:MarksMaterial(material.key) end,
            function(_, enabled) A.Store:SetMaterialMark(material.key, enabled) end)
        local name = material.label:lower()
        UI.Tip(check, "Mark new " .. name .. " for Mail", "When this character collects " .. name
            .. ", mark the new or growing stack for Mail to the recipient on this row. Items addressed to you stay in your bags. Each character chooses its own.")
        self.materialChecks[material.key] = check
    end

    UI.Line(regular, 0, -264, w)
    self.specialists = UI.Label(panel, "Specialist recipients", 0, -271, "GameFontNormal")
    -- Each specialist row shows only while its feature is on; RefreshRecipient stacks them.
    local function specialistRow(key, label, icon, tip, hint)
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(w, 28)
        row.fields = panel.fields
        addAddress(self, row, key, label, icon, 0, tip, hint)
        return row
    end
    self.disenchanterRow = specialistRow("disenchanter", A.MailRoutes.labels.disenchanter, "Trade_Engraving",
        "Receives items marked Disenchant. Leave blank to keep those items in your bags.", "Keep in bags")
    self.auctionRow = specialistRow("auctioneer", A.MailRoutes.labels.auctioneer, "INV_Misc_Coin_02",
        "Receives items marked Auction House, such as your auction alt. Leave blank to keep them in your bags.", "Keep in bags")
    self.bankRow = specialistRow("bankCharacter", A.MailRoutes.labels.bankCharacter, "INV_Misc_Bag_08",
        "Receives items marked Bank Character: the character who stores your items. Leave blank to keep them in your bags. "
        .. "Items marked Player Bank are never mailed. They go in the bank of the character carrying them.", "Keep in bags")
    self.mageRow = specialistRow("mageScrolls", "Mage scrolls", "INV_Scroll_03",
        "Receives untranslated scrolls marked for Mail that a mage can decipher with Comprehension.")
    self.guildRow = specialistRow("guildBank", A.MailRoutes.labels.guildBank, "INV_Shirt_GuildTabard_01",
        "The character that holds your guild's items. Item rules can send Mail here: choose Guild bank as a rule's recipient. "
        .. "Change this name and every guild bank rule follows.", "Guild bank character")

    local mailbox = UI.Panel(panel, 0, -382, w, 41)
    self.mailboxOptions = mailbox
    UI.Label(mailbox, "At the mailbox", 12, -13, "GameFontNormal")
    local fill = self:Check(mailbox, "autoFillRecipient", "Fill the To field", 164, -8, 210)
    UI.Tip(fill, "Fill recipient", "Fill a fresh draft with the next recipient. You can also type a name in the To field.")
    UI.Line(mailbox, 385, -10, 1, 21)
    local attach = self:Check(mailbox, "autoAttachMail", "Attach marked items", 410, -8, w - 422)
    UI.Tip(attach, "Attach marked items", "Open Send Mail to prepare a letter. Click Send for each draft. Use /bm stop to pause or /bm attach to try again.")
end

function S:CreateMailRecipes()
    local w = self.width
    local recipes = CreateFrame("Frame", nil, self.panels.Mail)
    recipes:SetSize(w, 427)
    recipes:SetPoint("TOPLEFT", 0, -36)
    recipes.fields = {}
    self.mailRecipes = recipes
    addAddress(self, recipes, "recipes", "Recipe default", "INV_Scroll_03", 0,
        "Used when a profession has no override. Clear this field to use a related material recipient or the mail fallback.", "Use related material or fallback")
    UI.Line(recipes, 0, -37, w)
    UI.Label(recipes, "Profession overrides", 0, -48, "GameFontNormal")
    for i, profession in ipairs(A.MailRoutes.professions) do
        local field = addAddress(self, recipes, profession.key, profession.label, profession.icon, -70 - (i - 1) * 29,
            "Send " .. profession.label .. " recipe items to this player.")
        field.profession = profession
    end
end

function S:ShowMailRecipes(show)
    if not self.mailMain then return end
    show = show and A.IsFeatureEnabled("mail")
    if show and not self.mailRecipes then self:CreateMailRecipes() end
    local field = self:EditingRecipient()
    if field and field.key then field:ClearFocus() end
    self.mailMain:SetShown(not show)
    if self.mailRecipes then self.mailRecipes:SetShown(show) end
    if show then self:RefreshRecipient() end
    UI.Select(self.recipeBack, not show)
    UI.Select(self.recipeButton, show)
end

function S:RefreshRecipient()
    if not self.mailMain then return end
    local regular = A.IsFeatureEnabled("mail")
    local field = self:EditingRecipient()
    local features = { disenchanter = "disenchant", auctioneer = "auction", bankCharacter = "bankAlt" }
    if field and field.key and not A.IsFeatureEnabled(features[field.key] or "mail") then
        field:ClearFocus()
    end
    if not regular and self.mailRecipes and self.mailRecipes:IsShown() then self:ShowMailRecipes(false) end
    self.mailRegular:SetShown(regular)
    self.recipeBack:SetShown(regular)
    self.recipeButton:SetShown(regular)
    self.mailRulesButton:SetShown(regular)
    self.professionLink:SetShown(regular)
    local rows = {}
    for _, entry in ipairs({ { self.disenchanterRow, A.IsFeatureEnabled("disenchant") },
        { self.auctionRow, A.IsFeatureEnabled("auction") }, { self.bankRow, A.IsFeatureEnabled("bankAlt") },
        { self.mageRow, regular }, { self.guildRow, regular } }) do
        entry[1]:SetShown(entry[2])
        if entry[2] then rows[#rows + 1] = entry[1] end
    end
    self.specialists:ClearAllPoints()
    self.specialists:SetPoint("TOPLEFT", 0, regular and -271 or 24)
    local y = regular and -290 or 0
    for _, row in ipairs(rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        y = y - 28
    end
    self.mailboxOptions:ClearAllPoints()
    self.mailboxOptions:SetPoint("TOPLEFT", 0, y - 8)
    local canChoose = not A.readOnly and MenuUtil and MenuUtil.CreateContextMenu and true or false
    for _, field in ipairs(self.addressFields) do
        local address = A.MailRoutes:DisplayName(saved(field.key))
        if not field:HasFocus() and field:GetText() ~= address then field:SetText(address) end
        if field.profession then
            local inherited = A.MailRoutes:RecipeDefault(field.profession)
            local hint = inherited and ("Use " .. A.MailRoutes:DisplayName(inherited)) or "Use default recipient"
            if field.Instructions:GetText() ~= hint then field.Instructions:SetText(hint) end
        end
        field:SetEnabled(not A.readOnly)
        field.choose:SetEnabled(canChoose)
    end
end
