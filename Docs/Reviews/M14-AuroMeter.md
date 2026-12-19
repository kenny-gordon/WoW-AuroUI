# M14: AuroMeter (EverMeter review)

This review covers three sources before porting:

- EverMeter in EverSuit 0.4.1 (`git show 0.4.1:EverMeter/...`).
- Forever's own meter, from Gethe/wow-ui-source, branch `forever`: `Blizzard_DamageMeter` and the generated `C_DamageMeter` and `C_DeathRecap` documentation.
- AuroUI as it stands.

Parity rows: MTR-01 to MTR-06.

The build was asked for directly ("build the AuroMeter module", 2026-12-14), so the open points below are decided here rather than asked. Each decision says why, and can be changed.

## EverMeter 0.4.1

EverMeter is eight files, about 1,980 lines:

| File | What it does |
|---|---|
| `Data.lua` | Modes, segments, formatting, and the readers for meter sessions, spell breakdowns and threat |
| `Window.lua` | The window, rows, tooltips, and mode and segment switching |
| `Breakdown.lua` | The spell panel beside the meter |
| `Recap.lua` | The death recap in that panel |
| `Report.lua` | Reports to chat |
| `Second.lua` | A second window, through a proxy table |
| `Native.lua` | Hides Blizzard's meter |
| `Core.lua` | Settings, visibility, events and commands |

### What it does

- **One window over `C_DamageMeter`.** Forever gives addons no combat log, so the client's meter is the only data source.
  - Displays: damage done, healing done, absorbs, damage taken, avoidable damage, interrupts, dispels, deaths, enemy damage taken, and threat.
  - Each display exists only where the client names its meter type.
- **Header.** Click or wheel the header to change display; right-click goes back; shift-click reports.
- **Segments.** Click or wheel the segment label: Current, Overall, then past fights newest first.
- **Bars.**
  - Bars are class-colored, with an optional spec icon and a rank.
  - A mark shows on your own bar and on the tank's.
  - Optional per-second values and share of the total.
  - "Always show yourself" puts your bar in place of the last one when you are below the visible bars.
  - The wheel scrolls.
- **Tooltips.** Rank, value, per second, share, and the top six spells.
- **Breakdown panel.** Click a bar for up to 25 spells in a panel beside the meter. In the Deaths display it is a death recap read from `C_DeathRecap`, with a button that opens Blizzard's own recap.
- **Threat.**
  - Threat is read on the target, or on the target's target when the target is friendly, for each group member with `UnitDetailedThreatSituation`.
  - Values are colored by threat status.
  - Your value turns red at a warning share unless you are tanking.
- **Visibility.** Always, in a group, in instances, or in combat. "In combat" stays up 8 seconds after combat.
- **Reports.** `report [count] [channel]`:
  - Channels: auto, self, say, party, raid, instance, guild, officer, and whisper with a name (quoted when it has spaces).
  - Only readable values are reported.
  - At most 14 lines plus a heading.
- **Moving.** `unlock` lets you drag the header and resize from a grip; `lock` ends it.
- **Blizzard's meter.** Hidden, with post-hooks on its Show, SetShown and UpdateShownState.

### What EverSuit learned (keep the fix, not the bug)

- **Restricted values.** In combat, meter values, names and spec icons can be restricted.
  - They go to bars and text untouched.
  - The client's `AbbreviateNumbers` and `SetFormattedText` format them.
  - They are sorted, compared or reported only when readable.
  - Readable data is re-sorted; restricted data keeps the client's order.
- **Entries are pooled.** The one-second combat tick does not allocate a table per source per second. Each row keeps its own snapshot, because a later read (a report or a tooltip) reuses the pool.
- **Every client call is guarded.**
  - Each call is wrapped in `pcall`, and each table is checked with `CanAccessTable`.
  - A restricted session or source gives a reason in the window instead of an error.
- **Spell details are restricted in combat.** The panel and tooltips say so instead of guessing.

## Forever's meter (Blizzard's source)

- **The frame.** `DamageMeter` is a global frame on UIParent: an Edit Mode system with `DamageMeterMixin`.
  - Its session windows (`DamageMeterSessionWindow1..3`) are its children.
  - Secondary windows are anchored to UIParent but are still parented to `DamageMeter`.
- **When it shows.** `UpdateShownState` calls `SetShown(ShouldBeShown())`. `ShouldBeShown` checks:
  - Edit Mode;
  - the `damageMeterEnabled` CVar;
  - `C_DamageMeter.IsDamageMeterAvailable()`;
  - its visibility setting.
- **Events.** It listens for combat, level, group, `VARIABLES_LOADED` and the CVar.
  - The data is the client's, not the frame's.
  - Availability does not depend on the CVar.
