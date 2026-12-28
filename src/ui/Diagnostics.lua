-- On-demand, read-only support reports. Keep diagnostic reads separate from
-- refresh/protection code so inspecting a failure cannot silently repair it.
local _, A = ...
local Diagnostics = {}
A.Diagnostics = Diagnostics

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value, second = pcall(fn, ...)
    if ok and A.Safe(value) then return value, A.Safe(second) and second or nil end
end

local function value(data)
    if not A.Safe(data) or data == nil then return "unknown" end
    local kind = type(data)
    if kind == "boolean" or kind == "number" then return tostring(data) end
    if kind == "string" then return data:gsub("[%c|]", " "):sub(1, 100) end
    return "unreadable"
end

local function metadata(location)
    local link = location and C_Item and read(C_Item.GetItemLink, location)
    local cached, spellID, consumable
    if type(link) == "string" and link ~= "" then
        cached = read(C_Item.GetItemInfo, link) ~= nil
        consumable = read(C_Item.IsConsumableItem, link)
        if type(C_Item.GetItemSpell) == "function" then
            local ok, _, id = pcall(C_Item.GetItemSpell, link)
            if ok and A.Safe(id) then spellID = id end
        end
    end
    return "cached=" .. value(cached) .. ", spellID=" .. value(spellID) .. ", consumable=" .. value(consumable)
end

