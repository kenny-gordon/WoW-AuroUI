# M12: AuroBags (EverBags review)

Review of EverBags in EverSuit 0.4.1 (`git show 0.4.1:EverBags/...`), Forever's
own bag and bank code (Gethe/wow-ui-source, branch `forever`:
`Blizzard_UIPanels_Game` Mainline `ContainerFrame`, Camelot `BankFrame`,
Mainline `BankFrameTemplates`, the generated `C_Bank` and `BagIndex` docs) and
comparable addons, before porting. Parity rows: BAG-01 to BAG-12.

The build was asked for directly ("please continue", 2026-12-13), so the open
points below are decided here rather than asked; each decision says why, and
can be changed.

## EverBags 0.4.1

Eight files, about 3,400 lines: `Bags.lua` (the bag model: bag IDs, special
bag kinds, one scan of every slot), `Slot.lua` (one flat slot on Blizzard's
`ContainerFrameItemButtonTemplate`), `Container.lua` (the one-window grid,
header, footer, bag bar, by-type order), `Actions.lua` (sort, junk marking,
junk selling), `Filters.lua` (search keywords, filter tabs), `Transfer.lua`
(moving shown items to or from the bank, restock), `Bank.lua` (the classic
bank window) and `Core.lua`.

### What it does

- One window for the backpack and every equipped bag (and the keyring),
  `perRow` slots wide, on Blizzard's item button template, so every native
  interaction works: use in combat, links, dress-up, splitting, selling.
- Compact mode packs items first and empty slots last; collapse folds empty
  slots into one per bag kind with a count; "By type" orders gear,
  consumables, trade goods, quest items, junk last.
- Search: names through Blizzard's `SetItemSearch`, plus keywords (`gear`,
  `rare+`, `ilvl>50`, `boe`, `junk`...). Filter tabs (All, Gear,
  Consumables, Trade, Quest, Junk) and saved searches as tabs.
- Special bag tints and marks; item level on gear; quality, quest, junk and
  new-item cues; cooldowns.
- Footer: bag bar (hover highlights a bag, drag to swap), free general slots,
  item count, money.
- Junk: grey items plus marked ones, minus protected ones; sold one per step
  at a merchant (manual or automatic), failing closed when quest data is
  unknown.
- Sort through `C_Container.SortBags`, right to left optional.
- Bank window, moving shown items, restock (classic bank only).

### What EverSuit learned (keep the fix, not the bug)

- **Never call Blizzard's bag functions from addon code.** `OpenAllBags`
  writes Blizzard's private `FRAME_THAT_OPENED_BAGS`; written from addon code
  it is tainted, and the bank's own `OnShow -> OpenAllBags` then tainted the
  free bank tab purchase that follows ("blocked by EverBags", 0.4.1 known
  issue). The window instead mirrors Blizzard's open state and records when
  it shows the opposite (closed with its own close button).
- **The bag key after closing the window** took two presses until the
  window tracked that it was showing the opposite of Blizzard's bags.
- **Junk selling fails closed:** an item whose quest state cannot be read is
  kept.
- **Layout never moves in combat:** compact order is frozen during lockdown,
  so items do not jump under the cursor.
- EverBags wrote its own fields on the item buttons (`everBag`, `EverIcon`):
  on buttons made from Blizzard's template that is a write on a Blizzard
  table the mixin reads (`self.bagID` is how the template finds its bag).

## Forever's bags and bank (Blizzard's source)

- **Bags are Mainline's container frames** (`ContainerFrame1..13`,
  `ContainerFrameCombinedBags`, all inside `ContainerFrameContainer`), with
  Camelot's one-function override. `IsBagOpen` reads the frames' shown state;
  `ContainerFrame.OpenBag`/`CloseBag` fire through `EventRegistry`.
- **The item button template supports addon buttons:**
  `ContainerFrameItemButtonMixin:SetBagID` stores the bag through an
  attribute ("Prevent bagID from tainting all interaction with items"), and
  `GetBagID` falls back to the parent's ID. Right-click uses
  `C_Container.UseContainerItem(bag, slot, nil, BankFrame:GetActiveBankType())`,
  so items deposit into whichever bank tab type Blizzard's bank shows.
