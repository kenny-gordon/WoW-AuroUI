# M7 review: AuroBars

This review compares EverSuit's action bar module with comparable addons and
with what Forever allows, and decides what M7 builds. It covers EverBars at
tag 0.4.1, 3,468 lines without its library:

- `Bars.lua` (165), `ActionBars.lua` (369) and `UtilityBars.lua` (231);
- `Blizzard.lua` (90), `Layout.lua` (788) and `Fade.lua` (312);
- `Skin.lua` (258), `Tint.lua` (126), `Hotkeys.lua` (133) and `Keybind.lua`
  (138);
- `Status.lua` (167) and `Core.lua` (691);
- LibActionButton-1.0, MINOR 171 (3,117 lines, vendored unmodified);
- EverSuit's own audit, `dev/docs/everbars-audit.md`, written before 0.4.1.

EverBars did not change after 0.4.1. The Parity rows are BAR-01 to BAR-14.

## Where AuroUI is today

- **AuroBars** is the early preview from the first commit: 216 lines that
  shorten the hotkey text on Blizzard's buttons (BAR-01, done). The
  BuildPlan says it is reviewed against EverBars, not kept as it is.
- **The BuildPlan's line for M7:** "native secure buttons with press-and-hold
  casting", with the micro menu and bag rows, fades and Masque.
- **D3** lists the libraries AuroUI uses, with optional Masque.
  LibActionButton is not on it.
- **The engine has the pieces:**
  - the Cleaner's `bars` and `bags` groups (Blizzard's bar frames, the micro
    menu and the bag bar), with park and silence and live restore;
  - the layout editor with movers, edge anchors and the action stack value
    (`Shared.lua`), which AuroFrames' bottom frames already follow;
  - the Edit Mode hand-off (ENG-68);
  - the skin, media (bar textures, icon crop, cooldown styling), text
    styles and Appearance;
  - `WhenSafe`, the secure snippet check, and the restricted-value helpers;
  - AuroFrames' fader, which already fades group frames by hover, combat and
    target.

## What EverSuit did

EverBars 0.4.1 was Bartender4-style: its own buttons on its own bars.

- **Bars:**
  - 13 action bars on LibActionButton-1.0 buttons: Blizzard's bars 1 to 8
    (6 to 8 only where the client has them), plus "Bar 1 page 2" and four
    "Class bars" that show the pages Blizzard swaps into bar 1;
  - Blizzard's pet, stance, vehicle exit and totem buttons, moved onto its
    own bars (as Dominos did);
  - per bar: buttons (1 to 12), rows, button size (or the shared size),
    spacing, the side buttons fill toward and the way rows grow, scale and
    opacity, and the flyout direction;
  - the Ever layout as the starting position until a bar is dragged: bars 1
    to 3 as centred bottom rows, 4 and 5 as right-edge columns, pet and
    stance above.
- **Paging** (one secure state driver per bar):
  - vehicle, possess and override actions;
  - stance and form pages;
  - following Blizzard's page arrows;
  - a page while Alt, Ctrl or Shift is held;
  - a custom macro condition;
  - a vehicle exit on button 12 during vehicle and override pages.
- **Visibility:** always, only in combat, only out of combat, a custom macro
  condition, or never; hide in vehicles; pet battles always hide.
- **Fading** (per bar, plus the micro menu, the bag bar and the XP bars):
  - always shown, on mouseover, in combat or on mouseover, with a target, or
    a custom condition;
  - the faded opacity, fade-in and fade-out times and a fade-out delay;
  - combat and a spell on the cursor show the bars at once.
- **Empty buttons:** a shared opacity (50 %), or the bar's own (bar 1: 35 %).
  Every empty button shows fully while something is on the cursor.
- **Buttons:**
  - flat 1 px square skin, or Masque;
  - a green border on equipped items;
  - range tint on the icon or the hotkey, and a blue icon when out of power
    (both drawn by LibActionButton);
  - long cooldowns desaturated (not the global cooldown);
  - sizes for hotkeys, counts, macro names and cooldown numbers, and the
    cooldown numbers setting;
  - short localized hotkeys, a hidden range dot on unbound buttons, and
    optional macro names;
  - Blizzard's vehicle, override, possess, extra action and zone buttons
    styled too.
- **Keys:**
  - Blizzard's bindings (`ACTIONBUTTON1`, `MULTIACTIONBAR1BUTTON1`, and so
    on) are redirected to the matching EverBars button;
  - a hover-and-press keybind mode that writes Blizzard's bindings;
  - **Press and hold casting:** the client repeats a held key only for
    Blizzard's own buttons. With the option on, a bar showing the same page
    as Blizzard's leaves its keys on Blizzard's commands, so the hidden
    native button casts. A vehicle page takes the keys back.
  - Lock Action Bars locks EverBars' buttons.
