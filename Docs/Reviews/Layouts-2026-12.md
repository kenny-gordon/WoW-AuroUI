# Layouts: Aurochs, Blizzard Classic and Blizzard Modern

Decided 2026-12-14. This replaces the old D5, which shipped one layout and no presets.

AuroUI ships three layouts:

| Layout | What it is | Who it is for |
|---|---|---|
| **Aurochs** (default) | An exact copy of your EverSuit Ever layout, as saved in EverSuit's active profile ("Default"). | Everyone, out of the box. |
| **Blizzard Classic** | Blizzard's Classic Edit Mode preset on Forever: unit frames at the top left, Blizzard's bar art. | Players used to the old game's layout. |
| **Blizzard Modern** | Blizzard's Modern Edit Mode preset on Forever: unit frames around the centre, Blizzard's bar art. | Players used to today's default UI. |

Picking a layout moves every AuroUI frame to that layout's place and gives the action bars that layout's look. It's like picking a layout in Edit Mode, but it doesn't depend on Edit Mode.

## What a layout covers

- **Positions** of every frame AuroUI places: unit frames (player, target, target of target, focus, focus target, pet), party, raid, main tanks, bosses, the cast bar, action bars, pet and stance bars, the micro menu, the bag bar, the minimap, chat, the meter, the bags window, the tooltip anchor and the panel.
- **Sizes and arrangement** where the layout defines them: unit frame sizes, bar button size, spacing, rows, and which bars are shown.
- **Bar style**: the flat Ever buttons in Aurochs, Blizzard's button art and bar frame in Classic and Modern.

A layout doesn't change colors, fonts, textures or behavior settings. Those stay in Appearance and each module's own settings.

## How it works

Each layout is **data in AuroUI**, written once. Switching a layout reads nothing back from the screen.

- Each module declares, for every frame it registers with the layout editor, a position for each layout. It also declares any size and arrangement values that layout sets.
- The Layout page in Setup gets a **Layout** choice. Picking one asks for confirmation, then applies that layout to every module in the active profile, at once.
- The choice is saved per profile, so a character or spec can use a different layout.
- After a switch you can still move frames with `/auro unlock`. Your moves stay until you pick a layout again. "Reset positions" returns frames to the active layout's places, not always to Aurochs.
- Existing profiles keep the positions they have, and they're marked as Aurochs.

### How this avoids EverSuit's three failures

1. **EverSuit measured frames it had already hidden.** Its Classic/Modern switched Blizzard's Edit Mode layout, waited, then read the positions of frames it had already hidden, so the numbers were wrong. AuroUI measures nothing: Classic and Modern positions are copied from Blizzard's own preset data (`Blizzard_EditMode/Mainline/EditModePresetLayouts.lua` and `Camelot/EditModePresetLayoutConstants.lua`).
2. **EverSuit moved frames after placing them.** A clean-up pass pushed overlapping frames apart. AuroUI places each frame where its layout says, and nothing moves it afterwards. The layout editor still flags overlaps for you to fix.
3. **EverBars never changed style.** It kept the Ever buttons in every layout. AuroBars changes style with the layout (see below).

## What Blizzard's presets contain on Forever

From Blizzard's source for this client:

- **Classic reuses Modern's action bars, micro menu, bags, minimap, cast bar, status bars and end caps.** On Forever the two differ in unit frames, party and raid, and chat.
- **Action bars, both layouts:**
  - The main bar sits left of the micro menu: its bottom right corner on the micro menu's bottom left, offset (-4.5, -4).
  - Bars 2 and 3 share a row: X offset 22 and 606.
  - Icon size setting 5, padding 2. Bar art shown, with gryphon end caps.
- **Micro menu and bags:** the micro menu sits at the bottom centre (116.5, 6), with the bags to its right.
- **Classic unit frames:** player at the top left (4, -4), target at (250, -4), focus at (500, -240). Party and raid hang from the raid manager. Chat at the bottom left (35, 145).
- **Modern unit frames:** player just left of centre, at (-300, 250) from the bottom. Target just right of centre, at (300, 250).
- **Positions Blizzard computes at runtime:** some frames (party, raid, boss, arena, buffs) have no fixed anchor in the preset. Blizzard's managed containers place them. For these, AuroUI uses the place they end up on a 1920x1080 screen, recorded once in game during this work and checked again on a 16:10 screen.

## Bar style in Classic and Modern

AuroBars already uses Blizzard's own action buttons (decision A in the M7 review), so Blizzard's look is close at hand:

- **Buttons:** in Classic and Modern, AuroBars doesn't apply its flat skin. The buttons keep Blizzard's own textures (icon frame, slot art, highlight, checked state).
- **Bar frame:** AuroBars draws the main bar's frame art, dividers, page arrows and page number, and the two gryphon end caps on its own frames. It uses the client's atlases: `UI-HUD-ActionBar-Frame`, `ui-hud-actionbar-frame-divider`, `ui-hud-actionbar-gryphon-left` and `-right`, and `ui-hud-actionbar-pageuparrow-*`.
- **Taint:** AuroBars never shows or moves Blizzard's own art frames, and never calls Blizzard bar methods (the R1 rule).
- **Sizes:** Blizzard's button size and spacing (icon size 5, padding 2).

**Fallback:** if Blizzard's art can't be drawn cleanly without taint, Classic and Modern hand the action bars back to Blizzard instead. That's the "release to Blizzard" option from the M7 review. The look is exact, but AuroBars' fading and paging options don't apply in those layouts. We decide this during L4, not before.

AuroFrames keeps its flat unit frames in every layout. Players who want Blizzard's own unit frames turn AuroFrames off.