- **Bag indices:** keyring `-1` (`KEYRING_CONTAINER`), backpack 0, bags 1-4,
  reagent bag 5 (`NUM_TOTAL_EQUIPPED_BAG_SLOTS`), character bank tabs 6-14,
  account bank tabs 15-23.
- **The bank is not the classic bank.** Forever's `BankFrame` (Camelot) is
  Blizzard's tabbed bank (`C_Bank`): character and account bank types, bank
  bags bought as tabs (`C_Bank.PurchaseBankTab`, protected), pages,
  `ShouldUsePlayerBagsInBank`. Its `OnShow` can buy the first, free tab.
  EverBags' classic bank window never ran on Forever: `ClassicBank()` saw
  `Enum.BagIndex.CharacterBankTab_1` and kept Blizzard's frame.
- **Sorting:** `C_Container.SortBags`, `SortBankBags`,
  `SetSortBagsRightToLeft` exist.

## Comparable addons

- **Bagnon, Baganator, AdiBags, ArkInventory, BetterBags:** one window over
  Blizzard's item button template; Baganator and Bagnon use `SetBagID` (or a
  bag-ID parent) and build buttons out of combat.
- **ElvUI bags:** the same template; its bank is its own window over the
  retail tabbed bank.

## AuroUI today

- The engine's Cleaner has a `containerFrames` group (park) for Blizzard's
  bag frames; parked frames keep their events and shown state, so
  `IsBagOpen` still answers.
- AuroPanel's Bags readout calls `ToggleAllBags` from addon code, and
  AuroBars leaves Blizzard's bag buttons native (their clicks are Blizzard's).
- The engine's UI kit has the search box, icon buttons, flat surfaces,
  `Media:CropIcon`, `Media:StyleCooldown` and number fonts.

## Decisions

### Keep

- The one window, compact and collapsed layouts, By type order, search with
  keywords, filter tabs and saved tabs, bag kinds, item levels and cues, the
  footer and bag bar, junk marking, protecting and selling (fail closed),
  sorting, the keyring option.
- Every fix above.

### Fix

- **Blizzard's bag functions are never called by AuroBags.** The window
  follows Blizzard's open state (its parked bag frames' show and hide) and
  shows the opposite only after its own close button or `/auro bags`.
  Merchants, the bank, mail, trade and auctions line them up again.
- **AuroPanel stops calling `ToggleAllBags`:** AuroBags publishes a
  `bagToggle` shared value; AuroPanel's Bags readout uses it when present
  and Blizzard's toggle otherwise.
- **No fields on item buttons:** each button gets its bag through
  `SetBagID` and its slot through `SetID`; AuroBags' own regions and state
  live in its weak tables.
- **Buttons are created and placed out of combat only;** in combat the
  existing buttons are redrawn in place, and a rebuild waits for combat to
  end.

### Decided here (would have been questions)

Confirmed by the user on 2026-12-19: keep these decisions as built.

1. **The bank stays Blizzard's.** Forever's bank is the tabbed `C_Bank` bank
   with protected tab purchases and account deposits; a replacement window
   would have to reproduce them without tainting the purchase EverSuit
   already broke once. The bag window opens beside it, and right-click still
   deposits into the shown tab type. (BAG-09, BAG-10 and BAG-11 deferred.)
   **Reversed later at the user's request (2026-12-19), without replacing
   Blizzard's bank:** an optional bank view (`Bank.lua`, off by default)
   sits beside Blizzard's bank and shows every purchased tab of the bank
   type it shows, on the same item button template. Deposit and Take move
   the items the bag search or tab shows, one per step, out of combat and
   only while no merchant, mail, trade or auction window is open; Restock
   takes stacks until the bags hold this character's counts
   (`Transfer.lua`, `/auro bags deposit`, `withdraw`, `restock`).
   Buying tabs and tab settings stay in Blizzard's bank, which AuroBags
   never opens, closes, moves or writes to.
