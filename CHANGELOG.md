# BagMarks Changelog

## 2.0.1 - Player Bank and Bank Character

- New **Bank Character** mark. It mails items to the character who stores them for you. Enter that character under **Mail → Specialist recipients → Bank character**. Until you do, marked items stay in your bags.
- The **Bank** mark is now called **Player Bank**. It works as before: opening your bank deposits the stack in the bank of the character carrying it. Your marks and rules carry over.
- The two marks look different in every theme. Player Bank keeps its bank icon. Bank Character shows a person, or a **C** in Letters.
- Both marks work in item rules and can be turned off in **General**.
- If your bank alt is your **Account default**, nothing changes for Mail items. Enter the name again as **Bank character** to use the new mark.
- The settings window is a little taller, to fit the new rows.

### Fixes

- Pointing at some rules in **Item rules** no longer causes a Lua error. It happened with rules that have no recipient, such as a Locked rule for Epic items.
- Changing a rule from a recipient to a mark keeps its place in the list. A rule that was turned off stays off.

## 2.0.0 - Inventory overview, stock targets and smarter routing

### Getting started

- **Shift + right-click** opens an item's mark menu on a fresh install. Upgrades keep saved shortcuts. Choose **Marking → Reset mouse shortcut** to switch without clearing your other settings.
- Open **`/bm overview`** to see vendor totals, mail recipients, deposits and held stacks. Search, filter or click a row to edit it. **Stop marking** stays available after the first mark.
- The [quick start](README.md) shows the new Overview. The [player guide](docs/GUIDE.md) covers setup, examples and troubleshooting.

### Automation

- **Stock** lets you keep a reserve, preview supplies for alts and track incoming mail. BagMarks prefers whole stacks and can split the excess into a free regular bag slot.
- **Professions** can route new materials to known crafters. Automatic shortage and profession routing both start off.
- **Review** lets you approve several suggested rules together. **Cleanup** flags unmarked items with steady or growing counts for you to review.
- Mark items and open the matching window. Merchants sell eligible Junk, your bank accepts Bank stacks and **Send Mail** prepares the next letter. All three start automatically on fresh installs. Upgrades keep saved preferences.
- **Safeguards** holds Rare or better items, stacks worth at least 10 gold and recent buybacks for review. Use `/bm sell` at a merchant to review them.
- Review each letter and click **Send**. Use `/bm attach` for one-time letters and retries or `/bm deposit` to retry a bank deposit.
- **`/bm stop`** interrupts a sale, deposit or mail batch. BagMarks still checks the last sale or deposit for completion. You can resume a stopped one-time letter when its recipient and attachments still match.

### Fixes

- Removed the extra sale, deposit and attachment buttons. BagMarks waits briefly for slow merchant windows, prices, bank access and a busy mail cursor. Automatic sales skip new or changed stacks during startup and stop if the merchant window is hidden.
- Bank marks now deposit automatically when EllesmereUI Bags hides Blizzard's bank. Switching to a cached character stops further transfers.
- Baganator marks follow the chosen position after a reload and the correct item after sorting. Upgrade arrows can share a button with a lock. Deposits work from Baganator's live character bank.
- The new window scales to fit smaller screens. Diagnostics compare Overview totals with a fresh bag scan without including search text.
- Blizzard's **Sell All Junk** button can no longer sell a protected grey item after you click the merchant window. BagMarks' cover over the button used to end up under it.

### Bag addons and UI suites

- **BetterBags** shows marks and takes marking clicks. A button that combines identical stacks opens a picker, as in Baganator.
- **DaylightUI** bags show marks above their slot art.
- Junk sells through DaylightUI's and BetterBags' vendor windows. Other addons that hide Blizzard's merchant window still get the chat notice.
- Bank marks deposit from the live bank in Bagnon, BetterBags and DaylightUI.
- BagMarks can't prepare letters on DaylightUI's Send page. Use its swap icon to switch to Blizzard's mailbox.
- `/bm debug` names the vendor and bank window in use and reports BetterBags and DaylightUI.

## 1.9.0 - Rule suggestions for repeat sales and mail

