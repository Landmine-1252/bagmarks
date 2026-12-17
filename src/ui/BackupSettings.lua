-- Backup page: copy settings and rules out as text, or paste them back in.
local _, A = ...
local UI, S = A.UI, A.Settings

local ready = "Click Export to create a backup, or paste one here and click Import or Add rules."

function S:CreateBackup(panel)
    local w = self.width
    -- The template draws its own border and scroll bar, as in Diagnostics.
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelInputScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetSize(w - 34, 294)
    scroll.hideCharCount = true
    scroll.CharCount:Hide()
    local edit = scroll.EditBox
    edit:SetWidth(w - 54)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(0)
    edit:SetScript("OnEscapePressed", function() edit:ClearFocus() end)
    self.backupText, self.backupScroll = edit, scroll
    self.backupStatus = UI.Label(panel, ready, 4, -320, "GameFontHighlightSmall")
    self.backupStatus:SetWidth(w - 8)
    self.backupExport = UI.Button(panel, "Export", 140, 0, -362, function() self:ExportBackup() end)
    UI.Tip(self.backupExport, "Export", "Copy your settings, item rules, mail recipients and stock targets as text.")
    self.backupImport = UI.Button(panel, "Import", 140, 150, -362, function() self:ImportBackup() end)
    UI.Tip(self.backupImport, "Import", "Restore settings, rules, mail recipients and stock targets from the backup in the box.")
    self.backupAdd = UI.Button(panel, "Add rules", 140, 300, -362, function() self:AddBackupRules() end)
    UI.Tip(self.backupAdd, "Add rules", "Add the backup's rules for all characters to yours, without their mail recipients. Your settings and rules stay as they are.")
    self.backupClear = UI.Button(panel, "Clear", 100, w - 100, -362, function()
        edit:SetText("")
        edit:ClearFocus()
        self.backupStatus:SetText(ready)
    end)
    panel:HookScript("OnHide", function() edit:ClearFocus() end)
    UI.Line(panel, 0, -409, w)
    UI.Caption(panel, "Backups include character names and recipients. Share them only with people you trust.", 0, -427, w, nil, "accent")
    UI.Caption(panel, "Bag counts, deliveries, cleanup history and suggestions stay on this installation.", 0, -451, w, "GameFontHighlightSmall", "muted")
end

function S:ExportBackup()
    local text = A.Backup:Export()
    if not text then return end
    self.backupText:SetText(text)
    self.backupText:SetFocus()
    self.backupText:HighlightText()
    self.backupScroll:SetVerticalScroll(0)
    self.backupStatus:SetText("Press Ctrl+C to copy your backup, then paste it somewhere safe, such as a text file.")
end

-- The backup in the box, or nil after showing why it can't be used now.
function S:PastedBackup()
    if A.readOnly then return end
    self.backupText:ClearFocus()
    if A.InCombat() then
        self.backupStatus:SetText("You can import a backup after combat.")
        return
    end
    local backup, message = A.Backup:Read(self.backupText:GetText())
    if not backup then self.backupStatus:SetText(message) end
    return backup
end

local function ruleName(self, entry)
    local mark = " (" .. A.states[entry.rule.mark] .. ")"
    if entry.kind == "id" then return self:RuleName(entry.value) .. mark end
    if entry.kind == "quality" then return A.Rules:DescribeQuality(entry.value) .. mark end
    if entry.kind == "category" then return A.Rules:Category(entry.value).label .. mark end
    return 'Name contains "' .. entry.rule.text .. '"' .. mark
end

-- Add another player's rules, or your own from another account, to yours.
function S:AddBackupRules()
    local backup = self:PastedBackup()
    if not backup then return end
    self.requestedRuleItems = self.requestedRuleItems or {}
    local added, existing, recipientOnly = A.Store:NewRules(backup)
    if #added == 0 then
        self.backupStatus:SetText("This backup has no rules for all characters that you don't already have.")
        return
    end
    local lines = { "Add " .. #added .. " rule(s) for all characters from this backup?", "" }
    for i = 1, math.min(#added, 8) do lines[#lines + 1] = ruleName(self, added[i]) end
    if #added > 8 then lines[#lines + 1] = "and " .. (#added - 8) .. " more" end
    lines[#lines + 1] = ""
    if existing > 0 then
        lines[#lines + 1] = "You already have a rule for " .. existing .. " of its items, names or qualities. Yours are kept."
    end
    local skipped = recipientOnly > 0 and (" " .. recipientOnly .. " rule(s) that only choose a recipient are skipped.") or ""
    lines[#lines + 1] = "Mail recipients aren't added, so Mail rules use your own mail settings." .. skipped
    lines[#lines + 1] = "Rules for single characters and your settings don't change. New rules mark only items you pick up afterward."
    self.backupStatus:SetText(ready)
    UI:Confirm("Add rules from this backup?", table.concat(lines, "\n"), "Add " .. #added .. " rule(s)", function()
        local count = A.Store:AddRules(backup)
        if count then
            self.backupStatus:SetText("Added " .. count .. " rule(s). Find them in Item rules.")
        else
            self.backupStatus:SetText("You can import a backup after combat.")
        end
    end)
end

function S:ImportBackup()
    local backup = self:PastedBackup()
    if not backup then return end
    self.backupStatus:SetText(ready)
    UI:Confirm("Import this backup?", A.Backup:Describe(backup), "Import", function()
        if A.Store:Import(backup) then
            self.backupText:SetText("")
            self.backupStatus:SetText("Backup imported.")
            A.Print("Backup imported. Your settings, item rules and mail recipients were replaced.")
        elseif A.InCombat() then
            self.backupStatus:SetText("You can import a backup after combat.")
        end
    end)
end

function S:RefreshBackup()
    local allowed = not A.readOnly
    self.backupExport:SetEnabled(allowed)
    self.backupImport:SetEnabled(allowed)
    self.backupAdd:SetEnabled(allowed)
end
