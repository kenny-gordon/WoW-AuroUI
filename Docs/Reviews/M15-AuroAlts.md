# M15: AuroAlts (EverAlts review)

This review covers, before porting:

- EverAlts in EverSuit 0.4.1 (`git show 0.4.1:EverAlts/...`) and its fix after 0.4.1 (`a8b121b`, currencies).
- The EverSuit audit's EverAlts rows (`dev/docs/eversuit-addon-audit.md`).
- AuroUI as it stands.

Parity rows: ALT-01 to ALT-06.

The build was asked for directly ("Build the AuroAlts module, postpone M16 & M17", 2026-12-14), so the open points below are decided here rather than asked. Each decision says why, and can be changed.

## EverAlts 0.4.1

Six files, about 3,500 lines:

| File | What it does |
|---|---|
| `Data.lua` | Records, collection, professions, recipe items, materials, views |
| `List.lua` | A virtualized, sortable list |
| `Window.lua` | The tracker window |
| `Tooltip.lua` | Item tooltip lines |
| `Minimap.lua` | Its own round minimap button |
| `Core.lua` | Events, mail capture, commands, settings |

### What it does

- **Per-character records**, account-wide, keyed `Name-Realm`:
  - level, class, faction, gold and gold history (one reading a day for 90 days);
  - experience and rest;
  - zone and hearthstone;
  - bags (with free slots), bank, worn gear and mail (attachments, gold, the soonest expiry);
  - currencies;
  - professions with recorded recipes and their reagents;
  - lockouts.
  - Item names are kept once per item for the account; records hold item IDs and counts only.
- **Mail to your own characters.** Mail sent to one of your characters is added to its mailbox at once (a secure hook on `SendMail`, confirmed by `MAIL_SEND_SUCCESS`).
- **The tracker window** has a character sidebar (sortable, with account gold), six tabs and a banner for the selected character (Hide and Forget). The tabs are:
  - **Overview:** level, rested estimate, gold, 7-day change, professions, location, last seen.
  - **Inventory:** bags, bank, worn and mail, with a location filter. Shift-click links an item; Ctrl-click previews it.
  - **Currencies:** with who holds what.
  - **Professions:** skill and recipes, with how many crafts the materials allow.
  - **Recipes:** recipe items on the account and who can learn each.
  - **Lockouts:** who is saved, bosses killed, reset times, and free max-level characters for raids.
  - Every tab is searchable and sortable.
- **Item tooltips:**
  - counts per character and place;
  - who can craft the item, with materials on the account;
  - on recipe items, each character with that profession (can learn, needs more skill, or already known).
  - A compact form shows above three characters, with Shift for the full list. Tooltips can be limited to the current faction.
- **Hide and forget.** Hidden characters leave totals, the All characters views and tooltips. Forget deletes a record, and the current character starts over.
- **Commands:** `recipes`, `lockouts`, `hide`, `gold`, `find`, `minimap`, `delete`.

### What EverSuit learned (keep the fix, not the bug)

1. **Never replace good data with a partial read.** This was the 0.4.0 lesson, and the audit's P1s:
   - A bag or bank container that cannot be read fails the whole scan, keeps the previous snapshot and is reported once.
   - An empty bank read is a failure.
   - Currencies change only by what was read: an empty list changes nothing, unreadable entries and collapsed headers keep their last amount, and only a currency read at zero is removed.
   - A profession scan that fails, or comes back empty while the window loads, keeps the recorded recipes. Older filtered lists keep recipes missing from them.
   - Linked, guild, NPC and runeforging windows are skipped.
   - A profession is removed only when a non-empty list stops reporting it.
2. **Forever clears money and experience before `PLAYER_LOGOUT`.** Only the time is stamped there.
3. **Realms.** Keys include the realm where the client has realms. Mail recipients without a realm match the sender's realm only.
4. **`C_Item` first** for item lookups, on Forever.

## AuroUI today

- **ENG-29.** Each module has `char` and `global` stores beside its profile. `setup(saved, store)` receives them. AuroPanel keeps its account gold in `store.global`.
- **Launchers and minimap buttons.** The engine ships LibDataBroker and LibDBIcon:
  - AuroMaps collects LibDBIcon buttons into its drawer (M9 decision: LibDBIcon only).
  - AuroPanel shows data feeds.
- **Tooltip lines.** AuroTips adds them through `TooltipDataProcessor.AddTooltipPostCall`.
- **Confirmations.** The engine has its own window, confirmation dialog, search box and resize grip; nothing uses Blizzard's StaticPopup.
- **Commands.** AuroUI owns one slash command, `/auro`.

## Decisions

### Keep

- Every record, collector, view, tab, tooltip line and command above, with EverAlts' fixes.
- **Its defaults:**
  - minimap button shown;
  - counts, crafters and learners on;
  - detail "auto";
  - all factions.

### Fix

1. **Records live in the module's account-wide store** (`store.global`, ENG-29); settings follow the profile. A profile reset or switch never touches records.
2. **Damaged saved data is set aside, never wiped.**
   - Repair fixes each bad field on its own.
   - A record that is not a table, or a records table that is not a table, moves to `damaged` with a warning instead of being deleted.
   - Nothing replaces the character list wholesale.
3. **The minimap button is a LibDataBroker launcher with a LibDBIcon button**, not EverAlts' own frame.
   - AuroMaps' drawer collects it, and broker displays (AuroPanel) show it.
   - Its position is account-wide, like the AuroUI launcher's.
