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
- Saved settings keep only what differs from the defaults, so a position saved under older defaults would mix its saved fields with new ones. When a release changes a default position, raise `Layout.DEFAULTS_VERSION` (AuroEngine/Layout.lua): each module's frames then move to the current defaults once per profile, the first time the module registers them, and a returning player is told once in chat. Version 2 is the Aurochs defaults from L2; version 3 stops the focus lifting for its aura rows.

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

**Fallback:** if Blizzard's art can't be drawn cleanly without taint, Classic and Modern hand the action bars back to Blizzard instead. That's the "release to Blizzard" option from the M7 review. The look is exact, but AuroBars' fading and paging options don't apply in those layouts. **Decided in L4: AuroBars draws the art** (see "L4 and L5: what changed, and what is left"). Handing back stays the fallback if `taint.log` shows trouble in game.

**Unit frames (reversed in L4/L5):** AuroFrames used to keep its flat unit frames in every layout. The user has reversed that: in Classic and Modern, the player, target, focus, pet, target of target, focus target and party frames take Blizzard's look on AuroFrames' own frames. Aurochs keeps the flat look exactly.

## Assets

**No new graphics are needed.**

- Blizzard's art for Classic and Modern comes from the game client's atlases at runtime. AuroUI must not ship copies of Blizzard art anyway.
- Aurochs uses the Ever fonts and bar textures already in `AuroEngine/Media`.
- Icons come from **Google Material Symbols**, the same way EverSuit did it. AuroEngine already has the setup: SVGs from the official repository, converted to TGA, listed in `Media/Icons/SOURCES.txt` under Apache 2.0. If the layout picker needs icons (one per layout card, for example), they're added there with their source line.

## Aurochs: the EverSuit capture

Aurochs copies the EverSuit profile that every character except one uses: "Default", in `WTF/Account/<account>/SavedVariables/EverCore.lua`.

Captured on 14 December 2026 with `dev/AuroCapture`, EverSuit unlocked from its Layout page, at 1920x1080 and UI scale 0.711. At that scale one UI unit is one screen pixel. The raw capture is in `dev/AuroCapture/captures/2026-12-14-1080p.lua`. Values are the frame's left and bottom edges from the screen's bottom-left corner, then its size.