- **The API:**
  - `GetCombatSessionFromType(sessionType, meterType)` and `GetCombatSessionFromID(id, meterType)` return a session: `combatSources`, `maxAmount`, `totalAmount` and `durationSeconds`.
  - Each source has `name`, `classFilename` (never restricted), `specIconID` (restricted), `totalAmount`, `amountPerSecond`, `isLocalPlayer` (never restricted), `sourceGUID`, `sourceCreatureID` and `deathRecapID` (never restricted).
  - `GetCombatSessionSourceFromType` and `GetCombatSessionSourceFromID` return a source's `combatSpells`.
  - Also available: `GetAvailableCombatSessions`, `GetSessionDurationSeconds` and `ResetAllCombatSessions`.
  - Events: `DAMAGE_METER_COMBAT_SESSION_UPDATED`, `DAMAGE_METER_CURRENT_SESSION_UPDATED` and `DAMAGE_METER_RESET`.
- **Enum values:**
  - `DamageMeterType`: DamageDone 0, Dps 1, HealingDone 2, Hps 3, Absorbs 4, Interrupts 5, Dispels 6, DamageTaken 7, AvoidableDamageTaken 8, Deaths 9, EnemyDamageTaken 10.
  - `DamageMeterSessionType`: Overall 0, Current 1, Expired 2.
  - EverMeter had no fallback for Deaths and EnemyDamageTaken. Now that the values are known, AuroMeter adds them.
- **Death recaps.** `C_DeathRecap.GetRecapEvents(recapID)` and `GetRecapMaxHealth`. The event fields are undocumented, so AuroMeter reads the same names EverMeter did and skips what it cannot read.

## AuroUI today

- **Cleaner.** The engine's Cleaner hides Blizzard frames by group. It never writes a field or hooks a Blizzard frame, and changes wait for combat. It has no group for the meter.
- **Position.** `engine.Layout` saves positions and gives the layout editor a mover (AuroBags' window uses it).
- **Restricted values.** `engine.IsSecret`, `SafeNumber`, `SafeString` and `CanAccessTable` are the only ways modules read restricted values.

## Decisions

### Keep

- **The same readers and displays as EverMeter.**
  - Modes, segments and history.
  - The rules for restricted values and entry pooling.
  - Threat.
  - Spell tooltips, the breakdown panel and the death recap.
  - Reports, with EverMeter's parser and its messages.
- **The same defaults.** The position moves into one `position` table.

### Fix

1. **Blizzard's meter is hidden by the engine.** EverMeter hooked `DamageMeter` and forced it hidden.
   - AuroMeter instead asks the Cleaner for a new group, `damageMeter` (`DamageMeter`, parked).
   - The frame and its session windows go under the hidden parent and keep their events.
   - They come back working when AuroMeter turns off or *Hide Blizzard's meter* is turned off.
   - The group is not a unit group, so it stays hidden while Edit Mode is open.
2. **Fallbacks for Deaths and Enemy damage taken** (9 and 10), from the documentation.
3. **The second window does not read through a proxy.** It is a second instance of the window (see "The second window" under As built), so the meter keeps no fallback metatable.

### Decided here (would have been questions)

Confirmed by the user on 2026-12-19: keep these decisions as built. Decision 1 was later reversed the same day (the user asked to finish the deferred work).

1. **The second window, built later as a second instance.** It was deferred at first. EverMeter built it on a metatable proxy over the main window's state; AuroMeter now builds a second instance of the window instead (see As built). It is off by default.
2. **Moving.**
   - The layout editor moves the window, like every AuroUI frame.
   - `/auro meter unlock` lets the header be dragged and shows the resize grip, as in EverMeter; `lock` ends it.
   - Unlocking lasts until locked or until the module turns off, and is not saved.
3. **Visibility follows EverMeter.** The choices are always, in a group, in instances, and in combat (with the 8-second linger). `/auro meter toggle` hides the window for the session, and the module's control does the same.
4. **Not secure.** AuroMeter makes no protected frames, so it turns on and off in combat. Hiding Blizzard's meter still waits for combat (the Cleaner's rule).
5. **Category Combat.** The conflicts are Details, Skada and Recount.

### Drop or defer

- **Deferred, then built:** the second window (see As built).
- **Dropped:** EverSuit's layout presets, density presets and edit-mode handling. They belong to EverSuit's layout system, and AuroUI's layout editor replaces them.

## Build order

1. Add the engine Cleaner group `damageMeter`.
2. Write `AuroMeter/Data.lua`: modes, segments, formatting, and the meter, breakdown, recap and threat readers.
3. Write `Window.lua`: the window, rows, tooltips, switching, scrolling, moving and resizing.
4. Write `Breakdown.lua`: the spell panel and the death recap.
5. Write `Report.lua`.
6. Write `Core.lua`: repair, visibility, events, commands, settings and the module.
7. Tests (`dev/tests/meter.lua`), the runtime `meter` mode, lint, and the docs.