- **`/bm suggestions`** shows items you marked by hand and sold in two batches or mailed twice to the same recipient. Pick a suggestion to review a rule for this character, then click **Save rule**. You can also reach suggestions from **Item rules** or the item's mark menu.
- Suggested Mail rules keep following your existing recipients. For repeated one-time letters, the editor fills in the recipient you used. Your selling settings stay the same and each letter still needs your click on **Send**.
- Turn off suggestions under **Item rules** to clear this character's history. History holds up to 100 recent item IDs and is excluded from backups.
- A matching rule can no longer skip review when a stack absorbs items with a different mark or no mark, or when incoming mail joins an outgoing stack. Splitting a Locked stack onto the cursor no longer lets a Junk rule claim the split on drop.
- **Mark now** and **Keep changed** check the stacks you reviewed. An old menu can't undo a new lock. Sale, mail and bank queues also check for changed item links.
- Resuming a rule, enabling **Mark new** for a second material and first login now leave existing items alone while bags and item data load.
- Mail marking waits for missing recipient data, distinguishes name variants and ignores stale bag slots after a successful send. Name rules with many wildcards also match faster.

## 1.8.1 - Merchant help and shorter docs

- **BagMarks now tells you when another addon hides Blizzard's merchant window.** BagMarks sells only through that window, so your Junk stays in your bags. You'll see one chat message per session.
- **`/bm debug`** shows whether Blizzard's merchant window and the **Sell Marked Junk** button are on screen.
- **Shorter, plainer README and docs.** The README and the selling tooltips now say where **Sell Marked Junk** is, that Junk sells only after you confirm the list unless **Automatically sell marked junk** is on, and that sold items go to the merchant's **Buyback** tab.

## 1.8.0 - Marking clicks in Blizzard's bags

- **Marking clicks now work in Blizzard's own bags.** Without a bag addon, your marking click (**Ctrl + Shift + Right Click** by default) and clicks in **Item Marking Mode** went to the bag slot instead of BagMarks, so no menu opened and no mark changed. The **Mark hovered item** key and Ellesmere's bags were not affected. The same change applies to Baganator and Bagnon.
- **`/bm debug`** now counts your marking clicks: how many reached BagMarks, and how many reached the bag slot instead.

## 1.7.9 - Better problem reports

- **`/bm debug`** helps more with problem reports. It now shows whether BagMarks is connected to Blizzard's bags, how many item slots carry its marks in Blizzard's bags and in a supported bag addon, your **Toggle Item Marking Mode** and **Mark hovered item** keys, and the names of your other loaded addons. If BagMarks seems to do nothing, open your bags, run `/bm debug`, and include the report.

## 1.7.8 - Combined stacks keep their marks

- Combining two stacks with the same mark no longer dims it. For example, when a bag sort tops up one Mail stack from another, the combined stack keeps its bright mark and still goes in your mail. Before, its mark turned grey and its tooltip said **Stack changed. Choose Keep mark in its menu to allow BagMarks helpers.**, so mailing, selling and depositing skipped it until you chose **Keep mark**. A mark still dims when items join from a stack with no mark or a different mark, or from mail you take from the inbox.
- Stacks that earlier versions dimmed this way stay dimmed. Choose **Keep mark** in a stack's menu, or **Keep marks on all changed stacks**, to restore them.

## 1.7.7 - Baganator, Bagnon and other bag addons

- BagMarks works with **Baganator** and **Bagnon**. Before, it drew marks and took marking clicks only in Blizzard bags and EllesmereUI Bags, so with another bag addon it seemed to do nothing. Now marks appear on their item icons, and the marking click and marking mode work in their bags and bank. Other characters' bags, offline views and the guild bank show no marks.
- In Baganator, the mark is an icon corner widget named **BagMarks**, in the top right at first. Choose its corner in Baganator's settings. Each corner shows one widget, so a widget listed before BagMarks in its corner can hide BagMarks' mark and click on an item. A category that combines identical stacks opens the stack picker and shows a mark only when every matching stack has it.
- In any other bag addon, an item's tooltip shows its mark, and **Mark hovered item** marks the stack you point at.
- **Cycle hovered item** is now **Mark hovered item**. It does what your **Click action** does: it opens the mark menu, or cycles marks if you chose **Cycle marks**. It works in any bag window without marking mode, and a key you already assigned keeps working. Before, it always cycled, and only in Blizzard bags and EllesmereUI Bags.
- If a mark or click looks wrong in your bag addon, run **`/bm debug`** and include the addon's name and version in your report. The report now says whether Baganator and Bagnon are connected.
- Depositing a Bank stack onto a stack of the same item already in your bank no longer marks that stack as changed. Before, its tooltip said **Stack changed. Reapply a mark to allow BagMarks helpers.**, even after you took it out, and item rules skipped items that joined it later. For example, with **Herbs → Bank**, herbs you gathered onto that stack weren't marked Bank. This affected automatic deposits, **Deposit Marked Items**, and Bank stacks you moved into the bank yourself.
- A stack that earlier versions marked as changed this way stays changed. Choose **Clear Mark** in its menu to clear it.

