# AuroUI build plan

This is the plan we follow, milestone by milestone. Where it differs from
[AuroUI-Ecosystem-Plan.md](AuroUI-Ecosystem-Plan.md), this plan wins. Feature
scope lives in [Parity.md](Parity.md); this file says **how** and **in what
order**.

## What AuroUI is

AuroUI is EverSuit rebuilt with what we learned from it. EverSuit already got
the important things right:

- the flat Charcoal and Gold look;
- engine-owned media, skin, layout and settings;
- modules that work alone or together;
- combat-safe deferral;
- many hard-won fixes for taint, restricted values and native frames.

AuroUI keeps all of that. What changes is **how things are done**: fewer
surprises, fewer reloads, simpler settings, cleaner code, and every unit
finished before the next one starts.

### Requirements

- **WoW: Forever** (Interface 16001) is the client. Every feature is built and
  checked against what Forever's API actually provides.
- **Character profiles:** each character can use its own profile or share
  one. Character-only and account-wide data live outside profiles.
- **Dual spec:** each talent group can use its own profile, and the switch
  happens automatically when you change spec, without a reload.

### Carried over from EverSuit unchanged

- **Charter pillars:** modularity, pixel-perfection, performance, combat
  safety, stability, configurable information, weighted ownership, native
  baseline. See EverSuit `dev/docs/project-charter.md`.
- **Visual contract:**
  - sharp 1px borders and flat fills, with no gradients or Blizzard art;
  - Charcoal and Gold by default;
  - bright class health over deeply darkened missing health;
  - thin outlined unit text and 4px power slivers;
  - square trimmed icons.
- **Ever layout:** the edge-aligned composition with wide-V player and
  target frames. It is the default look.
- **Settings window design:**
  - Setup pages (Profiles, Layout, Appearance), then modules grouped as Frames,
    Combat and Interface, then Tools;
  - search that jumps to and highlights a setting;
  - advanced settings behind a toggle;
  - a footer that shows queued and reload-required work.
- **Architecture rules:** shared code lives in the engine, and modules talk
  only through the engine. Shared Blizzard resources are claimed through the
  engine, and every module works with only the engine loaded.

### What "polished" means for AuroUI

These are the things that make people keep an addon. Every milestone is
judged against them.

1. **Right out of the box.** A new profile looks like the Ever layout with
   sensible sizes. No setup is needed to look good.
2. **Never the cause of an error.** There are no Lua errors on first login,
   reload, combat, loading screens or Edit Mode. Nothing taints, and no
   action is blocked.
3. **Reversible.** Turning a feature or module off gives Blizzard's UI back
   working, without a reload where the client allows it.
4. **Few reloads.** A reload is asked for only when the client truly needs
   one. Profile switches should apply live where the module can rebuild
   safely.
5. **Simple first.** Each module page opens on the few settings most people
   change. Everything else is advanced. Labels say what they do, and disabled
   settings say why.
6. **Quiet and fast.** There is no polling when idle and no per-frame work that
   an event could do. Work is coalesced, and frames are created lazily.
7. **Explains itself.** Failures produce one clear chat line and a log entry,
   not a stack trace. `/auro` help is short and accurate.
8. **Small, readable code.** Each file has one job and one owner, and none
   duplicates another. Docs are as short as the feature allows.

## Reviews before building

Nothing is ported from EverSuit until its review is written. Reviews are done
**one at a time**, at the start of the milestone that builds that piece, and
saved in [Docs/Reviews/](Reviews/).

A review covers:

1. **The EverSuit version:** what it does, its audit findings, CHANGELOG fixes
   and known issues.
2. **Comparable addons:** what the addons people already use do, which of
   their features players value, and what players complain about. This
   includes how each one works on Forever.
3. **Forever facts** that affect the design.
4. **Decisions:** keep, fix, drop and add. Choices that are the user's to make
   are listed as open questions and asked before building.
5. **Effect on the milestone's scope** in this plan.

Comparable addons to research for each piece:

