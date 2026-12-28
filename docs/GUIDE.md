# BagMarks player guide

[Quick start](../README.md) · [What's new](../CHANGELOG.md)

## Set up your bags

Open `/bm`. In **General**, turn off marks you don't use. Turning one back on restores the marks and rules you saved.

In **Marking**, choose your mouse shortcut and click action. **Open mark menu** lets you pick a mark. **Cycle marks** steps through enabled marks, then clears the mark. You can also bind **Mark hovered item** to a key.

- **Shift + right-click** opens the menu on a fresh install. **Reset mouse shortcut** restores that behavior.
- **Shift + left-click** still links or splits stacks with the default shortcut. Use it to fill a focused item field in a rule or stock target.
- **`/bm mode`** lets you use the marking button without holding a key. Toggle it again to return to normal clicks. Combat ends marking mode.

**Appearance** controls icons, position, size, theme and tooltips. Full item icons cover the slot, so position applies only to small and medium marks. You can cycle themes with `/bm theme` and toggle the minimap button with `/bm minimap`.

Blizzard bags, EllesmereUI Bags, Baganator, Bagnon, BetterBags and DaylightUI support icons and clicks. For other bag addons, try the hover key when the tooltip identifies a live stack. A grouped icon can represent several stacks. Use the menu to pick individual ones.

## Check a stack before it moves

Open `/bm overview` and click **Vendor**, **Mail**, **Player Bank** or **Held**. Search by name, item ID, recipient or mark. Click a row to change its mark, make a rule or set a quantity.

When a split or merge makes a mark uncertain, BagMarks skips that stack. Check its contents before choosing **Keep Junk mark**, for example, or pick a different mark. Locked stacks stay protected during review.

## Sell and deposit

Open a merchant on the **Buy** tab to sell eligible Junk. BagMarks checks the stacks you had marked when the merchant opened. New or changed stacks wait for another visit or a manual review. DaylightUI's and BetterBags' vendor windows work. Any other addon that hides Blizzard's merchant window blocks selling.

BagMarks holds Rare or better items, stacks worth at least 10 gold and items bought back in the last 30 minutes. Adjust these limits in `/bm safeguards`. At the merchant, use `/bm sell` to review and confirm up to 12 stacks, including held valuables. The merchant keeps only the last 12 sales for buyback.

Open your bank to deposit Player Bank stacks in that character's own bank. Their marks clear when they arrive. In a bag addon, keep your current character's live bank visible. Switching to another character's cached bank stops the batch. Return to the live bank and use `/bm deposit` to retry.

Automatic sales and deposits start on. You can turn either off in **General** and use `/bm sell` or `/bm deposit` when ready. Changes to automatic selling apply on your next merchant visit.

## Player Bank or Bank Character?

- **Player Bank** deposits the stack in the bank of the character carrying it. Nothing is mailed.
- **Bank Character** mails the stack to another character who stores your items. Set that name in **Mail → Specialist recipients → Bank character**.

Your bank character keeps the items they receive in their bags, and item rules leave those items unmarked. Mark them Player Bank on that character to deposit them.

## Mail to the right character

In **Mail**, set an **Account default** and optionally a **Character override** for the sender. Set **Cloth** to your tailor, for example. Check **Mark new** next to a material to mark future pickups for Mail on this character.

For ordinary Mail, BagMarks checks an item rule first, then configured recipients for materials, recipes and mage scrolls. Stock and profession routing come next when enabled. The character override and account default come last. A confirmed **Supply** goes only to the chosen character. Disenchant, Auction House and Bank Character each require their own recipient.

Open **Send Mail** to fill the **To** field and attach the first recipient's items. Review the letter and click **Send**. BagMarks prepares the next batch after a successful send and leaves replies alone. Both automatic options start on in **Mail**.

DaylightUI's own Send page isn't supported. Use its swap icon to switch to Blizzard's mailbox.

Use `/bm attach` to retry or to attach items with automatic attachment off. For a one-time letter, type the recipient in **To** on an empty draft, then run `/bm attach`. Assigned stacks for that recipient come first. If none qualify, unassigned Mail stacks can go instead. If you stop midway, retry with the same recipient and attachments.

## Keep 40 linen and mail the rest

1. Open Linen Cloth's mark menu and choose **Keep quantity...**.
2. Set **40** for this character. With 56 in your bags, up to 16 can leave.
3. Click **Save and set rule**, choose **Mail**, enter the recipient and save. Choose whether to mark stacks already in your bags.
4. Open **Send Mail** and check the draft. If the recipient has a stock target and needs only six, BagMarks prepares six.

A reserve applies to BagMarks sales, mail and deposits. It counts carried copies of the same item ID, including unmarked and Locked stacks. A split needs a free regular bag slot. If a split stops, check both stacks and your cursor.

## Supply alts and crafters

Log in on each character, then use `/bm stock` to set targets. **Supply** previews spare unmarked stacks for one recipient. Confirm to mark them. For future pickups, enable shortage routing on the sender. The largest known shortage comes first.

Bag counts older than seven days pause supply. Bank contents don't count. Successful letters count as incoming until the recipient collects them. For returned or expired mail, check the bags and inbox before using **Clear transit**.

Use `/bm professions` to route new materials to a known crafter. Choose a preferred crafter to break ties. Stock and profession routing start off. By default, the sender keeps materials their own professions use.

## Rules and cleanup

- **Item rule...** sets a mark, a recipient or both for future pickups. Match by item ID, name, material or quality. The first matching rule for each field wins. Use **Item rules → Check an item** to see why.
- **`/bm review`** shows repeat decisions you can turn into character rules. Two separate manual Junk sales or two letters to the same recipient can qualify. Use `/bm suggestions` to review individual suggestions.
- **`/bm cleanup`** suggests unmarked items with steady or growing counts. You review the stacks before anything is marked. Dismiss an item to restart its history.

Turning off **General → Apply saved item rules** pauses automatic marks. Recipients in rules still apply.

## Back up or troubleshoot

Use `/bm backup` to export settings, recipients, rules, stock targets and preferred crafters. The text includes character names. Keep it private. Stack marks, live counts, incoming deliveries and review history stay local. **Add rules** imports new shared rules without recipients or settings.

**`/bm reset`** asks before clearing preferences, mail recipients and review history. It turns automatic sales, deposits and mail attachments back on. It pauses saved rule marks and keeps stack marks, stock targets and key bindings. To change only the mouse shortcut, use **Marking → Reset mouse shortcut** instead.

Use `/bm debug` or `/bmcheck` for diagnostics. Add an item ID, as in `/bm debug 2589`, to narrow the report to that item.