## 1.7.6 - Guild bank and profession materials

- New **Guild bank** recipient. Enter your guild bank character under **Mail → Specialist recipients**, then choose **Guild bank** from **Choose** in an item rule, or type `Guild bank` as its recipient. For example, **Name contains "Recipe" → Mail → Guild bank** sends every recipe to the guild bank. Rules follow the guild bank's name, so changing it moves every guild bank rule at once. While no guild bank is set, those items stay in your bags and their tooltip says why. The guild bank character keeps what these rules send.
- A character keeps the materials its own crafting professions use. Many materials serve more than one profession: Fine Thread is filed as Cloth, but leatherworkers need it too. Now your leatherworker keeps its Fine Thread instead of marking it for Mail to your tailor, and still mails Linen, which Leatherworking doesn't use. This counts Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking and Tailoring, and any of their recipes, so an engineer keeps cloth and a blacksmith keeps leather. First Aid, Cooking and Mining don't count, so a miner's ore still goes to your blacksmith. An item rule that marks the item or names a recipient still decides. The setting is on by default: turn off **Mail → Keep materials this character's professions use** to mark every material again. **Check an item** says when a profession keeps an item.
- The settings window is a little taller, to fit the guild bank row.

## 1.7.5 - Bank mark and material rules

- New **Bank** mark. Opening your bank moves stacks marked Bank into your character bank, and **Deposit Marked Items** on the bank window does it on request. A stack's mark clears once it arrives, so you can take it out later without it going straight back, even with a Bank rule for the item. Turn off **General → Automatically deposit marked items** to deposit only on request. Stacks the bank won't accept, and stacks that changed since you marked them, stay in your bags. At merchants, Bank stacks are reserved like Mail stacks. Every icon theme has a Bank icon, and Letters shows a teal **B**.
- Item rules can match a kind of crafting material. In the rule editor, choose **Match items by → Crafting material** and pick **Herbs**, **Ore, bars and stone**, **Cloth**, **Leather and hides**, **Cooking**, **Elemental**, **Enchanting**, **Engineering parts**, **Other trade goods**, or **All crafting materials**. Kinds follow the item's trade goods type, as on the auction house. For example, **Herbs → Bank** sends every herb you gather to your bank, and **Ore, bars and stone → Mail** to your blacksmith. A material rule can choose a mail recipient too.
- Starting a rule from a crafting material and switching to Crafting material suggests its kind. **Check an item** shows an item's kind of material.
- Item rules now run in priority order, like firewall rules. The list is numbered, and the first turned-on rule that matches an item decides its mark, and separately its recipient. Move a rule with the arrows on its row. Rules for all characters and for one character share the list, so a character rule no longer always comes first. A new rule starts above the first broader rule: item, then name, material and quality rules, the narrower first. Your existing rules keep their current precedence.
- Each rule has an on/off checkbox. A turned-off rule stays in the list, dimmed, and doesn't mark items or choose a recipient. **Turned off rules** in the filter shows them.
- Each crafting material in **Mail** now has its own **Mark new** checkbox, replacing the single **Mark new materials for Mail** switch. For example, check Cloth to mark new silk and mageweave for your tailor while herbs stay unmarked. If you had the old switch on, every material starts checked.
- The settings window is wider, to fit the rule list's new columns.
- Automatic junk selling waits up to 5 seconds for another addon's junk sale to finish, then sells your marked Junk. Before, BagMarks could skip the visit without a word when another addon sold junk as the merchant opened. If a held cursor or spell keeps it from starting, BagMarks now says so in chat.

