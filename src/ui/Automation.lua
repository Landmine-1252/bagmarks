-- Routing and sale controls use the same saved choices as the queues.
local _, A = ...
local S, UI = A.Settings, A.UI
local small = "GameFontHighlightSmall"
local crafts = {
    { 171, "Trade_Alchemy" }, { 164, "Trade_BlackSmithing" }, { 333, "Trade_Engraving" },
    { 202, "Trade_Engineering" }, { 165, "Trade_LeatherWorking" }, { 197, "Trade_Tailoring" },
}

function S:CreateProfessions(panel)
    local w = self.width
    local header = UI.Panel(panel, 0, 0, w, 83)
    local enabled = self:Check(header, "routeProfessions", "Mark new reagents for Mail on this character", 10, -8, w - 24,
        function() return A.char.routeProfessions end, function(key, on) A.Stock:SetRouting(key, on) end)
    UI.Tip(enabled, "Profession routing", "Mark new pickups for a known crafter when no item rule or material recipient takes priority. Ingredients you use stay here when Keep materials is enabled in Mail.")
    UI.Label(header, "An item rule or material recipient takes priority. Stock requests come next.", 17, -40, small)
    UI.Label(header, "If several crafters use an item, choose a preference below or save an item rule.", 17, -57, small)
    UI.Label(panel, "Craft", 51, -101, small)
    UI.Label(panel, "Known characters", 217, -101, small)
    UI.Label(panel, "Preferred crafter", 386, -101, small)
    self.professionRows = {}
    for i, craft in ipairs(crafts) do
        local skill = craft[1]
        local row = UI.Panel(panel, 0, -122 - (i - 1) * 47, w, 43, "row")
        UI.Icon(row, "Interface\\Icons\\" .. craft[2], 10, -7, 28)
        UI.Caption(row, A.MailRoutes.crafts[skill], 51, -13, 157, nil, "text")
        row.known = UI.Caption(row, "", 217, -13, 159, small, "muted")
        row.choice = UI.MenuButton(row, "", w - 397, 386, -8, function(button)
            MenuUtil.CreateContextMenu(button, function(_, root)
                local choices = self:Characters(skill)
                root:CreateRadio("Automatic", function() return not A.db.crafters[skill] end,
                    function() A.MailRoutes:SetCrafter(skill) end)
                if #choices > 10 then root:SetScrollMode(320) end
                for _, character in ipairs(choices) do
                    root:CreateRadio(character.address, function() return A.db.crafters[skill] == character.guid end,
                        function() A.MailRoutes:SetCrafter(skill, character.guid) end)
                end
            end)
        end)
        UI.Tip(row.choice, A.MailRoutes.crafts[skill], function()
            return (row.hint or "") .. "\nAutomatic uses a single eligible crafter. Preferences apply to the account."
        end)
        self.professionRows[skill] = row
    end
    UI.Line(panel, 0, -417, w)
    UI.Label(panel, "Log in to a crafter to update their professions.", 0, -431, small)
    UI.Label(panel, "Use an item rule for shared ingredients with multiple preferred crafters.", 0, -452, small)
    UI.Button(panel, "Mail settings", 123, w - 123, -429, function() self:SelectTab("Mail") end)
    UI.Button(panel, "Item rules", 123, w - 123, -461, function() self:OpenItemRoutes() end)
end

