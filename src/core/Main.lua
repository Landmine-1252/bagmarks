-- Lifecycle and event routing. Inventory refreshes are delayed and combined;
-- protection checks that must react before the next click run synchronously.
local addonName, A = ...
local frame = CreateFrame("Frame")
A.eventFrame = frame

local function updateInventory()
    local scan = A.pendingRefresh == "inventory"
    A.pendingRefresh = false
    if not A.IsEnabled() then return end
    if scan then A.Store:RefreshInventory() end
    A.Refresh()
end

local function queueRefresh(scan)
    if not A.IsEnabled() then return end
    -- Inventory changes take precedence over a pending repaint. Opening bags,
    -- switching tabs and loading UI addons do not change their contents.
    if A.pendingRefresh then
        if scan then A.pendingRefresh = "inventory" end
        return
    end
    A.pendingRefresh = scan and "inventory" or "display"
    C_Timer.After(0, updateInventory)
end
A.QueueRefresh = queueRefresh

local function closeMail()
    local wasOpen = A.mailOpen
    A.mailOpen = false
    A.Mail:Close()
    if wasOpen then
        A.Operations:Cancel(nil, "mail")
        A.Refresh() -- Release our reusable-item holds only after every risk ends.
        queueRefresh(true)
    end
end

function A.Mail:OpenMailbox()
    local opening = not A.mailOpen
    A.mailOpen = true
    if opening then
        self.received = nil
        A.Operations:NewVisit("mail")
        A.Protection:Refresh()
    end
    self:InstallHooks()
    if opening and A.mailOpen and self:Available() then self:NewDraft(true) end
    queueRefresh()
end

local function isMailboxInteraction(kind)
    local mailType = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo
    return A.Safe(kind) and type(kind) == "number" and A.Safe(mailType) and kind == mailType
end

local function reconcileMail()
    -- The MAIL_SHOW flag can outlive the actual mailbox interaction.
    -- Only an explicit false clears the flag; a hidden custom UI or unavailable
    -- API cannot weaken protection while the mailbox is still active.
    if A.mailOpen and A.API:MailInteractionActive() == false then closeMail() end
end

function A.Slash(message)
    local command = (message or ""):match("^%s*(%S*)"):lower()
    if command == "" then A.Settings:Toggle()
    elseif command == "sell" then A.Operations:PreviewJunk()
    elseif command == "deposit" then A.Operations:DepositBank(false)
    elseif command == "attach" then
        if message:find("^%s*%S+%s+%S") then
            A.Print("Type the recipient in the To field, then use /bm attach on its own.")
        elseif not A.Mail:Available() then
            A.Print("Enable mail in BagMarks settings first.")
        else A.Operations:AttachMail(false) end
    elseif command == "stop" then A.Operations:Stop()
    elseif command == "mode" then A.ToggleMode()
    elseif command == "minimap" then A.SetOption("minimap", not A.db.minimap)
    elseif command == "theme" then A.CycleTheme()
    elseif command == "suggestions" then A.Settings:ShowSuggestions()
    elseif command == "overview" then A.Settings:OpenPage("Overview")
    elseif command == "review" then A.Settings:OpenReview("rules")
    elseif command == "cleanup" then A.Settings:OpenReview("cleanup")
    elseif command == "stock" then A.Settings:OpenPage("Stock")
    elseif command == "professions" then A.Settings:OpenPage("Professions")
    elseif command == "safeguards" then A.Settings:OpenPage("Safeguards")
    elseif command == "backup" then
        A.Settings:SelectTab("Backup")
        A.Settings.frame:Show()
        A.Settings.frame:Raise()
    elseif command == "debug" then A.Diagnostics:Open(message:match("^%s*%S+%s*(.-)%s*$"))
    elseif command == "reset" then
        local shortcut = A.Interaction:Shortcut(A.defaults)
        A.UI:Confirm("Reset BagMarks settings?", "Turn on automatic Junk sales, deposits and mail attachments. Clear mail recipients, preferred crafters, this character's routing preferences and review history.\n\nItem rules keep their marks but are paused until you turn on Apply saved item rules in General.\n\nYour marks, stock targets and keybindings are kept.\n\nDefault shortcut: " .. shortcut, "Reset settings", function() A.Store:ResetSettings() end)
    else
        A.Print("/bm opens settings. Use /bm mode to mark several items.")
        A.Print("/bm stop interrupts a batch. Use /bm sell to review Junk, /bm deposit to bank items or /bm attach to prepare a letter.")
        A.Print("/bm minimap toggles the minimap button. /bm theme changes your icons.")
        A.Print("/bm backup exports or imports your settings and item rules.")
        A.Print("/bm suggestions shows rules for items you often sell or mail.")
        A.Print("/bm overview shows destinations. /bm review approves rules. /bm cleanup reviews clutter.")
        A.Print("/bm stock sets quantities. /bm professions routes materials. /bm safeguards protects Junk.")
        A.Print("/bm reset restores preferences. /bm debug or /bmcheck opens diagnostics.")
    end