| Milestone | EverSuit module | Comparable addons |
| --- | --- | --- |
| M2a–M4 | EverCore | ElvUI, EllesmereUI, AceDB-3.0 with LibDualSpec-1.0, Bartender4's profiles |
| M5 | EverFrames | Shadowed Unit Frames, PitBull4, Z-Perl, ElvUI unit frames; Grid2, Cell and VuhDo for raid |
| M6 | EverTips | TipTac, TinyTooltip, idTip |
| M7 | EverBars | Bartender4, Dominos, ElvUI action bars |
| M8 | EverClick | Clique, Cell click-casting |
| M9 | EverMaps | SexyMap, BasicMinimap, HidingBar, MinimapButtonButton |
| M10 | EverPanel | Titan Panel, ChocolateBar, ElvUI DataTexts |
| M11 | EverChat | Prat, Glass, Chattynator |
| M12 | EverBags | Bagnon, AdiBags, Baganator, ArkInventory |
| M13 | EverPlates | Plater, Platynator, KuiNameplates |
| M14 | EverMeter | Details!, Skada, Recount |
| M15 | EverAlts | Altoholic, DataStore |
| M16 | EverGuild | Identified during its review |
| M17 | EverFishing | Fishing Buddy, Angler |

## How each piece is built

EverSuit is the reference implementation. Where its solution worked, we port
it instead of reinventing it, and we polish it as we go.

For every unit of work:

1. **Write the review** (see above), and settle its open questions.
2. **Read the EverSuit implementation.** That covers the code, its
   README section, its audit (`dev/docs/<module>-audit.md`), and every
   CHANGELOG fix and known issue for that area. Use
   `git -C <AddOns> show eversuit/0.4.1-beta:<path>`.
3. **Port onto AuroEngine's contracts.** Use the engine's Skin, Layout,
   settings and WhenSafe, not copies. Rename to Auro names.
4. **Polish** using the review's keep, fix, drop and add list. A known EverSuit
   bug is never ported.
5. **Test offline, then update the docs.** Add mock tests for behavior and
   edge cases. Update the matching Parity.md rows and the README.
6. **Mark it in-game-ready.** Add its in-game checks to the milestone's list.

### Definition of done for a milestone

- Its review is written, and its open questions are answered.
- Every Parity.md row in scope is Done, or marked as an intentional difference
  with a reason.
- Every offline test passes, including the standalone and full-suite runtime
  scenarios.
- The polish criteria above have been reviewed for this milestone, with any
  gaps written down.
- The README and Parity.md are updated.
- The milestone's in-game checklist is written in [InGameChecks.md](InGameChecks.md).
- It is committed and pushed. The user runs the in-game checklist, and
  problems found there are fixed before the next milestone builds on them.

## Decisions

These were open in Parity.md. They are settled here so work can proceed. Any of
them can be revisited; change this table when one is.