## 1.7.0 - Rules by quality

- Item rules can match an item's quality. In the rule editor, choose **Match items by → Quality**, pick a quality such as **Epic or better**, and check **Gear only** to match just weapons and armor, including rings, necklaces, trinkets and cloaks. For example, **Epic or better gear → Locked** protects every epic piece you loot, and **Poor items → Junk** marks grey items to sell. A quality rule can choose a mail recipient too.
- When rules overlap, an item rule beats a name rule, and a name rule beats a quality rule. Among quality rules, Gear only beats all items, an exact quality beats "or better", and a higher quality beats a lower one. This character's rules still come first.
- Starting a rule from an item and switching to Quality suggests that item's quality, with Gear only checked for gear. The editor lists the items in your bags that the rule matches.
- **Check an item** in Item rules shows which rule marks an item's new copies, the other rules that match it but don't decide, and where its Mail goes, including mail loops. Type an item ID or Shift-click an item in your bags. **Edit rule** opens the deciding rule, or a new rule for the item.
- Shift-clicking an item while the rule editor's item field is selected fills in the item.
- A dimmed stack's menu has **Keep mark**, which accepts the merged items in one click. With more than one changed stack, **Keep marks on all changed stacks** accepts them all. At a merchant, **Sell Marked Junk** offers **Keep changed** to add changed Junk stacks to the sale, and asks first when changed stacks are all that's left.
- New **Backup** page in settings, also opened with **`/bm backup`**. **Export** shows your settings, item rules (for all characters and each character) and mail recipients as text to copy and keep. Paste that text and click **Import** to restore it after a reinstall or on another account, or **Add rules** to add its rules to yours. Import asks first and replaces the account's settings, rules and recipients. Add rules adds only the rules for all characters that you don't have yet, without their mail recipients, and leaves everything else alone. Your marks and keybindings are kept, and imported rules mark only items you pick up afterward. A character's default recipient comes back only on that character.

## 1.6.1 - Marks stay put when stacks grow

- A marked stack keeps its mark when looting, crafting, buying or mail adds to it. Before, crafting more of a Junk item dimmed its mark and kept it from selling.
- When new items fill your stacks and spill into a new stack, the new stack gets their mark, as long as every stack of that item in your bags is full and has the same mark. Overflow from a Junk stack sells with it, and overflow from a Locked stack is protected at once. Gear and items whose stacks have different marks are unaffected, and an item rule still decides first.
- A mark still dims when another stack of the same item merges into it, including units you split onto the cursor and drop later, or when mail you take from the inbox joins a Mail, Disenchant or Auction House stack. Reapply the mark to include the stack.
- Stacks that dimmed in 1.6.0 stay dimmed until you reapply their mark once. Settings and marks from 1.6.0 carry over.
- When you open an item rule from an item's menu, the item ID no longer sits on top of the field's grey hint text. The rule search and empty mail recipient fields show their hints again after you clear them.
- Switching a new item rule from **Name contains** back to **Item ID** restores the item you started from.
- The `/bm reset` confirmation now says that it pauses item rules and clears the mail recipients saved in them.
- The item menu has one **Item rule…** entry in place of **Mail recipient for this item…** and **Remember for future copies…**. It suggests the stack's mark for new copies, and a Mail rule starts in the recipient field.
- The AddOns list describes what BagMarks does now: Lock, mail to alts, the Auction House, junk and rules.

## 1.6.0 - Rules that lock and mail for you