2. **Blizzard's bags are always hidden while AuroBags is on;** turning it off
   gives them back live (the Cleaner restores them), so EverBags'
   *Hide Blizzard bags* toggle and its reload note go.
3. **Junk selling stays one item per step on a timer**, like EverBags and
   most junk sellers; it stops when the merchant closes or combat starts.

### Drop or defer

- **Bank window, moving shown items, restock** (decision 1).
- **The fallback for clients without the item button template:** Forever has
  it.

## Build order

One step: the model, slots, window, filters and tabs, actions, the open
state, settings, tests and docs. Rows BAG-01 to BAG-12.

## As built

- **Files:** `Model.lua` (containers, bag kinds, one scan of every slot,
  item class, name, level, sell price, bind type, quest state, junk),
  `Slot.lua` (one slot on Blizzard's template: bag frames, AuroBags' own
  regions, cues), `Filters.lua` (keyword search, Blizzard's search, tabs
  and the tab bar), `Window.lua` (the window, order, layout, footer, bag
  bar, moving, the open state), `Actions.lua` (sorting, junk marks and
  selling), `Core.lua` (defaults, repair, settings,
  `/auro bags [toggle]|sort|selljunk|junk <item>|protect <item ID>|reset|enable|disable`).
- **Bag ID:** each bag has its own parent frame with `SetID(bag)`, which
  the template's `GetBagID` reads; buttons get only `SetID(slot)`.
  `SetBagID` was not needed, so nothing about the bag is on the button.
- **Open state:** Blizzard's bag frames are parked, so their `OnShow` (and
  the `ContainerFrame.OpenBag` callback it fires) does not run. AuroBags
  post-hooks Blizzard's open and close functions (`ToggleAllBags`,
  `ToggleBackpack`, `ToggleBag`, `OpenBag`, `CloseBag`, `OpenBackpack`,
  `CloseBackpack`, `OpenAllBagsMatchingContext`) and reads `IsBagOpen`;
  `OpenAllBags` realigns always, `CloseAllBags` only when it closed the
  bags. The hooks are installed once and do nothing while AuroBags is
  off.
- **Panels:** the merchant, bank, mail, trade and auction house open the
  window (they never close one the player opened).
- **Header buttons:** Sort and Sell are text buttons; the engine has no
  sort or sell glyph.
- **AuroPanel:** the Bags readout calls `bagToggle` when it is published,
  else Blizzard's toggle; the panel tests cover both.
- **Tests:** `dev/tests/bags.lua` (the window and template buttons, the
  open state with Blizzard's functions counted, search and keywords, tabs
  and saved tabs, layouts and order, cues, footer and bag bar, junk
  marking, protecting and selling with an unreadable quest state and a
  refused sale, sorting, the combat freeze, moving, repair, release;
  Blizzard's bag frames and every item button guarded against field
  writes) and `runtime.lua bags`. Mutations checked: fail-closed selling,
  the open-state flip, the combat freeze, the close-all realign, the
  collapse count, a field on a button, clearing Blizzard's search for
  keywords, sale confirmation, By type ranks, Escape, and the tab filter.
- **Built at once:** the grid is built when AuroBags turns on and kept built
  out of combat while hidden, so a window first opened in combat has its
  buttons.
- **Second review (Copilot CLI):**
  - The footer no longer re-lays the slots in combat; the rebuild after
    combat does it.
  - A bare `CloseAllBags()` (the backpack toggle with separate bags) is
    followed like any toggle, not treated as a realign, so closing the
    window and then pressing the toggle is not a dead key press.
    (`ToggleAllBags` closes through `CloseBackpack` and `CloseBag`, so it
    was never affected.)
  - Junk sells only while Blizzard's merchant window is shown, and the
    merchant flag is cleared when AuroBags turns on or off.
  - Removing a saved tab keeps the chosen one.
  - A profile switch rebuilds the hidden grid.
  - The tab bar shows a tab chosen in combat at once.
  - The keyring falls back to `Enum.BagIndex.Keyring`.
