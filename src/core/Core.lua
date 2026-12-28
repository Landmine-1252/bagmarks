-- WoW passes the same private addon table to each Lua file in TOC order.
-- Modules share state through A; Blizzard's named entry points use globals.
local addonName, A = ...
A.name = addonName
A.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "unknown"
-- SavedVariables format version, independent of the addon release number.
A.schema = 11
A.states = { locked = "Locked", junk = "Junk", mail = "Mail", disenchant = "Disenchant", auction = "Auction House",
    bank = "Player Bank", bankAlt = "Bank Character" }
A.markOrder = { "locked", "junk", "mail", "disenchant", "auction", "bank", "bankAlt" }

-- Marks that reserve a stack for another character. Disenchant, Auction House
-- and Bank Character go only to their specialist recipient, or stay in the bags.
function A.IsMailMark(state)
    return state == "mail" or state == "disenchant" or state == "auction" or state == "bankAlt"
end

-- Marks that keep a stack for a later destination. Merchants must not sell
-- them: Mail marks go to another character and Player Bank marks to this one's bank.
function A.IsReservedMark(state)
    return A.IsMailMark(state) or state == "bank"
end

-- Store.lua fills missing/invalid options from these values and keeps valid
-- saved choices, including shortcuts selected before a default changed.
A.defaults = {
    enabled = true, minimap = true, tooltips = true, overlays = true, iconSize = "corner",
    iconPosition = "TOPRIGHT", modifier = "SHIFT", mouseButton = "RightButton", markingAction = "menu",
    autoFillRecipient = true, autoAttachMail = true, autoSellJunk = true, autoDepositBank = true, theme = "Colorful", angle = 220,
    rememberItemTypes = true, -- Only explicitly saved item rules apply.
    keepProfessionMaterials = true, -- Materials a character's crafting professions use stay unmarked.
    protectQuality = 3, protectGold = 10, protectBuyback = 30,
}
A.mode = false -- Intentionally session-only, to avoid surprising right clicks after login.

function A.Safe(value)
    -- Restricted client values must be rejected before comparison or formatting.
    return not issecretvalue or not issecretvalue(value)
end

-- For calls from another addon's paint loop: report a BagMarks error without
-- stopping the rest of that addon's work.
function A.Contain(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then return result end
    geterrorhandler()(result)
end

function A.InCombat()
    return InCombatLockdown and InCombatLockdown()
end

function A.Print(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffcc66BagMarks:|r " .. message)
    end
end

-- Native protection and explicit mouse marks can run in combat. CanAct adds
-- the combat restriction for helpers, marking mode and keyboard shortcuts.
function A.IsFeatureEnabled(state)
    return A.db and A.db.features[state] == true
end

function A.MailFeaturesEnabled()
    return A.IsFeatureEnabled("mail") or A.IsFeatureEnabled("disenchant") or A.IsFeatureEnabled("auction")
        or A.IsFeatureEnabled("bankAlt")
end

function A.ReservedFeaturesEnabled()
    return A.MailFeaturesEnabled() or A.IsFeatureEnabled("bank")
end

function A.AnyFeatureEnabled()
    local features = A.db and A.db.features
    if not features then return end
    for _, state in ipairs(A.markOrder) do
        if features[state] then return true end
    end
    return false
end

function A.IsEnabled()
    return A.db and A.db.enabled and not A.readOnly and A.API.available and A.AnyFeatureEnabled()
end

function A.CanAct()
    return A.IsEnabled() and not A.InCombat()
end

function A.Refresh()
    if not A.ready then return end
    -- Apply holds first so refreshed click guards and indicators reflect the
    -- current marks. Individual modules handle their own combat restrictions.
    A.Protection:Refresh()
    A.Bags:Discover()
    A.Bags:Refresh()
    A.Hover:Refresh()
    A.Minimap:Refresh()
    A.Settings:Refresh()
    A.Operations:RefreshButtons()
end

function A.ToggleMode()
    if not A.IsEnabled() then A.Print("Enable BagMarks and choose at least one mark in /bm."); return end
    if A.InCombat() then A.Print("Item Marking Mode is unavailable during combat."); return end
    A.mode = not A.mode
    A.Refresh()
end

local function resumeFeatures(state)
    A.Store:BaselineRules(state)
    if not A.IsEnabled() then return end
    A.Bags:InstallHooks()
    A.Mail:InstallHooks()
    A.Operations:InstallJunkGuard()
end

function A.SetFeatureEnabled(state, enabled)
    if A.readOnly or not A.states[state] or type(enabled) ~= "boolean" or A.IsFeatureEnabled(state) == enabled then return end
    A.db.features[state] = enabled
    if enabled then
        if A.merchantOpen and state ~= "junk" then A.Protection:BaselineBuybackMark(state) end
        resumeFeatures(state)
    elseif state == "junk" or state == "bank" then
        A.Operations:Cancel(nil, state)
    elseif A.IsMailMark(state) then
        A.Mail:Pause(state)
    end
    if not A.AnyFeatureEnabled() then A.mode = false end
    A.Settings:RulesChanged()
    A.Refresh()
end

function A.SetOption(key, value)
    if A.readOnly then return end
    local previous = A.db[key]
    if key == "recipient" then A.Store:SetRecipient(value) else A.db[key] = value end
    if key == "enabled" and value and not previous then
        resumeFeatures()
    elseif key == "rememberItemTypes" and value and not previous and A.Store:HasAutomaticMarks() then
        A.Store:BaselineRules("rememberItemTypes")
    end
    if key == "enabled" and not value then
        A.mode = false
        A.Operations:Cancel()
        A.Mail:Pause()
    end
    if key == "autoSellJunk" and not value then A.Operations:CancelAutomatic("junk") end
    if key == "autoAttachMail" and not value then A.Operations:CancelAutomatic("mail") end
    if key == "autoDepositBank" and not value then A.Operations:CancelAutomatic("bank") end
    if key == "autoFillRecipient" or key == "recipient" then A.Mail:QueueDraftUpdate() end
    A.Refresh()
end
