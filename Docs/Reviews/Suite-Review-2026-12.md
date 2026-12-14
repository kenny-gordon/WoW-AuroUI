# Suite review, 2026-12-14

A review of the whole suite after M15, done for four things:

- style, consistency and code quality;
- errors that the code or the client logs show;
- lessons from EverSuit 0.4.1, especially its unfinished Classic and Modern layouts;
- how the Engine window handles modules and shows their settings.

## What mattered, in order

| # | Finding | Status |
|---|---|---|
| 1 | **AuroBars tainted action paging.** `taint.log` and `AuroEngineLog` held hundreds of `taint.blocked` entries, all from AuroBars. Bars stopped changing page in combat. | Fixed |
| 2 | **Micro menu Lua error** `FrameUtil.lua:247: centerX nil`, from `AuroBarsMicroMenu:Show` before the holder had a point. | Fixed |
| 3 | **Turning a module off was a setting inside the module**, and every module guarded its own rows with `disabled = off`. Paused modules (conflicts) had no way to be allowed from the window. | Fixed: the engine owns on/off |
| 4 | **The Overview duplicated the Profiles page** (input box plus New/Use/Copy/Delete) and showed little about the modules. | Fixed |
| 5 | Helpers copied across modules: `setEnabled` (11 modules), `report` (10), `say` (9), `setting()` wrappers (7), `off`/`OFF` (10). Message prefixes and print styles differ between modules. | Done (see Cleanup) |
| 6 | `.github/copilot-instructions.md` is untracked and lists only 5 addons. | Open, small |
| 7 | The offline tests run on Lua 5.5, not the client's 5.1. Code that only works on 5.5 would pass the tests and fail in game. `lint.lua` needs `luac`, which is not installed. | Open, known limit |

Everything else was style noise. The wowlua-ls warnings left are false positives: the restricted-value reads at AuroMaps `Info:245`, AuroTips `Info:133` and `Inspect:137`, and `ClassResources:253` are all guarded, and the type warnings come from `hooksecurefunc` and `pcall`.

`FrameXML.log` has one error, and it is from AuctionatorVendor, not AuroUI. `Client.log` and `EditMode.log` show nothing relevant. The installed Auro addons match the repo.

## Errors fixed

### AuroBars paging taint

Two habits left tainted values on Blizzard's bars:

1. `Buttons.lua` called `MainActionBar:UpdateShownButtons()` (through `refreshNativeBars`) after a skin change. That runs `UpdateDividers` and a frame pool `Release` from addon code, so a `SecureTypes` value became tainted, and every later `SetShown` during a combat page change was blocked.
2. `Bars.lua` set `actionpage` on Blizzard's ActionButtons from insecure code. That fires `OnAttributeChanged`, then `UpdateAction` and `bar:UpdateShownButtons`, all tainted.

Now:

- The page lives on AuroBars' own bar frame (the header). Buttons read it through `useparent-actionpage`, which the client resolves in C.
- AuroBars never sets an action-changing attribute on a Blizzard button and never calls a Blizzard bar method.
- Buttons beyond a bar's count sit on a hidden spare frame that carries the same page.
- The paging snippet does nothing when the page has not changed.
- `refreshShown` applies Blizzard's show rule itself, outside combat: not `statehidden`, inside `numButtonsShowable`, and either the grid is on or the slot has an action.

### Micro menu

`Menus.lua` now places the holder before showing it, if it has no points yet.

## Engine window: modules and settings

The rules now:

- **The engine owns on and off.** Each module page has an **On** switch at the top right. The "Use AuroX" setting is gone from every module, and so is the Enable/Disable quick action.
- **A state line** under the title says why a page is locked, with one button when there is something to do:
  - off: "Its settings are kept; turn it on to change them." with **Turn on**;
  - paused: "Paused because X is loaded, which does the same job." with **Use anyway**;
  - failed, not for this client, or still starting, with plain text.
- **Rows of a module that is off are locked** without a reason on each row. A setting that still works while the module is off says so with `whenOff = true` (AuroBars uses it for press-and-hold casting, free bag slots and Quick Keybind).
- **Sections in the sidebar.** A page with two or more section headers lists them under its sidebar entry; clicking one scrolls to it.
- **The footer** reports each switch: "X is on.", "X turns on after combat.", "X turns off after a reload."
- **The Overview** shows the profile name, any pending or dual-spec note, and a **Manage profiles** button. Below that, one row per module: its switch, its state (On, Off, Off after a reload, Paused, Could not start, Not for this client, Starting), its description, up to two quick actions while it is on, and **Settings**.
- **Profiles** are managed only on the Profiles page: New profile, Copy this profile as, and a chosen profile to delete.
- Modules describe themselves with `about =`. The engine checks it, `whenOff`, and the new limit of two controls.

## EverSuit 0.4.1: Classic and Modern

### Why they failed

From `EverCore/LayoutPresets.lua` and `EverBars/ActionBars.lua`:

