# Testing BagMarks

For player instructions, see the [quick start](../README.md) and [player guide](GUIDE.md).

## Automated tests

Run from the repository root:

```sh
make test      # checks and tests
make package   # the same, then builds dist/BagMarks-<version>.zip
```

You need Python 3 and Lua 5.1 with its compiler. If yours have other names, add `LUA=/path/to/lua5.1 LUAC=/path/to/luac5.1`. Pillow is needed only to rebuild artwork.

| Check | What it covers |
| --- | --- |
| `tools/check.py` | Lua 5.1 syntax, TOC entries, unbound key actions, textures, banned calls |
| `tests/run.lua` | BagMarks' code against a mock client: bags, merchant, mail, bank, combat, missing APIs, unreadable items |
| `tests/bank.lua` | Blizzard, EllesmereUI and Baganator bank windows, cached characters, delayed access, deposit confirmations and interruptions |
| `tests/bank_character.lua` | Player Bank and Bank Character stay separate: names, icons, bank deposits, mail and rules |
| `tests/bag_windows.lua` | Bagnon, BetterBags and DaylightUI banks, DaylightUI and BetterBags vendor windows, BetterBags slots, DaylightUI bags and the Sell All Junk guard |
| `tests/stock.lua` | Shared reserves, partial stacks, split failures, mixed marks, character changes, deliveries and crafter choices |
| `tests/insights.lua` | Sale safeguards, buyback windows, cleanup thresholds and bulk approval |
| `tests/inventory_ui.lua` | Navigation, window sizing, filters, previews, stopping a batch and stock editor interactions |
| Python tests | Version and changelog checks, ZIP contents, release upload retries |
| `tools/audit_api.py` | BagMarks' API calls against a local Blizzard UI export. See [Game APIs and limits](API_COMPATIBILITY.md). |

The mock can't show layout, mouse routing, taint or server timing. Those need the game.

To release, set the version in `BagMarks.toc` and add a matching section to `CHANGELOG.md`. [Packaging and release](PACKAGING.md)

## Before testing in game

1. Use Forever 1.60.1 with Blizzard's bags and no other addons. Note the build from `/dump GetBuildInfo()`.
2. Install the built `BagMarks` folder and restart the game.
3. Turn on errors with `/console scriptErrors 1`. For taint, also `/console taintLog 1`, reload, test, then read `Logs/taint.log`. Turn it off afterwards.
4. Use items you can lose: two identical gear pieces, stackable trade goods, grey vendor items, a bound item and a mailable item.

## Confirmed in game

- 1.0.3: a Locked sleeping bag can be used after closing the mailbox.
- 1.0.4: a Locked sleeping bag stays usable after Ellesmere's bag sort. Locked gear equips by right-click and by dragging. Dropping a Locked item outside the bags is cancelled.
- 1.8.0, from a player's report: marking clicks reach BagMarks in Bagnon.

Everything below is still to check.

## Inventory, Review and Stock

