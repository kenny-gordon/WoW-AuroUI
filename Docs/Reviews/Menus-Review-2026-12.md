# Menus review, December 2026

Part of milestone T, fine-tuning. This review compares the AuroUI settings window (AuroEngine after
971fac7) with EverSuit 0.4.1's EverCore window, as installed in the Forever AddOns folder. It also
checks the comparable addons listed in the build plan. Nothing here is built yet. Decisions marked
**Open** wait for the user.

## What was compared

- EverCore: OptionsModel.lua, OptionsPages.lua and OptionsWindow.lua, plus the option lists of all
  13 Ever modules.
- AuroEngine: Options.lua, ModuleOptions.lua, Settings.lua, AppearanceOptions.lua and Modules.lua,
  plus the settings lists of all 11 Auro modules.
- Comparable addons:
  - ElvUI: an AceConfig tree, with General first in every group.
  - Bartender4: a page per bar, with Enabled, General, Visibility and Position in the same order on
    every bar.
  - EllesmereUI: a sidebar of modules, each with its own power switch.

  All three keep the same order of section names on every page. That consistency is what makes
  them feel organised, not their number of options.

## What already matches

- A sidebar grouped Setup, Frames, Combat, Interface, with icons and search.
- Profiles, Layout and Appearance as engine pages, in EverSuit's who/where/how order.
- A footer with the last change, a Reload UI prompt and work waiting for combat.
- Show advanced settings is remembered for the whole account, and search finds hidden settings.
- An On switch per module page, which EverSuit lacks: Ever modules can't be turned off from their
  page.
- The minimap button, addon compartment and Blizzard Settings entry (Launcher.lua).
- A sidebar section list for pages with two or more headers.

## Gaps

### G1: Sections are one long scroll

- **EverCore:** a page with two or more headers gets a category column, and only the selected
  category is drawn. EverFrames' 72 controls appear 5 to 15 at a time.
- **AuroEngine:** draws every section in one scroll; the sidebar entries only jump within it.
  AuroFrames has 81 controls and AuroBars 53, so those pages are very long. A user who clicks
  "Fading" still sees "Raid tools" above it.

### G2: No subheaders

- **EverCore:** has `subheader`, which groups controls inside a category and hides itself when all
  its members are hidden.
- **AuroEngine:** has only `header`. Modules work around it with more headers. AuroFrames has a
  "Frames" header next to "General", for example.

### G3: No note rows

