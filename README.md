# BagMarks

Mark an item where you already use it, in your bags. BagMarks can protect a favorite weapon, set junk aside for the next merchant, or prepare a letter of crafting supplies for an alt. It works with Blizzard bags and banks and with EllesmereUI Bags in WoW Forever.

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

**Choose your features in Settings → AddOns → BagMarks, or in `/bm` → General.** For example, turn off Junk to keep using your usual seller. Its marks disappear from your bags and its sell button disappears from the merchant. Turn it back on to resume using your saved marks and rules. All four features start available when you first install BagMarks or upgrade from 1.1. Your choices apply across characters.

## Mail two of five stacks

Open the mark menu on one stack of Linen Cloth. Select **Choose stacks…**, check a second stack, and click **Mark for Mail**. On a single bag slot, the clicked stack starts checked. On an Ellesmere combined row, choose the physical stacks by their quantities and locations. **Select all** checks the eligible matching stacks in your carried bags, or in the current bank tab if you started there.

Each selection is for this action only. A sixth stack follows any item or material rule you already set. If all five stacks are already attached to a letter, right-click the three you want to keep, then click **Send**. Those three keep their marks for a later visit.

## Send cloth to your tailor and ore to your smith

1. Open **`/bm` → Mail**. Set **Cloth** to your tailor and **Ore, bars and stone** to your smith. Choose an alt you have logged into, or enter the character's full name. You can leave the default recipient blank.
2. Mark a stack **Mail** to send what you already own. To handle future pickups automatically, enable **Mark new materials for Mail** on the sending character. Set a category destination for each material you want to collect.
3. Open the mailbox and select **Send Mail**. BagMarks prepares one recipient's eligible stacks and fills a blank subject. Review the letter and click **Send**. After a completed batch, it can prepare the next recipient or the next letter.

Material marking starts off. Turning it on leaves existing stacks alone until you acquire more. Materials addressed to the character you're playing stay with that character. Hover over a marked stack to check its destination before going to the mailbox.

**Send a one-time letter.** Mark the items **Mail**, type the recipient's full name into an empty letter, and click **Attach Marked Items**. If no eligible marked stacks are assigned to that address, BagMarks takes eligible Mail stacks that have no destination. Items assigned to someone else stay in your bags. For repeat deliveries, choose **Set up mail** on an unaddressed draft or open the Mail settings.

**Other destinations.** Set an **Account default** to send unmatched Mail items to a bank alt. A **Character override** replaces that default for the current sender. An item-specific recipient takes priority, followed by its category, then the sender's default. Recipes can use a profession override, a recipe default, or the related material recipient. **Disenchant** uses only the designated disenchanter.

**Prepare mail by hand.** Turn off **Attach marked items** to start each letter with **Attach Marked Items**. If you turn off **Fill the To field** too, type the name first. BagMarks matches stacks to that address. BagMarks skips replies, keeps a subject you typed, and pauses batching if you remove an attachment.

## Remember recurring items

To mail future Light Feathers, open a feather's mark menu, choose **Remember for future copies…**, select **Mail**, and save the rule. New feathers on this character receive the mark. Other characters can keep theirs. Junk and Disenchant also support future-copy rules. Locked always protects the stacks you explicitly select.

**Clear Mark** clears the selected stack. To change what happens to future pickups, edit the rule in **Item rules**. A future mark belongs to the current character. An item-specific mail destination is shared across your account. **General → Apply saved item rules** pauses or resumes future marks across characters. Your saved rules and their previous on/off setting carry over on upgrade.

## Sell junk

At a merchant, click **Sell Marked Junk** to review up to 12 stacks and their value. The preview and the chat message after the sale tell you how many more stacks can sell in your next batch. If you'd like to skip the preview on future visits, enable **Automatically sell marked junk** in General. It starts off. Click **Stop Selling** to keep the rest of a running batch. Both sale options respect the game's per-bag junk-selling exclusions.

**A dimmed mark needs review.** If a Junk or Mail stack grows or changes after you mark it, BagMarks keeps the mark but leaves the stack in your bags, because it can't tell whether the new items belong with it. The mark dims, and the merchant or mailbox tells you once per visit. Reapply the mark to include the stack. To let future pickups join automatically, use **Remember for future copies…**.

At merchants, active Locked, Mail, and Disenchant marks also help reserve those stacks from other sellers. Some client actions can bypass an addon's holds. If another seller takes a protected stack, BagMarks attempts to recover that exact stack while it's still in buyback. [Protection details and limits](docs/API_COMPATIBILITY.md)

## Mark several items quickly

Right-click the minimap button or type **`/bm mode`**. Use your marking mouse button without holding a modifier. Right-click the minimap button again when you're done. Marking mode also ends on entering combat or reloading.

In **Marking**, choose your mouse shortcut or switch its action to **Cycle marks**. Cycling visits only the features you use. You can also bind **Cycle hovered item** and change marks with a keypress. Both keyboard actions start unbound. An Ellesmere combined row opens the stack picker even in cycle mode. Its icon column must be visible in list view.

**Appearance** controls icon style, size, and tooltip labels. You can hide the minimap button and open settings from the game's AddOns compartment or with **`/bm`**.

## Install or update

Extract the **BagMarks** folder from the release ZIP into your WoW Forever `Interface/AddOns` folder and restart the game. To update, replace the addon folder. Existing characters keep their marks, mail destinations, shortcuts, and preferences. [Download a release](https://github.com/Landmine-1252/bagmarks/releases) · [What's new](CHANGELOG.md)

For the full command list, use **`/bm help`**. To report a problem, run **`/bm debug`**, copy the report, and include which bag UI you use and what you expected to happen. [Report an issue](https://github.com/Landmine-1252/bagmarks/issues) · [Build and test](docs/TESTING.md) · [MIT license](LICENSE)
