# Review: engine module platform (M2b)

The parts of the engine every module builds on: how settings are declared,
how a module turns on and off, how it gets game events and timers, how
failures are recorded, and how versions are checked.

## EverSuit (EverCore)

- **Settings:** declared once per module, with `key` (a dotted path into the
  module's settings), `apply`, `reload`, `advanced`, `disabled` and
  `disabledReason`, all rendered by EverCore's window (`OptionsModel.lua`).
  This worked well and is kept.
- **Lifecycle:** there was no engine-level enable or disable. Each module had
  its own "enabled" setting and its own clean-up code, so "turn it off and
  Blizzard's UI comes back" was solved separately, and unevenly, in every
  module. Several CHANGELOG fixes came from exactly that: the buff-frame
  taint, the bag key needing two presses, and chat restoration.
- **Events:** one shared frame (`EC:On(event, fn)`), each handler run under
  `EC:Protect` so one failure doesn't stop the others, and unknown events
  refused safely. There was no per-module ownership, so modules unregistered
  by hand.
- **Diagnostics** (`Log.lua`):
  - a retained log (500 entries, 256 KiB) in its own saved variable, with
    repeats counted instead of duplicated;
  - routine entries are pruned before warnings and errors;
  - errors from Ever files are captured through BugGrabber or a chained error
    handler, and blocked protected actions are recorded as taint warnings;
  - nothing is ever uploaded.

  This is solid and is ported.
- **Version** (`Version.lua`): a local comparison of module versions against
  EverCore, plus peer notices over its comm prefix. Only the local part
  belongs here; peer notices wait for messaging (D8).

## How others do it

| Addon or library | Lifecycle | Events and timers | Settings |
| --- | --- | --- | --- |
| **AceAddon-3.0** (+ AceEvent, AceTimer) | `OnInitialize` once, then `OnEnable` and `OnDisable`; `module:Enable()` and `Disable()` at runtime. | Events and timers are registered per object, and disabling unregisters them all. | — |
| **AceConfig-3.0** | — | — | Declarative option tables with `get`, `set`, `disabled`, `hidden`, `confirm` and validation; one table drives the dialog, slash commands and other renderers. |
| **ElvUI** | Modules have their own `Initialize`; most toggles need a reload. | AceEvent, AceTimer. | AceConfig with `E.db` paths. |
| **BugGrabber / BugSack** | — | — | The standard way players capture errors. Addons observe it rather than replace it. |

What players notice: Ace-based addons that turn modules off live (Bartender4
bars, for example) feel polished. "Reload required" toggles, as in ElvUI, are
tolerated but are the most common complaint.

## Decisions

### Keep from EverSuit

- **Declarative settings** with `key`, `apply` and `reload`. The `advanced`,
  `disabled` and `disabledReason` fields are accepted now, and the window shows
  them in M3.
- **Protected handlers:** every event, timer and callback runs protected, and
  a failure is logged and reported once without stopping the others.
- **The diagnostics log as EverCore had it:** its own saved variable
  (`AuroEngineLog`), caps, repeat counting, pruning order, BugGrabber
  observer or chained handler, and taint warnings. The difference is that
  errors are attributed to `Auro` modules.

### Fix

- **The lifecycle is owned by the engine**, as in AceAddon:
  - `setup` runs once;
  - `onEnable` and `onDisable` run whenever the module is turned on or off;
  - each module's on/off state is saved per profile.
- **Ownership-based cleanup:** events, unit events, timers, tickers and
  deferred combat work registered through the module's handle are removed
  automatically when the module turns off.
  - A module that cannot fully undo itself declares `reloadToDisable`, and the
    player is told to reload.
- **Tickers sleep:** a ticker stops when its function returns `false` and
  wakes when started again. This is EverSuit's "settled fades now sleep" fix,
  made the default.

### Drop

- Per-module "Enable" settings that duplicate the lifecycle. AuroFrames' preview
  switch and AuroBars' hotkey switch become the engine's on/off for those
  modules.

### Add

- `engine:SetOption(module, key, value)` and `GetOption`, which apply a change
  exactly as the settings window does (ENG-50), with the same validation.
- **Restricted-value helpers on the engine** (`IsSecret`, `SafeNumber`,
  `SafeString`), so modules never touch the client library directly. A test
  enforces it.
- **A shared test client and a module contract suite.** Each module must:
  - start alone;
  - turn off and on cleanly, in and out of combat;
  - switch profiles live;
  - leave no stray globals, checked by both a runtime check and a `luac` lint.

## Open questions

None. The lifecycle replaces each module's own "enabled" switch. That changes
AuroFrames and AuroBars, but both are previews with no released settings.
## Outcome (M2b built)

Built as decided above. Notes from the polish pass:

- **Live testing.** Directory junctions put AuroEngine, AuroFrames and
  AuroBars in the AddOns folder, pointing at this repository. A `/reload`
  picks up edits; new files or TOC changes need a client restart.
- **AuroFrames and AuroBars** moved to the engine's on/off switch (version 2).
  Their old `enabled` value moves into the engine's per-profile state the
  first time each profile is used, so nobody's preview flips. AuroBars' own
  event frame became handle events. Both modules read restricted values
  through `AuroEngine.IsSecret`.
- **Control labels** show the saved choice, so a change made in combat reads
  correctly while it waits.
- **Debounce** joined Coalesce: Coalesce runs a burst once, a delay after the
  first call; Debounce runs once the calls stop.
- **Setting keys** are checked strictly: `a..b`, `.a` and `a.` are refused
  when the module registers. A test caught the gap.
- **Tests.** `platform.lua` covers the log (writing, repeats, cuts, pruning,
  capture, BugGrabber, persistence, a damaged log), `Protect`, events (error
  isolation, unit filters, unknown events), timers, tickers, Coalesce,
  Debounce, the lifecycle in and out of combat, `reloadToDisable`, settings
  validation and apply/safe/reload, section reset, versions and the new
  commands. `runtime.lua` runs the module contract. `lint.lua` adds compile,
  global-write and restricted-value checks. `frames.lua` covers the
  migration.
- **Placed later:** window display of advanced and disabled settings (M3),
  hidden Blizzard frames (M4), and one shared test client for the older suites
  (M3). See BuildPlan, M2b "Built".