- [ ] On a fresh character, open `/bm`. Try **Start marking**, the four Overview filters, search, Escape and the mouse wheel. At minimum and maximum UI scale, check long names, button labels, tooltips, the arrow controls, and both editor windows. Resize the game while one is open. Check that the modal blocks the controls behind it.
- [ ] With 9 stacks under **Held**, leave Overview open and mark 15 identical, sellable stacks **Junk**. Check the **Vendor** count and value. Use **Next** to reach 19 to 24 of 24, then **Previous** and the mouse wheel to go back. Select **Vendor** and page to 13 to 15 of 15. With automatic selling off, visit a merchant and use `/bm sell`, check the value for the first 12 and cancel.
- [ ] Check Overview with a seller, a bank, an open mailbox, a draft, combat and a disabled feature. Open the marked stack's menu from a row. Stop each queue while it is moving items. Confirm that each completed request is reflected and untouched stacks keep their marks.
- [ ] On a sender carrying 56 linen, set **Keep quantity** to 40. Click **Save and set rule**, select Mail, choose a second character and mark the existing copies. At the mailbox verify the excess is 16. Test again with 40 Locked and 16 marked. Verify that a complete matching stack needs no split.
- [ ] With disposable items, repeat the partial-stack test at the merchant and bank. Try full bags, a specialty bag, an excluded Junk bag, a moved stack, an occupied cursor, a refused request, an interaction closing and combat starting. Observe the actual split GUIDs and verify the parent quantity, marks, review flags and next action in `/bm debug ITEM_ID`.
- [ ] Cancel a split, reload, then open **Overview → Held**. Resolve an unmarked stack with **Clear review and leave unmarked**. On a merged **Supply** stack, confirm **Keep Mail mark** preserves the recipient and maximum quantity.
- [ ] Log in on a recipient holding 12 linen and set its target to 18. The sender with 56 and a reserve of 40 should attach only 6. Verify the preview, successful send, failed send, removal from a draft, **Clear transit**, partial collection and a returned letter. Check the sender and target quantities after logout and reload.
- [ ] Try **Supply** twice on the same row, then enable marking new pickups. Verify the first reserves only spare unmarked stacks, a second cannot overfill the request and the opt-in leaves existing stacks alone. Check that a week-old stale scan, unknown name or return route blocks supply.
- [ ] Log in on two crafters. Try one known crafter, a shared reagent, preferred crafters in conflict, a dropped profession, **Keep materials**, a configured material with **Mark new** off and an explicit item rule. Verify resolving a conflict doesn't send unrelated items to the default recipient.
- [ ] Accumulate eight or more suggestions. Select all across pages, deselect one, cancel, then confirm. No earlier stack should be remarked. While a confirmation is open, change a recipient or selling preference and check that the old batch is refused.
- [ ] In **Cleanup**, try an item seen on three days over two weeks and another that has grown three times across multiple stacks. Check Dismiss, marking once, changing the stack before confirmation and clearing **Track bag counts**. Confirm no automatic removal or new rule.
- [ ] With automatic selling enabled, verify the Rare, 10 gold and recent buyback holds with disposable items. Adjust each cutoff, test the manual sale preview and use **Restore safeguards**. Test buying an item back into an existing stack.
- [ ] Import a pre-2.0 backup and check the current target survives. Import a current backup and check the confirmation describes replacement. Verify backups exclude observations and the debug report omits names, delivery addresses and raw GUIDs.

## Marking

- [ ] On a fresh install, Shift + right-click an item and release Shift. The menu stays open. Try every mark and **Clear Mark**. Check the icon and tooltip. Adding Ctrl or Alt should leave the click to the game.
- [ ] Reload with a saved Ctrl + Shift shortcut. Check that it still works. Use **Marking → Reset mouse shortcut**. Shift + right-click now opens the menu. Verify the keyboard binding, theme and recipients survived, then reload again.
- [ ] In an empty Overview, click **Start marking** and mark a stack. **Stop marking** should remain available after the first mark. Click it and check that plain right-click works normally again.
- [ ] Blizzard bags, separate and combined, with only BagMarks: the marking click and a marking mode click open the menu right after a bag opens and after clicking the bag window. `/bm debug` shows `MarkingClicks` with `missed=0`.
- [ ] With Blizzard bags, check ordinary right-click use and equip, Shift + left-click links and splits, Ctrl + left-click previews, drag and drop, search shading and cooldowns.
- [ ] Set each mouse button (Left, Right, Middle, 4, 5) with each modifier combination, None and Marking Mode only. Extra modifiers don't match. Other clicks keep working, and an item on the cursor still drops normally.
- [ ] Cycle marks: Normal > Locked > Junk > Mail > Disenchant > Auction House > Player Bank > Bank Character > Normal, skipping marks you turned off. A dimmed stack opens its menu instead of cycling.
- [ ] Choose stacks: with five cloth stacks, pick two, sort the bags and loot another stack before applying. Only the two picked get Mail and attach. **Select all** leaves out Locked stacks, marks you turned off and bank copies. A stack split before applying asks for review.
- [ ] Mark hovered item: bind a key. With Click action on Menu it opens the menu; on Cycle marks it cycles. One step per press, even when held. A key bound before 1.7.7 still works. Nothing happens over empty slots, covered or hidden items, chat links, while typing, carrying an item, targeting a spell or in combat.
- [ ] Marking mode: the Marking badge follows the pointer over items without blocking clicks or replacing the game cursor. It hides off items, while typing or carrying an item, when bags close and in combat. Combat turns the mode off and leaving combat doesn't turn it back on.
- [ ] In combat, with the marking shortcut set to Shift + Left Click, marking works without opening the split dialog, in both Menu and Cycle. Switch back to another shortcut and Shift + Left Click splits again.