- **This version starts fresh.** Marks, rules, mail destinations and settings from earlier versions are cleared the first time each character logs in, and chat says so. Lock the items you want to protect again.
- Item rules now match part of an item's name as well as an item ID. For example, **Name contains** `Scroll:` → Mail to your mage. Matching ignores case, and `*` stands for any text.
- New **Auction House** mark, shown with a dollar sign in every icon theme. It sets items aside to sell, keeps them away from vendors, and can mail them to an **Auction alt** chosen in Mail settings. Turn it off in General if you don't use it.
- Choose where small and medium marks sit on an item in Appearance: any corner, or the center.
- The **Border** theme's outline is thicker and easier to see.
- Rules can lock items. Choose **Locked** to protect every new copy, such as your Hearthstone or a set piece, as soon as it reaches your bags.
- Each rule applies to all your characters or to one. Click the icon on a rule to switch. A character's own rules come before account rules. A "Mail to Mage" rule leaves the Mage's own copies in its bags.
- When rules of the same kind overlap, the most specific one decides: an item rule beats a name rule, and longer name text beats shorter text. A mark and a mail recipient are decided separately.
- BagMarks warns you when mail rules would send items in a loop between characters, such as your tailor forwarding linen back to the character that sent it. The rule list shows the loop, and stacks that would loop are not marked for Mail. Chat explains once per item.
- After saving a new mark, BagMarks lists the unmarked stacks in your bags that the rule matches and offers to mark them now. Choose **New items only** to leave them alone.
- The rule editor previews which items in your bags a name rule matches. The item menu shows which rule marks new copies.
- After BagMarks sells a marked stack or the server accepts a letter, that stack's mark is removed from your saved data. Saves no longer grow with every sale and letter. Locked marks are always kept.
- After a successful send, chat lists the items mailed to the recipient and adds up quantities across stacks in that letter.
- Compare all twelve icon themes in Appearance and click a preview to apply it.
- Picking up the stack being sold stops the sale. **Stop Selling** stays available while an automatic batch waits for the cursor or a spell target.
- Turning on material marking in combat records the stacks already in your bags. Materials picked up afterward can receive their Mail mark when combat ends.
- Mail diagnostics identify quest and refundable items that stay in your bags.
- Item tooltips keep their BagMarks label during combat, matching the mark shown on the stack.

## 1.5.0 - Choose how your bags work

- Turn Locked, Junk, Mail, and Disenchant on or off independently. The item menu and mark cycle follow your choices. Turning a feature off pauses its actions and hides its marks. Re-enable it to use your saved marks and rules again.
- Mark one stack directly, or use **Choose stacks…** to mark some or all matching stacks at once. Ellesmere combined rows show each physical stack. Selections follow stacks through a sort and check for quantity changes before applying.
- Choose **Remember for future copies…** to save a recurring mark. Marking, cycling, and clearing individual stacks leave your item rules intact. Existing rules and the setting to pause them carry over.
- Set Cloth to your tailor or mining materials to your smith, then enable **Mark new materials for Mail** on the character gathering them. Future pickups for those destinations receive a visible Mail mark. The mailbox prepares a draft for one recipient at a time and you click **Send**.
- For a one-time letter, type a recipient into an empty draft and click **Attach Marked Items**. Assigned stacks take priority. When none match, eligible Mail stacks without a saved destination can go to the address you typed.
- Choose your features in Blizzard Settings or open `/bm`. The settings window builds detailed controls as you visit them. Mail preferences, item rules, keybindings, and icon themes remain available.
- Item metadata notifications and bag layout changes avoid unnecessary inventory scans. The addon still checks the live stack before selling, attaching or changing its mark.
- Settings and marks migrate automatically. Material marking and automatic junk sales start off on a new profile.
- Marked junk keeps selling when a repair addon, another junk seller or a spell reports an error at the same merchant. Only the merchant refusing BagMarks' own sale stops the batch early.
- A sale pauses while you or another addon briefly holds an item or targets a spell, then continues. A slow server gets longer to confirm a sale that is still in progress.
- Mail batches no longer stop after the first stack when the client keeps attached stacks greyed in your bags. After leaving a reply, typing a new recipient lets **Attach Marked Items** work without reopening the mailbox.
- A Junk or Mail stack that grew since you marked it now shows a dimmed mark. The merchant or mailbox explains once per visit why it stayed in your bags. Reapply the mark to include it.
- The sale preview and the message after a batch say how many more stacks can sell and why others were kept. `/bm debug` shows whether each marked stack is ready to sell or mail and how the last batch ended.

## 1.1.1 - Disenchant mail and colored letter marks

- Mark gear **Disenchant** and choose your **Disenchanter** in Mail settings. At the mailbox, eligible stacks join that character's draft for you to review and send.
- Choose **Letters** in Appearance to mark items with a blue **M** for Mail, red **J** for Junk, violet **D** for Disenchant and gold **L** for Locked.
- Mail settings now start with your account and character defaults. Crafting materials are listed alphabetically, followed by the disenchanter and mage scroll recipients.
- Existing stacks keep their marks when a bag temporarily reports no slots or an item is unreadable. Selling and mailing wait for confirmation before moving to the next stack.
- Auto-mail waits for recipient edits to finish and groups routes saved on different realms for the same regional character. Changing the destination or the item on the cursor during pickup stops the attachment.
- A subject edited while a send is pending survives the draft refresh. Item rules can also be found by the name of the character keeping the item, including when the destination comes from a category or default.