- **Blizzard's bars** were hidden under a hidden parent, and their buttons'
  events were turned off. **Getting them back needed a reload.**
- **XP, reputation and honor bars:** EverBars' own, above the action bars or
  along EverPanel's edge. They had:
  - text, formats, rested XP, XP from completed quests, a flash on level-up;
  - watching the faction you last gained reputation with;
  - an honor bar at max level only;
  - tooltips.
- **Micro menu and bag bar:**
  - Blizzard's, skinned flat as square buttons, or drawn as game icons;
  - a backdrop, sizes and spacing;
  - free bag slots on the backpack;
  - optional placement with EverSuit.

### What EverSuit learned (keep the fix, not the bug)

From its audit, and from its own changelog:

- **Late pet and stance bars:** a pet summoned after login kept Blizzard's
  placement. Utility bars are watched from the first layout, and `UNIT_PET`
  queues a layout. The stance bar is sized to the class's forms
  (`GetNumShapeshiftForms`, when readable).
- **Performance:**
  - XP, rest and form events restyled about 116 buttons. Layout-only
    refreshes now move frames without restyling.
  - The fade timer rebuilt its frame lists every tick and never slept. Frames
    are cached, hover wakes the driver, and it sleeps when fades settle.
- **Skin:**
  - the flat skin hid the equipped-item border, so the flat border turns
    green instead;
  - unbound buttons showed the range dot as a hotkey; it is hidden.
- **Hotkeys:**
  - abbreviations come from the client's localized key names;
  - stacked modifiers (`c-s-1`), numpad, wheel and navigation keys are
    covered;
  - plain-text replacement, longest first.
- **API:** `C_ActionBar.IsUsableAction` before the global, and
  `ACTION_RANGE_CHECK_UPDATE` when the range callback is missing.
- **Fading changes alpha only:** buttons stay clickable and bound, and it
  works in combat. A secure show condition for fading was not adopted,
  because it would make visibility protected.
- **Blizzard's divider pools** on the main bar follow Hide bar art, through
  refreshes in combat.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| Bartender4 | Its own LibActionButton buttons; per-bar paging, visibility and fading; status tracking bar; a "WoW: Forever" preset of defaults | The model for EverBars 0.4.1. Its listing says hold to cast "is not currently available for addons". No Forever release: players on WoWAce ask for one (September 2026). |
| Dominos | Movable bars with fading and show conditions. Older versions reused Blizzard's buttons; the current ones use their own. For Midnight it went back to reusing Blizzard's pet buttons. | Its notes say press and hold casting stopped working because fully custom buttons cannot do it, an API limit. |
| HoldToCastFix (ElvUI, Dominos) | Redirects the bindings back to Blizzard's hidden native buttons | The same hand-off EverBars built. The pages it can't fix are listed. |
| ElvUI action bars | LibActionButton, suite skin, fading, equipped border, cooldown desaturation | EverBars' source for the key table, the equipped border and desaturation. |
| Masque | Button skins | Optional (D3). |

### Research (2026-12-13)

- **No action bar addon is confirmed on Forever.** Bartender4 and Dominos
  have no Forever release in the results; players ask for Bartender on
  Forever because Blizzard's bars are limited.
- **Press and hold casting needs Blizzard's own buttons.** The client
  repeats a held key only for the binding commands that reach Blizzard's
  action buttons. Bartender4 doesn't have it. Dominos lost it when it moved
  to its own buttons, and the HoldToCastFix add-ons hand the keys back to
  Blizzard's buttons to restore it.
- **Restricted values:** on Forever, Blizzard's buttons draw their own
  cooldowns, charges and counts, and handle the client's restricted values
  themselves. A custom button has to keep up with each change.