end

local function initialize()
    -- SavedVariables are available at our ADDON_LOADED event. Establish API
    -- capabilities and sanitized state before any UI callback can use them.
    A.API:Initialize()
    A.Store:Initialize()
    A.ready = true
    SLASH_BAGMARKS1, SLASH_BAGMARKS2 = "/bagmarks", "/bm"
    SlashCmdList.BAGMARKS = A.Slash
    SLASH_BAGMARKSCHECK1 = "/bmcheck"
    SlashCmdList.BAGMARKSCHECK = function(message) A.Diagnostics:Open(message) end
    A.Bags:InstallHooks()
    A.Minimap:Create()
    A.Diagnostics:Create()
    A.Settings:RegisterCategory()
    A.Protection:ObserveBulkSales()
    A.Insights:WatchBuyback()
    A.Mail:InstallHooks()
    A.Operations:InstallJunkGuard()
    if A.Store.freshStart then
        A.Print("BagMarks " .. A.version .. " starts fresh. Marks, rules and settings from earlier versions were cleared. Lock the items you want to protect again.")
    end
    if A.readOnly then A.Print("Saved data belongs to a newer version. BagMarks is inactive and has preserved it.")
    elseif not A.API.available then A.Print("Required modern inventory APIs are missing. Item marking and helpers are inactive.") end
    queueRefresh(true)
end

-- One dispatch table also supplies the event registrations.
local events = {}

function events.ADDON_LOADED(name)
    if name == addonName then
        initialize()
    elseif A.ready then
        -- Blizzard panels and replacement bags can arrive after login.
        A.Bags:InstallHooks()
        A.Mail:InstallHooks()
        A.Operations:InstallJunkGuard()
        A.Settings:RegisterCategory()
        queueRefresh()
    end
end

local function playerIdentityChanged()
    if A.IsEnabled() then
        if A.MailFeaturesEnabled() then A.MailRoutes:RememberPlayer() end
        local row = A.Stock:Remember()
        if row and not row.seen then queueRefresh(true) end
        A.Settings:RulesChanged()
        if A.Mail.pending and A.Mail.pending.waitingForSender then A.Mail:QueueDraftUpdate() end
    end
end

function events.UNIT_NAME_UPDATE(unit)
    if not A.Safe(unit) or unit ~= "player" then return end
    playerIdentityChanged()
    if A.Store:NeedsItemData() then queueRefresh(true) end
end

function events.PLAYER_ENTERING_WORLD()
    A.MailRoutes:RememberProfessions()
    playerIdentityChanged()
    queueRefresh(true)
end
events.PLAYER_LOGIN = events.PLAYER_ENTERING_WORLD

-- Learning or dropping a profession changes which materials stay here.
function events.SKILL_LINES_CHANGED()
    A.MailRoutes:RememberProfessions()
    A.Stock:Remember()
    queueRefresh()
end

function events.PLAYER_LOGOUT()
    local field = A.Settings:EditingRecipient()
    if field then field:ClearFocus() end
    A.Operations:Cancel()
    A.Protection:Stop()
end

function events.PLAYER_REGEN_DISABLED()
    A.mode = false
    A.Bindings:StopCapture()
    A.Operations:Cancel()
    A.Minimap:StopDrag()
    A.Refresh()
end

function events.PLAYER_REGEN_ENABLED()
    A.Bags:CreateCombatInput()
    A.Bags:RefreshCombatInput()
    A.Operations:InstallJunkGuard()
    A.Mail:QueueDraftUpdate()
    queueRefresh(true)
