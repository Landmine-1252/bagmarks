# BagMarks

Mark items in your bags to keep them safe, sell them, mail them to another character or put them in your bank. BagMarks then does the work at the merchant, mailbox or bank.

For WoW Forever. Works with Blizzard's bags and bank, EllesmereUI Bags, Baganator and Bagnon.

![BagMarks marks on bag items](https://raw.githubusercontent.com/Landmine-1252/bagmarks/refs/heads/main/Media/ItemMarks.png)

## Mark an item

Hold **Ctrl + Shift** and right-click an item in your bags, then pick a mark. The mark shows on the item's icon and in its tooltip. Use the same menu to change or clear it.

A mark belongs to that one stack, not to every copy of the item.

| Mark | What it does |
| --- | --- |
| **Locked** | Helps keep the item from being sold, mailed, traded or deleted. You can still use, equip and move it. |
| **Junk** | Sells the stack at a merchant. |
| **Mail** | Attaches the stack to a letter for its recipient. |
| **Disenchant** | Mails the item to your disenchanter. |
| **Auction House** | Mails the item to your auction alt. |
| **Bank** | Moves the stack into your character bank. The mark clears once it's there. |

Turn marks on or off in **`/bm` → General**. A mark you turn off disappears from your bags, and its saved marks and rules come back when you turn it on again.

## Stop marking the same items

Sell the same item in two BagMarks batches or send it in two letters to the same recipient. BagMarks suggests a rule for that character. Only stacks you marked **Junk** or **Mail** yourself count. Several stacks in one batch or letter count once.

1. Type **`/bm suggestions`** or open **Item rules → Suggestions**. You can also pick the suggestion in the next copy's mark menu.
2. Check the item, mark and recipient, then click **Save rule**. The rule covers every variant with that item ID. You can choose whether to mark copies already in your bags.
3. New copies get the mark automatically. Your usual selling settings still apply, and you still click **Send** for each letter.

For example, if you twice type your tailor's name and use **Attach Marked Items** for linen with no recipient, the suggestion fills in that name. If your Cloth setting already routes linen to the tailor, the rule keeps following that setting.

Changing the action or recipient starts the count over. Use **Dismiss suggestion** to start over for one item. Turn off **Suggest rules for repeat sales and mail** in **Item rules** to clear this character's history and stop collecting it. History covers up to 100 recent item IDs and stays out of backups.

## Sell junk

At a merchant, click **Sell Marked Junk** below the merchant window. BagMarks lists up to 12 Junk stacks and their total value. Confirm to sell them. Click the button again for the next batch.

To skip the list, turn on **General → Automatically sell marked junk**. All your Junk then sells as soon as you open a merchant. Click **Stop Selling** to stop. This option is off by default.

Sold items go to the merchant's **Buyback** tab, like any sale. It holds your last 12 sales.

Junk stays in your bags if it's a quest item, refundable, has no sell price, or is in a bag you excluded from junk selling.

BagMarks sells only through Blizzard's merchant window. If another addon shows its own vendor window instead, switch back to Blizzard's to sell.

## Mail items to your characters

1. In **`/bm` → Mail**, choose who gets what. For example, set **Cloth** to your tailor and **Ore, bars and stone** to your blacksmith. **Account default** gets every other Mail item.
2. Mark stacks **Mail**.
3. At a mailbox, open **Send Mail**. BagMarks fills in the recipient, attaches their marked stacks and fills a blank subject. Check the letter and click **Send**. BagMarks then starts the next letter.

BagMarks picks the recipient in this order:

1. The recipient in an item rule.
2. The recipient for the item's kind: a crafting material, a recipe or a mage scroll.
3. **Character override**, for the character you're on.
4. **Account default**.

Disenchant marks go only to your **Disenchanter**, and Auction House marks only to your **Auction alt**. Leave either blank to keep those items in your bags. Items addressed to the character you're on stay with it.

Check **Mark new** next to a material to mark its new stacks Mail on this character. It skips materials this character's own professions use, so your leatherworker keeps its thread. Uncheck **Keep materials this character's professions use** to send those too.

For a one-time letter, type a name in an empty letter and click **Attach Marked Items**. BagMarks attaches the Mail stacks for that character, or, if there are none, the Mail stacks with no recipient.

To prepare letters yourself, turn off **Attach marked items** and **Fill the To field** in Mail, then click **Attach Marked Items** when you're ready.

## Bank

When you open your bank, BagMarks moves your Bank stacks into it and clears their marks, so you can take them out freely. To deposit only when you ask, turn off **General → Automatically deposit marked items in your bank** and click **Deposit Marked Items** at the bank.

## Item rules

A rule marks new copies of an item when they reach your bags. Choose **Item rule...** in an item's menu, or click **Add rule** in **`/bm` → Item rules**.

A rule matches items by:

- **Item ID**: one item.
- **Name contains**: any item whose name includes the text. `*` matches any text.
- **Crafting material**: a kind of trade goods, such as Herbs or Cloth, or all of them.
- **Quality**: every item of a quality, such as Epic or better. Check **Gear only** to match only weapons and armor.

It then sets a mark, a Mail recipient or both. For example:

- Item ID Hearthstone → **Locked**
- Quality Poor → **Junk**
- Crafting material Herbs → **Bank**
- Name contains `Linen` → **Mail** to your tailor

BagMarks checks rules from the top of the list, and the first rule that matches decides. Use the arrows to reorder them. The mark and the recipient are decided separately. A rule applies to all your characters or to one; click its icon to switch. Uncheck a rule to pause it.

When you save a rule, BagMarks offers to mark matching stacks you already have. Stacks you marked yourself keep their marks.

**Check an item** shows which rule marks an item and where its Mail goes. BagMarks warns you if your rules would mail an item back and forth between characters.

Turn off **General → Apply saved item rules** to pause the marks your rules give. Recipients in rules keep working.

## Dimmed marks

Items you loot, craft or buy keep the mark of the stack they join. If they overflow into a new stack, it gets the mark too.

A mark dims when a stack with no mark or a different mark merges into it. BagMarks can't tell whether those items belong, so it won't sell, mail or bank a dimmed stack. Choose **Keep mark** in the stack's menu to include it.

## Locked items

While a merchant, mailbox, trade or auction window is open, or a spell is waiting for you to pick an item, BagMarks holds Locked items. Held items look greyed out until the window closes or the spell ends. BagMarks also cancels a trade that includes a Locked item, removes one from a letter, and puts one back in your bags if you try to delete it.

At a merchant, Mail, Disenchant, Auction House and Bank stacks are held too. If another addon sells a held stack anyway, BagMarks tries to buy it back.

Some game actions and other addons can get past these holds. [Protection details and limits](docs/API_COMPATIBILITY.md)

## Mark faster

- **Marking mode:** right-click the minimap button or type `/bm mode`, then click items with your marking mouse button, no modifier keys needed. Right-click the minimap button again to stop. Combat ends it too.
- **Cycle marks:** in **`/bm` → Marking**, set **Click action** to step through your marks with each click.
- **Mark hovered item:** bind a key in **Marking**, then point at an item and press it.

**Marking** also sets the mouse button and modifier keys.

## Other bag addons

Baganator and Bagnon show marks on item icons and take marking clicks. In Baganator, the mark is an icon corner widget named **BagMarks** that you can move in Baganator's settings.

In other bag addons, the tooltip shows an item's mark and **Mark hovered item** works, but item icons don't show marks and marking clicks don't work.

Other characters' bags and the guild bank show no marks.

## Appearance

In **Appearance**, choose an icon theme, the mark size and its position, and whether tooltips show marks. You can hide the minimap button there or with `/bm minimap`. `/bm` and the game's AddOns menu still open settings.

## Back up your settings

In **`/bm` → Backup**, click **Export** and save the text somewhere safe. It holds your settings, rules and mail recipients, but not the marks on your items. Paste it back and click **Import** to restore it. To share rules, a friend can paste your backup and click **Add rules**, which adds your rules without your recipients or settings.

## Install or update

Extract the **BagMarks** folder from the release ZIP into the `Interface/AddOns` folder of WoW Forever, then restart the game. Updating from 1.6.0 or later keeps your marks and settings; older versions start fresh. [Releases](https://github.com/Landmine-1252/bagmarks/releases) · [What's new](CHANGELOG.md)

## Commands

| Command | What it does |
| --- | --- |
| `/bm` | Open settings |
| `/bm mode` | Turn marking mode on or off |
| `/bm suggestions` | Review rules for items you often sell or mail |
| `/bm theme` | Switch to the next icon theme |
| `/bm minimap` | Show or hide the minimap button |
| `/bm backup` | Open Backup |
| `/bm reset` | Reset settings, after asking. Keeps your marks and key bindings. |
| `/bm debug` | Open a report to attach to a bug report |

## Report a problem

Open your bags, type `/bm debug`, click **Select all** and press **Ctrl+C**. Paste the report with what you did and what you expected. [Report an issue](https://github.com/Landmine-1252/bagmarks/issues)

[Build and test](docs/TESTING.md) · [MIT license](LICENSE)
