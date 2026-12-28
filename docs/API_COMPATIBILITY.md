# Game APIs and limits

Notes for maintainers on the game APIs and hooks BagMarks uses, and what they can't do. APIs were checked against Blizzard's UI export for Forever 1.60.1 (70938), TOC 16001. [Pinned source](https://github.com/Gethe/wow-ui-source/commit/bebcb6bf309cf41b41bd74f8ca651e6a105b2676)

To check BagMarks' API calls against a local copy of that export:

```sh
python3 tools/audit_api.py /path/to/wow-ui-source
```

BagMarks tests that an API exists before it uses it. It never infers APIs from the interface number. Without the item identity APIs, item features turn off. Unreadable (secret) values are ignored.

BagMarks never calls `SendMail`, `AcceptTrade`, `DeleteCursorItem`, `RunMacroText`, `C_Item.DeleteItem` or `SetOverrideBinding`, and never replaces Blizzard or addon functions or click handlers. `tools/check.py` enforces this.

## Item identity

- A mark belongs to one stack, keyed by `C_Item.GetItemGUID`. It follows that GUID through sorting, banking and mail. An item ID, name or link never stands in for a GUID.
- Before every sale, attachment and deposit, BagMarks rereads the stack and checks its GUID, item link, mark, count and eligibility.
- A sale, a deposit or a sent letter clears the stack's mark. A refused action keeps it.
- Account data is in `BagMarksDB`: settings, rules and recipients. Character data is in `BagMarksCharDB`: marks, review flags, inventory observations and character settings. The save format is schema 11, unchanged since 1.6.0. An older save is discarded with one chat notice. A newer save is left alone and BagMarks stays inactive.
- Rule suggestions use optional fields in `BagMarksCharDB`. Only a confirmed BagMarks sale or a successfully sent BagMarks attachment with a manual Junk or Mail mark contributes. History keeps the last action, Mail destination and repeat flag for up to 100 item IDs. The character's preference is backed up. History stays local.
- Bulk approval revalidates the selected observations, player GUID, current rules, sale mode and destinations together. It snapshots the bags once and inserts exact character rules as a group. A per-rule baseline protects existing copies in bags that haven't loaded.

### Stack changes

The client reports counts and GUIDs, but not splits or merges. BagMarks compares each scan with the last one:

- A marked stack that grows keeps its mark when no other stack of that item shrank, because the items came from outside the bags. Units still on the cursor count as shrinking.
- It also keeps its mark when every stack that shrank had the same mark and none needed review, such as a sort combining two Mail stacks.
- Otherwise the stack needs review: the mark dims, and no helper uses the stack until the player picks a mark again.
- A Mail, Disenchant, Auction House or Bank Character stack that grows after the player takes mail from the inbox also needs review.
- A new stack from outside the bags takes the mark of the other stacks of that item if all of them are full and share that mark. A rule for the item decides instead, if there is one.
- A player split starts unmarked. New stacks cannot inherit a one-time supply limit or profession route through overflow. A merge involving one of these assignments needs review.

## Quantities and cross-character stock

- `BagMarksDB.targets` stores quantities by player GUID and item ID. `crafters` stores a preferred character GUID per crafting skill. Backups include both. A backup without those fields preserves existing choices. Reset keeps stock targets and clears crafter preferences.
- The local `roster` stores each known character's address, professions, carried quantities, last observation and incoming deliveries. It stays out of backups. The timestamp comes from `GetServerTime()`. Unreadable slots, equipped bags reporting zero slots, a busy cursor, a running queue or draft attachments defer the update. A missing or older-than-seven-days timestamp pauses supply to that character.
- Confirmed mail submitted through Blizzard's draft contributes to incoming stock for a known target. Taking inbox items enables reconciliation against positive bag-count changes during that mailbox visit. The client doesn't confirm which incoming letter a gain belongs to. A missing observation or a returned letter may need **Clear transit** after checking the destination.
- The planner reserves units by item ID across carried bags and the active destinations, in bag order. Unmarked and Locked copies contribute to the reserve. Known outgoing quantities, stacks awaiting review, busy items without an owned hold and existing draft attachments cannot fill a second request. Regular Mail also respects the recipient's outstanding quantity. Disenchant and Auction House use only the local reserve.
- When no equivalent whole stack fits, `C_Container.GetContainerNumFreeSlots` and a fresh slot read must identify a free ordinary bag slot. Junk needs a bag included in sales. `C_Container.SplitContainerItem` puts the requested quantity on the cursor. BagMarks verifies the cursor identity, uses `C_Container.PickupContainerItem` on the empty slot and checks both GUIDs, the link, the counts and the saved mark before proceeding. A new cursor identity also needs a matching `C_Item.GetStackCount` and item link. The queue stops if the client can't confirm the split. It never clears an unknown cursor item.
- The character save tracks item IDs during a split. After an interruption, newly seen stacks of the same item stay under review through the next complete bag scan with an empty cursor. This also covers a reload or a cursor that reported the source GUID. Look in **Overview → Held** to review them.
- The local `cleanup` table keeps the current count, observation days, increases and timestamps only for items in the last complete scan. An increase resets the steady-count interval. A decrease restarts both measurements. Review requires an unchanged count for 14 days across at least three days of observations, or three increases without a drop across multiple stacks. Eligibility excludes marked, disputed, busy, quest, refundable, mixed-link, reserved and locally used crafting items. The player chooses a mark and confirms the exact stacks.

## Bags

| Bag UI | How BagMarks finds item buttons |
| --- | --- |
| Blizzard bags | Hooks `ContainerFrameItemButtonMixin.Initialize`, which reaches every pooled slot, and `UpdateItems` on each bag window, because each window keeps its own copy. [ContainerFrame.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua) |
| Blizzard bank | `BankFrame.BankPanel:EnumerateValidItems()`. Each button gives `GetBankTabID` and `GetContainerSlotID`. [BankFrame.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/BankFrame.lua) |
| EllesmereUI Bags | `EUI_Bags.RegisterItemOverlayIcon(name, callback)`, which passes `(button, data)` for each painted slot. Marks and input sit on `button._textOverlay`, which covers the icon in grid and list views. [EUI_Bags_Slots.lua](https://github.com/EllesmereGaming/EllesmereUI/blob/main/EllesmereUIBags/EUI_Bags_Slots.lua) |
| Baganator | `Baganator.API.RegisterCornerWidget` discovers buttons. On Baganator 874, a secure post-hook on `SetItemDetails` updates the regular overlay even when another widget wins the corner. Category sorts can bypass that hook, so BagMarks also rereads the button's `BGR` details and checks the slot, item ID and any cached GUID against the live item. Buttons without the setter use the corner callback and `RequestItemButtonsRefresh()`. |
| Bagnon | A `hooksecurefunc` post-hook on `Bagnon.Item.Update`, which reaches all its bag and bank buttons. Only the `inventory` and `bank` frames get marks. |
| BetterBags | Listens for the `item/Updated` and `item/Clearing` messages of BetterBags' `Events` module, found with `LibStub("AceAddon-3.0"):GetAddon("BetterBags")`. Marks and input sit on each item's click button, a Blizzard container button that names its bag and slot. BetterBags skips the message for a slot it already drew, so BagMarks asks once for a full redraw (`bags/Redraw` with `buttons = true`) after it starts listening. [frames/item.lua](https://github.com/Cidan/BetterBags/blob/main/frames/item.lua) |
| DaylightUI Bags | DaylightUI 3.0.1 answers Baganator's corner widget calls with its own `Baganator` table, marked `DaylightUI = true`, when Baganator isn't loaded. BagMarks uses the corner callback and puts the mark on the widget frame, which DaylightUI places above its slot art. [Plugins.lua](https://github.com/dayightt/DaylightUI/blob/main/DaylightUI_Bags/Plugins.lua) |
| Any other bag addon | No icons or clicks. Item tooltips show the mark, and the hover key works, using the item GUID from the tooltip data of a stack BagMarks scanned. |

Forever, the `camelot` game type, loads `Mainline/ContainerFrame.lua` and then a small `Camelot/ContainerFrame.lua` that changes only empty-slot icons and the portrait mask.

Offline views, other characters' bags and the guild bank never show marks: Baganator's cached buttons have no bag ID, and Bagnon reports them with `IsCached()`. Before using a button, BagMarks checks that its bag, slot and item ID still match what was painted.

Ellesmere, Baganator and BetterBags can show identical stacks as one button. BagMarks treats such a button as a group: its icon shows only when every stack in it shares the mark, and a marking click opens a picker for the individual stacks.

BagMarks' calls run inside the other addon's paint. Errors there go to `geterrorhandler()` so the other addon keeps working. `OptionalDeps` loads these addons first when they're installed. No other addon's files, functions or saved settings are changed.

### Mark icons

The mark is a texture on the item button: ARTWORK sublevel -1 on Blizzard, Baganator and Bagnon buttons, below counts and cooldowns, and sublevel 1 on Ellesmere's base button. Medium marks are opaque and full-size marks use 0.6 alpha. Anchoring is protected in combat, so sizes, layers and anchors change only out of combat. In combat, existing icons repaint from the last layout, and new ones wait. [Item button template](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_ItemButton/Shared/ItemButtonTemplate.xml)

## Marking input

- **Click input.** Each item button gets an unprotected `Button` overlay, a child of the item button or of Ellesmere's host. It uses `SetMouseMotionEnabled(false)` so Blizzard keeps hover and tooltips, `RegisterForClicks("AnyUp")`, and `SetPassThroughButtons` for every mouse button except the marking one. Bag windows are toplevel: the client raises one when it opens or is clicked. An input outside the window ends up under the slot, which is why the input moved from `UIParent` to the item button in 1.8.0. [Script region API](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleScriptRegionAPIDocumentation.lua)
- **Gesture.** Shift + right-click opens the menu by default. Shift + left-click passes through to the game, as do shortcuts with extra modifiers. An occupied or unreadable cursor blocks marking. Saved shortcuts survive upgrades. **Marking → Reset mouse shortcut** restores only the modifier, button and click action.
- **Combat.** Overlays can't change in combat, so BagMarks makes one click receiver per mouse button beforehand. While the gesture's modifiers are held, it moves the matching receiver over the hovered slot.
- **Menus** use `MenuUtil.CreateContextMenu`, owned by the item button so releasing the modifiers doesn't close the menu.
- **Hover key.** `BAGMARKS_CYCLE_HOVERED` (**Mark hovered item**) and `BAGMARKS_TOGGLE_MODE` are normal `Bindings.xml` actions. Both start unbound and refuse keys already in use. The hover key finds the item through `GetMouseFoci()[1]` or its ancestors: a registered bag button, or a frame that owns `GameTooltip`, whose tooltip data gives the GUID. It does nothing while typing, capturing a key, holding an item on the cursor, targeting a spell or in combat.
- **Marking mode** lasts for the session only. It ends in combat.

## Rules

Rules live in `BagMarksDB.rules` for all characters and `BagMarksDB.characterRules[playerGUID]` for one character, in four buckets: `ids`, `names`, `categories` and `qualities`. Each rule can set a `mark`, a recipient `to`, its `order` and `off`.

- **Order.** Account and character rules share one list. The first rule that is on, matches and sets the field decides. The mark and the recipient are decided separately. A new rule goes above the first broader one: item ID before name, name before material, material before quality; longer name text, a single material and a narrower quality go first. The player can move it.
- **Matching.** Names are matched case-insensitively against the bag link, then `C_Item.GetItemNameByID`; `*` matches any text. Quality comes from `C_Item.GetItemQualityByID`. **Gear only** means class Weapon (2) or Armor (4). A stack whose data hasn't loaded waits for `ITEM_DATA_LOAD_RESULT`.
- **New copies only.** A character's first login records its existing stacks without marking them. A new rule marks only stacks that arrive later, unless the player chooses **Mark now**. Bank withdrawals count as arrivals, but a stack taken out of the bank never gets a Player Bank mark again.
- **Loops.** A Mail or Bank Character rule never marks a stack on the character it sends to. BagMarks follows each recipient's own rules to find loops, warns once per item per session, and leaves a looping stack unmarked. Other characters' material and default recipients aren't visible, so those hops aren't followed.

### Item classes

Crafting materials use the Trade Goods subclass from `C_Item.GetItemInfoInstant`, as in build 1.60.1.70959: Parts (1), Explosives (2) and Devices (3) are Engineering parts; Cloth (5); Leather (6); Metal & Stone (7); Cooking (8); Herb (9); Elemental (10); Enchanting (12); and Other (11), the obsolete Trade Goods (0) and anything unlisted are Other trade goods. There's no Jewelcrafting subclass, so gems are Other. [Item subclasses](https://wago.tools/db2/ItemSubClass?build=1.60.1.70959)

Mail recipients by kind use Cloth, Leather, Metal & Stone, Cooking and Herb. Cooking also covers 37 meal and drink ingredients filed elsewhere. Recipes use their profession subclass. Fourteen teaching items filed under the wrong subclass are matched by item ID. The Mage scrolls recipient covers 17 untranslated scroll IDs. [Item data](https://wago.tools/db2/Item?build=1.60.1.70959)

A character's professions come from `GetProfessions()` and the skill line, the seventh result of `GetProfessionInfo`, read at login and on `SKILL_LINES_CHANGED`. `src/features/Reagents.lua` lists the Trade Goods each crafting profession uses. `tools/build_reagents.py` generates it from build 1.60.1.70959's SkillLineAbility, SpellReagents and Item tables. Rerun it when a client update changes recipes.

## Mail

The recipient is chosen in this order:

1. Disenchant, Auction House and Bank Character marks go only to the Disenchanter, Auction alt or Bank character, or stay if none is set.
2. An item rule's recipient. A guild bank rule follows the Guild bank name set in Mail.
3. Mage scrolls, then recipes: profession override, recipe default, related material.
4. The material recipient.
5. Optional stock and profession routing for otherwise unassigned items. The largest fresh shortage wins, with ties sorted by address. A preferred crafter wins over automatic choices. Different preferred crafters for the same material require a rule.
6. The character override, then the account default.

The separate **Supply** action explicitly reserves unmarked stacks for a single target and caps their quantity. A disabled or expired stock route cannot fall through to the default recipient. The sender must still review the draft and click **Send**.

A recipient that is the current character keeps the item.

At Send Mail, BagMarks fills an empty To field one frame after Blizzard focuses it. A name the player typed wins. It attaches one recipient's stacks at a time and fills a blank subject. A one-time letter attaches the stacks for the typed name, or Mail stacks with no recipient. Choosing a name from Blizzard's autocomplete counts as typing it. [MailFrame.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua)

Each attachment is checked by item ID, count and the attachment's tooltip GUID. Without that GUID, the stack must leave its slot or stay locked in it. Bound and account-bound items are never attached. A mail refusal for the pending attachment stops the queue. The player always clicks **Send**.

Automatic attachment waits up to 2 seconds for a busy cursor when a draft opens. Use `/bm attach` to retry or to prepare a one-time letter. It takes no recipient argument and skips replies and pending sends. `/bm stop` leaves current attachments in place and cancels further pickups. A letter already submitted still receives its normal success or failure handling.

For an explicit retry of a one-time letter, every occupied slot must match a previous one-time attachment for the same typed recipient by GUID, item ID and count. An unreadable or replaced stack blocks further unassigned attachments. One-time letters never start the next batch automatically.

DaylightUI 3.0.1 shows its own mailbox. Its Send page has its own To field and leaves Blizzard's Send Mail page hidden, so BagMarks doesn't fill or attach there. Its swap icon switches to Blizzard's mailbox.

Forever names have a first name and surname. BagMarks reads them from the unit name functions, falling back to the player GUID. A fresh draft waits until the full name is readable. [NameUtil.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_FrameXMLUtil/Camelot/NameUtil.lua#L14-L29)

## Selling

- **Prices.** Overview and the sale preview use `C_CurrencyInfo.GetCoinTextureString` with an exact text fallback for unavailable coin icons. While Overview is visible, item data events for missing prices refresh the plan, including stacks hidden by a filter.
- At an open merchant, `/bm sell` previews up to 12 eligible stacks and sells them only after the player confirms. A preview from an earlier merchant visit can't be confirmed.
- **Automatic selling** starts on for fresh installs. Upgrades preserve saved choices. When enabled, BagMarks captures the carried Junk GUIDs, mark records, item IDs, links and counts at merchant opening. It checks eligibility after 0.2 seconds, allows a second for the window and prices to load and waits up to 5 seconds for another seller to finish. Moving a stack keeps it in the selection. New, replaced or changed stacks wait for a manual sale or the next visit.
- **Eligible** means marked Junk and not dimmed, busy, a quest item, refundable or without a sell price (return 11 of `GetItemInfo`), and in a bag that allows junk selling: `C_Container.GetBackpackSellJunkDisabled()` for the backpack and `GetBagSlotFlag(bag, Enum.BagSlotFlags.ExcludeJunkSell)` for other bags. An unreadable value counts as not eligible.
- **Each sale** is `C_Container.UseContainerItem`. It needs a vendor window in view, Blizzard's merchant window on the Buy tab, an empty cursor, no spell targeting and no combat. A held cursor or spell target pauses the queue for up to 2 seconds. BagMarks waits for each stack to leave the bags: 2 seconds, or 6 while the stack stays locked. A merchant refusal (`ERR_VENDOR_*`, `ERR_TOO_MUCH_GOLD`) stops the queue; other errors at the merchant don't. A stack another seller took is skipped.
- **Another vendor window.** DaylightUI 3.0.1 and BetterBags' Next design keep Blizzard's merchant window shown but out of sight while their own vendor window is open. BagMarks sells while `DaylightUINpc` is visible, or while BetterBags' `addon.Vendor` frame is visible on its Buy tab and not set aside for TradeSkillMaster. The queue cannot start while any other addon hides Blizzard's merchant window. One second after a merchant opens, BagMarks says so in chat, once per session, if any Junk could sell. `/bm debug` shows the window, selected tab, readiness, pending automatic sale and the vendor window it accepted.
- **Bulk sellers.** DaylightUI's Sell Junk button and EllesmereUI's automatic junk sale call `C_MerchantFrame.SellAllJunkItems()` directly, so the Sell All Junk guard can't stop them. Holds and the buyback in Protection cover protected grey items.
- **Buyback.** Every sale lands in the merchant's buyback list, which holds 12 items.
- **Automatic sale safeguards** check quality, full stack value and recent buybacks during planning and again before use. The default cutoffs are Rare, 10 gold and 30 minutes. Zero disables a cutoff. A post-hook on `BuybackItem` uses the previous slot index from `C_MerchantFrame.GetBuybackItemID` and `C_TooltipInfo.GetBuybackItem` before the list shifts. The item ID also protects merged returns. A refused buyback request can cause an extra hold. The manual preview flags these stacks for confirmation.

## Bank deposits

Automatic deposits wait about 2 seconds for a live window and character bank access from `C_Bank.CanUseBank`. BagMarks checks both before each transfer. A cached view cannot start or advance a batch. Return to the live bank and run `/bm deposit` to retry.

- EllesmereUI Bags 10.1.8 puts Blizzard's bank under a hidden parent. BagMarks checks that `EUI_BankFrame` and its `_scrollFrame` are visible. Ellesmere sets the live scroll frame's alpha to zero when it displays another character's cached bank.
- Baganator 874 hides Blizzard's bank. BagMarks uses `Baganator.API.Skins.GetAllFrames()` to find its visible bank window and requires `liveBankActive` and the live Character tab.
- Bagnon 12.1.18 puts Blizzard's bank under a hidden frame. BagMarks requires `Bagnon.Frames:Get("bank")` to be visible, not cached, and showing this character's bank (its owner isn't `offline`).
- BetterBags puts Blizzard's bank under a hidden frame. BagMarks requires `addon.atBank`, a visible `addon.Bags.Bank.frame`, and a bank tab below `Enum.BagIndex.AccountBankTab_1`.
- DaylightUI 3.0.1 puts Blizzard's bank under a hidden frame. BagMarks requires `DaylightUIBank` to be visible.

With the bank open and no other interaction window open, `C_Container.UseContainerItem(bag, slot, nil, Enum.BankType.Character)` moves a Player Bank stack into the character bank. A deposit is confirmed when the stack arrives there, and the mark is cleared. A full bank or a refused stack stops the queue and keeps the mark. `C_Bank.IsItemAllowedInBankType` decides which stacks can go. [BankDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_APIDocumentationGenerated/BankDocumentation.lua)

After an explicit Stop, BagMarks can still confirm the one sale or deposit already sent. It checks only that stack, for up to six seconds while busy, and never starts a new request. Closing the visit or starting another batch discards the pending check.

## Protection

Holds, cursor checks and transfer checks are in `src/features/Protection.lua`.

| Case | What BagMarks does | Limits |
| --- | --- | --- |
| Merchant, mail, trade, auction and item targeting | Holds Locked stacks with `C_Item.LockItem` while one of these is open, or while `SpellCanTargetItem()` or `SpellCanTargetItemID()` is true (`SpellIsTargeting()` if those are missing). At a merchant it also holds Mail, Disenchant, Auction House, Player Bank and Bank Character stacks. | A hold isn't a server veto. Some paths ignore holds. Held items can't be used or equipped until the window closes. |
| Other sellers | Covers Blizzard's **Sell All Junk** button with a guard, a child of the button so it stays on top when the merchant window rises, while a protected grey item is in a bag that allows junk selling. Snapshots the buyback list when a merchant opens, and buys back a newly sold protected GUID once per visit, after checking its price and your money. | Needs a readable buyback GUID, money, bag space and an open merchant. Items pushed out of buyback are lost. |
| Deleting | On `DELETE_ITEM_CONFIRM`, returns a Locked item to the bags with `ClearCursor`, using the event's GUID or the cursor's. | Deleting without the cursor, gamepad deletion and a missing GUID aren't covered. |
| Dragging | Returns a Locked item from the cursor only during the cases above. Other drags are allowed, so equipping works. | |
| Trade | Reads each outgoing trade slot's tooltip GUID and calls `CancelTrade` if one is Locked. | Needs a readable GUID. A finished trade can't be undone. |
| Outgoing mail | Removes a Locked attachment with `ClickSendMailItemButton(index, true)`. If that fails, closes the mailbox. | A sent letter can't be recalled. |
| Combat | Holds, cursor, trade and mail checks keep running. Helpers and new overlays wait. | Unreadable data can hide an icon or skip a hold. |

**Hold ownership.** BagMarks records a hold before calling `LockItem`, because locking can fire events right away. It never adopts or releases a hold it didn't make, including items another addon or a sort made busy. To release, it calls `C_Item.UnlockItem(location)` when the location still holds that GUID, or else `UnlockItemByGUID`. The record stays until `IsLocked` reads false at that exact location. If that takes more than 2 seconds, BagMarks warns once; a later event can still confirm the release. The client has no lock owner token, so two addons locking the same item can still conflict. Holds release when the context ends, the mark changes, BagMarks is turned off or the player logs out.

**Cursor timing.** `CURSOR_CHANGED` is handled on the next frame, so a sort's pick-up and put-down pairs aren't interrupted. `DELETE_ITEM_CONFIRM` is handled immediately. The deletion dialogs hide themselves once the cursor is empty, except with the gamepad UI. [Deletion dialogs](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_StaticPopup_Game/GameDialogDefs.lua)

**Mailbox state.** `MAIL_SHOW` can outlive the mailbox. BagMarks clears it only when `C_PlayerInteractionManager.IsInteractingWithNpcOfType(MailInfo)` returns false, rechecking on `PLAYER_INTERACTION_MANAGER_FRAME_HIDE` and every 0.2 seconds while the flag is set. A hidden mail window alone doesn't end mail protection.

**Native bulk sales.** A secure post-hook sees Blizzard's bulk junk sale. Recovery waits for a bulk seller's next pass and favors entries close to falling out of buyback. The bulk call has no way to exclude single items.

## Diagnostics

`/bm debug` and `/bmcheck` open a copyable report. Making a report never changes marks, holds or items. It leaves out character names, recipients and raw GUIDs, lists at most 40 marked stacks, skips a closed bank, and skips inventory in combat. `/bm debug ITEM_ID` shows only that item.

| Line | Meaning |
| --- | --- |
| `BlizzardBags` | Whether the slot, bag window, bank and tooltip hooks are installed, and whether bags are combined |
| `ItemButtons` | Item buttons BagMarks is attached to, in Blizzard's bags and in bag addons, and how many are shown |
| `Overview` and `Bag plan` | Current page, displayed range, filter and Vendor and Held totals compared with a fresh plan for all carried stacks. Search text stays private. |
| `MarkingClicks` | Marking clicks since login: `caught` reached BagMarks, `missed` reached the slot instead |
| `MerchantWindow` | Visibility of Blizzard's merchant window, selected tab, readiness to sell, pending automatic sale, and the vendor window in use: `Blizzard`, `DaylightUI`, `BetterBags` or `none` |
| `BankWindow` | Recognized live window, readiness to deposit and whether an automatic deposit is waiting to start |
| `LastQueue` | The last sale, mail or bank queue and how it ended |
| `Planned` | Units that can go, stack size, reserve and any blocker or sale safeguard |
| `OtherAddOns` | Other loaded addons |
| Item lines | Each marked stack's mark, whether a helper would use it and why not, and its hold state |

## Not verified in the client

The tests use a mock client. It doesn't model secure execution, taint, real frame layering, mouse routing, menus, GUID allocation or server replies. Still to check in game, with [TESTING.md](TESTING.md):

- Stock splits and cursor GUIDs in all three contexts, buyback slot timing, live inbox reconciliation, display scaling and the new inventory pages in 2.0.0.
- Marking clicks in Blizzard's bags since 1.8.0. A player's 1.8.0 report showed Bagnon marking clicks reaching BagMarks (`MarkingClicks: caught=18, missed=0`).
- Baganator.
- BetterBags and DaylightUI 3.0.1, read from their source only: marks, clicks, selling through their vendor windows and deposits through their banks.
- Whether tooltip data carries a GUID for trade, mail and buyback items in every case.
- Holds against every sale, trade, mail, auction and targeting path, and against other lock addons.
- Taint.