end

function events.MERCHANT_SHOW()
    local opening = not A.merchantOpen
    A.merchantOpen = true
    if opening then
        A.Operations:NewVisit("junk")
        A.Protection:MerchantOpened()
        A.Insights:IndexBuyback()
        A.Store:RefreshInventory()
        A.Protection:SyncHolds()
    end
    A.Operations:InstallJunkGuard()
    queueRefresh()
    if opening then
        A.Operations:AutoSellJunk()
        C_Timer.After(1, function() A.Operations:CheckMerchantWindow() end)
    end
end

function events.MERCHANT_CLOSED()
    A.merchantOpen = false
    A.Protection:MerchantClosed()
    A.Operations:Cancel(nil, "junk")
    A.Refresh()
end

function events.MERCHANT_UPDATE()
    A.Protection:CheckBuyback()
    -- The event can run inside BuybackItem, before its post-hook.
    if not A.Insights.reindex then
        A.Insights.reindex = true
        C_Timer.After(0, function()
            A.Insights.reindex = nil
            A.Insights:IndexBuyback()
        end)
    end
    queueRefresh()
end

function events.TRADE_SHOW()
    A.tradeOpen = true
    A.Protection:Refresh()
    A.Bags:Refresh()
end

function events.TRADE_CLOSED()
    A.tradeOpen = false
    A.Protection:SyncHolds()
    A.Bags:Refresh()
end

function events.TRADE_UPDATE() A.Protection:CheckTrade() end
events.TRADE_PLAYER_ITEM_CHANGED = events.TRADE_UPDATE
events.TRADE_ACCEPT_UPDATE = events.TRADE_UPDATE

function events.MAIL_SHOW() A.Mail:OpenMailbox() end
events.MAIL_CLOSED = closeMail

function events.PLAYER_INTERACTION_MANAGER_FRAME_SHOW(kind)
    if isMailboxInteraction(kind) then A.Mail:OpenMailbox() end
end

function events.PLAYER_INTERACTION_MANAGER_FRAME_HIDE(kind)
    if not A.mailOpen or not isMailboxInteraction(kind) then return end
    reconcileMail()
    -- Re-read next frame if the server interaction has not ended yet.
    if A.mailOpen then C_Timer.After(0, reconcileMail) end
end

function events.MAIL_SEND_SUCCESS()
    A.Operations:Cancel(nil, "mail")
    if A.IsEnabled() and A.Mail:Available() then A.Mail:Sent() end
    queueRefresh(true)
end

function events.MAIL_FAILED()
    local sending = A.Mail.sending
    A.Mail.sending, A.Mail.submission, A.Mail.continueAfterSend = nil, nil, nil
    if sending and A.API:ComposeOpen() and SendMailFrame_CanSend then SendMailFrame_CanSend() end
    A.Operations:RefreshButtons()
end

function events.MAIL_SEND_INFO_UPDATE()
    A.Protection:CheckMail()
    A.Mail:QueueDraftUpdate()
    queueRefresh()
end

local function bankChanged(open)
    local opening = open and not A.bankOpen
    A.bankOpen = open
    if opening then A.Operations:NewVisit("bank") end
    if not open then A.Operations:Cancel(nil, "bank") end
    A.Protection:SyncHolds()
    queueRefresh(true)
    if opening then A.Operations:DepositBank(true) end
end
function events.BANKFRAME_OPENED() bankChanged(true) end
function events.BANKFRAME_CLOSED() bankChanged(false) end
function events.PLAYERBANKSLOTS_CHANGED()
    if A.bankOpen then queueRefresh(true) end
end
events.PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED = events.PLAYERBANKSLOTS_CHANGED

local function auctionChanged(open)
    A.auctionOpen = open
    A.Protection:SyncHolds()
    queueRefresh()
end
function events.AUCTION_HOUSE_SHOW() auctionChanged(true) end
function events.AUCTION_HOUSE_CLOSED() auctionChanged(false) end

function events.CURSOR_CHANGED()
    if not A.IsEnabled() then return end
    A.Protection:QueueCursorCheck()
    A.Bags:RefreshCombatInput()
