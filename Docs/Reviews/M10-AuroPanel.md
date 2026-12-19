# M10: AuroPanel (EverPanel review)

Review of EverPanel in EverSuit 0.4.1 (`git show 0.4.1:EverPanel/...`) and
comparable addons, before porting. Parity rows: PNL-01 to PNL-09.

The build was asked for directly (2026-12-13), so the open points below are
decided here rather than asked; each decision says why, and can be changed.

## EverPanel 0.4.1

Six files, about 1,700 lines:

| File | Lines | What it does |
| --- | --- | --- |
| `Core.lua` | 480 | Defaults, the bar, readout widgets, layout (equal or fit-content widths), tooltips, the once-a-second tick, reserved space, shared values, settings, registration |
| `Data.lua` | 542 | Readouts: zone, XP, friends, guild, gold, bags, durability, ammo, soul shards, performance, time |
| `Addons.lua` | 265 | The Addons readout: Blizzard's compartment entries and LibDataBroker launchers in one flat menu |
| `MicroMenu.lua` | 142 | The Menu readout: a flat list that clicks Blizzard's micro buttons |
| `Progress.lua` | 86 | XP, reputation and honor strips along the panel's inner edge (EverCore's shared strips) |
| `Broker.lua` | 186 | Other addons' LibDataBroker feeds as optional readouts, with a custom toggle list |

### What it does

- **The bar:** full width on the top or bottom edge; height 18 to 40, font
  8 to 16; labels on or off; value color accent, class or white (warnings
  keep green, yellow and red); equal or fit-content widths.
- **Readouts:** each has a short value, a tooltip with details and a click:
  zone (world map), XP (off by default), friends (friends list), guild
  (guild window; the message of the day read out of combat only), gold
  (session change and every character's gold, account-wide), bags (free
  general-purpose slots warn), durability (character window), ammo
  (hunters, or with ammo equipped), soul shards (warlocks), performance
  (click frees addon memory), time (local or realm, 24-hour; click the
  calendar, right-click the stopwatch).
