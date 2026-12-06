# BagMarks

Mark an item where you already use it, in your bags. BagMarks can protect a favorite weapon, set junk aside for the next merchant, or prepare a letter of crafting supplies for an alt. It works with Blizzard bags and banks, EllesmereUI Bags, Baganator and Bagnon in WoW Forever.

![BagMarks marks on bag items](https://raw.githubusercontent.com/Landmine-1252/bagmarks/refs/heads/main/Media/ItemMarks.png)

## Mark your first item

1. Open your bags. Hold **Ctrl + Shift** and **right-click** an item.
2. Choose a mark. Its icon appears on that stack, and its tooltip explains what will happen.
3. Use the same menu to change or clear the mark. Identical items can have different marks.

| Mark | What happens |
| --- | --- |
| **Locked** | Helps prevent selling, mailing, trading, and deleting that copy. You can still move, equip, or use it. Using a consumable can consume it. |
| **Junk** | Adds eligible stacks to **Sell Marked Junk** at a merchant. You review the sale first. |
| **Mail** | Reserves the stack for its recipient. Open **Send Mail** to prepare the letter. |
| **Disenchant** | Sets gear aside for your disenchanter. Choose a recipient to mail it, or leave the recipient blank to keep it in your bags. |
| **Auction House** | Sets items aside to sell on the Auction House, marked with a dollar sign. Choose an **Auction alt** in Mail to send them there, or leave it blank to keep them in your bags. |
| **Bank** | Moves the stack into your character bank the next time you open it, or when you click **Deposit Marked Items** there. The mark clears once the stack arrives, so you can take it out later without it going back. |

**Choose your features in Settings → AddOns → BagMarks, or in `/bm` → General.** For example, turn off Junk to keep using your usual seller. Its marks disappear from your bags and its sell button disappears from the merchant. Turn it back on to resume using your saved marks and rules. Every feature starts available when you first install BagMarks. Your choices apply across characters.

## Mail two of five stacks

Open the mark menu on one stack of Linen Cloth. Select **Choose stacks…**, check a second stack, and click **Mark for Mail**. On a single bag slot, the clicked stack starts checked. On an Ellesmere combined row, choose the physical stacks by their quantities and locations. **Select all** checks the eligible matching stacks in your carried bags, or in the current bank tab if you started there.

Each selection is for this action only. A sixth stack follows any item or material rule you already set. If all five stacks are already attached to a letter, right-click the three you want to keep, then click **Send**. Those three keep their marks for a later visit. Once the send succeeds, chat lists the recipient and the total quantity of each item in that letter.

## Send cloth to your tailor and ore to your smith

1. Open **`/bm` → Mail**. Set **Cloth** to your tailor and **Ore, bars and stone** to your smith. Choose an alt you have logged into, or enter the character's full name. You can leave the default recipient blank.
2. Mark a stack **Mail** to send what you already own. To handle future pickups automatically, set a recipient for each material under **Crafting materials** and check its **Mark new** box on the sending character. For example, Cloth → your tailor with **Mark new** checked marks every new stack of silk or mageweave cloth for Mail. Each material and each character has its own box.
3. Open the mailbox and select **Send Mail**. BagMarks prepares one recipient's eligible stacks and fills a blank subject. Review the letter and click **Send**. After a completed batch, it can prepare the next recipient or the next letter.

Material marking starts off. Turning it on leaves existing stacks alone until you acquire more. Materials addressed to the character you're playing stay with that character. So do materials that the character's own crafting professions use: with **Keep materials this character's professions use** checked (the default), your leatherworker keeps its Fine Thread even though Cloth goes to your tailor. Any recipe counts, so an engineer keeps cloth and a blacksmith keeps leather. First Aid, Cooking and Mining don't count. To send such an item anyway, give it an item rule with a recipient. Hover over a marked stack to check its destination before going to the mailbox.

**Send a one-time letter.** Mark the items **Mail**, type the recipient's full name into an empty letter, and click **Attach Marked Items**. If no eligible marked stacks are assigned to that address, BagMarks takes eligible Mail stacks that have no destination. Items assigned to someone else stay in your bags. For repeat deliveries, choose **Set up mail** on an unaddressed draft or open the Mail settings.

**Other destinations.** Set an **Account default** to send unmatched Mail items to a bank alt. A **Character override** replaces that default for the current sender. A rule's recipient takes priority, followed by the item's category, then the sender's default. Recipes can use a profession override, a recipe default, or the related material recipient. **Disenchant** uses only the designated disenchanter. Enter a **Guild bank** character to let item rules send items there: choose **Guild bank** as a rule's recipient. Those rules follow the guild bank's name if you change it.

**Prepare mail by hand.** Turn off **Attach marked items** to start each letter with **Attach Marked Items**. If you turn off **Fill the To field** too, type the name first. BagMarks matches stacks to that address. BagMarks skips replies, keeps a subject you typed, and pauses batching if you remove an attachment.

## Let rules lock and mail for you

A rule marks every new copy of an item as soon as it reaches your bags. Open an item's mark menu and choose **Item rule…**, or click **Add rule** in **Item rules**. From an item, the editor suggests the stack's current mark, and a Mail rule starts in the recipient field.

**Match an item, a name, a crafting material or a quality.** Choose **Item ID** to match one item, or **Name contains** to match every item whose name includes some text. Matching ignores case, and `*` stands for any text, so `Scroll*Agility` matches *Scroll of Agility II*. Choose **Crafting material** to match a kind of trade goods, grouped as on the auction house: **Herbs**, **Ore, bars and stone**, **Cloth**, **Leather and hides**, **Cooking**, **Elemental**, **Enchanting**, **Engineering parts** or **Other trade goods** (gems, venom sacs, spices and the like). **All crafting materials** matches every one of them. Choose **Quality** to match every item of a quality, such as **Epic** or **Rare or better**, and check **Gear only** to match just weapons and armor, including rings, necklaces, trinkets and cloaks. The editor shows which items in your bags a name, material or quality rule matches. While the item field is selected, Shift-click an item to fill it in.

**Then choose what happens.** Pick a mark for new copies: **Locked**, **Mail**, **Junk**, **Disenchant**, **Auction House** or **Bank**. For Mail, you can also name a recipient. Examples:

- **Item ID** Hearthstone → **Locked**. Every Hearthstone you get is protected from selling, mailing and deleting.
- **Name contains** `Scroll:` → **Mail** to your mage. New scrolls on any character are marked and attach the next time you open Send Mail.
- **Name contains** `Linen` → **Mail** to your tailor. The tailor keeps its own linen.
- **Quality** Epic or better, Gear only → **Locked**. Every epic weapon or armor piece you loot is protected.
- **Quality** Poor → **Junk**. Grey items are marked to sell.
- **Crafting material** Herbs → **Bank**. Herbs you gather go into your bank at your next visit. Herbs you take out of the bank stay unmarked.
- **Crafting material** Ore, bars and stone → **Mail** to your blacksmith.
- **Crafting material** All crafting materials → **Locked**. No crafting material is sold by accident.

**Choose who a rule is for.** Each rule shows an icon: a group for all your characters, a single head for this character only. Click it to switch. Use a character rule for exceptions, such as keeping linen on your tailor while every other character mails it. Both kinds share one priority list. A character's first login records its existing stacks without marking them.

**Rules run in order, like firewall rules.** The list is numbered, and BagMarks checks it from the top: the first turned-on rule that matches an item decides. Use the arrows on a rule to move it up or down. A new rule starts above the first broader rule, so it works right away: item rules go above name rules, name rules above material rules, and material rules above quality rules. Longer name text, one kind of material such as Herbs, and narrower qualities go above broader ones. The mark and the recipient are decided separately, so the first rule that names a recipient chooses where Mail goes, even if a rule above it decided the mark. The item menu shows which rule marks new copies.

**Turn a rule off.** Uncheck the box at the start of a rule to pause it without deleting it. It stays in its place, dimmed, and neither marks items nor chooses a recipient. Choose **Turned off rules** in the filter to find them. Turning a rule back on doesn't mark the stacks already in your bags.

**Check an item.** Click **Check an item** in **Item rules**, then type an item ID or Shift-click an item in your bags. It shows which rule marks new copies, which other rules match but don't decide, and where marked Mail goes.

**No mail loops.** A Mail rule leaves items in the recipient's own bags. If your rules would send an item around in a circle, for example Main mails linen to Tailor and Tailor forwards it back to Main, BagMarks warns you when you save the rule, the rule list shows the loop, and the stack stays unmarked. A Mail rule without a recipient uses each character's mail settings and doesn't mark mail that character receives.

**Mark what you already have.** After you save a new mark, BagMarks lists the unmarked stacks in your bags that the rule matches and offers to mark them. Choose **New items only** to leave them alone. Stacks you marked yourself always keep their marks.

**Clear Mark** clears the selected stack. To change future pickups, edit the rule in **Item rules**. **General → Apply saved item rules** pauses or resumes rule marks on every character. Mail recipients in rules keep working while marks are paused.

## Sell junk

At a merchant, click **Sell Marked Junk** to review up to 12 stacks and their value. The preview and the chat message after the sale tell you how many more stacks can sell in your next batch. If you'd like to skip the preview on future visits, enable **Automatically sell marked junk** in General. It starts off. Click **Stop Selling** to keep the rest of a running batch. Both sale options respect the game's per-bag junk-selling exclusions.

**A dimmed mark needs review.** Items you loot, craft or buy join a marked stack and keep its mark. When they fill your stacks and spill into a new one, the new stack gets the mark too, as long as every stack of that item in your bags is full and has the same mark. If a stack of the same item with no mark, a different mark or a dimmed mark merges into a marked stack, BagMarks keeps the mark but leaves the stack in your bags, because it can't tell whether the merged items belong with it. The same happens when mail you take from the inbox joins a stack marked for Mail, Disenchant or Auction House. Stacks with the same mark can combine without dimming, for example when a bag sort tops up one Mail stack from another. When a mark dims, the merchant or mailbox tells you once per visit. Choose **Keep mark** in the stack's menu to include the merged items, or **Keep marks on all changed stacks** to accept every dimmed stack at once. **Sell Marked Junk** also offers to keep changed Junk stacks before it sells. To mark new stacks of an item automatically, save a rule for it.

At merchants, active Locked, Mail, Disenchant, Auction House and Bank marks also help reserve those stacks from other sellers. Some client actions can bypass an addon's holds. If another seller takes a protected stack, BagMarks attempts to recover that exact stack while it's still in buyback. [Protection details and limits](docs/API_COMPATIBILITY.md)

## Mark several items quickly

Right-click the minimap button or type **`/bm mode`**. Use your marking mouse button without holding a modifier. Right-click the minimap button again when you're done. Marking mode also ends on entering combat or reloading.

In **Marking**, choose your mouse shortcut or switch its action to **Cycle marks**. Cycling visits only the features you use. You can also bind **Mark hovered item** to a free key: point at an item and press it to do what your click action does. Both keyboard actions start unbound. A combined row in Ellesmere or Baganator opens the stack picker even in cycle mode. Ellesmere's icon column must be visible in list view.

**Appearance** controls icon style, size, position, and tooltip labels. Small and medium marks can sit in any corner of the item icon or in its center. You can hide the minimap button and open settings from the game's AddOns compartment or with **`/bm`**.

## Use another bag addon

Baganator and Bagnon show marks on their item icons, and the marking click works in their bags and bank. In Baganator, the mark is an icon corner widget named **BagMarks**, in the top right at first. Choose its corner in Baganator's settings; BagMarks' own icon position doesn't apply there. Only one widget shows in each corner, so a widget listed before BagMarks there can hide its mark and its click on that item. Other characters' bags, offline views and the guild bank show no marks.

In any other bag addon, an item's tooltip shows its mark, and **Mark hovered item** marks the stack the tooltip names. Icons and marking clicks need Blizzard bags or a supported bag addon.

## Back up your settings

Open **Backup** in settings, or type **`/bm backup`**. Click **Export**, press Ctrl+C, and paste the text somewhere safe. It holds your settings, item rules and mail recipients, but not the marks on your items. To restore, paste the text into the box and click **Import**. BagMarks shows what the backup holds and asks before it replaces anything. To share rules with a friend, have them paste your backup and click **Add rules**: it adds your rules for all characters that they don't have yet, without your mail recipients or settings. Imported and added rules mark only items you pick up afterward.

## Install or update

Extract the **BagMarks** folder from the release ZIP into your WoW Forever `Interface/AddOns` folder and restart the game. To update, replace the addon folder. Updates keep your marks, rules, mail destinations, shortcuts, and preferences. Export a backup first if you want a copy. Version 1.6.0 is the exception: it starts fresh and clears saved data from earlier versions. [Download a release](https://github.com/Landmine-1252/bagmarks/releases) · [What's new](CHANGELOG.md)

For the full command list, use **`/bm help`**. To report a problem, open your bags, run **`/bm debug`**, click **Select all**, press **Ctrl+C**, and paste the report with what you did and what you expected to happen. The report shows whether BagMarks is connected to your bags, whether your marking clicks reach it, your BagMarks keys, and the names of your other loaded addons. [Report an issue](https://github.com/Landmine-1252/bagmarks/issues) · [Build and test](docs/TESTING.md) · [MIT license](LICENSE)