-- The latest sale or attachment queue result. It holds no recipient name.
-- This character's materials marked for Mail, such as "cloth,herbs", or "none".
local function materialList()
    local keys = {}
    for _, material in ipairs(A.MailRoutes.materials) do
        if A.Store:MarksMaterial(material.key) then keys[#keys + 1] = material.key end
    end
    return #keys > 0 and table.concat(keys, ",") or "none"
end

-- This character's crafting professions, such as "Leatherworking,Tailoring", or "none".
local function professionList()
    local names = {}
    for skill in pairs(A.char.professions) do names[#names + 1] = A.MailRoutes.crafts[skill] end
    table.sort(names)
    return #names > 0 and table.concat(names, ",") or "none"
end

-- Whether BagMarks found Blizzard's bags. Each bag window it hooked directly
-- is a frame key in Bags.hooks; the other hooks have string keys.
local function blizzardBags()
    local hooks, windows = A.Bags.hooks, 0
    for key in pairs(hooks) do
        if type(key) == "table" then windows = windows + 1 end
    end
    local settings = ContainerFrameSettingsManager
    return "BlizzardBags: slotHook=" .. value(hooks["bag-init"] == true) .. ", windowHooks=" .. windows
        .. ", bankHook=" .. value(hooks["bank-item"] == true) .. ", tooltipHook=" .. value(hooks.tooltip == true)
        .. ", combined=" .. value(settings and read(settings.IsUsingCombinedBags, settings))
end

-- Item buttons that carry BagMarks' marks and clicks, and how many show now:
-- Blizzard's own, and those of a supported bag addon.
local function itemButtons()
    local count = { blizzard = 0, blizzardShown = 0, addon = 0, addonShown = 0 }
    for button in pairs(A.Bags.overlays) do
        local kind = A.Bags.views[button] and "addon" or "blizzard"
        count[kind] = count[kind] + 1
        if read(button.IsVisible, button) then count[kind .. "Shown"] = count[kind .. "Shown"] + 1 end
    end
    return "ItemButtons: Blizzard=" .. count.blizzard .. " (shown " .. count.blizzardShown .. "), bag addon="
        .. count.addon .. " (shown " .. count.addonShown .. ")"
end

-- Every other loaded addon, to spot conflicts. Names only, without Blizzard's.
local function otherAddOns()
    local names, total = {}, C_AddOns and read(C_AddOns.GetNumAddOns)
    for index = 1, type(total) == "number" and total or 0 do
        local name = read(C_AddOns.GetAddOnInfo, index)
        if type(name) == "string" and name ~= A.name and not name:find("^Blizzard_") and read(C_AddOns.IsAddOnLoaded, index) then
            names[#names + 1] = value(name)
        end
    end
    table.sort(names)
    return "OtherAddOns (" .. #names .. "): " .. (#names > 0 and table.concat(names, ", ") or "none")
end

local function merchantWindow()
    local _, vendor = read(A.API.MerchantWindow, A.API)
    return "MerchantWindow: shown=" .. value(A.API:WindowVisible(MerchantFrame))
        .. ", tab=" .. value(MerchantFrame and MerchantFrame.selectedTab)
        .. ", ready=" .. value(A.API:MerchantReady())
        .. ", pending=" .. value(A.Operations.autoSalePending ~= nil)
        .. ", vendor=" .. value(vendor or "none")
end

local function bankWindow()
    local _, live = read(A.API.BankWindow, A.API)
    return "BankWindow: live=" .. value(live or "none")
        .. ", ready=" .. value(read(A.API.BankReady, A.API))
        .. ", pending=" .. value(A.Operations.autoDepositPending ~= nil)
end

local function lastQueue()
    local last = A.Operations.lastResult
    if not last then return "none" end
    return value(last.kind) .. ", completed=" .. value(last.completed) .. ", result=" .. value(last.result)
end

-- Read the actual labels before scanning. A failed paint can leave them
-- behind the internal page number. Never include the player's search text.
local function overview()
    local settings = A.Settings
    local list = settings.overview
    if not list or not settings.panels.Overview:IsVisible() then return "Overview: closed" end
    local function label(widget)
        -- An empty label returns nil, so tell it apart from a failed read.
        local ok, text = pcall(widget.GetText, widget)
        if ok and A.Safe(text) and (text == nil or text == "") then return "empty" end
        return ok and value(text) or "unknown"
    end
    local search = read(settings.bagSearch.GetText, settings.bagSearch)
    return "Overview: page=" .. value(list.page) .. "/" .. value(list.pages)
        .. ", range=" .. label(list.count) .. ", filter=" .. value(list.filter or "all")
        .. ", vendor=" .. label(settings.summary.junk.total) .. ", held=" .. label(settings.summary.held.total)
        .. ", searching=" .. value(type(search) == "string" and search ~= "")
end

-- Whether the sale or mail helper would use a marked stack now, and why not.
-- Mail destinations are described by their rule, never by character name.
local function helperStatus(item, state)
    if not A.API:IsCarriedBag(item.bag) then return "stored in the bank; helpers use carried bags only" end
    local ok, blocker = pcall(A.Operations.Blocker, A.Operations, item, state)
    local status = not ok and "unknown" or blocker and ("kept, " .. (A.Operations.holdReasons[blocker] or value(blocker))) or "ready"
    if A.IsMailMark(state) then
        local resolved, to, source = pcall(A.MailRoutes.Resolve, A.MailRoutes, item.itemID, state, item.link, item.guid)
        status = status .. "; destination=" .. (not resolved and "unknown"
            or ((to and "assigned" or "none") .. " (" .. value(source) .. ")"))
    end
    return status
end

function Diagnostics:Report(itemID)
    local mailbox = A.API:MailInteractionActive()
    local risk = read(A.Protection.RiskyContext, A.Protection)
    local counts = A.Rules:Counts()
    local lines = {
        "BagMarks " .. A.version .. " diagnostics",
        "ProtectionRevision=" .. value(A.protectionRevision),
        "Client=" .. value(read(GetBuildInfo)) .. "; combat=" .. value(A.InCombat()),
        "Enabled=" .. value(A.IsEnabled()) .. "; readOnly=" .. value(A.readOnly) .. "; itemAPI=" .. value(A.API.available),
        "Features: Locked=" .. value(A.IsFeatureEnabled("locked")) .. ", Junk=" .. value(A.IsFeatureEnabled("junk"))
            .. ", Mail=" .. value(A.IsFeatureEnabled("mail")) .. ", Disenchant=" .. value(A.IsFeatureEnabled("disenchant"))
            .. ", AuctionHouse=" .. value(A.IsFeatureEnabled("auction")) .. ", PlayerBank=" .. value(A.IsFeatureEnabled("bank"))
            .. ", BankCharacter=" .. value(A.IsFeatureEnabled("bankAlt")),
        "MarkingMode=" .. value(A.mode) .. "; gestureActive=" .. value(read(A.Interaction.Active, A.Interaction)),
        "Controls=" .. A.Interaction:Hint(),
        "Keys: markingMode=" .. value(read(A.Bindings.Text, A.Bindings))
            .. ", markHovered=" .. value(read(A.Bindings.Text, A.Bindings, A.Bindings.hoverAction)),
        "Theme=" .. value(A.db.theme) .. "; markSize=" .. value(A.MarkSize()) .. "; position=" .. value(A.db.iconPosition)
            .. "; icons=" .. value(A.db.overlays) .. "; labels=" .. value(A.db.tooltips),
        blizzardBags(),
        itemButtons(),
        overview(),
        "MarkingClicks: caught=" .. A.Bags.clicks.caught .. ", missed=" .. A.Bags.clicks.missed,
        "EllesmereRegistered=" .. value(A.Ellesmere.registered ~= nil),
        "EllesmereRefreshEnabled=" .. value(EUI_Bags and EUI_Bags.refreshEnabled),
        "Baganator: loaded=" .. value(Baganator ~= nil and not A.DaylightUI:Shim()) .. ", registered=" .. value(A.Baganator.registered == true)
            .. ", inCorner=" .. value(A.Baganator:Active() == true)
            .. "; Bagnon: loaded=" .. value(Bagnon ~= nil) .. ", hooked=" .. value(A.Bagnon.hooked == true)
            .. "; BetterBags: hooked=" .. value(A.BetterBags.registered == true)
            .. "; DaylightUI: bags=" .. value(A.DaylightUI:Shim()),
        "Contexts: merchant=" .. value(A.merchantOpen) .. ", mail=" .. value(A.mailOpen)
            .. ", trade=" .. value(A.tradeOpen) .. ", bank=" .. value(A.bankOpen) .. ", auction=" .. value(A.auctionOpen),
        merchantWindow(),
        bankWindow(),
        "LiveMailbox=" .. value(mailbox) .. "; riskyContext=" .. value(risk),
        "Targeting: active=" .. value(read(SpellIsTargeting)) .. ", item=" .. value(read(SpellCanTargetItem))
            .. ", itemID=" .. value(read(SpellCanTargetItemID)),
        "HoldsAvailable=" .. value(A.Protection.holdsAvailable) .. "; syncing=" .. value(A.Protection.syncing == true)
            .. "; stopping=" .. value(A.Protection.stopping == true),
        "CursorProtection: pending=" .. value(A.Protection.cursorCheck ~= nil)
            .. ", checks=" .. value(A.Protection.cursorChecks or 0) .. ", returns=" .. value(A.Protection.cursorReturns or 0),
        "AutoSell=" .. value(A.db.autoSellJunk) .. "; autoDeposit=" .. value(A.db.autoDepositBank)
            .. "; rememberItemTypes=" .. value(A.db.rememberItemTypes)
            .. "; materialMarks=" .. materialList()
            .. "; keepProfessionMaterials=" .. value(A.db.keepProfessionMaterials) .. "; professions=" .. professionList()
            .. "; mailAutofill=" .. value(A.db.autoFillRecipient)
            .. "; mailAutoAttach=" .. value(A.db.autoAttachMail)
            .. "; recipientConfigured=" .. value(A.char.recipient ~= "" or next(A.db.mailRoutes) ~= nil or A.Rules:HasRecipients()),
        "Rules: item=" .. counts.account.id .. ", name=" .. counts.account.name .. ", material=" .. counts.account.category
            .. ", quality=" .. counts.account.quality .. "; character item=" .. counts.character.id
            .. ", name=" .. counts.character.name .. ", material=" .. counts.character.category .. ", quality=" .. counts.character.quality,
        "Sale safeguards quality=" .. A.db.protectQuality .. ", gold=" .. A.db.protectGold .. ", minutes=" .. A.db.protectBuyback,
        "SupplyStock=" .. value(A.char.supplyStock) .. ", professionRouting=" .. value(A.char.routeProfessions)
            .. ", trackCleanup=" .. value(A.char.trackCleanup) .. ", incompleteBags=" .. value(A.Store.incompleteCarried),
        "Mail draft: senderKnown=" .. value(A.MailRoutes:PlayerAddress() ~= nil)
            .. ", composeVisible=" .. value(SendMailFrame and SendMailFrame:IsVisible() or false)
            .. ", waitingForSender=" .. value(A.Mail.pending and A.Mail.pending.waitingForSender or false),
        "LastQueue=" .. lastQueue(),
        otherAddOns(),
    }
    if A.mailOpen and mailbox == false then
        lines[#lines + 1] = "Mailbox flag is stale: the client reports that mailing has ended."
    end
    if A.InCombat() then
        lines[#lines + 1] = "Inventory details paused during combat. Refresh after combat ends."
        return table.concat(lines, "\n")
    end
    if not A.API.available then
        lines[#lines + 1] = "Inventory details unavailable: required item APIs are missing."
        return table.concat(lines, "\n")
    end

    local items = {}
    local scanned = A.API:Scan(true)
    local plans = {}
    if A.CanAct() then
        local ok, rows = pcall(A.Operations.Plan, A.Operations, scanned, nil, A.db.autoSellJunk)
        if ok then
            local vendor, held = 0, 0
            for _, row in ipairs(rows) do
                plans[row.guid] = row
                if row.held then held = held + 1
                elseif row.kind == "junk" then vendor = vendor + 1 end
            end
            lines[#lines + 1] = "Bag plan: stacks=" .. #rows .. ", vendor=" .. vendor .. ", held=" .. held
        end
    end
    for _, item in pairs(scanned) do
        if (itemID and item.itemID == itemID) or (not itemID and A.char.marks[item.guid]) then
            items[#items + 1] = item
        end
    end
    table.sort(items, function(a, b)
        if a.bag == b.bag then return a.slot < b.slot end
        return a.bag < b.bag
    end)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Readable items" .. (itemID and (" matching " .. itemID) or " with marks") .. ": " .. #items
    -- Bound report length, not identity. Filtering by item ID only chooses what
    -- to describe; marks and hold ownership are still checked per live GUID.
    for index = 1, math.min(#items, 40) do
        local item = items[index]
        local state = A.Store:Get(item.guid)
        local saved = A.char.marks[item.guid]
        local label = A.states[state] or (saved and (A.states[saved.state] .. " (paused)")) or "Normal"
        local owned = A.Protection.held[item.guid] == true
        local release = A.Protection.releases and A.Protection.releases[item.guid]
        local nativeHeld = C_Item and read(C_Item.IsLocked, item.location)
        local lookup = C_Item and read(C_Item.GetItemLocation, item.guid)
        local matches = lookup and read(C_Item.GetItemGUID, lookup) == item.guid
        local slotReusable = read(A.API.IsReusable, A.API, item.location)
        local lookupReusable
        if matches then lookupReusable = read(A.API.IsReusable, A.API, lookup) end
        local reason
        if release then reason = "Unlock requested; the client has not confirmed the item is free."
        elseif not A.IsEnabled() or (saved and not state) then reason = "BagMarks actions for this item are paused."
        elseif A.IsMailMark(state) and A.merchantOpen then reason = "Merchant protection reserves this stack for mailing."
        elseif state == "bank" and A.merchantOpen then reason = "Merchant protection reserves this stack for this character's bank."
        elseif state ~= "locked" then reason = owned and "Owned hold awaiting release." or "This mark permits ordinary item use."
        elseif A.Protection.syncing then reason = "Protection synchronization is active."
        elseif A.mailOpen and mailbox == false then reason = "Stale mailbox flag is blocking reusable use."
        elseif risk ~= false then reason = "Transfer or item-targeting protection is active or unreadable."
        elseif not matches then reason = "The GUID lookup cannot confirm this item."
        elseif owned then reason = "Item has an owned hold awaiting reconciliation."
        elseif nativeHeld == true or item.busy then reason = "Client reports the item busy; BagMarks has no owned hold."
        elseif nativeHeld ~= false then reason = "Client hold status is unavailable."
        else reason = "Ordinary use, equipping, and inventory movement are allowed by protection." end
        lines[#lines + 1] = "Item " .. item.itemID .. "; bag=" .. item.bag .. "; slot=" .. item.slot
            .. "; mark=" .. label .. "; review=" .. value(A.char.review[item.guid] == true)
        lines[#lines + 1] = "  " .. reason
        if state == "junk" or A.IsReservedMark(state) then lines[#lines + 1] = "  Helper: " .. helperStatus(item, state) end
        local plan = plans[item.guid]
        if plan then
            lines[#lines + 1] = "  Planned=" .. plan.count .. "/" .. plan.whole .. ", reserve=" .. A.Stock:Target(item.itemID)
                .. ", held=" .. (plan.held or "none") .. ", safeguard=" .. (plan.guard or "none")
        end
        lines[#lines + 1] = "  reusable: slot=" .. value(slotReusable) .. ", lookup=" .. value(lookupReusable)
            .. "; held: native=" .. value(nativeHeld) .. ", owned=" .. value(owned) .. "; busy=" .. value(item.busy)
        lines[#lines + 1] = "  Lookup data: " .. metadata(matches and lookup or nil)
        lines[#lines + 1] = "  Release: state=" .. (release and release.state or "none")
            .. ", method=" .. (release and release.method or "none")
    end
    if #items > 40 then
        lines[#lines + 1] = "Showing 40 items. Use /bm debug ITEM_ID to narrow the report."
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Report reads state only. Closed-bank items are not scanned."
    return table.concat(lines, "\n")
end

function Diagnostics:Create()
    if self.frame then return end
    -- Lift the backdrop and all its children together, including when opened
    -- over an item editor or another addon dialog.
    local f = A.UI.Window("BagMarksDiagnostics", "BagMarks diagnostics", 500, 390, nil, "TOOLTIP")
    A.UI.Label(f, "Select all, then press Ctrl+C to copy this report.", 20, -42, "GameFontHighlightSmall")
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelInputScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 24, -72)
    scroll:SetSize(450, 260)
    scroll.hideCharCount = true
    scroll.CharCount:Hide()
    local edit = scroll.EditBox
    edit:SetWidth(430)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(0)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    f:SetScript("OnHide", function() edit:ClearFocus() end)
    self.selectAll = A.UI.Button(f, "Select all", 140, 20, -350, function()
        edit:SetFocus()
        edit:HighlightText()
    end)
    self.refresh = A.UI.Button(f, "Refresh", 140, 180, -350, function() self:Show(self.itemID) end)
    A.UI.Button(f, "Close", 140, 340, -350, function() f:Hide() end)
    self.frame, self.edit, self.scroll = f, edit, scroll
end

function Diagnostics:Show(itemID)
    self:Create()
    if A.Bindings.capture and A.Bindings.capture:IsShown() then A.Bindings:StopCapture() end
    self.itemID = itemID
    self.edit:SetText(self:Report(itemID))
    self.frame:Show()
    self.frame:Raise()
    self.scroll:SetVerticalScroll(0)
end

function Diagnostics:Open(message)
    local text = (message or ""):match("^%s*(.-)%s*$")
    local itemID = text ~= "" and tonumber(text) or nil
    if text ~= "" and (not text:match("^%d+$") or not itemID or itemID < 1 or itemID > 2147483647) then
        A.Print("Use /bm debug or /bmcheck, optionally followed by an item ID (for example, /bm debug 211527).")
        return false
    end
    self:Show(itemID)
    return true
end