4. **Item tooltips use only `TooltipDataProcessor`.** The post-call is registered once and acts only while AuroAlts is on; there is no `HookScript` on GameTooltip.
   - Shift refreshes a shown tooltip through `MODIFIER_STATE_CHANGED`, on the module's handle.
5. **Forgetting a character asks in AuroUI's confirmation dialog** (or with the banner's two-click button), not a StaticPopup.

### Decided here (would have been questions)

Confirmed by the user on 2026-12-19: keep these decisions as built.

1. **Off until turned on, like every module.** A character is recorded while AuroAlts is on when you play it. Turning it on records the current character at once.
2. **The `SendMail` capture stays a secure hook on the global function**, as AuroBags hooks Blizzard's bag functions. It is installed once and acts only while on. Without it, mail to alts shows only after the recipient opens the mailbox.
3. **No `/ea`.** The commands are `/auro alts [show]`, `recipes`, `lockouts`, `gold`, `find <item>`, `hide <name>`, `delete <name>`, `minimap`, `enable` and `disable`.
4. **The window remembers its place, size, tab and character sort account-wide**, as EverAlts did. It is a floating window that is dragged by its title area, not a layout-editor frame (it is not part of the screen layout).
5. **BuildPlan D8 (LibAuro or AceComm) moves to AuroGuild.** AuroAlts needs no messaging.
6. **M16 AuroGuild and M17 AuroFishing are postponed** (asked 2026-12-14). M18, the release, comes next.

### Drop or defer

- **Dropped:**
  - EverAlts' migration of its own older saved shapes (AuroUI starts fresh: EverSuit data is not imported);
  - its settings migration;
  - `/ea`.
- **No Alterego import**, as before.

## Build order

1. Write `Data.lua`: the port, with repair.
2. Write `List.lua`, then `Window.lua`.
3. Write `Tooltip.lua`.
4. Write `Core.lua`: events, mail capture, launcher, commands, settings and the module.
5. Tests (`dev/tests/alts.lua`), the runtime `alts` mode, lint, and the docs.

## As built

- **Files:** `Data.lua` (records, collection, repair, views), `List.lua`,
  `Window.lua`, `Tooltip.lua`, `Core.lua`; about 3,500 lines, like EverAlts.
- **Store:** `store.global` holds `chars`, `items`, `craftableBy`,
  `recipeInfo`, `hidden`, `view` (window place, size, tab, character sort),
  `minimap` (LibDBIcon's `hide` and `minimapPos`, 220 degrees as in
  EverAlts) and, only after a repair found something, `damaged`. The profile
  holds the five tooltip settings.
- **Repair** (`Data.Repair`, every load): a record list or record that is
  not a table moves to `damaged` with the time; each record's tables are
  restored one by one; bad item counts, unused item names and links to
  missing characters are dropped. It warns once in the log.
- **Engine:** `Launcher:RegisterModuleButton(owner, name, spec, db)` and
  `Launcher:ShowModuleButton(name, show)`, so a module's LibDBIcon button
  gets AuroUI's ring styling from one place. Show and hide are protected.
- **Collection** runs 2 seconds after login, a level change or turning
  AuroAlts on (coalesced); profession scans wait for the list to settle
  (0.1-second debounce). Every handler is on the module's handle, so
  nothing runs while it is off. The `SendMail` hook and the tooltip
  post-call are installed once at setup and check `alts.active`.
- **Forget** from the banner is the engine's two-click button; from the
  sidebar (shift-right-click) and `/auro alts delete` it is `UI.Confirm`.
  The character being played has no Forget button.
- **Ported fix:** `ClassHex` rounds the color bytes (Lua 5.4 rejects a
  float for `%02x`; the client truncated it silently).
- **Tests:** `dev/tests/alts.lua` covers collection, failed and partial
  reads, mail to alts, lockouts, logout, tooltips, the window, commands,
  repair, profiles and turning it off (mutation results under Review fixes). The
  runtime gains an `alts` mode, and lint lists AuroAlts.

## Review fixes

Copilot's read-only review before the commit found these, all fixed and tested:

1. **Restricted text was truth-tested** in recipe tooltip parsing, in reading
   a tooltip's own lines, in the base profession's skill and in the older
   profession lists' row kinds. Each is now read through `SafeString` or
   `SafeNumber` first.
2. **The older bank's bags were counted from the wrong slot** when a reagent
   bag exists; they now start after it.
3. **One unreadable profession could delete another's record.** Professions
   are only removed when every entry in the list could be read.
4. **More partial reads that replaced good data:**
   - worn gear, mail headers and attachments, experience, lockouts and
     modern recipe lists now keep the last record when any part cannot be
     read;
   - a recipe with an unreadable reagent slot has no reagent list rather than
     a short one, so "Can make" never overcounts;
   - the mailbox is no longer read again on `MAIL_CLOSED`, when the inbox may
     already be empty.
5. **A failed gold read recorded 0** in the history. Nothing is recorded now.
6. **Commands worked while AuroAlts was off.** `gold`, `find`, `hide` and
   `delete` now ask to turn it on first. The launcher tooltip says it is off.
7. **Repair replaced a damaged `damaged` value** and dropped non-table
   professions. Both are now set aside.
8. **Closing the window hid any tooltip**, not only its own rows' tooltips.

Mutations: 35 caught. Four survive because they are equivalent under the
mock: its restricted value is a plain table, and other guards already cover
the case.