function S:RefreshProfessions()
    for skill, row in pairs(self.professionRows) do
        local choices, names = self:Characters(skill), {}
        for _, character in ipairs(choices) do names[#names + 1] = character.address end
        local preferred = A.db.crafters[skill]
        local person = preferred and A.db.roster[preferred]
        local active = person and person.crafts[skill]
        local own = A.char.professions[skill]
        row.known:SetText((#choices == 0 and "None yet" or tostring(#choices)) .. (own and "   /   You craft this" or ""))
        row.hint = #names > 0 and table.concat(names, "\n") or "Log in to a character who knows this profession."
        row.choice:SetText(active and A.MailRoutes:DisplayName(person.address) or preferred and "Unavailable" or "Automatic")
        row.choice:SetEnabled(not A.readOnly and (#choices > 0 or preferred ~= nil))
    end
end

local quality = { [0] = "Off", "Common or better", "Uncommon or better", "Rare or better", "Epic or better", "Legendary or better" }

function S:CreateSafeguards(panel)
    local w = self.width
    local status = UI.Panel(panel, 0, 0, w, 76)
    UI.Icon(status, "Interface\\Icons\\INV_Shield_06", 14, -17, 40)
    self.guardTitle = UI.Caption(status, "", 68, -13, w - 231, "GameFontNormal", "accent")
    UI.Caption(status, "Use /bm sell at a merchant to review protected Junk.", 68, -38, w - 216, small, "muted")
    UI.Button(status, "General", 112, w - 128, -25, function() self:SelectTab("General") end)
    UI.Label(panel, "Hold for manual review", 0, -99, "GameFontNormal")
    UI.Caption(panel, "Account-wide", w - 172, -98, 172, small, "muted", "RIGHT")
    local area = UI.Panel(panel, 0, -124, w, 213)
    local function label(title, text, y)
        UI.Caption(area, title, 16, y, 383, nil, "text")
        UI.Caption(area, text, 16, y - 21, 383, small, "muted")
    end
    label("Item quality", "Protect this quality and every quality above it.", -14)
    label("Stack vendor value", "Hold the whole stack at this many gold or more. Use 0 for off.", -85)
    label("Recently bought back", "Protect copies of an item you just bought back.", -156)
    UI.Line(area, 16, -70, w - 32)
    UI.Line(area, 16, -141, w - 32)
    local function setting(key, y, options, title)
        return UI.MenuButton(area, "", 215, w - 231, y, function(button)
            MenuUtil.CreateContextMenu(button, function(_, root)
                for _, option in ipairs(options) do
                    root:CreateRadio(title(option), function() return A.db[key] == option end, function() A.SetOption(key, option) end)
                end
            end)
        end)
    end
    self.guardQuality = setting("protectQuality", -21, { 0, 1, 2, 3, 4, 5 }, function(n) return quality[n] end)
    self.guardGold = UI.Input(area, w - 231, -91, 87, "Gold")
    self.guardGold:SetMaxLetters(5)
    UI.Label(area, "gold", w - 137, -98, small)
    local function commit()
        local field = self.guardGold
        local n = field:GetText():match("^%d+$") and tonumber(field:GetText())
        if not n or n > 99999 then
            self.guardNote:SetText("Enter a whole gold amount from 0 to 99,999.")
            return
        end
        field:ClearFocus()
        A.SetOption("protectGold", n)
    end
    self.guardGold:SetScript("OnEnterPressed", commit)
    self.guardGold:SetScript("OnEscapePressed", function(field) field:ClearFocus(); self:RefreshSafeguards() end)
    self.applyGold = UI.Button(area, "Apply", 75, w - 91, -91, commit)
    self.guardGold:HookScript("OnTextChanged", function(field)
        self.applyGold:SetEnabled(not A.readOnly and field:GetText() ~= tostring(A.db.protectGold))
    end)
    self.guardBuyback = setting("protectBuyback", -163, { 0, 15, 30, 60, 120, 1440 },
        function(n) return n == 0 and "Off" or (n .. " minutes") end)
    self.guardNote = UI.Caption(panel, "", 0, -349, w, small, "warning")
    UI.Label(panel, "Always excluded", 0, -387, "GameFontNormal")
    UI.Caption(panel, "Changed stacks, quest items, refundable items and bags excluded from junk sales.", 0, -411, w, small, "muted")
    UI.Label(panel, "Applies to BagMarks sales only.", 0, -467, small)
    UI.Button(panel, "Restore safeguards", 163, w - 163, -459, function()
        if A.readOnly then return end
        for _, key in ipairs({ "protectQuality", "protectGold", "protectBuyback" }) do A.db[key] = A.defaults[key] end
        self.guardGold:ClearFocus()
        A.Refresh()
    end)
end

function S:RefreshSafeguards()
    self.guardTitle:SetText(A.db.autoSellJunk and "Automatic selling is on" or "Manual sale preview is on")
    self.guardQuality:SetText(quality[A.db.protectQuality])
    self.guardBuyback:SetText(A.db.protectBuyback > 0 and (A.db.protectBuyback .. " minutes") or "Off")
    if not self.guardGold:HasFocus() and self.guardGold:GetText() ~= tostring(A.db.protectGold) then
        self.guardGold:SetText(tostring(A.db.protectGold))
    end
    self.applyGold:SetEnabled(not A.readOnly and self.guardGold:GetText() ~= tostring(A.db.protectGold))
    self.guardGold:SetEnabled(not A.readOnly)
    self.guardQuality:SetEnabled(not A.readOnly)
    self.guardBuyback:SetEnabled(not A.readOnly)
    self.guardNote:SetText(A.db.autoSellJunk and "These checks run again immediately before each automatic sale."
        or "These settings take effect if you turn on automatic selling in General.")
end