## 1.1.0 - Mail routing, item rules and new icon themes

### Mail recipients

- Set an **Account default** in **Mail** to use one bank alt across your account. A **Character override** takes priority only for mail sent by that character. Your saved 1.0.5 recipient becomes that character’s override. **Use previous recipient** is now on the Mail page.
- Choose recipients for cloth, mining materials, herbs, leather and hides, cooking ingredients, and untranslated mage scrolls. Shared ingredients such as herbs used in tea go to their material recipient first. Ordinary stat scrolls use your default unless you give them an item rule.
- Under **Profession recipes**, a profession’s recipient takes priority over **Recipe default**. With both blank, a tailoring pattern can follow **Cloth** or a cooking recipe can follow **Cooking**. Recipes without a matching recipient use your character or account default.
- The character picker shows full names, so you can distinguish alts who share a first name. Saved recipients carry over, and settings, tooltips and drafts show the same name when you switch characters.
- Hover over a Mail-marked stack to see its destination. At the mailbox, review and send one recipient’s stacks at a time. With automatic attachment on, sending a completed batch prepares the next letter. With recipient autofill off, enter a full name and choose **Attach Marked Items**. Items addressed to yourself or without a destination stay in your bags.

### Item rules and settings

- Open **Item rules** from the settings sidebar or a bag item’s menu to add, edit or remove a rule. A future Mail or Junk mark applies to the current character. An item-specific mail recipient applies account-wide and takes priority over category and default recipients.
- Search by item name or ID and combine filters for future mark and mail recipient. You can find every rule for one alt or see which items inherit their destination from Mail settings. Each row shows the destination and how it was chosen. The page flags paused automatic marks.
- **General** shows your active mouse shortcut and its action. The bag menu says **Clear mark and forget future mark** when clearing a stack also removes its rule for future copies.
- Confirmation dialogs open above the settings and rule editor windows. Open **Diagnostics** from the sidebar to see its report, background and controls together above those windows.

### Appearance and marking

- Choose from eight new themes. **Border** outlines the entire item icon and **Circles** draws a solid dot at your chosen size. Both use gold for Locked, red for Junk and blue for Mail. The other six are Heraldry, Runic, Workshop, Ledger, Nautical and Postage.
- **Appearance** previews all three marks on item artwork. **Medium corner** adds a size between Small corner and Full item icon. Revised outlines make the marks easier to read at small sizes.
- Your configured mouse shortcut now works on identifiable stacks in combat, including **Shift + Left Click** to open the mark menu or cycle marks.

### Mailbox fixes

- Fixed an empty **To** field and missing attachments when Forever initially supplied only the sender’s first name. BagMarks resumes preparing the draft when the full name becomes available.
- Fixed a delivered item lingering in the attachment slot and causing “Item not found” on a second send. Mouse and controller Send wait for the slot to clear. If you start writing another letter during cleanup, automatic batching pauses until you choose **Attach Marked Items**.

## 1.0.5 - Per-character mail, remembered items and junk selling

- Opening **Send Mail** automatically attaches eligible **Mail** stacks up to the available slots. Turn off **Automatically attach marked items** in General to attach them manually.
- Fill an empty subject from the first attachment, including its stack count. Keep custom subjects and reply drafts intact.
- Save a default **To** name for each character and fill it once per fresh draft, including after a successful send. Switching tabs preserves recipient edits and removed attachments. To keep an old shared address, choose **Use previous recipient** in General on the character that should use it.
- Enable **General → Remember Mail and Junk by item type** to mark future copies on that character. The option starts off. Mail your tailoring supplies from your blacksmith and your tailor can keep them for crafting. **Clear Mark** forgets a type for the current character.
- Reserve Mail stacks at merchants, respect WoW's bag sale exclusions and continue selling eligible Junk when another seller takes a queued stack.
- Give native bulk sellers time to finish before recovering a protected stack from buyback. BagMarks verifies the exact item and makes at most one purchase attempt per stack per visit.

