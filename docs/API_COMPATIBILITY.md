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

### Stack changes

The client reports counts and GUIDs, but not splits or merges. BagMarks compares each scan with the last one:

- A marked stack that grows keeps its mark when no other stack of that item shrank, because the items came from outside the bags. Units still on the cursor count as shrinking.
- It also keeps its mark when every stack that shrank had the same mark and none needed review, such as a sort combining two Mail stacks.
- Otherwise the stack needs review: the mark dims, and no helper uses the stack until the player picks a mark again.
- A Mail, Disenchant or Auction House stack that grows after the player takes mail from the inbox also needs review.
- A new stack from outside the bags takes the mark of the other stacks of that item if all of them are full and share that mark. A rule for the item decides instead, if there is one.
- A split starts unmarked.

## Bags

| Bag UI | How BagMarks finds item buttons |
| --- | --- |
| Blizzard bags | Hooks `ContainerFrameItemButtonMixin.Initialize`, which reaches every pooled slot, and `UpdateItems` on each bag window, because each window keeps its own copy. [ContainerFrame.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua) |
| Blizzard bank | `BankFrame.BankPanel:EnumerateValidItems()`. Each button gives `GetBankTabID` and `GetContainerSlotID`. [BankFrame.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/BankFrame.lua) |
| EllesmereUI Bags | `EUI_Bags.RegisterItemOverlayIcon(name, callback)`, which passes `(button, data)` for each painted slot. Marks and input sit on `button._textOverlay`, which covers the icon in grid and list views. [EUI_Bags_Slots.lua](https://github.com/EllesmereGaming/EllesmereUI/blob/main/EllesmereUIBags/EUI_Bags_Slots.lua) |
| Baganator | `Baganator.API.RegisterCornerWidget`, added once to the top-right corner. BagMarks returns false for an item with no mark and calls `Baganator.API.RequestItemButtonsRefresh()` after a mark changes. |
| Bagnon | A `hooksecurefunc` post-hook on `Bagnon.Item.Update`, which reaches all its bag and bank buttons. Only the `inventory` and `bank` frames get marks. |
| Any other bag addon | No icons or clicks. Item tooltips show the mark, and the hover key works, using the item GUID from the tooltip data of a stack BagMarks scanned. |

Forever, the `camelot` game type, loads `Mainline/ContainerFrame.lua` and then a small `Camelot/ContainerFrame.lua` that changes only empty-slot icons and the portrait mask.

Offline views, other characters' bags and the guild bank never show marks: Baganator's cached buttons have no bag ID, and Bagnon reports them with `IsCached()`. Before using a button, BagMarks checks that its bag, slot and item ID still match what was painted.

Ellesmere and Baganator can show identical stacks as one button. BagMarks treats such a button as a group: its icon shows only when every stack in it shares the mark, and a marking click opens a picker for the individual stacks.

BagMarks' calls run inside the other addon's paint. Errors there go to `geterrorhandler()` so the other addon keeps working. `OptionalDeps` loads these addons first when they're installed. No other addon's files, functions or saved settings are changed.

### Mark icons

The mark is a texture on the item button: ARTWORK sublevel -1 on Blizzard, Baganator and Bagnon buttons, below counts and cooldowns, and sublevel 1 on Ellesmere's base button. Medium marks are opaque and full-size marks use 0.6 alpha. Anchoring is protected in combat, so sizes, layers and anchors change only out of combat. In combat, existing icons repaint from the last layout, and new ones wait. [Item button template](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_ItemButton/Shared/ItemButtonTemplate.xml)

## Marking input

- **Click input.** Each item button gets an unprotected `Button` overlay, a child of the item button or of Ellesmere's host. It uses `SetMouseMotionEnabled(false)` so Blizzard keeps hover and tooltips, `RegisterForClicks("AnyUp")`, and `SetPassThroughButtons` for every mouse button except the marking one. Bag windows are toplevel: the client raises one when it opens or is clicked. An input outside the window ends up under the slot, which is why the input moved from `UIParent` to the item button in 1.8.0. [Script region API](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleScriptRegionAPIDocumentation.lua)
- **Gesture.** The default is Ctrl + Shift + Right Click. The modifiers must match exactly, so Ctrl + Shift + Alt doesn't count. A saved gesture is kept when the default changes.
- **Combat.** Overlays can't change in combat, so BagMarks makes one click receiver per mouse button beforehand. While the gesture's modifiers are held, it moves the matching receiver over the hovered slot.
- **Menus** use `MenuUtil.CreateContextMenu`, owned by the item button so releasing the modifiers doesn't close the menu.
- **Hover key.** `BAGMARKS_CYCLE_HOVERED` (**Mark hovered item**) and `BAGMARKS_TOGGLE_MODE` are normal `Bindings.xml` actions. Both start unbound and refuse keys already in use. The hover key finds the item through `GetMouseFoci()[1]` or its ancestors: a registered bag button, or a frame that owns `GameTooltip`, whose tooltip data gives the GUID. It does nothing while typing, capturing a key, holding an item on the cursor, targeting a spell or in combat.
- **Marking mode** lasts for the session only. It ends in combat.

## Rules

Rules live in `BagMarksDB.rules` for all characters and `BagMarksDB.characterRules[playerGUID]` for one character, in four buckets: `ids`, `names`, `categories` and `qualities`. Each rule can set a `mark`, a recipient `to`, its `order` and `off`.

- **Order.** Account and character rules share one list. The first rule that is on, matches and sets the field decides. The mark and the recipient are decided separately. A new rule goes above the first broader one: item ID before name, name before material, material before quality; longer name text, a single material and a narrower quality go first. The player can move it.
- **Matching.** Names are matched case-insensitively against the bag link, then `C_Item.GetItemNameByID`; `*` matches any text. Quality comes from `C_Item.GetItemQualityByID`. **Gear only** means class Weapon (2) or Armor (4). A stack whose data hasn't loaded waits for `ITEM_DATA_LOAD_RESULT`.
- **New copies only.** A character's first login records its existing stacks without marking them. A new rule marks only stacks that arrive later, unless the player chooses **Mark now**. Bank withdrawals count as arrivals, but a stack taken out of the bank never gets a Bank mark again.
- **Loops.** A Mail rule never marks a stack on the character it sends to. BagMarks follows each recipient's own rules to find loops, warns once per item per session, and leaves a looping stack unmarked. Other characters' material and default recipients aren't visible, so those hops aren't followed.

### Item classes

Crafting materials use the Trade Goods subclass from `C_Item.GetItemInfoInstant`, as in build 1.60.1.70959: Parts (1), Explosives (2) and Devices (3) are Engineering parts; Cloth (5); Leather (6); Metal & Stone (7); Cooking (8); Herb (9); Elemental (10); Enchanting (12); and Other (11), the obsolete Trade Goods (0) and anything unlisted are Other trade goods. There's no Jewelcrafting subclass, so gems are Other. [Item subclasses](https://wago.tools/db2/ItemSubClass?build=1.60.1.70959)

Mail recipients by kind use Cloth, Leather, Metal & Stone, Cooking and Herb. Cooking also covers 37 meal and drink ingredients filed elsewhere. Recipes use their profession subclass. Fourteen teaching items filed under the wrong subclass are matched by item ID. The Mage scrolls recipient covers 17 untranslated scroll IDs. [Item data](https://wago.tools/db2/Item?build=1.60.1.70959)

A character's professions come from `GetProfessions()` and the skill line, the seventh result of `GetProfessionInfo`, read at login and on `SKILL_LINES_CHANGED`. `src/features/Reagents.lua` lists the Trade Goods each crafting profession uses. `tools/build_reagents.py` generates it from build 1.60.1.70959's SkillLineAbility, SpellReagents and Item tables. Rerun it when a client update changes recipes.

## Mail

The recipient is chosen in this order:

1. Disenchant and Auction House marks go only to the Disenchanter or Auction alt, or stay if none is set.
2. An item rule's recipient. A guild bank rule follows the Guild bank name set in Mail.
3. Mage scrolls, then recipes: profession override, recipe default, related material.
4. The material recipient.
5. The character override, then the account default.

A recipient that is the current character keeps the item.

At Send Mail, BagMarks fills an empty To field one frame after Blizzard focuses it. A name the player typed wins. It attaches one recipient's stacks at a time and fills a blank subject. A one-time letter attaches the stacks for the typed name, or Mail stacks with no recipient. Choosing a name from Blizzard's autocomplete counts as typing it. [MailFrame.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua)

Each attachment is checked by item ID, count and the attachment's tooltip GUID. Without that GUID, the stack must leave its slot or stay locked in it. Bound and account-bound items are never attached. A mail refusal for the pending attachment stops the queue; other errors at the mailbox don't. The player always clicks **Send**.

Forever names have a first name and surname. BagMarks reads them from the unit name functions, falling back to the player GUID. A fresh draft waits until the full name is readable. [NameUtil.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_FrameXMLUtil/Camelot/NameUtil.lua#L14-L29)

## Selling

- **Manual:** **Sell Marked Junk** previews up to 12 eligible stacks and sells them only after the player confirms. A preview from an earlier merchant visit can't be confirmed.
- **Automatic:** off by default. When on, opening a merchant schedules one sale 0.2 seconds later. It captures every eligible Junk GUID once; later marks wait for the next visit. If another seller is mid-sweep, it waits up to 5 seconds for it to finish.
- **Eligible** means marked Junk and not dimmed, busy, a quest item, refundable or without a sell price (return 11 of `GetItemInfo`), and in a bag that allows junk selling: `C_Container.GetBackpackSellJunkDisabled()` for the backpack and `GetBagSlotFlag(bag, Enum.BagSlotFlags.ExcludeJunkSell)` for other bags. An unreadable value counts as not eligible.
- **Each sale** is `C_Container.UseContainerItem`. It needs Blizzard's merchant window shown on the Buy tab, an empty cursor, no spell targeting and no combat. A held cursor or spell target pauses the queue for up to 2 seconds. BagMarks waits for each stack to leave the bags: 2 seconds, or 6 while the stack stays locked. A merchant refusal (`ERR_VENDOR_*`, `ERR_TOO_MUCH_GOLD`) stops the queue; other errors at the merchant don't. A stack another seller took is skipped.
- **Another vendor window.** An addon that hides Blizzard's merchant window also hides **Sell Marked Junk**, and the queue won't run. One second after a merchant opens, BagMarks says so in chat, once per session, if any Junk could sell. `/bm debug` shows the window and button state.
- **Buyback.** Every sale lands in the merchant's buyback list, which holds 12 items.

## Bank deposits

With the bank open and no other interaction window open, `C_Container.UseContainerItem(bag, slot, nil, Enum.BankType.Character)` moves a Bank stack into the character bank. A deposit is confirmed when the stack arrives there, and the mark is cleared. A full bank or a refused stack stops the queue and keeps the mark. `C_Bank.IsItemAllowedInBankType` decides which stacks can go. [BankDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_APIDocumentationGenerated/BankDocumentation.lua)

## Protection

Holds, cursor checks and transfer checks are in `src/features/Protection.lua`.

| Case | What BagMarks does | Limits |
| --- | --- | --- |
| Merchant, mail, trade, auction and item targeting | Holds Locked stacks with `C_Item.LockItem` while one of these is open, or while `SpellCanTargetItem()` or `SpellCanTargetItemID()` is true (`SpellIsTargeting()` if those are missing). At a merchant it also holds Mail, Disenchant, Auction House and Bank stacks. | A hold isn't a server veto. Some paths ignore holds. Held items can't be used or equipped until the window closes. |
| Other sellers | Covers Blizzard's **Sell All Junk** button with a guard while a protected grey item is in a bag that allows junk selling. Snapshots the buyback list when a merchant opens, and buys back a newly sold protected GUID once per visit, after checking its price and your money. | Needs a readable buyback GUID, money, bag space and an open merchant. Items pushed out of buyback are lost. |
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
| `MarkingClicks` | Marking clicks since login: `caught` reached BagMarks, `missed` reached the slot instead |
| `MerchantWindow` | Whether Blizzard's merchant window is shown and its tab, and whether **Sell Marked Junk** is visible, on screen and enabled |
| `LastQueue` | The last sale, mail or bank queue and how it ended |
| `OtherAddOns` | Other loaded addons |
| Item lines | Each marked stack's mark, whether a helper would use it and why not, and its hold state |

## Not verified in the client

The tests use a mock client. It doesn't model secure execution, taint, real frame layering, mouse routing, menus, GUID allocation or server replies. Still to check in game, with [TESTING.md](TESTING.md):

- Marking clicks in Blizzard's bags since 1.8.0. A player's 1.8.0 report showed Bagnon marking clicks reaching BagMarks (`MarkingClicks: caught=18, missed=0`).
- Baganator.
- Whether tooltip data carries a GUID for trade, mail and buyback items in every case.
- Holds against every sale, trade, mail, auction and targeting path, and against other lock addons.
- Taint.