- **Menus:** Addons (compartment entries plus launchers, deduplicated by
  name) and Menu (Blizzard's micro buttons), both flat lists that close on a
  click elsewhere or Escape.
- **Data feeds:** every LibDataBroker data source and launcher can be added
  as a readout, one toggle each.
- **Reserved space:** the panel's height plus a gap becomes the edge inset;
  "native UI anchors" moved with it.
- **Strips:** XP, reputation (with auto-watch) and honor strips stacked on
  the panel's inner edge; EverBars could take that edge over
  (`progressEdge`).
- **Shared values:** `panelClock`, `panelAddons`, `panelEdge`.
- **Edit Mode:** the panel hid while Edit Mode was open.
- **Conflicts:** ElvUI, Titan Panel, ChocolateBar.

### What EverSuit learned (keep the fix, not the bug)

- **The guild message of the day** is blocked for addons in combat
  (`ADDON_ACTION_BLOCKED`): read it out of combat and keep the last value.
- **Slot 0 is not reliably the ammo slot:** only a projectile there counts.
- **Readouts fail one at a time:** a broken readout shows "Unavailable" and
  reports once, never stopping the others.
- **Compartment entries and launchers** of the same addon are listed once.
- **Applying in combat** queued the whole panel; only the reserved space
  needs to wait.

## Comparable addons

| Addon | Relevant to AuroPanel |
| --- | --- |
| [Titan Panel](https://www.curseforge.com/wow/addons/titan-panel) | The reference: plugins are LibDataBroker objects; top and bottom bars; adjusts Blizzard frames for the bar. A conflict. |
| [ChocolateBar](https://www.curseforge.com/wow/addons/chocolatebar) | LibDataBroker display with drag-and-drop placement. A conflict. |
| ElvUI DataTexts | Panels of data texts with the same readouts (System, Durability, Gold with all characters, Guild, Friends, Time). |

## AuroUI today

- **Insets (ENG-71):** `SetInset` reserves an edge; placed Blizzard frames
  on that edge move, and unplaced ones when a module asks
  (`FollowInsets`). **Module frames did not move:** a bottom panel would
  have covered AuroBars' bars, and a top one AuroMaps' map.
- **Progress (ENG-124):** the engine's readers and formats; AuroBars draws
  its XP, reputation and honor bars above the action bars, on by default.
- **Data scopes (ENG-29):** each module has `char` and `global` stores.
- **Shared values (ENG-09):** `panelClock`, `panelAddons`, `panelEdge`,
  `progressEdge` are reserved; AuroMaps reads the first two and publishes
  `minimapAddons = "panel"` when its addon button should live in the panel.
- **LibDataBroker** is embedded in the engine (for the launcher).

## Decisions

### Keep

- Every readout, its tooltip and click, the menus, data feeds, gold across
  characters, labels, value colors, widths, fonts, both edges, the strips.
- Every fix above.

### Fix

- **The engine moves module frames by the inset** (new, ENG-71): a saved
  position anchored to the top or bottom screen edge moves by that edge's
  inset, in the layout editor too, and is placed again when the inset
  changes. Centre positions do not move; stacked positions already follow
  the stack (whose fallback includes the bottom inset). AuroMaps no longer
  works around insets; its map moves with the panel like everything else.
- **The panel is not a secure module:** it is AuroUI's own frame and
  updates in combat. Only its inset waits for combat, since the inset moves
  protected frames.
- **Blizzard frames follow the inset only through the engine**
  (`FollowInsets`): the minimap, buffs and debuffs, the objective tracker
  and the top-centre widgets. Only points anchored to the screen edge move;
  nothing is written on them. Chat frames are not moved (the client and
  chat addons save and dock them).
- **Gold** lives in the module's account-wide store, keyed by character,
  with the class for colored names; never in a profile.
- **Edit Mode:** the panel hides while Edit Mode is open, but keeps its
  inset, so nothing jumps.
- **Settings are declarative;** the data feed list is a small window of the
  module's own (feeds appear at any time), also reachable with
  `/auro panel feeds`.

### Decided here (would have been questions)

Confirmed by the user on 2026-12-19: keep these decisions as built.

1. **Default edge: top.** EverPanel's own default. The bottom (the Ever
   preset) also works now that frames move with the inset, but most of
   Blizzard's bottom frames (chat, bags) are not moved.
2. **Strips off by default.** AuroBars shows XP, reputation and honor above
   the action bars by default; two copies would be noise. AuroPanel's
   strips use the engine's readers. Handing AuroBars' bars to the panel's
   edge (`progressEdge`) was deferred. **Built later at the user's request
   (2026-12-19):** AuroBars > Status bars > Place > Along AuroPanel hands
   its rows to the panel's inner edge in Aurochs; the panel's strip settings
   wait while it does, and its height counts in the reserved space (PNL-09).
3. **Readouts on by default:** zone, friends, guild, gold, bags,
   durability, ammo and shards (where they apply), performance, time;
   XP, Menu and Addons off (EverPanel's defaults). Addons comes on by itself
   when AuroMaps asks for it.

Later changes: the layout presets now set the edge (bottom in Aurochs, top
in Classic and Modern), and the experience strip is on by default in
Aurochs, where AuroBars' status bars are off; Classic and Modern hide the
strips and show AuroBars' bars instead. `progressEdge` stays deferred.

### Drop or defer

- **`progressEdge`** (AuroBars' bars along the panel): deferred.
- **Moving chat and bag frames** with a bottom panel: not done.

## Build order

One step: the bar and its layout, readouts, menus, feeds, strips, insets
and shared values, settings, tests and docs. Rows PNL-01 to PNL-09.

## As built

- **Files:** `Readouts.lua` (the eleven readouts), `Menus.lua` (Addons and
  Menu on one flat menu), `Feeds.lua` (LibDataBroker feeds and their
  window), `Strips.lua` (progress strips), `Bar.lua` (the bar, widths,
  refresh, tooltips, tick, inset, followers, shared values), `Core.lua`
  (defaults, repair, settings, `/auro panel enable|disable|feeds|refresh`).
- **Engine (ENG-71):** `Layout` lifts a saved position anchored to the
  bottom edge by the bottom inset and lowers one anchored to the top edge
  by the top inset, and re-applies those entries when the inset changes.
  AuroMaps' own inset workaround is gone.
- **Inset:** the bar's height, its strips and the gap, set through
  `WhenSafe`; kept while Edit Mode hides the bar; released when the module
  turns off.
- **Tests:** `dev/tests/panel.lua` (every readout, warnings, tooltips,
  clicks, failures reported once, gold across characters, menus, feeds,
  strips, inset in combat and Edit Mode, both edges, shared values, widths,
  repair and release; Blizzard frames guarded against field writes) and
  `runtime.lua panel`. Mutations checked: the inset's combat wait, the
  AuroMaps request, report-once and the guild message's combat guard.
- **Deferred:** `progressEdge` (AuroBars' bars along the panel) and moving
  chat and bag frames.