1. **It measured frames it had already hidden.** It switches the Edit Mode layout with `C_EditMode.SetActiveLayout`, waits, then reads the positions of Blizzard frames that its Cleaner has hidden or reparented. Hidden frames drop out of Blizzard's managed containers, so the numbers are wrong (the cast bar needed its own fix for this).
2. **It moved frames after placing them.** A settle pass pushes overlapping frames apart, away from Blizzard's positions.
3. **The bars never changed style.** EverBars uses its own LibActionButton buttons in the Ever grid. Classic and Modern moved them but kept the Ever look, and never showed Blizzard's bar art.

### What Blizzard's presets are on Forever

From `Blizzard_EditMode/Mainline/EditModePresetLayouts.lua` and `Camelot/EditModePresetLayoutConstants.lua`:

- Classic reuses the Modern action bar map. The main bar sits left of the micro menu (BOTTOMRIGHT to its BOTTOMLEFT, -4.5, -4). Bars 2 and 3 share a row (X 22 and 606). The micro menu is at BOTTOM (116.5, 6), with the bags to its right.
- Bar settings: icon size 5, padding 2, **bar art shown**.
- Classic unit frames: player TOPLEFT (4, -4), target TOPLEFT (250, -4), focus TOPLEFT (500, -240). Chat BOTTOMLEFT (35, 145).
- Modern unit frames: player BOTTOMRIGHT (-300, 250), target BOTTOMLEFT (300, 250).
- Many frames have no anchor in the preset. Blizzard's managed containers place them.

So a faithful Classic is mostly about **Blizzard's bars with their art**, not about coordinates.

### Lesson for AuroUI

Do not rebuild Blizzard's look in our own frames and then chase its positions. Either hand the job to Blizzard, or copy its numbers once and own them.

## Proposal: Classic and Modern for AuroUI

**Decided 2026-12-14:** D5 is reversed. AuroUI ships Aurochs (the default), Blizzard Classic and Blizzard Modern, as data copied from Blizzard's presets plus a Blizzard bar style in AuroBars: option B with the bar style fixed, not A. The plan is [Layouts-2026-12.md](Layouts-2026-12.md). The options as they were weighed:

| Option | What it does | Cost | Faithful? |
|---|---|---|---|
| **A. Follow Edit Mode** (recommended) | A "Layout" choice: Ever, or Blizzard. In Blizzard mode, AuroBars releases the bars to Blizzard (option C from the M7 review), so Classic and Modern bar art comes for free. AuroFrames and the others read the active layout's anchors from `C_EditMode.GetLayouts` and place themselves there. Works for Classic, Modern and your own Edit Mode layouts. | Medium. AuroBars already has release code. Positions need a reader for Edit Mode's anchor data, and frames with no anchor need a sensible fallback. | Yes, for bars and positions. Our unit frames keep the Ever look. |
| B. Copy the presets | Store Classic and Modern positions and bar settings as data in AuroUI, applied once like a profile. | Small. | Positions only. The bars keep the Ever style, which is the problem you had with EverSuit. |
| C. Keep D5 | Ever only. | None. | n/a |

A avoids all three EverSuit failures: Blizzard places its own bars, nothing is measured after being hidden, and nothing is nudged afterwards.

## Cleanup

Done after the review:

- The module handle has `Say`, `Report` and `SetEnabled`. Every module's
  enable and disable commands use `SetEnabled`, so chat, `/auro enable` and the
  window's switch all say the same sentence (`engine:ModuleSwitchMessage`),
  including "turns off after a reload". The per-module `report` and
  `setEnabled` copies are gone.
- `engine:SetOption` refuses a setting of a module that is off ("Turn on X
  first."), unless it is marked `whenOff`, so slash commands follow the same
  lock as the window. Every `off`/`OFF` guard is gone from the modules.
- AuroBars' locked rows now name their real cause ("Turn on Show Bar 2 first.",
  "Turn on Show status bars first."), not "Turn on AuroBars first.".
- Kept on purpose: each module's one-line `say`, because other files of the
  module use it (`bags.Say`, `meter.Say`) before the handle exists. It prints
  in the same "AuroX: text" form as `handle:Say`. The `setting()` wrappers stay
  too; they now only add each module's own `apply` default.

Still open: update or remove `.github/copilot-instructions.md`.

## In-game checks

- In combat, change pages (stance, form, vehicle, possess, override bar) and confirm `/auro logs` and `taint.log` show no new AuroBars `taint.blocked` entries, including for the gamepad bars, MainActionBar and the stance bar.
- Open and close the micro menu, then `/reload` and open it again.
- Turn a module off and on from its page and from the Overview, in and out of combat. Check the footer message and that a reload is asked for when needed.
- Load a conflicting addon and use **Use anyway**.
- Check the sidebar sections on AuroBars and AuroFrames.
- Create, copy and delete a profile on the Profiles page.
