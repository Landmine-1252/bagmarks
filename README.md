# BagMarks

**Shift + right-click** an item in your bags and pick a mark. Open a merchant, your bank or the **Send Mail** tab and BagMarks processes the matching stacks automatically. Marks follow stacks when you sort your bags. Use the same menu to change or clear a mark.

BagMarks is for **WoW Forever**. Extract the **BagMarks** folder from the [release ZIP](https://github.com/Landmine-1252/bagmarks/releases) into `Interface/AddOns` and restart the game.

**Upgrading?** Versions 1.6.0 and later keep your marks and settings, including your old shortcut. To switch to Shift + right-click, open **`/bm` → Marking → Reset mouse shortcut**. Your keyboard bindings and other settings stay the same. Earlier versions start fresh.

## What each mark does

| Mark | What happens by default |
| --- | --- |
| Locked | Helps prevent selling, mailing, trading and deletion. You can still use and equip the item during normal play. |
| Junk | Opening a merchant sells eligible Junk. Rare or better items, stacks worth at least 10 gold and recent buybacks wait for review. |
| Mail | Choose a recipient in **`/bm` → Mail**. Opening **Send Mail** fills in the name and attaches their items. |
| Disenchant | Prepares a letter to your **Disenchanter**. |
| Auction House | Prepares a letter to your **Auction alt**. |
| Player Bank | **Deposits** the stack in the bank of the character carrying it when you open that bank, then clears its mark. Nothing is mailed. |
| Bank Character | **Mails** the stack to another character who stores your items. Prepares a letter to your **Bank character**. |

For Disenchant, Auction House and Bank Character, set the recipient in **`/bm` → Mail**. Without one, the items stay in your bags.

**Review each letter and click Send.** After a successful send, BagMarks can prepare the next batch. For a one-time recipient, type their full name in the **To** field of an empty letter, then use `/bm attach`.

Upgrades keep your automation settings. Check **General** for sales and deposits or **Mail** for automatic attachments.

## Everyday controls

| Action | Shortcut |
| --- | --- |
| Open settings | `/bm` or left-click the minimap button |
| Mark several items with plain right-click | Toggle `/bm mode` or right-click the minimap button |
| Check what will sell, mail or move to the bank | `/bm overview` |
| Review Junk at a merchant before confirming a sale | `/bm sell` |
| Retry deposits at your bank | `/bm deposit` |
| Prepare or retry a letter | `/bm attach` |
| Stop before the next sale, attachment or deposit | `/bm stop` |

A request already sent to the game can finish after you stop. Overview filters only change the list you see. Actions still process all eligible stacks.

![BagMarks 2.0 Overview preview with vendor totals, mail recipients, bank deposits and held stacks](Media/ItemMarks.png)

## If something looks wrong

- **Dimmed mark or skipped item?** Open **`/bm overview` → Held**. Check the reason before keeping or changing its mark.
- **Missing icon?** Check **Appearance**. In Baganator, enable the **BagMarks** widget. If an upgrade arrow covers the mark, try **Position → Bottom right**.
- **Need help?** Open `/bm debug`, copy the report and [describe what happened](https://github.com/Landmine-1252/bagmarks/issues).

Locked items can look grey while a merchant, mailbox, trade or auction window is open. Close it to use them normally. Some game actions and other addons can bypass protection. Read the [protection limits](docs/API_COMPATIBILITY.md) before relying on it for valuable items.

[Player guide](docs/GUIDE.md) · [What's new](CHANGELOG.md) · [Testing](docs/TESTING.md) · [MIT license](LICENSE)