## 1.0.4 - Keep Locked items usable

### Changed

- Equip and use Locked items normally, including weapons, armor, and consumables. Intentional consumable use can consume the item; the Locked mark protects against selling, mailing, trading, dropping, and deleting it.
- Allow dragging gear to equipment slots and moving items within inventory or the bank without clearing the mark. Marks continue to follow each item's GUID.
- Apply native item holds during merchant, mail, trade, auction, and item-targeting actions. Ordinary use no longer depends on cached use-spell or consumable metadata.

### Fixed

- Let a bag sort finish its pickup-and-place sequence before checking for a Locked item left on the cursor. This addresses a reproduced conflict with Ellesmere sorting that interrupted moves involving reusable items such as Cozy Sleeping Bag.
- Keep deletion protection immediate. Cursor checks permit ordinary equipment drags and return Locked cursor items during transfer or item-targeting contexts.
- Pair native item holds with a matching location-based release when available. Keep release tracking until the client confirms the same item is free, including while sorting or server movement keeps an item busy.

### Improved

- Add the protection revision, pending release status, cursor-check counters, and Ellesmere repaint status to `/bm debug` and `/bmcheck` reports.

### Validation

- The equip regression fails with the earlier permanent-hold behavior and passes with this change. The user confirmed both right-click and dragged equipping while Locked, and that dropping an expendable Locked item is cancelled and returns it. Offline checks cover equipped GUID marks, consumable use, transfer safeguards, immediate deletion checks, sorting, and release verification. The earlier sorting repair was also user-confirmed. Broader interaction paths and taint checks remain pending.

## 1.0.3 - Full-size marks and reusable-item fixes

### Added

- Choose **Appearance → Mark size → Full item icon** for a translucent mark that fills the item icon square. The original **Small corner** option remains the default.
- Support full-size marks in Blizzard bags and banks and Ellesmere Grid/List views. Size changes made during combat apply automatically after combat ends.
- Open a copyable status report with **`/bm debug`** or **`/bmcheck`**. Include an item ID, such as `/bm debug 211527`, to focus on one item type. Reports show controls, interaction states, and item-hold reasons without changing markings or items.

### Fixed

- Release BagMarks' hold on reusable items when the mailbox has closed but its session flag remains open. This addresses the reported grey Cozy Sleeping Bag while keeping its Locked mark and protection during active mail interactions.
- Recheck an earlier hold when hovering an item reveals its reusable use effect, including when tooltip labels are disabled.

### Validation

- Offline tests cover full-size marks, stale mailbox state, delayed item data, and read-only diagnostics. User testing confirmed the sleeping bag remains usable while Locked after closing mail with this repair. Broader interaction paths, the report window, rendering, and taint still need in-game verification.

## 1.0.2 - Hover marking and clearer controls

### Added

- Mark by hovering over an item and pressing a configurable key. Cycle **Normal → Locked → Junk → Mail → Normal**, with Locked first. Choose **Cycle hovered item** in Marking settings to assign a key; it starts unbound and preserves existing shortcuts.
- Show a small **Marking** badge beside the pointer over supported bag items while Item Marking Mode is active.

### Changed

- Use **Ctrl + Shift + Right Click** as the default marking shortcut for new installs and settings resets, keeping Alt available for other addons. Existing saved shortcuts are preserved; change them in Marking settings to use the new default.
- Use Blizzard-style **General**, **Marking**, and **Appearance** tabs with a distinct selected tab.
- Show a clear **Item Marking Mode: ON/OFF** status, current controls, and an explicit on/off button in the settings footer.
- Configure the hover key and mode-toggle key separately, with independent Clear and Restore controls.
- Explain the new controls in the player guide. Hover marking still asks for an individual stack in Ellesmere's combined views and for review after stack changes.

### Validation

- Offline regression tests cover hover identity, binding conflicts, settings tabs, and mode indicators. Native cursor routing, keyboard behavior, tab rendering, and combat taint still need in-game verification in WoW Forever.

## 1.0.1 - Combat icons and safer marking

### Fixed