| ID | Decision | Why |
| --- | --- | --- |
| D1 | Build order is the milestone list below. | Dependencies first, so the engine is stable before modules. |
| D2 | Engine events use **CallbackHandler** (`engine:On`, `engine:Fire` wrap it). | It is needed by LibSharedMedia and AceDB anyway, and other addons already know how to listen to it. |
| D3 | **Established libraries where other addons depend on them or the problem is solved:** LibStub, CallbackHandler, AceDB-3.0, LibSharedMedia-3.0, LibDataBroker-1.1, LibDBIcon-1.0, LibDeflate, and optional Masque support. Nothing else from Ace3. Each one is pinned with its license and upstream version noted. | Other addons share fonts, textures, minimap buttons and data feeds through these, and they cover years of edge cases. |
| D4 | Carry over EverCore's OFL fonts and Ever bar textures, with their licenses. Since 2026-12-15 the default font is Blizzard's Friz Quadrata with Arial Narrow for numbers; Inter stays a choice. | They are part of the visual design you like. You preferred Blizzard's fonts, as on the unit frames since M5: names fit without being cut. |
| D5 | Ship three layouts: **Aurochs** (the default, an exact copy of your EverSuit Ever layout), **Blizzard Classic** and **Blizzard Modern**. Layouts are data in AuroUI, never measured from the screen, and the action bars take each layout's style. Positions are aligned by named shared values (ENG-09). Plan: [Layouts-2026-12.md](Reviews/Layouts-2026-12.md). | Your choice (2026-12-14, which reverses the first D5): Aurochs is the product, and Classic and Modern give players who know Blizzard's layouts a familiar start. Copying Blizzard's data and changing the bar style avoids the three faults of EverSuit's presets. |
| D6 | Move the unit-frame builder, cast bar and aura rows into the engine during the AuroFrames milestone. | AuroPlates reuses them, as in EverCore. Moving them now avoids building them twice. |
| D7 | Forever only. Code paths for other clients are dropped until a client review. | Fewer branches and fewer restricted-value cases. |
| D8 | Keep LibAuro vendored in `AuroEngine/Libs` as the single copy, and don't extend it. Decide at AuroGuild whether to keep it or move to AceComm-3.0 with ChatThrottleLib (M15 found AuroAlts needs no messaging). `WoW-LibAuro` is parked. | Nothing needs player-to-player messaging until AuroGuild. |
| D9 | The engine is complete (M2a–M4) before any module milestone starts. | You asked for a stable engine before modules. |
| D10 | **Saved data on AceDB-3.0**, with one namespace per module (`profile`, `char` and `global` scopes). Our own code adds the dual-spec service, per-module versions and migrations, validation and live switching on top. **Not LibDualSpec.** | AceDB saves only what the user changed, so improved defaults reach existing users. It also brings profile copy, reset and delete and live change notifications. LibDualSpec keys on specialization, but Forever's two talent groups can report the same one, so EverCore's talent-group service is used instead. |
| D11 | **New characters use the shared "Default" profile.** The Profiles page offers "Use a profile just for this character" in one click. | Your choice (2026-12-12). It matches EverSuit, so alts look the same out of the box. |
| D12 | Our own code stays the product: the settings window, layout editor, skin, module lifecycle and restricted-value helpers. These are hardened, not replaced by AceConfig or AceGUI. | They carry the EverSuit look and the Forever-specific behavior. No library does them our way. |

## Milestones

Status: **Done**, **Now**, **Next**, or blank for later.

