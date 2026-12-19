# EverSuit parity review, December 2026

A module-by-module comparison of AuroUI (main at `6ff7fee`, 2026-12-15) with
the EverSuit installed in the Forever AddOns folder: 0.4.1 plus one later
commit, `3f2814f` ("Add HoT and DoT prediction overlays").

[Parity.md](../Parity.md) is the feature checklist. Every row there has an ID
and a status. This review checks that list against the code as it stands now,
and against every setting each EverSuit module offers. It does three things:

- It corrects rows that went stale (listed under [Parity.md changes](#paritymd-changes)).
- It adds the EverSuit features the checklist never listed.
- It ranks what is left.

How menus are organised is covered in [Menus-Review-2026-12.md](Menus-Review-2026-12.md).
Positions, the Classic and Modern layouts and Blizzard's art are covered in
[Layouts-2026-12.md](Layouts-2026-12.md). This review only links to them.

## Method

1. Every Parity.md row that is not Done was checked against the current code.
   So was every Done row whose note names a later milestone.
2. The settings of each EverSuit module were extracted from its option tables:
   every `toggle`, `range`, `select`, `color`, `text` and `button`. Each was
   matched to an AuroUI setting, a deliberate difference, or nothing.
3. Each gap was checked in the AuroUI code before it was listed. Gaps the
   module reviews had already settled (dropped or deferred, with a reason) are
   not reopened. They are named only so the list is complete.

## Summary

| EverSuit | AuroUI | Lines (Auro / Ever) | Verdict | What is left |
| --- | --- | --- | --- | --- |
| EverCore | AuroEngine | 12,819 / 16,770 | Close | Custom unit colors, readability presets, peer version notices |
| EverFrames | AuroFrames | 3,304 / 4,777 | Close | HoT and DoT estimates, party spacing, a few per-frame toggles |
| EverBars | AuroBars | 2,992 / 3,468 | Gaps | Flat micro buttons, totem bar, per-bar opacity, class-colored experience |
| EverClick | AuroClick | 2,769 / 2,937 | Parity | None. Checked in game. |
| EverPlates | AuroPlates | 1,507 / 1,650 | Gaps | Own aura row with priority highlight, Keep plates on screen (cast target name done since) |
| EverBags | AuroBags | 2,226 / 3,386 | Differs | The bank stays Blizzard's (decided) |
| EverTips | AuroTips | 1,785 / 1,572 | Parity | None |
| EverPanel | AuroPanel | 1,942 / 1,701 | Close | Bars along the panel (`progressEdge`), the zone warning, the strip level-up flash |
| EverMaps | AuroMaps | 2,114 / 1,905 | Parity | In-game check of fabb105 |
| EverChat | AuroChat | 2,302 / 2,429 | Close | Tab text size; short channels (decided against) |
| EverMeter | AuroMeter | 1,786 / 1,981 | Close | Second window |
| EverAlts | AuroAlts | 3,597 / 3,490 | Parity | None |
| EverGuild | AuroGuild | 1,689 / 1,593 | Parity | In-game check (built 2026-12-19) |
| EverFishing | AuroFishing | 449 / 1,098 | Parity | In-game check (built 2026-12-19) |

Lines count each addon's own `.lua` files, without libraries. AuroUI is
smaller mostly because shared code lives in the engine: the unit-frame, aura,
cast-bar and progress builders, the Cleaner, and the settings window.

The verdicts mean:

- **Parity:** every EverSuit feature is present or deliberately replaced.
- **Close:** what is left is small, or already scheduled.
- **Gaps:** a visible EverSuit feature is missing.
- **Differs:** the difference is a recorded decision.

Nothing in AuroUI is checked in game except AuroClick, and the AuroBars layout
rows checked on 2026-12-13. Parity here means parity in the code. The
in-game checks in [InGameChecks.md](../InGameChecks.md) still decide release.

## Module by module

Each section has three parts:

- **Missing:** what EverSuit does that AuroUI doesn't. New rows are marked
  **new** and added to Parity.md.
- **Different on purpose:** a decision already recorded.
- **AuroUI only:** worth keeping in mind when EverSuit users compare.

### AuroEngine (EverCore)

Done since the review:

- **Blizzard UI scale −1% and +1% (ENG-91),** with "Use Blizzard UI scale".
  **Done (P1):** Appearance > Scale.

Missing:

- **Custom unit colors (ENG-90).** EverCore lets you edit reaction (8 levels),
  power, secondary power and dispel colors. AuroPlates has its own editable
  colors; AuroFrames' colors are fixed.
- **Readability presets (ENG-94):** Compact and Comfortable, with a preview.
- **Blizzard shared fonts (ENG-92),** opt-in.
- **Peer version notices (ENG-105) and router receipts (ENG-107).**
- **Layout editor previews (new, ENG-97).** EverCore lets you choose which
  group frames to preview, the raid preview size and the density, and set the
  grid's opacity. AuroUI's previews are fixed: party, a 40-member raid, and 3
  bosses.
- **Module shortcut commands (ENG-11),** such as `/ef` and `/eb`. Still
  undecided. `/auro <module>` covers them.

Different on purpose:

- **Suite scale (new, ENG-96).** EverCore has its own scale: "Scale with
  screen resolution" and "EverSuit scale (%)", from 50% to 200%. EverSuit
  needs it because it measures sizes in physical pixels: without the
  resolution factor, a 4K screen would draw it at half size. AuroUI measures
  sizes in UI units, as Blizzard does, and keeps only borders on physical
  pixels (`Pixel:Px`). So AuroUI already keeps its proportions on any screen,
  and Blizzard's UI scale (ENG-91) sizes AuroUI and Blizzard's interface
  together. What is lost is scaling AuroUI apart from Blizzard's interface.
  That would need every placed frame scaled, and its saved position measured
  in the new scale (`Layout`), for little gain. Not planned unless asked.
- Profiles switch live (ENG-22).
- Only running modules own capabilities (ENG-07).
- The sidebar sorts modules by name instead of by `order` (Menus review).

AuroUI only:

- Three layouts with Blizzard's art in Classic and Modern (L1 to L5).
- Profile export and import.
- Per-module migrations.
- Live reset of one module.
- The Menus review's section paging and two-column pages.

### AuroFrames (EverFrames)

Missing:

- **HoT and DoT estimates (FRM-15b).** This is the one feature EverSuit added
  after 0.4.1. The estimates come from spell text, not readable values, and
  EverSuit shares them with the group. It needs its own review, as M5d says.
- **Party spacing.** AuroUI's party cells step 76 apart; EverSuit's step 104,
  leaving room for its detail row and two aura rows. Tracked in the layouts
  review for an in-game recapture.
- **Class resource placement (new, FRM-36).** EverFrames has "Keep class
  resources with the player frame" and "Class resource position". AuroFrames
  always keeps its own class resources above the player frame. Its combat,
  resting and pet happiness icons already have toggles. Small; add only if
  someone asks.

Different on purpose:

- Class resources are AuroUI's own bars, not Blizzard's moved (FRM-22).
- The centre boss debuff is dropped (FRM-28).
- Names truncate instead of stacking over health (FRM-32).
- Mirror timers are AuroUI's own bars (FRM-35).

AuroUI only:

- Blizzard's art in Classic and Modern (L5).
- An out-of-combat fader that reacts to events instead of polling.
- Main tanks docked to the raid by an anchor.
- Raid tools with secure buttons in combat.

### AuroBars (EverBars)

Missing:

- **Flat or game-icon micro buttons (BAR-09).** AuroBars places and scales
  Blizzard's micro menu and bag bar, but doesn't skin them. EverSuit's bag bar
  is its own 208 x 28 row with the backpack first.
- **Totem bar (new, BAR-15).** EverSuit places the shaman totem bar. AuroBars
  has no counterpart. AuroFrames shows totem timers, but placing totems
  belongs to AuroBars.
- **Per-bar opacity (new, BAR-16).** Each EverBars bar has "Opacity (%)".
  AuroBars has opacity only for empty buttons and for faded bars.
- **Class-colored earned experience (new, BAR-17),** on AuroBars' experience
  bar and AuroPanel's strip.

Different on purpose:

- **Paging (new, BAR-18, Differs).** EverBars has these settings:
  - vehicle, possess and override actions
  - stance and form pages
  - follow the action bar page
  - modifier paging
  - custom paging

  AuroBars lays its look over Blizzard's own bars, so they keep Blizzard's
  paging. A custom paging condition would mean secure state drivers of
  AuroBars' own on Blizzard's buttons. Leave it unless asked.
- "Blue icons when out of power" is always on, as Blizzard's.
- The unbound dot is always hidden.

AuroUI only:

- Bars drawn in Blizzard's style, with gryphons and page arrows, in Classic
  and Modern (L4).
- Masque groups for each bar.

### AuroClick (EverClick)

At parity and checked in game on 2026-12-13. EverClick has three settings,
and AuroClick covers all of them. It adds:

- the binding editor
- the Anywhere set
- importing Blizzard's bindings
- frame management
- `/auro click check`

### AuroPlates (EverPlates)

Missing:

- **An own aura row with a priority highlight (PLT-07).** Blizzard's aura
  display always stays (M13 decision 1). This is the largest visible
  difference on plates.
- **Cast target name (PLT-06).** Not built (M13 decision 3). Built in the
  later gap review: Cast target name, on by default.
- **Keep plates on screen (new, PLT-13).** This is a Blizzard client setting
  that EverPlates exposes. It fits on the Blizzard settings section with the
  others.

Different on purpose:

- There is no display choice. Turning AuroPlates off shows Blizzard's plates
  (PLT-01).

### AuroBags (EverBags)

Every EverBags bag feature is present: window, search, tabs, compression,
tints, junk, sorting and keyring. Slot size, spacing, slots per row and count
size are under Size and layout.

Different on purpose:

- The bank stays Blizzard's tabbed `C_Bank` bank (BAG-09 to BAG-11, M12
  decision 1). This covers EverBags' bank window, moving items to and from the
  bank, and restocking from it.

### AuroTips (EverTips)

At parity. Every EverTips setting has a counterpart. EverTips' outline and
shared-font options are AuroTips' "Text style", which follows Appearance.

AuroUI only:

- Targeted by
- Readable health text when the value is restricted
- `/auro tips find`

### AuroPanel (EverPanel)

Missing:

- **AuroBars' bars along the panel (`progressEdge`, PNL-09).** Deferred with
  the strips hand-off. The Aurochs layout shows progress on the panel's strip
  instead, so the user sees no gap in the default layout.
- **Strip level-up flash and class-colored experience (new, PNL-10).** AuroBars
  flashes its experience bar; AuroPanel's strip doesn't.

Bug:

- **"The zone name is not available."** In `AuroPanel/Readouts.lua`,
  `location`: when `GetMinimapZoneText` returns an empty string (as it can
  while the world loads), the empty string is truthy in Lua, so the
  `GetZoneText` fallback is never tried. `SafeString("")` then gives nil
  and the assert fires: the readout shows Unavailable and logs a warning. The
  fix is to try `GetZoneText` when the first name is empty, and to show an
  empty readout instead of failing when both are. **Fixed:** each name is
  checked on its own, and with neither the last name read stays (`dev/tests/panel.lua`).

### AuroMaps (EverMaps)

At parity since fabb105:

- the real AddonCompartmentFrame, skinned
- buttons placed on the square edge
- the drawer fixes

None of these has been checked in game yet. EverMaps' world map button and
wheel zoom settings don't apply on Forever (M9).

### AuroChat (EverChat)

Missing:

- **Tab text size (new, CHT-10).** EverChat's "Tab text size". AuroChat's
  tabs use the AuroUI font at a fixed size.

Different on purpose:

- **Short channel names (CHT-03).** They would need AddMessage replaced, and
  EverChat itself warns that they "can cause chat errors" (M11 decision 2).
- **Sticky channels (CHT-06).** Writing `ChatTypeInfo` taints the edit box
  (M11 decision 3).
- **Timestamps, class colors and whispers.** EverChat had its own versions;
  AuroChat uses Blizzard's settings on its page (CHT-04).

The other session's handover list named classColors, sticky and timestamps as
missing. They are covered by the last two points above.

### AuroMeter (EverMeter)

Missing:

- **Second window (MTR-01).** Deferred (M14 decision 1). EverMeter's settings:
  "Show a second window", "Second window display", "Second window bars".

Everything else matches, including the threat warning, the sizes and the
report.

### AuroAlts (EverAlts)

At parity. AuroAlts adds:

- experience and rest
- zone and hearthstone
- lockouts
- mail sent to an alt
- a hide or forget action that asks first

### AuroGuild and AuroFishing

First postponed after 1.0 (2026-12-14), then built on 2026-12-19: every
GLD and FSH row is Done. AuroFishing is smaller because the engine owns the
binding and secure helpers; AuroGuild uses the engine's message router and
list. Reviews: [M16-AuroGuild.md](M16-AuroGuild.md),
[M17-AuroFishing.md](M17-AuroFishing.md).

## Ranked work list

Ranked by what a player switching from EverSuit notices first. None of these
blocks the menus work or the layouts work; L6 in-game checks come first.

| # | Work | Rows | Module | Size |
| --- | --- | --- | --- | --- |
| P1 | Blizzard UI scale steps on the Appearance page; suite scale settled as Differs | ENG-91, ENG-96 | Engine | Done |
| P2 | AuroPanel zone readout falls back to `GetZoneText` and never asserts | bug | Panel | Done |
| P3 | Own nameplate aura row with priority highlight | PLT-07 | Plates | Done |
| P4 | Flat micro and bag buttons; EverSuit's bag row | BAR-09 | Bars | Done |
| P5 | Party spacing to EverSuit's 104 in Aurochs | Layouts L2 | Frames | Small, after the in-game recapture |
| P6 | Totem bar placement | BAR-15 | Bars | Done |
| P7 | Custom unit colors (reaction, power, dispel) for AuroFrames | ENG-90 | Engine, Frames | Done |
| P8 | Small settings: per-bar opacity, class-colored experience, strip flash, tab text size, Keep plates on screen | BAR-16, BAR-17, PNL-10, CHT-10, PLT-13 | several | Done |
| P9 | Second meter window | MTR-01 | Meter | Done |
| P10 | HoT and DoT estimates | FRM-15b | Frames, Engine | Done |
| P11 | Readability presets, shared fonts, preview options, version notices | ENG-94, ENG-92, ENG-97, ENG-105, ENG-107 | Engine | Done |

Not planned at first, built on 2026-12-19 when the user asked to finish
everything: BAR-18 (paging), FRM-36 (class resource placement), ENG-11
(shortcut commands) and BAG-09 to BAG-11 (bank). CHT-03 stays Partial: the
fixed chat types' short prefixes would mean writing Blizzard's chat format
strings, which taints the chat frames (reason in Parity.md).

## Parity.md changes

Made with this review:

- **ENG-41:** the sidebar sorts by name; there is no `order` field (Menus
  review).
- **ENG-67:** Differs → Done. Aurochs, Blizzard Classic and Blizzard Modern
  (layouts L1 to L5; D5 reversed).
- **ENG-123:** — → Done. `AuroEngine/CastBar.lua` is the shared cast bar.
  AuroFrames (M5c) and AuroPlates (M13) both use it.
- **FRM-01:** sizes per layout: Aurochs 260 x 60 for the player and target,
  Blizzard's sizes in Classic and Modern.
- **New rows:**
  - ENG-96 suite scale
  - ENG-97 layout editor previews
  - FRM-36 class resource placement
  - BAR-15 totem bar
  - BAR-16 per-bar opacity
  - BAR-17 class-colored experience
  - BAR-18 paging (Differs)
  - PLT-13 Keep plates on screen
  - PNL-10 strip flash and color
  - CHT-10 tab text size
- **Module map:** the EverCore summary names the layouts. A review line links
  here.