| Frame | Left | Bottom | Width x height |
|---|---|---|---|
| Player | 420 | 112 | 260 x 60 |
| Target | 1240 | 114 | 260 x 60 |
| Pet | 420 | 227 | 115 x 37 |
| Target of target | 1385 | 226.5 | 115 x 37 |
| Focus | 1240 | 263.5 | 141 x 44 |
| Focus target | 1385 | 272 | 115 x 37 |
| Player cast bar | 850 | 272 | 220 x 18 |
| Party (5 frames of 140 x 40, 104 apart, top first) | 4 | 303 | 140 x 518 |
| Raid (5-wide grid of 104 x 40, 106 across, 42 down) | 4 | 411 | 528 x 334 |
| Main tanks (104 x 40, 106 apart) | 0 | 829.5 | 528 x 40 |
| Raid tools | 4 | 852 | 56 x 20 |
| Bosses (3 previewed, 160 x 26) | 520 | 924 | 880 x 68 |
| Buffs | 1484 | 1014 | 222 x 62 |
| Debuffs | 1484 | 915 | 222 x 62 |
| Bar 1 | 722 | 68 | 476 x 36 |
| Bar 2 | 722 | 110 | 476 x 36 |
| Bar 3 | 722 | 152 | 476 x 36 |
| Bar 4 | 1880 | 324 | 36 x 476 |
| Bar 5 | 1840 | 324 | 36 x 476 |
| Pet bar | 792 | 230 | 336 x 30 |
| Stance bar | 894 | 194 | 132 x 30 |
| Totem bar | 845 | 190 | 230 x 38 |
| Vehicle exit | 682 | 68 | 36 x 36 |
| Micro menu | 1588 | 112 | 328 x 28 |
| Bag bar | 1708 | 68 | 208 x 28 |
| Minimap | 1718 | 878 | 198 x 198 |
| Chat | 8 | 104 | 380 x 80 |
| Meter | 4 | 990 | 380 x 86 |
| Meter, second window | 4 | 891 | 380 x 86 |
| Bags | 1432 | 68 | 390 x 377 |
| Info panel | 0 | 0 | 1920 x 24 |
| Objective tracker | 1655 | 123 | (Blizzard's) |
| Tooltip anchor | 1661 | 85 | 250 x 150 |

Two things this shows:

- The player and target sit beside the bar stack, 42 and 42 from its sides and level with bar 2, not 12 above it as AuroFrames' comments assume. EverSuit's profile placed them there, so Aurochs does the same.
- The player and target are 260 wide. AuroFrames' defaults (187 and 189) come from EverSuit's first defaults, not this profile. Aurochs takes 260 x 60 for both.
- EverSuit's info panel is on the bottom edge: 24 high, with a 16-high experience strip and a gap of 4. Everything on the bottom edge sits 44 up, which is why EverSuit's bars start at 68 and AuroUI's (panel on top) at 24.

### L2: what changed, and what is left

AuroUI was captured the same way (`/aurocapture auro-default`, a new profile, `/auro unlock`) and compared frame by frame. The defaults now match the table:

- AuroPanel: the bottom edge, 24 high, gap 4, experience strip on at 16. AuroBars' status bars are off by default, so progress shows once.
- AuroBars: bars 1–3, pet and stance land 44 up through the panel's inset. Bars 4 and 5 are 22 up from the middle. The vehicle exit is 36. The bag bar is at 0.6 in the bottom-right corner with the micro menu 12 above it.
- AuroFrames: player and target 260 x 60 beside the bars; pet and target of target above them; focus and focus target above the target (no frame moves for aura rows, which hang below); the cast bar 12 above the stack; buffs and debuffs 12 left of the map at the top; party 140 wide and raid at the left; main tanks on their own spot above the raid; bosses in a centred row at the top, 20 apart, cast bars above them; raid tools at the top left.
- AuroMaps at the top-right corner, 4 in. AuroMeter at the top-left corner, 380 wide, 5 rows. The AuroBags window 98 in from the right.

Still different, for an in-game recapture (`/aurocapture auro-aurochs`) to measure, or for L5:

- Party cells step 76 apart; EverSuit's step 104 (its detail row and two aura rows).
- EverSuit's bag bar is its own 208 x 28 row with the backpack first; AuroBars scales Blizzard's.
- EverSuit has a second meter window; AuroMeter has one.
- EverSuit moves chat (380 x 80 at 8, 104) and the objective tracker (right edge 1915). AuroChat now places chat there (8, 60 above the panel's 44 inset, 380 x 80); no AuroUI module places the objective tracker yet.
- EverSuit's totem bar has no AuroBars counterpart.

L2 compares each value with AuroUI's current defaults and records each difference. Where EverSuit's coordinates differ only because of an AuroUI anchor change (for example, measuring from the stack), the visible place on screen must match, not the numbers.

### L3: what changed, and what is left

Every registered frame now has Classic and Modern positions, taken from the 1080p captures (`classic` and `modern` in `dev/AuroCapture/captures/2026-12-14-1080p.lua`). Each frame keeps the corner Blizzard anchors, so it stays in place at other resolutions. `/auro layout classic` and `/auro layout modern` move every frame there. `/auro layout aurochs` brings back the L2 defaults, which are unchanged.

- AuroEngine: `Layout:ResolveDefault(default, name)` gives a default's position in a layout. Modules that keep their own defaults (AuroBars, the meter's and bags' reset commands) use it, so they agree with the editor.
- AuroBars: Blizzard's fixed spots, the same in both layouts:
  - Bar 1's right edge is on the micro menu, with the bag bar after it.
  - Bars 2 and 3 are on the row above, with the status bars between.
  - Stance and pet bars sit on bar 2. Bars 4 and 5 are columns at the right edge. Bars 6 to 8 are Blizzard's centre rows.
  - The vehicle exit is left of bar 1.
  - These spots don't follow the stack's sizes. A bar keeps Blizzard's anchored edge, and the stack top for AuroFrames is the highest bottom bar.
  - Switching layouts leaves bars unmoved, so Aurochs restacks them.
- AuroFrames:
  - Classic: player and target at the top left, target of target under the target, focus and focus target below them.
  - Modern: player and target either side of the centre above the bars, with the small frames on their outer edges.
  - Party and raid sit at the top left under the raid tools. Main tanks are under the raid, clear of the party column.
  - Buffs and debuffs are at Blizzard's top-right spots. They follow AuroMaps' map only in Aurochs, and the setting's description says so.
- Other modules:
  - AuroMaps: the map is at Blizzard's minimap spot.
  - AuroChat: the window's corner is at Blizzard's first chat window's corner (35, 145).
  - AuroTips: the anchor is at Blizzard's tooltip corner (9 in, 85 up).
  - AuroBags: the window is above the bag bar, left of bars 4 and 5. In Modern it rises above the focus.
  - AuroMeter: Blizzard has no meter, so it goes at the left edge under the party.
- Tests: each module suite switches to Classic, Modern and back, and checks key frames. AuroFrames also checks that no unit frame covers another's health bar at 1920x1080 (since L5; see below).

Still to do:

- Some frames were hidden in the captures (Blizzard places them at runtime), so their places are estimates: the pet frame, the cast bar (centred, 200 up), the pet bar, the vehicle exit, bosses and raid frames. Recapture with Edit Mode open and those frames shown.
- AuroUI's player and target were 260 wide, against Blizzard's 232, so Classic's target sat 26 right and Modern's focus 52 right. **Resolved in L5:** the frames now take Blizzard's sizes in Classic and Modern, and these spots are back to Blizzard's exact spacing.
- Bosses keep Aurochs' top row. Blizzard's column at the right edge needs L5's arrangement.
- No module places the objective tracker. In Classic and Modern it shares the right side with the bags window when both are open.
- AuroPanel has no layout entry. It stays on the bottom edge in every layout, and the bottom frames are lifted by its inset.
- Bar art: done in L4.

### L4 and L5: what changed, and what is left

Classic and Modern are now a reskin, not just new places. Aurochs keeps its flat look exactly, and switching layout restyles at once, with no reload.

- **Engine:** `Layout:GetStyle(name)` returns `"flat"` (Aurochs) or `"blizzard"` (Classic, Modern) for the active layout or a named one. Modules read this one query; none of them checks layout names. A layout switch fires `LayoutPresetChanged`, and AuroBars and AuroFrames restyle on it (after combat).
- **AuroBars (L4):**
  - Buttons: the Flat skin gives way to Blizzard's own button textures. Masque, when chosen and loaded, stays Masque.
  - Bar shape: Blizzard's, whatever the bar settings say. Bars 1 to 3 and 6 to 8 are rows of 12 buttons of 45 with 2 between (bar 1 is 562 x 45); bars 4 and 5 are columns; pet and stance buttons are 30; the vehicle exit is 32. The player's own shape settings stay saved for Aurochs. They are greyed out, with the reason, while Classic or Modern is active.
  - Bar art, on AuroBars' own frames around bar 1, from client atlases: the `UI-HUD-ActionBar-Frame` border, a divider between each pair of buttons, the page arrows and number left of the bar, and the gryphon (Alliance) or wyvern (Horde) end caps (none for neutral characters). The left cap sits at bar 1's left edge, the right cap at the bag bar's right edge (or bar 1's when AuroBars doesn't place the bag bar), as in Blizzard's preset.
  - The page arrows are AuroBars' own secure buttons using Blizzard's secure `actionbar` click type, so they work in combat. AuroBars never shows, moves or calls methods on Blizzard's art frames or bar mixins (R1). Blizzard's main bar, with its art, stays parked.
  - Which bars show stays each player's own toggle in every layout. Blizzard's presets show bars 1 to 3 and the right columns; AuroBars doesn't turn the player's bars on or off when the layout changes.
- **AuroFrames (L5 unit frames):**
  - The engine builder has an art style (`AuroEngine/UnitFrameArt.lua`). In the Blizzard style, AuroFrames lays Blizzard's options over the player's own: the size, the portrait frame atlas, the health and mana bar atlases, a gold name in Blizzard's place, the level in a circle in a difficulty colour (player and target), and the reputation strip behind the target's name.
  - Player: 232 x 100 (`UI-HUD-UnitFrame-Player-PortraitOn`). Target and focus: 232 x 100 (Target art). Pet, target of target and focus target: 120 x 49 (TargetofTarget art). Party: 120 x 53 (Party art). Raid, main tanks, bosses and group pets stay flat.
  - **Focus:** Blizzard's default focus is the small (0.75) frame. AuroFrames draws the full target art for the focus instead, and the focus target sits where the target of target sits beside the target.
  - Secure clicks, auras (below the frame), the cast bar, range fading and the tooltip keep working. The settings the art fixes (size, power height, portrait, health colour, text size and fitting, aura placement, highlights) are greyed out, with the reason, and stay saved for Aurochs.
  - Aurochs brings everything back: the flat surface, the bar textures and backgrounds, the cropped portrait, the text places and colours.
- **Tests:** `dev/tests/layout.lua` checks `GetStyle`. `bars.lua` checks the skin, the shape, the art and the greyed settings in Classic and Modern, and the flat look after Aurochs. `frames.lua` checks sizes, atlases, the portrait, the name and level, the secure attributes, the cast bar and the greyed settings, then the flat restore. `groups.lua` checks the party art and its restore. The overlap test now checks that no frame covers another's health bar: Blizzard's own spacing puts the target of target in the target box's corner (Classic) and overlaps the focus with the target box by 12 (Modern).

Still to do, in game:

- The art geometry (portrait, bar and name rects, the level circle, the reputation strip) and the divider atlas names (`-top`, `-mid`, `-bottom`) come from the Blizzard source, not a screen. Check them against Blizzard's frames side by side.
- The layout editor may flag the overlaps above. They are Blizzard's own spacing; leave them.
- The pet and stance button size (30) is an estimate.
- The micro menu and bag bar keep their scale settings in every layout.
- Bosses in Blizzard's column and the arrangement of the remaining frames (L5 for the other modules).

## Build order

This work belongs to fine-tuning (T). It starts after W8, because W8 is editing the same module files.

| # | Step | Touches |
|---|---|---|
| L1 | **Done.** Engine: layouts as data. Positions keyed by layout, plus a profile `layout` value. `Layout:ApplyLayout(name)` and Reset return frames to the active layout. A Layout choice on the Layout page. Tests for both. | AuroEngine Layout.lua, Shared.lua, the Layout page, tests |
| L2 | Aurochs: capture the EverSuit Default profile. Make every module's Aurochs defaults match it on screen. A test checks every registered frame has an Aurochs position. | every module's defaults |
| L3 | **Done** (see "L3: what changed, and what is left"). Classic and Modern positions from Blizzard's preset data, for every registered frame. Managed-container frames hidden in the capture have estimated places until a recapture. | every module's layout data |
| L4 | **Done** (see "L4 and L5: what changed, and what is left"). AuroBars Blizzard style: Blizzard's button textures, bar shape, bar art, end caps and page arrows from client atlases. Decided: AuroBars draws the art. | AuroBars |
| L5 | Sizes and arrangement per layout: bars shown, rows, button size, unit frame sizes. **Unit frames done** (Blizzard's look and sizes in Classic and Modern); bar sizes and rows done with L4; bosses and the other modules are left. | AuroBars, AuroFrames |
| L6 | In-game checks, below. | Docs/InGameChecks.md |

## Capturing positions in game (for L2 and L3)

Your EverSuit unit frames sit at EverSuit's stock Ever places, which EverSuit works out at runtime rather than
saving. Blizzard also places party, raid and bosses at runtime. So the reliable source for both is where the
frames actually are on screen, recorded once with `dev/AuroCapture`. It's a development addon that only reads
positions; it never moves anything and is never shipped.

1. Add a junction `AddOns\AuroCapture` to this repo's `dev\AuroCapture` folder, then restart the client.
2. **Aurochs:** with EverSuit on and the AuroUI addons off, on a character that uses the "Default" profile, open
   EverSuit's options, pick Layout and click **Unlock all**, then type `/aurocapture ever-unlocked`. Every frame gets a
   labelled mover, and AuroCapture records each mover by its label. For the party and raid cells, also capture
   `/ef unlock party` (`/aurocapture ever-party`) and `/ef unlock raid` (`/aurocapture ever-raid`). A second capture
   with the same label replaces the first, so give each setting its own label.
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
- Classic and Modern show Blizzard's bar art and gryphons, and Blizzard's unit frame look. Paging in combat still works, and `taint.log` stays clean (the R1 checks).
- Compare each layout with Blizzard's own preset, with AuroUI's modules off and Edit Mode set to the same preset. Frames are in the same places.
- Move a frame, `/reload`: it stays put. Reset positions: it returns to the active layout's place.
- Switch profiles and specs: each one keeps its own layout.

## Open questions

None for the user. These are settled in the work itself:

- **L4:** whether Classic and Modern draw Blizzard's bar art or hand the bars back to Blizzard. Settled: they draw it. Handing back stays the fallback if `taint.log` shows trouble.
- **L3:** the recorded places for frames Blizzard positions at runtime.
