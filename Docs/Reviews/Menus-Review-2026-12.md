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

## Organisation rules (proposed)

These would go into the module API docs and be checked by the engine tests.

1. **Page order.**
   - Setup: Overview, Profiles, Layout, Appearance.
   - Frames, Combat, Interface, Tools: modules sorted by `order`, then name.
2. **Module page order.**
   - Title, then the command line, the On switch and the about text.
   - **General**: always first, with the main options.
   - The module's own content sections.
   - The shared tail, in this order and only where it applies: **Text**, **Colors**,
     **Size and layout**, **Fading**, **Behaviour**.
   - Engine-added sections: **Appearance**, then **Reset**.
3. **Section names.** Use the shared names above. A module's own sections name the thing ("Cast
   bars", "Threat", "Junk and sorting"), never "Frames", "Look" or "Misc".
4. **Headers and subheaders.** A page with two or more headers shows one section at a time (G1). A
   subheader groups related controls within a section; nothing nests deeper.
5. **Advanced.** Mark a setting advanced only if most players never touch it: thresholds, debug
   aids, per-unit overrides of a shared value. Aim for under 15% of a module's controls. Every
   section with hidden settings says how many.
6. **Descriptions.** Every control has one. It says what changes on screen, not what the setting
   is called. A toggle says what happens when it is on.
7. **Notes.** Sections whose purpose isn't obvious open with a one-line note. Live state goes in a
   note, not in a description.
8. **Buttons.** Related actions share one row. A destructive action uses ConfirmButton.
9. **Reload and combat.** `reload = true` settings show "Needs /reload" in their row. Settings
   deferred until combat ends say so in the footer, as they do now.

## Work list (once the open questions are answered)

| # | Change | Files |
|---|---|---|
| W1 | Section view: one header at a time (G1) | ModuleOptions.lua, Options.lua |
| W2 | `subheader` and `note` types; `buttons` rows (G2–G4) | Settings.lua, ModuleOptions.lua, Widgets.lua |
| W3 | Two columns when wide enough (G5) | ModuleOptions.lua |
| W4 | Reset section per module: positions and all settings (G6) | Modules.lua, Profiles.lua, ModuleOptions.lua |
| W5 | Hidden-advanced count; Show advanced toggle at the top of the page (G7) | ModuleOptions.lua |
| W6 | Sidebar: `order`, icons for the four modules and the Setup pages, a state word (G11) | Options.lua, 4 TOCs, module registrations |
| W7 | Command line under the title; section in the breadcrumb (G12) | ModuleOptions.lua, Options.lua |
| W8 | Rename and reorder sections in every module to the rules; revisit advanced flags; fill in descriptions (G8–G10) | each module's Core.lua settings list |
| W9 | Engine tests for the rules: General first, known shared names in order, every control described, advanced share | dev/tests/engine.lua, window.lua |

W8 touches every module's Core.lua. It starts only after the module cleanup in milestone T is
committed, so the two changes don't collide.

## Open questions

1. **Section view (G1).** Show one section at a time, as EverSuit does, or keep the long scroll and
   only add the missing pieces? Recommended: one at a time. Search still shows matches across
   sections.
2. **Two columns (G5).** Adopt, or keep a single column for easier reading? Recommended: adopt,
   with the same 230 minimum width as EverSuit.
3. **AuroFrames advanced flags (G8).** Bring AuroFrames down to about 15%, which shows about 27 more
   settings by default? Recommended: yes, together with W1, so the page doesn't grow long.
4. **Per-module reset (G6).** "Reset all X settings" needs a reload, as it does in EverSuit. Is
   that acceptable?