## As built

Five files, about 1,970 lines with the second window, plus one engine group:

| File | What it holds |
|---|---|
| `Data.lua` | Displays, segments, formatting, and the meter, breakdown, death recap and threat readers |
| `Window.lua` | The window, rows, tooltips, switching, scrolling, moving and resizing, and the second window |
| `Breakdown.lua` | The spell panel and the death recap |
| `Report.lua` | Report parsing, channels and sending |
| `Core.lua` | Repair, visibility, events, commands, settings and the module |

- **Engine.** `Cleaner.groups.damageMeter` parks `DamageMeter`, with its session windows as children. `Handle:RestoreBlizzard` gives it back when *Hide Blizzard's meter* is turned off. Turning the module off releases it like every other group.
- **Restricted values.** Values, per-second values, names and spec icons go to widgets untouched. Formatting goes through `AbbreviateNumbers` and `SetFormattedText`. Sorting, shares, tooltips' numbers and reports use readable values only.
- **Death recap IDs.** A `deathRecapID` of 0 counts as no recap.
- **Threat.** Your own entry is found with `UnitIsUnit` and `rawequal`, so a restricted answer reads as "not you".
- **The combat refresh.** It is a handle ticker that stops itself out of combat, when hidden, or in the threat display. Meter and threat events are coalesced 0.2 seconds.
- **Unlocking** is session state. It keeps the meter shown whatever the Show setting says, and turning the module off ends it.
- **The breakdown panel's position.** It is anchored beside the meter on the side with room, and closes with the meter.
- **Saved variables.** Settings are saved in the profile (`AuroMeter` in `AuroEngineDB`). The browsed past fight, the scroll offset and the session hide are not saved.
- **The second window.** *Show a second window* (`second`, off) builds `meter.second`, a second instance of the window (`AuroMeterSecondFrame`).
  - The window methods take the window as `self`. Each window keeps its own frame, rows, offset, browsed fight and info, and names its saved settings in `self.keys`: `secondMode` (Healing), `secondSegment` and `secondPosition`.
  - The window methods are copied onto `meter.second` by name. There is no metatable, so nothing falls back to the main window's state.
  - It shares the meter's look and size: bars, width, fonts, background and the other bar settings. Only the main window has the resize grip; resizing it resizes both.
  - It shows when the meter shows (the same Show rule, toggle and unlock), and only while it is on.
  - It has its own layout entry, `AuroMeter:second` ("Meter (second window)"). Aurochs and Modern put it under the meter; Classic puts it beside the meter, as the chat is below. `/auro meter unlock` drags it by its header, and `/auro meter position` resets both windows.
  - The one breakdown panel belongs to the window whose bar opened it and sits beside that window. The other window's changes leave it alone.
  - Shift-clicking its header reports its display and segment. `/auro meter second` turns it on or off.
  - Restricted values are handled exactly as in the main window: the same readers and rows.

### Tests

- `dev/tests/meter.lua` covers:
  - every display, with the enum fallbacks and the client's enum values;
  - restricted values and tables;
  - an unavailable or failing meter;
  - the pinned bar and scrolling;
  - switching displays and segments, including past fights that vanish;
  - threat (solo, group, warning, tanking, target's target, no target);
  - tooltips;
  - the breakdown panel and death recap, including a restricted event that errors when read;
  - reports (channels, parse errors, restricted values, shift-click);
  - visibility, including a stale linger timer;
  - unlocking, moving and resizing;
  - Blizzard's meter, given back and waiting for combat, with the frame guarded against field writes;
  - repair, profiles, and turning off and on;
  - the second window: off by default, its own display, bars, segment and past fight, the shared size, the breakdown's owner, shift-click reports, restricted values, visibility with the meter, dragging, each layout's spot clear of the meter, repair, the command, and turning it off.
- `runtime.lua meter` checks the module contract.
- 24 mutations of the logic were all caught.

### Review fixes (Copilot, read-only review before commit)

1. **No restricted value is truth-tested or compared.** Per-second values and spec icons were assigned through `x and value or nil`, and a restricted name was chosen with `IsSecret(n) and n or ...`. Both test the value itself, which errors in the client. They are now plain assignments and `if` branches. Presence checks go through `meter.Present` (`IsSecret(v) or v ~= nil`).
2. **Channel checks.** Instance chat needs an instance group, and party chat is refused in a raid.
3. **Restricted fight list.** While the client's list of past fights is restricted, the browsed fight is kept rather than dropped.
4. **Bars without identifiers.** A bar with no readable GUID or creature ID (in combat) opens the panel with the "restricted" note. Clicking the same row again closes it.

The test's mock restricted value is a table, so it cannot catch a truth test. Those were found by review and checked by reading the code.