end

function events.DELETE_ITEM_CONFIRM(_, _, _, _, guid)
    -- The fifth argument identifies the item. Return the cursor synchronously.
    A.Protection:ReturnCursor(guid, true)
    A.Protection:SyncHolds()
end

function events.MODIFIER_STATE_CHANGED()
    if not A.IsEnabled() then return end
    A.Bags:Refresh()
    A.Operations:RefreshButtons()
    A.Hover:Refresh()
end

function events.CURRENT_SPELL_CAST_CHANGED()
    A.Protection:SyncHolds()
    events.MODIFIER_STATE_CHANGED()
end

function events.UPDATE_BINDINGS() A.Settings:Refresh() end
-- Repairs, spells, other sellers and other addons report errors at the same
-- NPC. Only a refusal of the queue's own request type stops it early.
function events.UI_ERROR_MESSAGE(errorType, message)
    A.Operations:ClientError(errorType, message)
end

function events.ITEM_DATA_LOAD_RESULT(id, success)
    A.Settings:RuleItemLoaded(id, success)
    if A.Mail.provisionalSubject then A.Mail:QueueDraftUpdate() end
    if A.Store.incompleteInventory then queueRefresh(true); return end
    if not A.Safe(id) then return end
    local priceLoaded = A.Safe(success) and success and A.Settings:NeedsVendorPrice(id)
    if A.Store:NeedsItemData(id) or priceLoaded then queueRefresh(true) end
end
events.GET_ITEM_INFO_RECEIVED = events.ITEM_DATA_LOAD_RESULT

function events.BAG_UPDATE()
    -- The player can open a stack menu before the combined bag update arrives.
    A.Store.inventoryDirty = true
end

function events.BAG_UPDATE_DELAYED()
    if not A.IsEnabled() then return end
    -- Reserve freshly marked outgoing stacks before a competing seller's deferred pass.
    local immediate = A.merchantOpen and A.Store:HasAutomaticMarks()
    if immediate then A.Store:RefreshInventory() end
    A.Protection:SyncHolds()
    A.Protection:CheckBuyback()
    if A.Mail.pending and (A.Mail.pending.waitingForSender or A.Mail.pending.waitingForSlots) then
        A.Mail:QueueDraftUpdate()
    end
    queueRefresh(not immediate)
end

function events.ITEM_LOCK_CHANGED()
    A.Protection:SyncHolds()
    queueRefresh()
end

function events.BAG_CONTAINER_UPDATE() queueRefresh() end
events.BAG_OPEN = events.BAG_CONTAINER_UPDATE
events.BAG_CLOSED = events.BAG_CONTAINER_UPDATE

frame:SetScript("OnEvent", function(_, event, ...)
    if A.ready or event == "ADDON_LOADED" then events[event](...) end
end)
for event in pairs(events) do
    -- Some optional notifications vary across client versions.
    pcall(frame.RegisterEvent, frame, event)
end

-- Button initialization, bag layout events and Ellesmere's item painter handle
-- discovery. Only interaction state needs a periodic check for missed events.
local elapsed = 0
local lastRisk, lastTab, lastJunkButton
frame:SetScript("OnUpdate", function(_, delta)
    if not A.ready then return end
    elapsed = elapsed + delta
    if elapsed < .2 then return end
    elapsed = 0
    if not A.IsEnabled() then return end
    -- A missed mailbox close can leave an item held even during combat.
    reconcileMail()
    if A.InCombat() then return end
    -- Some spell targets, merchant tabs and replacement UIs change without a
    -- bag event. A stable panel needs no repaint or repeat guard calculation.
    local risk = A.IsFeatureEnabled("locked") and A.Bags:RiskyContext() or false
    if risk ~= lastRisk then
        lastRisk = risk
        A.Protection:SyncHolds()
        A.Bags:Refresh()
    end
    local tab = A.merchantOpen and A.API:MerchantWindow() and MerchantFrame.selectedTab
    local junkButton = tab and MerchantSellAllJunkButton and MerchantSellAllJunkButton:IsVisible()
    if tab ~= lastTab or junkButton ~= lastJunkButton then
        lastTab, lastJunkButton = tab, junkButton
        A.Operations:RefreshButtons()
    end
end)