- **EverCore:** has `text`, a static or live paragraph. It is used for intros ("These choices apply
  to every module that…"), state lines and the reset guidance.
- **AuroEngine:** `text` is a text box. Explanations live only in setting descriptions, so a
  section can't say what it is for, and live state (for example "Effective size 1.33x") has no
  place on the page.

### G4: One button per row

- **EverCore:** a `buttons` row holds 2 or 3 buttons, such as Unlock all / Lock all or
  Reset positions / Reset all.
- **AuroEngine:** puts each `button` on its own full-width row. Pages with actions, like Bags and
  Layout, grow tall.

### G5: Single column

- **EverCore:** lays out toggles, ranges and selects in two columns when each column would be at
  least 230 wide, and gives headers, notes and button rows the full width.
- **AuroEngine:** always uses one column, which at 980 wide leaves half the page empty.

### G6: No standard ending for module pages

- **EverCore:** every module page ends the same way. After the module's settings come Appearance
  (Use suite appearance or Custom) and then Reset, which holds "Reset positions" (if the module has
  frames) and "Reset all X settings", with a note on the smallest reset to use.
- **AuroEngine:** appends Appearance, but has no per-module reset. Resetting a module now means
  resetting the whole profile.

### G7: Hidden advanced settings are invisible

- **EverCore:** when a section has hidden advanced settings it says so: "3 advanced settings are
  hidden here. Turn on Show advanced settings…". The toggle also sits at the top of any page that
  has advanced settings.
- **AuroEngine:** says nothing unless every setting on the page is advanced. The toggle is only in
  the footer.

### G8: Advanced is used inconsistently

| Module | Controls | Advanced |
|---|---|---|
| AuroFrames | 81 | 39 |
| AuroBars | 53 | 10 |
| AuroTips | 27 | 3 |
| AuroMaps | 29 | 1 |
| The other 7 modules | | 0 |

EverFrames marks 1 of 72 and EverBars 3 of 75. AuroFrames hides half its page, which makes the
module look thin. Other modules hide nothing, so their pages are long.

### G9: Section names and order differ between modules

Every module starts with General (good). After that the names drift:

- size: "Size" (Meter), "Layout" (Bags, Bars), "Size and layout" (Plates);
- text: "Look" (Chat), "Text" (Maps, Panel, Tips);
- AuroFrames and AuroClick each have a section called "Frames", with different meanings.

The shared sections also appear in a different order on each page: Text, then Placement, then
Combat on Tips, but Size, then Text, then Cast bars on Plates. EverSuit drifts too, so this is the
place to do better than it, not to copy it.

### G10: Missing descriptions

| Module | Controls | Descriptions |
|---|---|---|
| AuroBars | 53 | 23 |
| AuroChat | 25 | 13 |
| AuroPanel | 22 | 10 |
| AuroBags | 14 | 11 |

AuroAlts and AuroClick describe everything. EverSuit is uneven too, but its tooltips cover the gap.

### G11: Sidebar details

- **Icons:** AuroBars, AuroClick, AuroFrames and AuroTips have no `## IconTexture`, so the
  sidebar mixes rows with and without icons. Profiles, Layout and Appearance have no icons;
  EverCore gives them one each.
- **Order:** modules are listed in registration order. EverCore sorts by `order`, then title, so
  the order is stable whatever the load order.
- **State:** a module that is off or paused is only muted. EverCore adds a short word on the right
  of the row (paused, update, loading), which explains the muting. Ours would say "off" or "paused".

### G12: Page header

- **EverCore:** shows the addon name and its slash commands beside the title, for example
  "EverBags - /ever bags or /evb". The breadcrumb reads "EverFrames > Fading".
- **AuroEngine:** shows only the module name. The breadcrumb doesn't name the section.

## Organisation rules

These rules apply to every module. dev/tests/menus.lua checks rules 2 and 3 against each module's
source.

1. **Page order.**
   - Setup: Overview, Profiles, Layout, Appearance.
   - Then Frames, Combat and Interface, each listing its modules by name, whatever order they
     loaded in.
2. **Module page order.**
   - The page header: the title and the module's slash command, the On switch, and the about text.
   - **General**: always first, with the main options.
   - The module's own sections.
   - The shared sections, in this order and only where they apply: **Text**, **Colors**,
     **Size and layout**, **Visibility**, **Blizzard settings**, **Advanced**.
   - The engine's sections, which a module never declares: **Appearance**, then **Reset**.
3. **Section names.**
   - Shared names exactly as above. "Visibility" covers fading and hiding in combat. "Blizzard
     settings" covers the client options a module offers a shortcut to.
   - A module's own section names what it holds ("Cast bars", "Threat", "Junk and sorting").
   - Retired names: Look, Layout, Size, Placement, Fading, Combat, Frames, Misc, Other, Options,
     Settings, Display. No name is used twice on a page.
4. **Sections and subheaders.** A page with two or more sections shows one at a time, and the
   sidebar lists them under the page. A subheader groups related controls inside a section;
   nothing nests deeper.
5. **Advanced.** Mark a setting advanced only if most players never touch it: thresholds, debug
   aids, per-unit overrides of a shared value. Aim for under 15% of a module's controls. Every
   section with hidden settings says how many.
6. **Descriptions.** Every control has one. It says what changes on screen, not what the setting
   is called. A toggle says what happens when it is on.
7. **Notes.** A section whose purpose isn't obvious opens with a one-line note. Live state goes in
   a note, not in a description.
8. **Buttons.** Related actions sit side by side, one per column. A destructive action is
   confirmed (`confirm = true`).

## Decisions

The user left the open questions to this review and asked for polish and consistency. EverSuit's
controls are kept; its grouping is improved by the fixed section order and the test above.

1. **One section at a time.** As EverSuit does, but the sections are listed in the sidebar under
   the page instead of in a third column, which leaves the page its full width. The open section is
   remembered per module for the session. A search shows every match, advanced settings included.
2. **Two columns** when each column would be at least 260 wide.
3. **AuroFrames advanced settings** come down toward 15% as part of W8.
4. **Reset needs no reload.** `engine:ResetModule` reapplies the module's profile at once, so the
   Reset section applies live, which is better than EverSuit's.
5. **Sidebar order is by name** within a group, not by an `order` field, so there is no API
   change and the order is stable.

## Work list

| # | Change | Status |
|---|---|---|
| W1 | One section at a time; the sidebar lists and switches them (G1) | Done |
| W2 | `subheader` and `note` types; buttons pair up in columns (G2–G4) | Done |
| W3 | Two columns when wide enough (G5) | Done |
| W4 | Reset section on every module page with saved settings: positions (when the module has movable frames) and all settings (G6) | Done |
| W5 | Hidden-advanced count in each section (G7). The toggle stays in the footer; the note points to it. | Done |
| W6 | Sidebar: sorted by name; icons for Bars, Click, Frames and Tips and for the Setup pages; a state word: off, paused, failed, starting, n/a (G11) | Done |
| W7 | Slash command beside the title; the open section in the breadcrumb (G12) | Done |
| W8 | Rename and reorder each module's sections to the rules; revisit advanced flags; fill in descriptions (G8–G10) | Done (e4fbf49, 0445295); menus.lua checks all 11 modules |
| W9 | dev/tests/menus.lua checks section names and order; modules move off its PENDING list as W8 lands | Done |

## As built (engine)

- **ModuleOptions.lua**
  - `splitSections` drops hidden settings (not while searching), and advanced ones unless shown
    or searching. It counts the advanced settings each section hides, and drops subheaders and
    sections with nothing left in them.
  - `pageSettings` lays out the intro and one section, or all of them while searching.
  - `LayoutModuleOptions` pairs half-width rows into two columns.
- **Options.lua:** the section entries in the sidebar switch the view, and the breadcrumb reads
  "Module > Section".
- **Modules.lua:** `BuildModuleResetSettings` adds the Reset section after Appearance. "Reset
  positions" is hidden when the module has no movable frames.
- **Profiles.lua:** `ApplyModuleProfile` now skips modules without `onProfile`. The API makes it
  optional, but a profile switch or reset used to fail with an error for such a module.
- **AuroFrames:** each frame's header is now a subheader, so the frame picker and the chosen
  frame's settings stay in one section.
- **Tests:**
  - window.lua covers sections, remembering the open one, the hidden count, search, two columns,
    subheader pruning and the sidebar state word.
  - layout.lua covers both resets.
  - appearance.lua and frames.lua open the section they test, using two new helpers in
    support/client.lua: `client.openSection` and `client.row`.
- **AuroPlates (W8):**
  - The sections are now General (Refresh, then the name-only options), Target, Indicators, Cast
    bars, Text, Colors, Size and layout, and Blizzard settings.
  - Every control has a description, and the threat color swatches sit under a "Color choices"
    subheader.
  - The Blizzard settings open with a note and are `whenOff`, so they can be changed while
    AuroPlates is off.
- **AuroClick (W8):** General, Class bindings, Unit frames (was Frames), Blizzard Click Casting.
- **AuroBars (W8):**
  - Sections: General (style and button cues), Bars, Status bars, Micro menu and bags, Text
    (hotkeys, macro names, cooldown numbers and the four text sizes, no longer advanced), Size and
    layout, Visibility (the fade timings), and Blizzard settings (press and hold casting, free bag
    slots, Quick Keybind, all `whenOff`).
  - Each bar, the status bars and each menu are split by subheaders, and every control has a
    description.
  - The page's own Reset positions button is gone; the engine's Reset section does the same thing.
- **AuroFrames (W8):**
  - Sections: General, Unit frames (was Frames: the frame picker, then the chosen frame), Cast
    bars, Player buffs and debuffs, Class resources, Raid tools, Visibility (was Fading).
  - Each frame's settings are split by subheaders (health and power, auras, text, details).
  - Advanced now covers only the custom text tags, smallest text, private auras, the dock gap and
    the four health prediction parts, down from 39 flags.
  - Every control has a description, and the duplicate Reset positions button is gone.

## Review fixes

Copilot reviewed the engine change read-only and made five findings. Four are fixed:
- The open section is remembered by label, since sections come and go as advanced or hidden
  settings change.
- The command text is bounded by the On switch.
- A failed module's state line points to `/auro reset <name>`.
- The page lays out again one frame later, because wrapped text can report its height late.

The fifth, an intro made of a note alone, is intended and stays.

Copilot also reviewed the W8 module changes read-only. It found no lost, duplicated or misplaced
settings, and `whenOff` appears only on Blizzard client options. It found three inaccurate
descriptions, all now fixed:
- AuroChat's font outline offers no shadow.
- AuroChat's Whispers has a third choice, Both.
- AuroFrames' Health color offers a dark bar, not one color.

It also flagged a stale button name in Keep beside the minimap: "Reset position" is now
"Reset positions".

Left for the layouts work (L1): AuroBags and AuroMeter keep their own Reset position buttons,
because they place their windows from `db.position` rather than as Layout owners, so the engine's
Reset section does not cover them yet.