- Keep existing Locked, Junk, and Mail icons visible during combat in Blizzard and Ellesmere bags when the item can be identified. Marking clicks and sale/mail helpers still pause.
- Clear uncertain icons when slots are reused or combined stacks change, so an old mark is not shown on another item.
- Finish existing GitHub releases by attaching a missing addon ZIP, and verify matching ZIPs on repeat runs without replacing them.

### Changed

- Put Locked first when cycling marks: **Normal → Locked → Junk → Mail → Normal**, matching the marking menu. The first click on an unmarked item now locks it.
- Shorten the README and put default controls near the top.
- Run release builds on version tags or manual requests. Ordinary commits and pull requests no longer start the workflow.

### Notes

- Saved preferences and item marks are preserved.
- New slots and changed icon hosts wait until combat ends. Unreadable items and uncertain combined stacks may have their icons hidden.
- **185 Lua 5.1 mock tests**, **67 Python tests**, and static checks passed. In-game rendering and taint verification remain pending. See the [testing checklist](docs/TESTING.md) and [protection limits](docs/API_COMPATIBILITY.md).

## 1.0.0 - Initial release

Initial release for **WoW: Forever 1.60.1**.

### Added

- **Item marks:** Mark individual items or stacks as Locked, Junk, or Mail, with small bag icons and tooltip labels.
- **Locked-item protection:** Add safeguards against accidental selling, destruction, trading, and mailing. Clear the mark before moving or transferring a Locked item. Recognized reusable items can still be used.
- **Automatic junk selling:** Optionally sell eligible marked Junk when visiting a merchant, with a **Stop Selling** button to keep the remaining items.
- **Manual junk selling:** Preview and confirm up to 12 marked stacks at a time. Locked, Mail, and unmarked items are excluded from both sale methods.
- **Mail helper:** Attach eligible Mail items and automatically fill a configured default recipient. Review the mail and press Send yourself.
- **Custom controls:** Choose modifier keys and mouse buttons, or cycle through marks with each marking click.
- **Item Marking Mode:** Mark items without holding a modifier, with an optional keyboard shortcut.
- **Three icon themes:** Choose Classic, Minimal, or Colorful and see changes immediately.
- **Minimap button:** Open settings, toggle marking mode, and drag the button into position. Support for common minimap button collectors.
- **Bag support:** Integrate with Blizzard bags and banks, plus EllesmereUI Bags. Choose individual stacks in Ellesmere's combined item views.
- **Saved preferences:** Keep settings across characters and save item marks separately for each character.
- **Version display:** Show the installed version in settings and minimap/AddOns-menu tooltips.

### Fixes before the first release

- Allow locked reusable items, such as the sleeping bag, to be used without clearing their mark when the game identifies them as nonconsumable.
- Keep reusable items held while merchant, mail, trade, bank, or auction windows are open, and during item-targeting spells. Cursor and deletion safeguards remain active between uses.
- Keep stricter locks on consumables and items with missing or unreadable information. Locked items remain excluded from BagMarks' sale and mail helpers.
- Update tooltips to explain when a Locked item can still be used.
- Rebuild the release ZIP with explicit folders and standard file metadata, and validate its contents before replacing the previous build.
- Update installation and upload instructions. The file to upload is **BagMarks-1.0.0.zip** from the `dist` folder.
- Add GitHub Actions checks and automatic GitHub releases from matching version tags or a **Run workflow** request on GitHub's website. Each release includes the installable addon ZIP and changelog notes.

### Getting started

- Hold **Alt** and **right-click** an item to choose its mark.
- Open settings with `/bm` or `/bagmarks`.
- Automatic junk selling is **off by default**. Enable it under **General → Automatically sell marked junk**.

### Known limitations

- Some game actions and other addons can bypass Locked-item protection. See the [protection limits](docs/API_COMPATIBILITY.md).
- Keep the icon column visible when using Ellesmere's List view.
- **175 Lua 5.1 mock tests**, **36 Python archive and release tests**, and static checks passed for this release. In-game behavior, the sleeping bag's item data, visuals, and taint verification were pending. See the [testing checklist](docs/TESTING.md).
- Local archive validation cannot confirm CurseForge acceptance. The corrected package still needs to pass its upload checks.

Licensed under the [MIT License](LICENSE). Earlier build notes are preserved in the [development history](docs/DEVELOPMENT_HISTORY.md).