| # | Milestone | Status |
| --- | --- | --- |
| M0 | Parity checklist | Done |
| M1 | Engine layout editor and appearance | Done (in-game check pending) |
| M2a | Engine data: AceDB, profiles and dual spec | Done (in-game check pending) |
| M2b | Engine module platform | Done (in-game check pending) |
| M3 | Engine look: media and settings window | Done (in-game check pending) |
| M4 | Engine Blizzard services and coordination | Done (in-game check pending) |
| M5 | AuroFrames | Done (in-game check pending) |
| M6 | AuroTips | Done (in-game check pending) |
| M7 | AuroBars | Done (steps 2 and 3: in-game check pending) |
| M8 | AuroClick | Done (checked in game 2026-12-13) |
| M9 | AuroMaps | Done (checked in game 2026-12-19; square-edge alignment deferred) |
| M10 | AuroPanel | Done (in-game check pending; `progressEdge` deferred) |
| M11 | AuroChat | Done (in-game check pending; dock and short channel names not built) |
| M12 | AuroBags | Done (in-game check pending; the bank stays Blizzard's) |
| M13 | AuroPlates | Done (in-game check pending; Blizzard's auras stay) |
| M14 | AuroMeter | Done (in-game check pending; the second window is deferred) |
| M15 | AuroAlts | Done (in-game check pending) |
| M16 | AuroGuild | Done (in-game check pending). Review: [M16-AuroGuild.md](Reviews/M16-AuroGuild.md) |
| M17 | AuroFishing | Done (in-game check pending). Review: [M17-AuroFishing.md](Reviews/M17-AuroFishing.md) |
| M19 | AuroNavigation: a TomTom replacement with routes through FarstriderLib | Done (in-game check pending). Review: [M19-AuroNavigation.md](Reviews/M19-AuroNavigation.md) |
| R1 | Suite review: AuroBars paging taint, micro menu error, engine-owned module switch, options window | Done (in-game check pending). Review: [Suite-Review-2026-12.md](Reviews/Suite-Review-2026-12.md) |
| T | Fine-tuning: module cleanup, menus review, layouts (L1–L6), the in-game pass and its fixes, polish | Now |
| M18 | Release 1.0 | After fine-tuning |

### M2a: Engine data: AceDB, profiles and dual spec

The engine must never lose or mix up data, never half-start, and always tell
the user what happened.

Review: [M2-Engine-Profiles.md](Reviews/M2-Engine-Profiles.md).

- **Move to AceDB-3.0** (D10):
  - embed LibStub, CallbackHandler and AceDB, pinned;
  - each module gets a namespace whose defaults are not written to disk;
  - there has been no release yet, so the development `AuroEngineDB` starts
    fresh with a new baseline marker. Future schemas are still refused
    without overwriting.
- **New characters** use "Default" (D11).
- **Character key:** use "Name-Realm", or the regional key when Forever has
  regionally unique names, exactly as EverCore did.
- **Data scopes** (ENG-29): profile, character-only and account-wide stores
  (a module namespace with `profile`, `char` and `global`).
- **Specialization service** (ENG-28): use the talent group first and the
  modern spec as the fallback. Fire `SpecChanged`, and treat missing talent
  data as "not yet".
- **Dual spec** (ENG-27):
  - each character maps talent groups to profiles, remembering the profile
    from before the map was turned on;
  - the profile switches automatically on spec change;
  - a change during combat waits until combat ends.
- **Live profile switching:**
  - switch, copy and reset apply without a reload;
  - the engine fires `ProfileChanged`;
  - modules implement `onProfile(db)`;
  - modules without it are marked "applies after reload";
  - AuroFrames and AuroBars adopt the hook.
- **Settings versions:**
  - modules declare `version` and an optional `migrate(db, from)`;
  - the engine records each module's version and runs migrations once;
  - a type mismatch in saved data no longer stops the module for good: it is
    reported, and the user can reset that module.
- **Resets** (ENG-24, ENG-25): reset the active profile, or one module's
  settings. Both are confirmed, and they state any reload they need.
- **Profile safety** (ENG-26): profile changes are refused in combat. Deleting
  an assigned profile needs a replacement.
- **Failure handling:**
  - if saved data cannot be loaded, the engine stays in a safe state;
  - `/auro` explains what happened and how to recover, instead of throwing
    Lua errors;
  - add `/auro db` for persistence status (ENG-30).

**Exit:** offline tests cover:

- first run and reload;
- defaults not saved, so a changed default reaches an existing profile;
- a bad saved value and a migration;
- resets and combat refusal;
- two characters sharing a profile and one with its own;
- a dual-spec switch out of combat, during combat, and with talent data
  arriving late;
- live switching for AuroFrames and AuroBars.

### M2b: Engine module platform

Everything a module needs to be built well, so no module repeats engine
bookkeeping.

- **Declarative settings:**
  - each setting declares its saved path, default, limits, and whether it
    needs a reload or must wait for combat to end;
  - the engine validates and applies it, and handles search, per-section
    reset and re-applying after a profile switch;
  - scripts can set any setting the same way the window does (ENG-50).
- **Module lifecycle:**
  - each module has `onEnable` and `onDisable` steps in addition to `setup`;
  - turning a module off in game cleans up everything it registered through
    the engine: events, timers, hidden Blizzard frames and deferred protected
    work;
  - modules that cannot fully undo themselves declare that a reload is
    needed.
- **Event and timer service:**
  - events are registered per module through one dispatcher and cleaned up
    automatically on disable;
  - player-only unit event filtering;
  - one module's error is logged and doesn't stop the others;
  - `Debounce` and `Coalesce` helpers for bursts of events;
  - tickers that stop when idle.
- **Diagnostics** (ENG-100, ENG-101):
  - a retained log with its own saved variable and a size cap;
  - `Log:Action`, `Warn`, `Error` and `Debug`, plus `Protect` for guarded
    calls;
  - module setup failures and failed deferred work are logged;
  - `/auro logs` opens a viewer with filter and copy.
- **Restricted values** (ENG-12): the engine exposes `IsSecret`, `SafeNumber`
  and `SafeString`. Modules stop calling the library directly, and a test bans
  direct `issecretvalue` in module code.
- **Version check** (ENG-104): engine and module versions are compared
  locally, and `/auro version` lists them.
- **Shared test client:**
  - one mocked WoW API in `dev/tests/` that every test uses;
  - a module contract suite every module must pass: works alone, enables and
    disables cleanly, switches profiles live, and leaks no globals;
  - a lint check for global writes.
- **Events** (ENG-08, part): `engine:On` and `engine:Fire` for
  ModuleReady, ModuleFailed, SkinChanged, LayoutChanged, SpecChanged and
  ProfileChanged.
- **Freeze:** engine API 3, documented in the README.

**Exit:**

- AuroFrames and AuroBars are moved onto declarative settings, the
  lifecycle and the event service, and they pass the contract suite.
- Offline tests cover logging, a module setup failure, disabling and
  re-enabling in and out of combat, and the event service's error isolation.
- Then the user runs the M1, M2a and M2b in-game checks together.

**Built.** Everything above, with three items placed where they fit better:

- The settings window shows `advanced`, `disabled` and `disabledReason` in M3,
  with the rest of the window work. The engine already accepts them, and
  `SetOption` refuses disabled settings.
- Hiding and restoring Blizzard frames is part of the Blizzard services in M4
  (ENG-120). The lifecycle already gives that service a place to undo itself.
- The module contract runs in `runtime.lua`, on the real TOCs with a generic
  widget. The older suites keep their detailed mocks. They move onto one shared
  client in M3, when the widget kit changes what those mocks need.

### M3: Engine look: media and settings window

Everything a module draws with is ready and matches EverSuit.

- **Media** (ENG-84, 85, 86, 87, 89, 93):
  - the fonts and bar textures from D4, plus LibSharedMedia;
  - a number font, outline and shadow;
  - bar background mode, icon zoom and adaptive bar text;
  - font-load fallback and retry.
- **Pixel-perfect helpers:**
  - an exact 1-pixel size, and snapping frames to the pixel grid;
  - a `ScaleChanged` event, so 1px borders stay exact and geometry reflows
    (EverSuit finding F2).
- **Shared on-screen controls** in the AuroUI look: button, checkbox, slider,
  dropdown, scroll list, search box and icon button. Module windows (bags,
  meter, alts) use these.
- **Profile strings:** export and import a profile as one pasted line
  (LibDeflate plus EverSuit's safe parser).
- **Color and text options** (ENG-44): a color picker, custom accent and
  border color (ENG-81).
- **Per-module appearance source** (ENG-88): suite or custom.
- **Settings window**, finished to the EverSuit design:
  - grouped sidebar (ENG-41; text only since 2026-12-19);
  - advanced toggle (ENG-45) and disabled reasons (ENG-46);
  - footer with Reload UI (ENG-47);
  - remembers its size and position, and minimises to a restore bar (ENG-48);
  - `SetOption` for scripts (ENG-50);
  - Blizzard Options and addon-compartment entry (ENG-51);
  - minimap launcher with LibDataBroker and LibDBIcon (ENG-52).
- **Polish:** a Profiles page with every operation, consistent section naming
  (General, then features, then Size and layout, Text, Appearance, Reset), and
  US spelling.

**Exit:** a module can be built entirely from engine visuals with no
hard-coded media. The settings window matches EverSuit's design at several UI
scales.

M3 is split in two (see the [review](Reviews/M3-Engine-Look.md)): **M3a** is
the look, **M3b** the media and window options.

**M3a built:**

- `AuroEngine.Pixel` (physical-pixel sizes, snapping, window fitting) and the
  `ScaleChanged` event; borders and shadows re-snap and windows refit.
- `AuroEngine.Media`: EverCore's eight OFL fonts plus two Blizzard fonts, Inter
  by default, a type scale, cold-start retries and fallback, **Retry fonts**,
  and the `MediaChanged` event. Material Symbols glyphs for close, search and
  chevrons.
- A texture-drawn `Skin:Flat`, `Skin:Shadow`, `Skin:Texture`, `Skin:Vertex`.
- The `AuroEngine.UI` kit and the `/auro controls` gallery.
- The settings window rebuilt from the kit: grouped sidebar, search,
  breadcrumb, pooled rows that reflow on resize, advanced toggle, disabled
  reasons, the footer, a resize grip, saved size and position, minimise.
- The diagnostics window, movers, grid and layout toolbar rebuilt from the kit.
  The engine no longer uses a Blizzard UI template or GameFont object; lint
  checks it.
- Tests: `widgets.lua` is new; `window.lua` and `layout.lua` use the shared
  client, and `frames.lua` extends its own mock with it. `bars.lua` keeps its
  mock until AuroBars is rebuilt in M7.

**M3b built:** everything listed next, plus AuroFrames on engine media (bar
texture, icon zoom, custom appearance; its text keeps Blizzard's font until M5) so it can be checked in
game. The `custom` option type waits for the first module that needs it; role
accent comes with the group modules. Restyling Blizzard's shared fonts
(ENG-92), UI scale buttons (ENG-91) and readability presets (ENG-94) stay with
the Blizzard services in M4 and later.

**M3b scope:** LibSharedMedia media and bar textures, number font, outline and
shadow (ENG-84 to 89), the color option type with custom accent and border
(ENG-44, 81), per-module appearance source (ENG-88), profile strings, the
LibDataBroker/LibDBIcon launcher, the Blizzard Options and addon-compartment
entry (ENG-51, 52), and flat confirmations in place of StaticPopup.

### M4: Engine Blizzard services and coordination

These are the services that touch Blizzard frames. They are where EverSuit had
its taint bugs, so they get the most care.

Review: [M4-Engine-Blizzard.md](Reviews/M4-Engine-Blizzard.md). Built as M4a
(Cleaner, native frames, Edit Mode: done), M4b (coordination and measuring: done)
and M4c (layout editor finish: done).

- **Cleaner** (ENG-120), redesigned:
  - hide Blizzard frames without tainting them, fixing EverSuit's known
    "secret number" buff-frame error and the blocked bank-tab purchase;
  - restore them working when the owning module turns off;
  - each hidden frame has one documented strategy and a test.
- **Native frames** (ENG-70): `CaptureNativePosition`, `PlaceNative` and
  `ReleaseNative`.
  - Re-place after loading screens and Edit Mode updates (EverSuit 0.4.1
    fixes).
  - Hand off to native Edit Mode while it is open (ENG-68).
- **Capabilities** (ENG-07): weighted ownership, so two modules never build the
  same thing.
- **Shared layout values** (ENG-09) and screen-edge insets (ENG-71), so modules
  align to the Ever layout without reading each other's frames.
- **Click-frame registry** (ENG-125) and window helpers (ENG-72).
- **Measuring tools:**
  - `/auro cpu` reports memory and CPU per module (ENG-103);
  - `/auro probe` reports what this Forever build supports (ENG-102).
  - Module reviews use these numbers.
- **Layout editor finish:** align with nearby frames, arrow-key nudge and size
  readout (ENG-62, ENG-63), and undo (ENG-65).

**Exit:** each service is tested alone and with a mock consumer. Hiding and
restoring every Blizzard frame on EverSuit's list leaves no taint in game.

### M5–M17: modules, one at a time

Each module milestone follows the same shape:

1. **Review** the EverSuit module against the comparable addons, write
   `Docs/Reviews/M<n>-<Module>.md`, and answer its open questions.
2. **Link the review** from the module's Parity.md section.
3. **Port** in vertical slices, with the Ever defaults first.
4. **Run the polish review** against the eight criteria, especially defaults,
   the simple-first settings page, a clean disable and restore, and idle CPU.
5. **Test** standalone, with the modules already done, and in the full suite.
6. **Commit, and write its in-game checklist.**

Module order and notes:

- **M5 AuroFrames:** solo frames to the Ever layout. Review:
  [M5-AuroFrames.md](Reviews/M5-AuroFrames.md), built as M5a to M5f.
  - **M5a done:** the engine unit frame builder (D6), the six solo frames at
    Blizzard's sizes on the Ever layout with edge anchors on the action
    stack, frame types through the Cleaner, formats and colors, the fader.
  - **M5b done:** builder parts: portraits and combat feedback, the detail
    row, status and role icons, threat, aggro and mouseover highlights, and
    health prediction. Dispel highlights wait for auras (M5d).
  - **M5c done:** the engine cast bar (D6) with empowered stages and
    "Interrupted" or "Failed" feedback, the standalone player cast bar, and
    AuroUI's own breath and fatigue timers in place of Blizzard's.
  - **M5d done:** client-drawn auras: the player buff and debuff boxes with
    right-click cancel, aura rows and debuff type borders on the frames
    (frames below make room), and class resources (combo points, holy
    power, druid mana, totems). The dual spec fix for Forever 1.60's
    `C_SpecializationInfo`.
  - **M5e done:** group frames on Blizzard's secure group headers: party,
    raid (compact cells, groups or one sorted list), the docked main tank
    list, party and raid pets, and boss frames with side cast bars and a
    secure alignment handler. Healers-only power, range fading, the target
    border, private auras, the debuff type badge and fitted text. Review:
    [M5e-Groups.md](Reviews/M5e-Groups.md).
  - **M5f done:** raid tools in place of Blizzard's raid manager (secure
    markers and world markers, checks, pull, convert, everyone assistant,
    leave) and group fading. Review:
    [M5f-RaidTools.md](Reviews/M5f-RaidTools.md).
  - The shared builder moves into the engine (D6).
  - Cast bar; Ever, Blizzard, Both or Hidden display; health colors and
    prediction; status icons; auras.
  - Then party, raid, boss and raid tools on capabilities.
- **M6 AuroTips:** small, and exercises the skin and media.
  - **M6 done:** the flat skin on Blizzard's and addons' tooltips, fonts,
    borders and names, target and Targeted by lines, guild rank and item
    levels, IDs, the health bar, cursor and fixed placement, and combat
    hiding. Review: [M6-AuroTips.md](Reviews/M6-AuroTips.md).
- **M7 AuroBars:** native secure buttons with press-and-hold casting.
  - Micro menu and bag rows, fades, Masque.
  - The existing AuroBars code is reviewed against EverBars, not kept as is.
  - **M7 done:** Blizzard's own buttons on AuroBars' secure bars (bars 1 to
    8, pet, stance, vehicle exit) with Blizzard's paging and press and hold
    casting, the Ever layout on movers, visibility rules, the flat skin or
    Masque with tints, desaturation and empty-button opacity, the XP,
    reputation and honor bars on the engine's progress readers, the micro
    menu and bag bar placed, fading, free bag slots and Quick Keybind. Turning
    it off gives everything back without a reload. Review:
    [M7-AuroBars.md](Reviews/M7-AuroBars.md).
- **M8 AuroClick:** uses the click-frame registry and specialization service.
  - **M8 done:** click casting with mouse buttons, the wheel and keys on
    AuroUI's, Blizzard's and other addons' unit frames (`ClickCastFrames`,
    `ClickCastHeader`, Grid2, oUF, ElvUI and Cell), All units, Friendly,
    Hostile, In combat, Out of combat and Anywhere sets, its own editor
    window, Forever class presets, per talent group sets, tooltips, `check`
    and warnings, and the Blizzard Click Casting pause with import. Every
    attribute it writes comes back when it turns off. Review:
    [M8-AuroClick.md](Reviews/M8-AuroClick.md).
- **M9 AuroMaps, M10 AuroPanel:** use the shared layout values and edge
  insets.
  - **M9:** done: the square map placed by its visible edge on a mover,
    zone text, coordinates, difficulty badge, pings, flat tracking and
    calendar icons, click menus, mail, clock, the addon compartment button
    and the drawer with live restore. Blizzard's parts are faded or parked
    by the Cleaner; nothing is written on Blizzard's or other addons'
    frames. Publishes `minimapLeft` (AuroFrames' buff boxes follow it) and
    `minimapAddons`. Review: [M9-AuroMaps.md](Reviews/M9-AuroMaps.md).
  - **M10:** done: the bar on the top or bottom edge, eleven readouts with
    tooltips and clicks, gold across characters, the Addons and Menu menus,
    LibDataBroker feeds, progress strips, reserved space and the shared
    values. The engine now moves module frames anchored to an edge by its
    inset (ENG-71), so AuroMaps no longer works around the panel. Review:
    [M10-AuroPanel.md](Reviews/M10-AuroPanel.md).
- **M11 AuroChat:** uses Blizzard's message filters only, never hooks inside
  Blizzard's chat calls (EverSuit 0.4.1 lesson).
  - **M11:** done: the panel, flat tabs, edit box, scroll bar and button
    glyphs over Blizzard's chat windows, with Blizzard's art cleared and
    given back; web links, keyword highlights with a sound and the repeat
    filter through `ChatFrameUtil` message filters; the copy box; history
    read from the main window at logout; the button modes (the Cleaner's
    `chatButtons` group); Blizzard's timestamps, class colors, whisper mode
    and message size on the page. Edit Mode keeps placing chat (no dock);
    short channel names are not built. Review:
    [M11-AuroChat.md](Reviews/M11-AuroChat.md).
- **M12 AuroBags:** never calls Blizzard's bag functions and writes no field
  on the template's item buttons.
  - **M12:** done: one window over `ContainerFrameItemButtonTemplate`
    buttons (bag frames carry the bag ID), following Blizzard's bag state;
    search with keywords, filter and saved tabs, compact and collapsed
    layouts, By type order, bag kinds and item cues, the bag bar and
    footer, junk marking and selling (fail closed), Blizzard's sort, the
    keyring option. Publishes `bagToggle` (AuroPanel's Bags readout uses
    it). The bank stays Blizzard's. Review:
    [M12-AuroBags.md](Reviews/M12-AuroBags.md).
- **M13 AuroPlates:** writes no field and hooks nothing on Blizzard's
  plates; what it fades it gives back.
  - **M13:** done: AuroPlates' own overlay on each plate's base frame
    (UIParent's scale), Blizzard's replaced parts at alpha 0 per unit and
    given back per unit, pooled unit frames included; EverPlates' colors
    with the hidden-threat fallbacks, target, focus, size, opacity,
    mouseover, name-only plates and titles, level and quest markers,
    execute, the targeting-you outline, the engine's cast bar and
    prediction, Blizzard's nameplate settings. Blizzard's auras stay; the
    cast target name came in the December gap review. Review:
    [M13-AuroPlates.md](Reviews/M13-AuroPlates.md).
- **M14 AuroMeter:** hooks nothing on Blizzard's meter; the engine Cleaner
  parks it and gives it back.
  - **M14:** done: EverMeter's displays (plus deaths and enemy damage
    taken), segments and past fights, restricted-value handling, threat,
    spell tooltips, the breakdown panel and death recap, reports, visibility
    with the combat linger, unlock, resize and the layout editor; Blizzard's
    meter parked by a new Cleaner group (`damageMeter`). The second window
    is deferred. Review: [M14-AuroMeter.md](Reviews/M14-AuroMeter.md).
- **M15 AuroAlts:** never wipe saved data on a partial load (EverSuit 0.4.0
  lesson).
  - **M15:** done: every EverAlts record, tab, tooltip line and command,
    with its partial-read fixes; records in the account-wide store, repair
    that sets damaged records aside, a LibDBIcon button through a new
    engine helper (`Launcher:RegisterModuleButton`), tooltips through the
    data processor only, and mail to alts through a `SendMail` hook. Review:
    [M15-AuroAlts.md](Reviews/M15-AuroAlts.md).
- **M16 AuroGuild, M17 AuroFishing:** first postponed after 1.0 (asked
  2026-12-14), then built on 2026-12-19 when the user asked to finish
  everything before release.
  - **M16:** done: every EverGuild view, the scan, the budget and opt-in
    sharing through the engine's message router in pages; the engine's
    list moved from AuroAlts so both share it. Review:
    [M16-AuroGuild.md](Reviews/M16-AuroGuild.md).

### T: Fine-tuning

Release waits until all of this is done (decided 2026-12-14):

- Module cleanup: message and settings helpers on the module handle, the
  copies in each module removed.
- The menus and options review against EverCore
  ([Menus-Review-2026-12.md](Reviews/Menus-Review-2026-12.md)) and its build.
- The in-game pass, R1 first, then M1 to M15, with every problem fixed and
  tested offline.
- Polish of positions, defaults and behavior found during the pass.
- Layouts L1 to L6: Aurochs as the default, Blizzard Classic and Blizzard
  Modern ([Layouts-2026-12.md](Reviews/Layouts-2026-12.md)). After W8, which
  edits the same module files.

### M18: Release 1.0

- Deterministic suite and per-module ZIPs, one version across addons, and a
  license check, ported from EverSuit's `package.js`.
- Full acceptance (ACC-01 to ACC-09) and the full in-game checklist signed off.
- Install and upgrade notes.

## Working rules

- Work only on the current milestone. A milestone is done only when everything
  in its definition of done is true.
- Commit and push at every finished milestone, and at clear checkpoints
  inside large ones.
- A bug found in an earlier milestone is fixed before going on, with a test.
- When this plan and the work disagree, update this plan in the same commit.
