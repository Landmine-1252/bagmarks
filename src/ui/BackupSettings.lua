-- Backup page: copy settings and rules out as text, or paste them back in.
local _, A = ...
local UI, S = A.UI, A.Settings

local ready = "Click Export to create a backup, or paste one here and click Import."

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
    UI.Tip(self.backupExport, "Export", "Show your settings, item rules and mail recipients as text you can copy.")
    self.backupImport = UI.Button(panel, "Import", 140, 150, -362, function() self:ImportBackup() end)
    UI.Tip(self.backupImport, "Import", "Replace your settings, item rules and mail recipients with the backup in the box.")
    self.backupClear = UI.Button(panel, "Clear", 100, w - 100, -362, function()
        edit:SetText("")
        edit:ClearFocus()
        self.backupStatus:SetText(ready)
    end)
    panel:HookScript("OnHide", function() edit:ClearFocus() end)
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

function S:ImportBackup()
    if A.readOnly then return end
    self.backupText:ClearFocus()
    if A.InCombat() then
        self.backupStatus:SetText("You can import a backup after combat.")
        return
    end
    local backup, message = A.Backup:Read(self.backupText:GetText())
    if not backup then
        self.backupStatus:SetText(message)
        return
    end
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
end