Sources:
[Bartender4 (CurseForge)](https://www.curseforge.com/wow/addons/bartender4),
[Bartender4 comments (WoWAce)](https://wowace.com/projects/bartender4?page=3),
[Dominos (CurseForge)](https://www.curseforge.com/wow/addons/dominos),
[Dominos HoldToCastFix](https://www.curseforge.com/wow/addons/dominos-holdtocastfix),
[ElvUI HoldToCastFix](https://www.curseforge.com/wow/addons/elvui-holdtocastfix),
[Press and hold casting (Blizzard forums)](https://us.forums.blizzard.com/en/wow/t/press-and-hold-casting/1646343).

## The main decision: whose buttons (question 1)

| | A. Blizzard's buttons on AuroBars' bars (recommended) | B. EverBars 0.4.1: its own buttons | C. Blizzard's bars restyled where they are |
| --- | --- | --- | --- |
| How | Blizzard's action, pet and stance buttons move into AuroBars' secure bar frames, as EverBars already did for pet and stance. Blizzard's bar frames stay alive but hidden. | LibActionButton buttons on AuroBars' bars; Blizzard's bars hidden. | Skin and move Blizzard's bars; Edit Mode keeps the layout. |
| Press and hold casting | Works, always: the keys still reach Blizzard's buttons. | Only on bars whose page matches Blizzard's, through the key hand-off. | Works. |
| Paging, vehicles, possess, forms | Blizzard's own. | Its own drivers, custom paging and modifier pages. | Blizzard's own. |
| Cooldowns, charges, restricted values | Blizzard draws them. | LibActionButton has to keep up with Forever. | Blizzard draws them. |
| Keybindings | Blizzard's, unchanged. Blizzard's Quick Keybind mode works on them. | Redirected to the new buttons; a keybind mode of its own. | Unchanged. |
| Layout | Per bar: count, rows, size, spacing, growth, movers, the Ever layout. | The same. | What Edit Mode allows, and moving Edit Mode frames risks taint. |
| Bars | Blizzard's 1 to 8 (as the client has them), pet, stance, vehicle exit. | Also "Bar 1 page 2" and the four class bars. | Blizzard's. |
| Turning it off | Live, out of combat: the buttons go back to Blizzard's bars. | Needs a reload. | Live. |
| Library | None (D3 as it is). | Adds LibActionButton (changes D3). | None. |

A is what the BuildPlan line means. It keeps EverBars' bar features (layout,
visibility, fading, the Ever layout) and gives up only EverBars' custom
paging and its five extra page bars. Those were the parts that broke press
and hold casting. The risk is in the main bar: Blizzard's code may expect
its buttons inside the main bar while it pages them. Step 1 checks this in
game early (the probe and a short live test). If it fails, B is the
fallback, with its key hand-off.

## Decisions

With A (question 1).

### Keep

- **EverBars' features and defaults** that do not depend on owning the
  buttons:
  - the Ever layout;
  - per-bar layout, scale and opacity, and the flyout direction;
  - visibility rules with custom macro conditions, and hiding in vehicles;
  - per-bar fading with timing, and the micro menu and bag bar fades;
  - empty-button opacity, with every empty button shown while something is
    on the cursor;
  - the flat skin or Masque, the equipped border and the auxiliary buttons'
    skin;
  - range and out-of-power tint, long-cooldown desaturation, the font sizes
    and the cooldown numbers setting;
  - short hotkeys, the hidden unbound dot and macro names;
  - the micro menu and bag bar styling, game-icon micro buttons, and free
    bag slots;
  - Lock Action Bars.
- **Every audit fix** above.
- **AuroUI's rules:**
  - changes to secure frames wait for combat to end (`WhenSafe`);
  - restricted values go through the engine helpers;
  - Blizzard frames are hidden through the Cleaner;
  - nothing is written to a Blizzard frame that cannot be undone.

### Fix

- **Turning AuroBars off is live:** the buttons go back to Blizzard's bars,
  which the Cleaner restores. EverSuit needed a reload.
- **Press and hold casting always works.** The setting becomes a shortcut to
  Blizzard's option, as EverBars had it. The key hand-off is not needed.
- **Positions are layout movers** on the action stack value, so AuroFrames'
  bottom frames follow the bars' height.
- **Fading shares one driver with AuroFrames' fader** if the engine can host
  it, instead of a second polling loop. This is decided while building.
- **One module file per part:**
  - Bars, Buttons, Skin, Hotkeys (the current preview, folded in), Tint;
  - Fade, Menus, Status, Core;
  - on AuroEngine's module contract, with settings and `/auro bars`.

### Add

- **An Action bars area in `/auro probe`:**
  - Blizzard's bar frames and button names, and MultiBar5 to 7;
  - `GetActionBarToggles`, `C_ActionBar`, the hold-to-cast setting;
  - the stance, pet, possess, override and extra action frames, and the
    vehicle and override indexes;
  - the micro menu and bag bar, and the status tracking bars.

### Drop or defer

- **Bar 1 page 2 and the four class bars:** dropped. Blizzard's paging shows
  those pages on bar 1.
- **Custom paging and modifier pages:** dropped with A (question 3).
- **EverBars' own keybind mode:** replaced by Blizzard's Quick Keybind mode
  (question 4).
- **The totem bar:** only if the probe finds Blizzard's multi-cast bar on
  Forever. Shaman totems already show on AuroFrames' player frame (M5d).
- **XP bars along the panel's edge:** wait for AuroPanel (M10), whatever
  question 2 decides.

## Build order

M7 is committed when all parts are done.

1. **Bars:**
   - the module, and the probe area;
   - Blizzard's buttons on AuroBars' secure bars: bars 1 to 8, pet, stance
     and vehicle exit;
   - grid layout, the Ever layout and movers;
   - visibility drivers, and Blizzard's bars hidden and restored live;
   - Edit Mode and combat handling.
   - Rows BAR-05, BAR-06, BAR-13, BAR-14.
2. **Buttons:**
   - the skin or Masque, the equipped border, auxiliary buttons;
   - hotkeys (the preview, folded in), range and power tint, desaturation;
   - fonts, cooldown numbers, empty-button opacity and macro names.
   - Rows BAR-01 to BAR-04, BAR-10, BAR-12.
3. **Fading, menus and the rest:**
   - fading;
   - the micro menu and bag bar, free bag slots;
   - Quick Keybind;
   - the XP, reputation and honor bars, if question 2 says so.
   - Rows BAR-07 to BAR-09, BAR-11.

## Open questions

1. **Answered (2026-12-13): A, Blizzard's buttons on AuroBars' bars.** If
   main-bar paging fails in game, B is the fallback.
2. **Answered (2026-12-13): build the XP, reputation and honor bars in
   M7**, above the bars, with the shared readers in the engine for AuroPanel
   (M10).
3. **Answered (2026-12-13): Blizzard's paging only.** No modifier or custom
   pages.
4. **Answered (2026-12-13): Blizzard's Quick Keybind mode**, opened from
   `/auro bars bind` and AuroBars' page.

## As built (2026-12-13)

AuroBars is rebuilt on AuroEngine's module contract (version 3). It is off
until turned on: `/auro bars enable`, or Use AuroBars on its page. Files:

- `Bars.lua`: Blizzard's action, pet and stance buttons and the vehicle exit
  on AuroBars' `SecureHandlerStateTemplate` bars; each button gets its own
  `actionpage` (bar 1 through a page driver and snippet with Blizzard's
  rules); the grid, the Ever layout, movers, visibility drivers, Edit Mode and
  live restore. Parts that are not button bars join the layout as extras.
- `Buttons.lua`: the flat skin, Blizzard's art or Masque; the equipped
  border, range tint, long-cooldown desaturation, empty-button opacity, the
  hidden range dot, macro names, text sizes, cooldown numbers and the
  auxiliary buttons. Every region is saved before it changes and given back.
- `Hotkeys.lua`: short hotkeys (the earlier preview, folded in).
- `Status.lua`: experience, reputation and honor bars on the engine's
  readers (`AuroEngine/Progress.lua`, ENG-124), with Blizzard's status
  tracking bars parked through a new Cleaner group, `status`.
- `Menus.lua`: Blizzard's micro menu and bag bar in AuroBars' movers, free
  bag slots (Blizzard's option) and Quick Keybind.
- `Fade.lua`: fading per bar, the status bars and the menus.
- `Core.lua`: settings, repair, commands (`enable`, `disable`, `reset`,
  `bind`) and registration.

Step 1 was checked in game on 2026-12-13; steps 2 and 3 are in
[InGameChecks.md](../InGameChecks.md).

Decided while building:

- **Fading has its own driver.** AuroFrames' fader decides by unit frame
  rules (health, casting); bars fade by hover, combat, target and a
  condition. Both are event-driven and sleep when settled.
- **Empty buttons use Blizzard's `showgrid`**, with AuroBars' own bit, so
  Blizzard still decides what shows; 0 % hands empty buttons back to
  Blizzard's hiding.
- **Free bag slots and press and hold casting are shortcuts** to Blizzard's
  own options, not AuroBars' copies.
- **Cooldown desaturation reads the action's cooldown**; when the client
  restricts it (possibly in combat), the icon is left as it is.

Not built, for later:

- flat or game-icon micro buttons (BAR-09 stays Partial);
- the totem bar: the probe found `MultiCastActionBarFrame` on Forever, but
  not whether it works; shaman totems already show on AuroFrames' player
  frame;
- XP bars along AuroPanel's edge (M10).