## Assets

**No new graphics are needed.**

- Blizzard's art for Classic and Modern comes from the game client's atlases at runtime. AuroUI must not ship copies of Blizzard art anyway.
- Aurochs uses the Ever fonts and bar textures already in `AuroEngine/Media`.
- Icons come from **Google Material Symbols**, the same way EverSuit did it. AuroEngine already has the setup: SVGs from the official repository, converted to TGA, listed in `Media/Icons/SOURCES.txt` under Apache 2.0. If the layout picker needs icons (one per layout card, for example), they're added there with their source line.

## Aurochs: the EverSuit capture

Aurochs copies the EverSuit profile that every character except one uses: "Default", in `WTF/Account/<account>/SavedVariables/EverCore.lua`.

What it holds (main values; the full capture lands with L2):

| Part | EverSuit value |
|---|---|
| Player / target | 260 x 60 / 260 x 58 |
| Focus | 141 x 44 |
| Target of target, focus target, pet | 115 x 37 |
| Party | LEFT (4, 22) |
| Raid | LEFT (4, 38) |
| Main tanks | LEFT (4, 240) |
| Bosses | TOP (0, -89.5) |
| Cast bar | BOTTOM (0, 272) |
| Action bars | buttons 36, spacing 4, bottom offset 24. Bars 1–3 are rows; bars 4 and 5 are columns; bars 6–8 are off. Pet, stance, totem and vehicle bars are on. |
| Micro menu | BOTTOMRIGHT (-4, 68) |
| Bag bar | BOTTOMRIGHT (-4, 24) |
| Minimap | TOPRIGHT (23.5, 33.5) |
| Chat | BOTTOMLEFT (8, 60), 382 x 140 |
| Meter | TOPLEFT (4, -24), 400 x 172 |
| Bags | RIGHT (-381.5, 92.5) |
| Tooltip | Blizzard's default anchor |
| Panel | bottom |

L2 compares each value with AuroUI's current defaults and records each difference. Where EverSuit's coordinates differ only because of an AuroUI anchor change (for example, measuring from the stack), the visible place on screen must match, not the numbers.

## Build order

This work belongs to fine-tuning (T). It starts after W8, because W8 is editing the same module files.

| # | Step | Touches |
|---|---|---|
| L1 | **Done.** Engine: layouts as data. Positions keyed by layout, plus a profile `layout` value. `Layout:ApplyLayout(name)` and Reset return frames to the active layout. A Layout choice on the Layout page. Tests for both. | AuroEngine Layout.lua, Shared.lua, the Layout page, tests |
| L2 | Aurochs: capture the EverSuit Default profile. Make every module's Aurochs defaults match it on screen. A test checks every registered frame has an Aurochs position. | every module's defaults |
| L3 | Classic and Modern positions from Blizzard's preset data, for every registered frame. Managed-container frames get their recorded places. | every module's layout data |
| L4 | AuroBars Blizzard style: Blizzard's button textures, bar art, end caps and page arrows from client atlases. Decide here between drawing the art and handing the bars back to Blizzard. | AuroBars |
| L5 | Sizes and arrangement per layout: bars shown, rows, button size, unit frame sizes. | AuroBars, AuroFrames |
| L6 | In-game checks, below. | Docs/InGameChecks.md |

## Capturing positions in game (for L2 and L3)

Your EverSuit unit frames sit at EverSuit's stock Ever places, which EverSuit works out at runtime rather than
saving. Blizzard also places party, raid and bosses at runtime. So the reliable source for both is where the
frames actually are on screen, recorded once with `dev/AuroCapture`. It's a development addon that only reads
positions; it never moves anything and is never shipped.

1. Add a junction `AddOns\AuroCapture` to this repo's `dev\AuroCapture` folder, then restart the client.
2. **Aurochs:** with EverSuit on and the AuroUI addons off, on a character that uses the "Default" profile, open
   EverSuit's layout preview with `/ef unlock party` and type `/aurocapture ever-party`. Then `/ef unlock raid` and
   `/aurocapture ever-raid`. The preview shows every frame, with sample party or raid frames, so you don't need a
   group. AuroCapture records each mover by its label.
3. **Classic and Modern:** with EverSuit and AuroUI off, so Blizzard's UI is showing, pick Classic in Edit Mode.
   Open Edit Mode so party, raid and boss previews show, and type `/aurocapture classic`. Do the same with
   Modern (`/aurocapture modern`).
4. `/reload`. The captures are saved in `WTF/Account/<account>/SavedVariables/AuroCapture.lua`, ready for
   L2 and L3.

Each capture records the screen size and UI scale with it. Captures in a different screen shape are kept as
separate labels.

## In-game checks (added to InGameChecks.md with L6)

- On a new profile, AuroUI starts in Aurochs and matches EverSuit side by side. Use screenshots of both at 1920x1080.
- Switch to Classic, then to Modern. Every AuroUI frame moves at once, with no Lua errors. Nothing is left where the previous layout put it.
- Classic and Modern show Blizzard's bar art and gryphons. Paging in combat still works, and `taint.log` stays clean (the R1 checks).
- Compare each layout with Blizzard's own preset, with AuroUI's modules off and Edit Mode set to the same preset. Frames are in the same places.
- Move a frame, `/reload`: it stays put. Reset positions: it returns to the active layout's place.
- Switch profiles and specs: each one keeps its own layout.

## Open questions

None for the user. These are settled in the work itself:

- **L4:** whether Classic and Modern draw Blizzard's bar art or hand the bars back to Blizzard. Drawing the art is the goal; handing back is the fallback.
- **L3:** the recorded places for frames Blizzard positions at runtime.