## Appearance

- [ ] Every theme, in bags and bank, also through `/bm theme`. Each preview matches its bag mark. Border outlines the icon with a clear center, visible at small UI scales.
- [ ] Small, Medium and Full size, and every position for Small and Medium, on Blizzard bags, the bank and Ellesmere grid and list. Marks stay readable around counts, quality borders and cooldowns. Full ignores position. Reset settings returns to Small.
- [ ] Change size or position in combat: existing marks keep their shape until combat ends. Theme and visibility changes apply at once.
- [ ] Turn icons and tooltip labels on and off separately.
- [ ] The logo looks right in the minimap, AddOns list, AddOns menu and Ellesmere's flyout. Turning BagMarks off greys the minimap icon.

## Selling

- [ ] With automatic selling off, `/bm sell` lists only eligible Junk, at most 12, with the total value. Nothing sells before you confirm. With more than 12, the list and the chat message after the sale say how many more can sell.
- [ ] Before confirming, mark a listed stack Locked, move it, split it, swap its slot for a copy, close the merchant, switch to Buyback or enter combat. Nothing changed or newly Locked sells.
- [ ] Quest, refundable, busy, unsellable and not-yet-loaded items stay. So do stacks in a bag excluded from junk selling.
- [ ] On a fresh profile, mark disposable items Junk, Player Bank, Mail and Locked. Set the mail recipient. Open a merchant, your bank and Send Mail in turn. Only the matching stacks should move. Locked stays in your bags. Check that disabling automatic selling survives a reload and enabling it starts sales on the next visit.
- [ ] Automatic selling with 20 or more Junk stacks, plus Locked, Mail and unmarked copies of the same items: only eligible Junk sells, one at a time, with one message at the end.
- [ ] Use `/bm stop` during an automatic sale. Remaining stacks keep their marks and merchant updates don't restart the sale. Turning automatic selling off stops an automatic sale. A confirmed manual sale can finish.
- [ ] During a sale, close the merchant, enter combat, turn BagMarks off or switch to Buyback: selling stops. Pick up an item or start targeting a spell: selling waits up to 2 seconds, then stops. Reopening the merchant never sells anything twice.
- [ ] During a sale, change a queued stack's mark or count, or mark a new stack Junk. Only the stacks captured at the start sell, and a changed one stops the queue.
- [ ] Hold the cursor busy as the merchant opens. Mark a new stack Junk, reapply a mark and grow a marked stack. Release the cursor. Only unchanged opening stacks should sell. Repeat with `/bm stop` before releasing the cursor. No sale should start.
- [ ] Use `/bm stop` immediately after the first sale. Check `/bm debug` and Buyback. A confirmed sale counts once and loses its Junk mark. A refused sale keeps its mark.
- [ ] Another seller (Ellesmere QoL, RestedXP Guides, Blizzard's Sell All Junk) and an auto-repair addon without enough gold at the same merchant: their errors don't stop BagMarks, and BagMarks skips stacks they took. A sale slower than 2 seconds still completes. Note any stop message and `/bm debug`'s `LastQueue`.
- [ ] A vendor addon that replaces Blizzard's merchant window, such as TradeSkillMaster: with sellable Junk, chat says once per session that BagMarks can't sell. `/bm debug` shows `MerchantWindow: shown=false`. Switch to Blizzard's window and use `/bm sell` to review the Junk.
- [ ] DaylightUI's vendor window and BetterBags' Next vendor window: marked Junk sells automatically with no chat notice, and `/bm debug` shows `vendor=DaylightUI` or `vendor=BetterBags`. On BetterBags' Buyback tab nothing sells.
- [ ] With a protected grey item in the bags, click the merchant window's title, then **Sell All Junk**. The protected item stays.
- [ ] Sold items appear on the Buyback tab. Sold Junk and sent Mail are gone from `marks` in the character's `SavedVariables/BagMarks.lua` after logout. A refused sale or failed send keeps the mark.
- [ ] Check the merchant, bank, mailbox and Overview at both UI scale extremes. There should be no BagMarks buttons for starting sales, deposits or attachments. A long `/bm sell` preview scrolls.

## Mail

- [ ] Set material recipients and an Account default. Open Send Mail: the recipient fills in, only that recipient's eligible stacks attach, and a blank subject fills. After **Send**, the next letter starts.
- [ ] Attach three or more stacks in one letter. Note whether each leaves its slot or stays greyed in place; all must attach either way.
- [ ] A typed subject, a reply, a full letter and a refused attachment are left alone. Remove one attachment and switch tabs: it stays in your bags until the next batch.
- [ ] With both automatic options on, mark 13 stacks for one character and one for another. Open Send Mail. Verify the first 12 attach without an extra button. Click Send as soon as the last stack appears. Each successful send prepares the next letter, and each letter waits for a separate Send click.
- [ ] Use `/bm stop` during attachment. Existing slots stay filled. Use `/bm attach` to finish that recipient's letter. Try it on a reply and while sending. Neither should pick up another stack. Stop after clicking Send and check that the sent marks clear without attaching the next batch.
- [ ] Type a one-time recipient in an empty letter. Use `/bm attach`, stop after one stack, then retry. Check that the same draft continues without duplicates. Repeat after changing the recipient or replacing an attachment. No unassigned stack should attach.
- [ ] Turn off **Attach marked items**. Nothing attaches until you use `/bm attach`. Turn off **Fill the To field** too, type a configured name and repeat. Only that character's stacks attach. A cursor item or combat stops the batch.
- [ ] An existing or reply recipient isn't replaced. Your own edits stay. Typing replaces the filled-in default. A realm-qualified name works.
- [ ] For a one-time letter, pick a name with no assigned stacks from autocomplete by mouse and by keyboard. Use `/bm attach`. Only Mail stacks with no recipient attach. After sending, the next letter starts empty.
- [ ] Disenchant goes only to the Disenchanter and Auction House only to the Auction alt. Each goes in its own letter. Blank, or set to yourself, keeps them in the bags. Auction House still mails with the Mail mark turned off.
- [ ] Cloth, ore, herbs, a hide and a cloth robe: tooltips show the right recipients, the robe goes to the Account default, and a second letter starts when the first is full. On the tailor, cloth addressed to it stays.
- [ ] A tailoring pattern, a cooking recipe and raw fish with Cloth and Cooking recipients: the pattern goes to the tailor, the recipe and fish to the cook. A Recipe default and a Tailoring override take over as shown in Mail.
- [ ] Mage scrolls: an untranslated scroll and a stat scroll go in separate letters. Other characters' names show without the realm.
- [ ] Two characters with the same first name and different surnames show both surnames, and each letter holds only its recipient's items.
- [ ] Locked stays protected at the mailbox with Mail, Disenchant and Auction House turned off, and an ordinary letter you write is untouched.

## Bank

- [ ] Opening Blizzard's bank moves Player Bank stacks in, even with the Warband tab showing, and clears their marks. A stack taken out stays unmarked, even with a Player Bank rule.
- [ ] With EllesmereUI Bags enabled, mark two stacks Player Bank and another Locked. Open the bank at a banker. Both Player Bank stacks should move automatically and the Locked item should stay. Check for `BankWindow: live=EllesmereUI, ready=true` in `/bm debug`. Switch to another character's cached bank during a longer batch. No further deposits should start.
- [ ] In both Baganator layouts, open the live character bank at a banker. Verify that deposits start automatically when the live view loads. Switch to a cached character during a deposit. No new stack should move until you return to the live character and use `/bm deposit`. Opening the cached bank away from a banker must do nothing.
- [ ] With automatic deposits off, use `/bm deposit` to move Player Bank stacks. A full bank stops the queue and the remaining stacks keep their marks. Use `/bm stop` during an automatic deposit and check that no new deposit starts.
- [ ] Items in the bank don't offer **Mark for Player Bank (deposit)**.
- [ ] Every theme shows the Player Bank, Bank Character and Auction House icons.
- [ ] Mark one stack Player Bank and one Bank Character. The bank takes only the first. Send Mail attaches only the second, to the **Bank character** set in Mail. With no name set, its tooltip says "No bank character set" and it stays in the bags.
- [ ] Settings at the smallest and largest UI scale: the Mail page shows all five specialist rows and the mailbox options, General fits above the marking mode panel, and the two-line labels in Appearance don't overlap.

## Rule suggestions

- [ ] Mark multiple identical stacks Junk and sell them together. After a reload, sell another marked copy. Check for one suggestion in chat, **`/bm suggestions`**, **Item rules** and the next copy's menu. Cancelling leaves the copy alone. Saving defaults to this character and offers to mark existing unmarked copies.
- [ ] Repeat with Mail. Fail or cancel a send, remove an attachment, then send two letters to the same character. Only successful letters count. Try two characters with the same first name and different surnames. Changing the recipient starts the count over.
- [ ] A one-time recipient fills the suggested rule's recipient field. A configured Cloth route keeps working if you change the tailor later. A saved Mail rule prepares a draft and waits for Send.
- [ ] Verify **Dismiss suggestion**, turning suggestions off, logging in on another character, pausing rules and exporting a backup. Check that no history appears in the export. Check the footer controls and a long Suggestions menu at small UI scales.

## Rules

- [ ] Save an item rule from an item's menu: it appears once, with the item filled in. New copies get the mark. **Mark now** marks existing copies, **New items only** leaves them, and hand-made marks stay either way.
- [ ] With **Mark now** or **Keep changed** open, move one stack, lock another and replace a third with an identical copy. Only the unchanged stack that moved should be accepted. An old item menu cannot override a new lock.
- [ ] Name contains `Scroll:` → Mail to an alt. Loot a scroll on another character: it's marked and attaches. On the alt, scrolls stay unmarked.
- [ ] An item rule and a material rule for the same item: the higher one in the list decides. Move it with the arrows. An unchecked rule stays dimmed in place and doesn't apply.
- [ ] Quality Epic or better + Gear only → Locked, and Poor → Junk: an epic weapon locks, an epic non-gear item doesn't, a grey item is Junk. A rule started from a rare armor piece suggests Rare and Gear only.
- [ ] Crafting material Herbs → Player Bank and All crafting materials → Locked: herbs get Player Bank, ore, cloth and gems get Locked, and water, food and quest items stay unmarked. A rule started from ore suggests Ore, bars and stone.
- [ ] A character rule doesn't apply to, or show for, other characters. Clicking its icon switches it back.
- [ ] Mark new: Cloth to a tailor with Mark new checked marks new silk; a herb stays unmarked. Each character has its own boxes.
- [ ] Keep materials this character's professions use: a leatherworker keeps new Fine Thread, and **Check an item** names Leatherworking. Unchecking it, or an item rule with a recipient, marks the thread. Learning or unlearning a profession applies to the next pickup.
- [ ] Guild bank: a rule for Guild bank asks you to set one first. The tooltip and mailbox use it, and renaming it updates the rules. Cleared, the item stays with "No guild bank set".
- [ ] A loop (Linen → Tailor on all characters, Linen → Main on the tailor) shows an alert when saved and on both rows, and new linen stays unmarked with one chat message per session.
- [ ] Two characters whose overrides point at each other, plus a Mail rule with no recipient: mailed items stay unmarked on the receiver.
- [ ] **Check an item** names the deciding rule, the other matches and the Mail recipient. Shift + left-click fills the focused item field.
- [ ] Search and filters in Item rules, and **Clear filters**. Removing a rule keeps marks it already gave. The window fits on screen.
- [ ] Turning off **Apply saved item rules** stops rule marks on every character. Rule recipients still apply.

## Stack changes

- [ ] Loot more of a marked Junk item: the stack stays bright and sells.
- [ ] Drop part of an unmarked stack onto a Junk stack: the mark dims, the tooltip asks for review, and the merchant says once per visit that it stayed. **Keep mark** restores it. With two dimmed stacks, **Keep marks on all changed stacks** restores both. With only dimmed Junk, `/bm sell` offers **Keep marks** first. With other Junk, it offers **Keep changed**.
- [ ] Mail at the mailbox does the same, and taking that item from the inbox dims the Mail stack.
- [ ] Two partial Mail stacks combined by a sort or a drag stay bright and attach. The same for Junk.
- [ ] A full Junk stack overflowing into a new stack: the new one is Junk and sells. Locked overflow is held at a merchant at once. If only one of two full stacks is Junk, the new stack stays unmarked. Gear never shares marks.
- [ ] Split Junk and Mail stacks: the original keeps its mark and the split is unmarked.

## Protection

- [ ] Outside merchant, mail, trade, auction and item targeting, Locked gear and consumables aren't held: use, equip, move, bank and `/use` work, and consumables get used up normally. A bank window alone holds nothing.
- [ ] Open each of those windows: the exact Locked stack is held at once (check `C_Item.IsLocked`) and released when the window closes. Only that copy, not identical ones.
- [ ] At a merchant, Mail, Disenchant, Auction House, Player Bank and Bank Character stacks are held and skipped by both junk sellers.
- [ ] Mailbox: open and close repeatedly, switch tabs, press Escape, walk away. Locked items work again after it closes. Capture `/bm debug 211527` if one stays grey.
- [ ] Sort the bags in different views, before and after mail or trade: Locked items stay usable. A slow release warns once.
- [ ] Turning Locked off, clearing a mark, turning BagMarks off and logging out release only BagMarks' own holds.
- [ ] Delete or drop a Locked item: it returns to the bags and the dialog closes. Note what happens with the gamepad UI.
- [ ] Trade with a second player: a Locked item in any slot, including the enchant slot, cancels the trade. Normal copies trade.
- [ ] A Locked item that reaches Send Mail is removed, or the mailbox closes.
- [ ] Blizzard's Sell All Junk with a Locked grey item is blocked by BagMarks' guard. With another seller, a protected stack it sells is bought back once per visit at the right price. Note what still sells. Test with no money and with full bags.
- [ ] Disenchant or enchant targeting a Locked item is blocked. Note any other path that gets through: auction posting, professions, macros, Ellesmere quick actions.
- [ ] In combat, holds and cursor, trade and mail checks still work, icons stay, and helpers wait until combat ends.

## Bag addons

- [ ] Ellesmere: marking click and marking mode in Grid, List with the icon column, One Bag, Multi Bag, reagent bag and bank. Scroll, resize, switch categories and tabs. Marks stay on the icon. Hidden and offline views leave nothing clickable.
- [ ] Ellesmere groups: the click opens a stack picker, also in Cycle marks. Mixed marks show in the tooltip, not as one icon. A stack moved while the picker is open keeps its mark.
- [ ] Ellesmere's Alt quick actions: use another modifier if they take the click.
- [ ] Baganator, bag and category views: change **Appearance** > **Position** from **Top right** to **Bottom right** with bags open. Check that small and medium marks move immediately and stay there after `/reload`. Put Forever Leveling BiS and BagMarks in the top-right widget list. Verify a locked upgrade shows both the top-right arrow and the bottom-right lock in either priority order. Replace it with an unmarked item and check the lock clears. Grouped stacks open the picker. Bank tabs work. Other characters, the closed bank and the guild bank show nothing.
- [ ] In Baganator category view, lock one of two identical trinkets. Sort several times with upgrade arrows enabled. Move the locked copy into an empty slot. Check that the lock follows that copy and always agrees with the tooltip.
- [ ] Bagnon: marks and marking clicks in bags and the open bank, readable around counts. Other characters, the bank away from a banker and the guild bank show nothing. Marks follow sorts and splits.
- [ ] BetterBags: marks and marking clicks in bags and the open bank, including items already shown before `/reload`. A button that merges stacks opens the picker. Marks follow sorts and stay on the icon above BetterBags' art.
- [ ] DaylightUI bags: marks show above the slot art and Shift + Right Click reaches BagMarks. With DaylightUI's controller mode on, unmodified clicks in Item Marking Mode may go to DaylightUI instead. Saved bags show nothing.
- [ ] Bagnon, BetterBags and DaylightUI banks: open the live bank at a banker. Player Bank stacks deposit, and `/bm debug` names the window in `BankWindow: live=`. Bagnon showing another character's bank, or a BetterBags Warbank tab, starts nothing.
- [ ] Any other bag addon: tooltips show marks and the hover key changes only the hovered stack, in the bags and the open bank.

## Keys, minimap and settings

- [ ] Both keys start unbound. Binding refuses a key in use, such as Space for Jump. Escape cancels. Clear and Restore affect only the chosen action. Bindings survive a reload and show in Blizzard's key bindings. Typing during capture doesn't reach a text field.
- [ ] Minimap: left-click opens settings, right-click toggles marking mode, dragging moves it without a click and the spot survives a reload. `/bm minimap` hides and shows it. In Ellesmere's minimap flyout BagMarks is one entry, doesn't cover the flyout toggle and can't be dragged out. The AddOns menu has one BagMarks entry.
- [ ] Settings open from `/bm`, the minimap, the AddOns menu and an item's menu. Every tab fits and works at small UI scales and in combat. Leaving Marking cancels key capture. The title shows the TOC version.
- [ ] Turning a mark off hides its icons, menu choice and cycle step and pauses its automatic actions. Turning it back on restores them with the saved marks.
- [ ] `/bm reset` asks first, then restores defaults and keeps marks and key bindings.

## Backup and diagnostics

- [ ] **Export** selects the text. Change a setting, a rule and a recipient, then **Import**: it lists what it will restore and restores all three. Cancel changes nothing. Importing on another character keeps that character's own recipient. A cut-off or random paste is refused with a reason. Import waits for combat to end.
- [ ] **Add rules** with another player's backup adds only new rules for all characters, without recipients or settings.
- [ ] `/bm debug`, `/bmcheck` and the Diagnostics button open the report. **Select all** and Ctrl+C copy it. It scrolls, refreshes, closes and works in combat. Typing in it doesn't trigger the hover key. It changes nothing.
- [ ] With only BagMarks and bags open: `BlizzardBags` shows `slotHook=true` and some `windowHooks`, and `ItemButtons` counts the shown slots.

## Upgrades and other addons

- [ ] Update from the last release: settings, mark size, keys, marks, rules and recipients stay. From a save older than 1.6.0, chat reports a fresh start once.
- [ ] Two characters: account settings are shared, marks and character settings aren't.
- [ ] With full bags and the bank open, change marks quickly, sort and switch tabs. No errors and no slowdown when idle.
- [ ] Repeat the marking, merchant and mail checks with your usual addons. Write down what doesn't work.
- [ ] After a full pass, check the taint log and errors. For each failure, record the build, addons, steps and result.

## Commands for testing

Read the GUID and hold state of bag 0, slot 1:

```lua
/dump C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0, 1))
/dump C_Item.IsLocked(ItemLocation:CreateFromBagAndSlot(0, 1))
```

Read this character's marks and dimmed stacks:

```lua
/dump BagMarksCharDB.marks
/dump BagMarksCharDB.review
```

These only read. Don't edit SavedVariables by hand.
