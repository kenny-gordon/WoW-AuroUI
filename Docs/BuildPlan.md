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
| M2–M4 | EverCore | ElvUI, EllesmereUI, AceDB-3.0 with LibDualSpec-1.0, Bartender4's profiles |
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
| D2 | Engine-owned callback list (`engine:On(event, fn)`), not CallbackHandler. | Small and testable, with failures isolated through `geterrorhandler`. Skin already uses this pattern. |
| D3 | Embed LibSharedMedia, CallbackHandler (needed by LSM), LibDataBroker and LibDBIcon. Masque support is optional. No Ace3. | These carry EverSuit's look and its integrations: media, launcher, panel feeds, minimap drawer. AuroEngine already has its own database and settings window, so Ace3 is dead weight. |
| D4 | Carry over EverCore's OFL fonts (Inter default) and Ever bar textures, with their licenses. | They are part of the visual design you like. |
| D5 | Ship the **Ever** layout as every module's default positions, aligned by named shared values (ENG-09). The Classic and Modern presets are not planned. | The Ever look is the product. EverSuit's three-way preset system was its most fragile part. |
| D6 | Move the unit-frame builder, cast bar and aura rows into the engine during the AuroFrames milestone. | AuroPlates reuses them, as in EverCore. Moving them now avoids building them twice. |
| D7 | Forever only. Code paths for other clients are dropped until a client review. | Fewer branches and fewer restricted-value cases. |
| D8 | Keep LibAuro vendored in `AuroEngine/Libs` as the single copy. `WoW-LibAuro` is parked until a second addon needs it. | Avoids a sync workflow with no benefit yet. |
| D9 | The engine is complete (M2–M4) before any module milestone starts. | You asked for a stable engine before modules. |

## Milestones

Status: **Done**, **Now**, **Next**, or blank for later.

| # | Milestone | Status |
| --- | --- | --- |
| M0 | Parity checklist | Done |
| M1 | Engine layout editor and appearance | Done (in-game check pending) |
| M2 | Engine stable core | Now |
| M3 | Engine look: media and settings window | |
| M4 | Engine Blizzard services and coordination | |
| M5 | AuroFrames | |
| M6 | AuroTips | |
| M7 | AuroBars | |
| M8 | AuroClick | |
| M9 | AuroMaps | |
| M10 | AuroPanel | |
| M11 | AuroChat | |
| M12 | AuroBags | |
| M13 | AuroPlates | |
| M14 | AuroMeter | |
| M15 | AuroAlts | |
| M16 | AuroGuild | |
| M17 | AuroFishing | |
| M18 | Release 1.0 | |

### M2: Engine stable core

The engine must never lose or mix up data, never half-start, and always tell
the user what happened.

Review: [M2-Engine-Profiles.md](Reviews/M2-Engine-Profiles.md).

- **Character key:** use "Name-Realm", or the regional key when Forever has
  regionally unique names, exactly as EverCore did.
- **Data scopes** (ENG-29): profile, character-only and account-wide stores
  (`GetModuleDB(name, defaults, scope)`).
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
- **Events** (ENG-08, part): `engine:On` and `engine:Fire` for
  ModuleReady, ModuleFailed, SkinChanged, LayoutChanged, SpecChanged and
  ProfileChanged.
- **Freeze:** engine API 3, documented in the README.

**Exit:** offline tests cover:

- first run and reload;
- a bad saved value and a migration;
- resets and combat refusal;
- logging and a module setup failure;
- two characters sharing a profile and one with its own;
- a dual-spec switch out of combat, during combat, and with talent data
  arriving late.

Then the user runs the M1 and M2 in-game checks together.

### M3: Engine look: media and settings window

Everything a module draws with is ready and matches EverSuit.

- **Media** (ENG-84, 85, 86, 87, 89, 93):
  - the fonts and bar textures from D4, plus LibSharedMedia;
  - a number font, outline and shadow;
  - bar background mode, icon zoom and adaptive bar text;
  - font-load fallback and retry.
- **Pixel-perfect sizing:** 1px borders stay exact, and UI-scale changes
  reflow geometry (EverSuit finding F2).
- **Color and text options** (ENG-44): a color picker, custom accent and
  border color (ENG-81).
- **Per-module appearance source** (ENG-88): suite or custom.
- **Settings window**, finished to the EverSuit design:
  - grouped sidebar with TOC icons and order (ENG-41);
  - advanced toggle (ENG-45) and disabled reasons (ENG-46);
  - footer with Reload UI (ENG-47);
  - remembers its size and position, and minimises to a restore bar (ENG-48);
  - `SetOption` for scripts (ENG-50);
  - Blizzard Options and addon-compartment entry (ENG-51);
  - minimap launcher (ENG-52).
- **Polish:** a Profiles page with every operation, consistent section naming
  (General, then features, then Size and layout, Text, Appearance, Reset), and
  US spelling.

**Exit:** a module can be built entirely from engine visuals with no
hard-coded media. The settings window matches EverSuit's design at several UI
scales.

### M4: Engine Blizzard services and coordination

These are the services that touch Blizzard frames. They are where EverSuit had
its taint bugs, so they get the most care.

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

- **M5 AuroFrames:** solo frames to the Ever layout.
  - The shared builder moves into the engine (D6).
  - Cast bar; Ever, Blizzard, Both or Hidden display; health colors and
    prediction; status icons; auras.
  - Then party, raid, boss and raid tools on capabilities.
- **M6 AuroTips:** small, and exercises the skin and media.
- **M7 AuroBars:** native secure buttons with press-and-hold casting.
  - Micro menu and bag rows, fades, Masque.
  - The existing AuroBars code is reviewed against EverBars, not kept as is.
- **M8 AuroClick:** uses the click-frame registry and specialization service.
- **M9 AuroMaps, M10 AuroPanel:** use the shared layout values and edge
  insets.
- **M11 AuroChat:** uses Blizzard's message filters only, never hooks inside
  Blizzard's chat calls (EverSuit 0.4.1 lesson).
- **M12 AuroBags, M13 AuroPlates, M14 AuroMeter.**
- **M15 AuroAlts:** never wipe saved data on a partial load (EverSuit 0.4.0
  lesson).
- **M16 AuroGuild, M17 AuroFishing:** come last because they need the
  messaging and secure-click contracts.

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
