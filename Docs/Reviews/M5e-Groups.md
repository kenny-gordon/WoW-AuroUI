# M5e review: group frames

Part of [M5-AuroFrames.md](M5-AuroFrames.md). Compares EverSuit's group
frames (tag 0.4.1: `EverFrames/Groups.lua` 743 lines, `EverFrames/Indicators.lua`
469, the group half of `EverFrames/Settings.lua` and `EverFrames/Options.lua`)
with comparable addons and with what Forever allows, then decides what M5e
builds. The raid tools drawer and group fading are M5f.

## Where AuroUI is today

- **The builder:** the engine unit frame builder (M5a to M5d) draws one unit
  on a `SecureUnitButtonTemplate` button, with:
  - health, power, text and colors that work with restricted values;
  - parts: portrait, detail row, status icons, prediction, aura rows and
    the debuff type border;
  - range fading (`rangeAlpha`) and the tooltip modes.
- **Group frames:** none. Blizzard's party frames, compact raid frames,
  raid manager and boss frames still show. The Cleaner already has their
  groups (`party`, `raid`, `raidManager`, `boss`).
- **Click-casting:** frames register with the click-frame registry
  (ENG-125), so AuroClick can bind them later.
- **Capabilities** (ENG-07, M4b): a module can provide `partyFrames` and
  `raidFrames`; the highest weight owns them, live.
- **Open Parity rows:** FRM-23 to FRM-30, FRM-32; the target highlight and
  badges in FRM-28; FRM-29 (private auras, moved here from M5d).

## What EverSuit did

- **Four grids:** party, raid, main tank and assist, and boss. Each is a
  container with one pre-made secure button per unit token: `player` and
  `party1-4`, `raid1-40`, `boss1-5`, and five buttons for the main tank
  list.
- **Defaults:**

  | Grid | Spot | Cell | Arrangement | Sorting | Power bar |
  | --- | --- | --- | --- | --- | --- |
  | Party (with the player) | top left, 22 in, 16 down | 136 x 40 | one column of 5, growing down | party order | everyone, 4 high |
  | Raid | top left, 22 in, 145 down | 104 x 40, compact | each group a row of 5, rows stacked down | groups together | healers only, 3 high |
  | Main tank and assist | docked above the raid | raid cell size | a row of up to 5 | as the raid lists them | as the raid |
  | Boss | top right, 100 in, 275 down | 160 x 26, portrait | a column, centred | boss order | 3 high, cast bar at the side |

  - **Party and raid:** out-of-range cells at 45 %. Tooltips out of combat
    only. Pets off: party pets beside their owner, raid pets in a band
    after the grid.
  - **Party only:** "show while solo" (off). Everyone's buffs (6 at 16).
  - **Raid only:** your own buffs only, at 14, so heals over time stand out.
  - **Compact raid cells:** auras, private auras and icons inside the cell,
    as Blizzard's raid frames. Off gave stacked rows under each cell.
- **Group highlights:** one border shows the most urgent state: dispel,
  then aggro, then target. Also:
  - a mouseover wash;
  - a dispel wash over the health bar;
  - **own-buff corners:** up to four of your buffs, by spell name, one per
    corner, with a class list of heals over time;
  - **boss debuff:** one large icon in the centre for a boss's debuff;
  - **debuff type badge:** a small square in the debuff's color (off).
- **Details on cells:** raid marker, ready check, summon, phase, leader
  (not on bosses), role icon and private aura anchors.
- **Sorting:** party or raid order, by role, by name, and (raid) groups
  together. Buttons moved between cells out of combat; a roster change in
  combat stayed unsorted until it ended.
- **Main tank list:** filled by Blizzard's `SecureGroupHeaderTemplate`
  (`groupFilter = MAINTANK,MAINASSIST`), in combat too, with a fallback that
  changed members out of combat only.
- **Boss alignment:** bosses sit at the start, centre or end of five slots,
  or spread along them. A secure state handler re-placed them in combat
  from offsets worked out beforehand.
- **Visibility:** state drivers (`[group:raid] show; hide` and so on).
- **The unlocked preview:** sample members (40, 20 or 10 in the raid).

### What EverSuit learned (keep the fix, not the bug)

- **Click handling:** unit buttons use `SecureUnitButtonTemplate` alone.
  `SecureActionButtonTemplate`'s handler ignores mouse-up clicks while
  `ActionButtonUseKeyDown` is on. AuroUI's builder already does this.
- **No buttons made in combat:** every button existed from the start, so a
  roster change in combat never had to create one.
- **The cost of pre-made buttons:** sorting moved buttons between cells, and
  that cannot happen in combat. A player joining mid-fight sat in a spare
  cell, unsorted, until combat ended.
- **Aura reads stop in combat:** own-buff corners, the boss debuff and the
  dispel wash read aura data. Forever hides aura data in combat (the probe:
  `ShouldAurasBeSecret` true), so in a fight they froze or emptied.
- **Docking was fragile:** the docked main tank list wrote a computed screen
  position into its saved settings on every layout pass, so the layout
  editor had something to move.
- **Two cell paths:** compact cells and stacked rows were separate layout
  code.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| Blizzard compact raid frames | Client-sorted groups, auras inside cells, role and dispel indicators | The layout players know; it works in combat. |
| ElvUI (oUF headers) | `SecureGroupHeaderTemplate`, buttons made up front (`startingIndex`), filters per cell | The header model AuroUI planned in M5. |
| Grid2 | Headers; statuses mapped to indicators | Has a Forever build. Its indicator model is powerful but slow to learn. |
| Cell | Headers; raid debuffs, spotlight, raid tools | No Forever build; EverSuit's compact cells and raid tools follow it. |
| KstyleUI (Forever) | Party and raid on `SecureGroupHeaderTemplate`, eight group headers or one sorted header; restricted values straight to the bars | The same plan, merged for Forever 1.60 (November). |
| Forever Orbs | Eight secure group headers, one per raid group | Group headers are in use on Forever. |

## Research (2026-12-13)

- **Secure group headers work on live Forever.**
  - KstyleUI merged party and raid frames on `SecureGroupHeaderTemplate`
    for Forever on 2026-11-07. Every button is made when settings apply,
    out of combat, so a roster change in combat only reassigns units.
  - Forever Orbs uses eight group headers.
  - A wowlua emulator issue describes raid frames on headers on the live
    client (2026-11-18).
- **A taint trap with headers.** An addon that called
  `SecureGroupHeader_Update` or `SecureGroupPetHeader_Update` directly
  tainted the headers' shared sort tables. The next update in combat that
  listed fewer units (a pet or a member gone) then had every `Hide()`
  refused, hundreds of times a frame. The fix reported in game: never call
  the game's update or event functions on a header. Drive it through its
  own attributes (an attribute change re-runs the update in secure code)
  and its `OnShow`.
- **Secure snippets on the beta.** A September beta write-up (build
  1.60.1.69913) says secure snippets failed to compile because the client
  lacked `loadstring_untainted`. That would break header setup snippets,
  state handlers and click-casting. It called this probably a bug. Live
  addons now use headers, but nothing confirms snippets on live, so
  `/auro probe` now tests one ("Secure snippets run"). It also lists
  `SecureGroupPetHeaderTemplate`.
- **Restricted values in group frames.** Health, power and range are
  restricted; frames that do arithmetic on them (Grid2 on the beta) break.
  AuroUI's builder already passes them straight to bars, text and alpha.
- **The probes so far** were both taken in combat, which skips the template
  checks. An out-of-combat probe is needed before building (question 4).

Sources:
[KstyleUI PR #45](https://github.com/korallis/KstyleUI/pull/45),
[wowlua issue #275](https://github.com/DomenikIrrgang/wowlua/issues/275),
[What the WoW Forever beta breaks for addons](https://wowforeverbuilds.com/news/what-the-wow-forever-beta-breaks-for-addons-secret-health-values-dead-secure-sni),
[Forever Orbs](https://www.curseforge.com/wow/addons/forever-orbs),
[Grid2 in WoW Forever](https://wowforeveraddons.com/addons/grid2),
[Cell in WoW Forever](https://wowforeveraddons.com/addons/cell),
[SecureGroupHeaderTemplate](https://warcraft.wiki.gg/wiki/SecureGroupHeaderTemplate).

## Decisions

### Keep

- EverSuit's four grids, their spots, sizes, arrangements and defaults (the
  table above), with Blizzard's font on every cell (as the solo frames).
- Compact raid cells on by default; the main tank list on and docked above
  the raid; boss frames with side cast bars and alignment.
- Party and raid pets (off by default), sorting choices, power bars for
  everyone or healers only, out-of-range opacity, tooltips out of combat on
  party and raid cells.
- The border priority (dispel, then aggro, then target), the mouseover
  wash, the debuff type badge (off), private aura anchors on the cells.
- Capabilities: AuroFrames provides `partyFrames` and `raidFrames`, so
  another group addon can take them over.
- The unlocked preview with sample members.

### Fix

- **Groups on secure group headers** (the M5 decision, now backed by the
  research):
  - The client fills and sorts party, raid, main tank and pets, in combat
    too: `groupBy` and `groupingOrder` for groups and roles, `sortMethod`
    for names, `groupFilter` for the main tank list, and
    `SecureGroupPetHeaderTemplate` for pets.
  - **Buttons:** every button is made out of combat when the header is set
    up (the `startingIndex` trick oUF uses), and the engine builder adopts
    each one. Nothing is created in combat.
  - **No direct updates:** AuroUI never calls `SecureGroupHeader_Update` or
    the header's event handlers. A layout change sets an attribute, and the
    header runs its own update in secure code.
  - **Fallback:** EverSuit's pre-made buttons stay only if the
    out-of-combat probe shows the header template missing. AuroUI targets
    Forever only (D7), so a working header means one path.
- **The builder adopts buttons.** `UnitFrame:Create` makes its own button;
  groups need the same build on a button the header made. The unit can then
  change at any time through the header, and the builder already follows
  the `unit` attribute.
- **One cell, two aura placements.** Compact cells are an option on the
  M5d aura part (rows inside the health bar, debuffs from the left, buffs
  from the right), not a second layout path.
- **Highlights are engine parts.** The target border joins the M5b aggro
  border and the M5d debuff type border, with the priority above. Only the
  client-drawn dispel border works in combat; the dispel wash goes.
- **Docking without writing positions.** The docked main tank list anchors
  to the raid grid. Its mover shows only when it is undocked, so nothing is
  written to its saved spot while docked.
- **Boss alignment:** a secure state handler, as EverSuit's, if the probe
  shows snippets run. Otherwise the bosses keep fixed slots from the top.
- **Plain UI units and edge anchors** for every grid (as M5a).

### Defer or drop

- **Raid tools drawer, Blizzard's raid manager and group fading:** M5f.
  Blizzard's raid manager stays until then.
- **By-spell own-buff corners and the centre boss debuff icon:** dropped
  (question 1). Client-drawn rows of your own buffs and the debuffs take
  their place.
- **Raid layouts per raid size:** dropped (question 3).
- **HoT and DoT estimates:** deferred (question 2, FRM-15b).
- **Density and layout presets:** dropped (D5).
- **"Run alongside healing-frame addons":** dropped; capabilities decide
  who owns the groups.

## Build order

M5e is committed when all parts are done.

1. **Engine (built 2026-12-13):**
   - the builder adopts header-made buttons;
   - the compact aura placement;
   - the target border and the border priority;
   - private aura anchors.

   See "Step 1 as built" below.
2. **Party (built 2026-12-13):**
   - the header, the defaults and the Cleaner hand-off;
   - capabilities, movers and the preview.
   - Rows FRM-23, part of FRM-30.

   See "Step 2 as built" below.
3. **Raid (built 2026-12-13):**
   - compact cells, sorting and groups;
   - power for healers only, range opacity.
   - Rows FRM-24, FRM-30.

   See "Step 3 as built" below.
4. **Main tank list and pets (built 2026-12-13):** docking, the pet header.
   Rows FRM-25, FRM-27. See "Step 4 as built" below.
5. **Boss frames (built 2026-12-13):** side cast bars, alignment, the
   Cleaner. Row FRM-26. See "Step 5 as built" below.
6. **Indicators and text (built 2026-12-13):**
   - the debuff type badge (off by default);
   - fitted text.
   - Rows FRM-28, FRM-29, FRM-32. See "Step 6 as built" below.

## Step 1 as built (2026-12-13)

- **`UnitFrame:Adopt(owner, button, unit, options)`** builds a frame on a
  secure unit button made elsewhere. `UnitFrame:Create` now makes its button
  and adopts it.
  - **A header's button:** it starts with no unit ("none"), and nothing is
    written to its unit attribute. The builder follows the unit the header
    sets and changes, in combat too: its events and aura rows move with it.
  - **`watch = false`:** the header shows and hides the button, so there is
    no unit watching.
- **Core events and parts:** a part that follows an event the frame also
  follows for itself (the target frame and `PLAYER_TARGET_CHANGED`) no
  longer stops the frame's own full update. Frames that do not follow it
  are not updated in full.
- **Auras inside a compact cell** (`auraPlacement = "inside"`): one line
  along the bottom of the health bar, debuffs from the left and buffs from
  the right, each capped to what fits in half the width. It takes no room
  below the cell. Each placement keeps its own containers for reuse.
- **Target border** (`highlightTarget`): white while the unit is your
  target, never on the target frame itself. Aggro (red) comes first, and the
  client-drawn debuff type border draws above both.
- **Private aura anchors** (`privateAuras`, up to 4, and `privateAuraSize`):
  slots centred on the health bar, above its text. The client draws each
  aura there. The anchors are made again when the unit changes and removed
  while the frame is hidden. Blizzard's argument names are used
  (`showCountdownFrame`); EverSuit's differed, so this is in the in-game
  checks.
- **Tests:** a new `cells` suite.

## Step 2 as built (2026-12-13)

- **`AuroFrames/Groups.lua`** holds the group grids (`frames.groups`); the
  party is the first. Its settings sit with the solo frames' (the party is
  one of the frames under **Edit frame**), in `db.units.party` and
  `db.positions.party`, plus growth, spacing, sort, include yourself, show
  while solo, aura placement and private auras.
- **The header:** `AuroFramesPartyHeader` on `SecureGroupHeaderTemplate`
  (inside the container `AuroFramesParty` since step 3),
  with `SecureUnitButtonTemplate` buttons. The first time it is set up (out
  of combat) a negative `startingIndex` makes all five buttons, and the
  builder adopts each with no unit and no unit watching. After that only
  attributes change: point, offsets, sort, groupBy, showPlayer, showSolo.
  The header runs its own update; AuroUI never calls it.
- **Room under each frame:** a column's offsets add each frame's detail
  row and aura rows to the spacing, so the rows never reach the next frame.
  Side by side, only the spacing counts.
- **Visibility:** a state driver (on the container since step 3),
  `[group:raid] hide; show`, so the raid
  grid (step 3) takes over in a raid. Until then Blizzard's raid frames
  stay.
- **Capabilities:** AuroFrames provides `partyFrames` (weight 100). If a
  group addon with a higher weight is on, the party stops and AuroFrames
  lets go of Blizzard's party frames. It comes back when that addon is
  turned off.
- **The Cleaner:** AuroUI's frames hide `PartyFrame` and
  `CompactPartyFrame`; Blizzard, Both and a missing header bring them back.
- **Layout:** a mover the size of a full party, and five sample members
  (plain frames, not the secure cells) while unlocked.
- **Defaults** (EverSuit's): top left, 22 in and 16 down; 136 x 40 with a
  4-high power bar and size 12 text; everyone's buffs (6 at 16) and 3
  debuffs below; role and state icons; aggro, target and mouseover borders;
  the debuff type border for debuffs you can dispel; 2 private auras;
  tooltips out of combat.
- **Tests:** a new `groups` suite. The shared test client now has a
  simplified group header and state drivers.

## Step 3 as built (2026-12-13)

- **Containers:** each grid is now a plain frame at the saved spot
  (`AuroFramesParty`, `AuroFramesRaid`). It holds the visibility driver, and
  its headers sit inside it, held to the corner they grow from. A party
  growing up now holds to the bottom of its box.
  - **Found while building:** a header runs its update only while visible.
    So the container shows while buttons are made, out of combat, and the
    driver then decides. Without this, the starting index trick would make
    no buttons inside a hidden container.
- **The raid while groups stay together** (the default): eight headers
  (`AuroFramesRaidHeader1` to `8`), each with `groupFilter` set to its raid
  group and five buttons.
  - Each group is a row of five and the rows stack down (EverSuit's), or
    each is a column, side by side (**Arrange**).
  - The slots are fixed, so an empty group leaves its row empty, and
    nothing moves in combat.
- **Sorted another way** (raid order, role, name): header 1 takes all eight
  groups. It has 5 per column and 8 columns, with `columnAnchorPoint` and
  `columnSpacing` giving the same rows or columns, and headers 2 to 8 stop.
  Its other 35 buttons are made, out of combat, the first time this is
  chosen; going back to groups puts them to rest.
- **Raid cells** (EverSuit's):
  - 104 x 40, a 3-high power bar for healers only, size 12 text;
  - auras inside the health bar: your own buffs (3) from the right and
    debuffs (3) from the left, at 14;
  - the cell defaults shared with the party (borders, private auras, role
    and state icons, tooltips out of combat). The raid marker sits on the
    top edge.
- **Healers-only power** is an engine option, `powerFilter`, using
  EverSuit's rule:
  - a cell with an assigned role keeps its bar only if it is a healer;
  - without a role, mana users keep it;
  - an unreadable role keeps the bar.

  Otherwise the health bar takes the strip. These are plain bars, so this
  works in combat, and roles are followed through `PLAYER_ROLES_ASSIGNED`.
- **Out of range at 45 %** on party and raid cells, through the builder's
  existing `rangeAlpha` (`UNIT_IN_RANGE_UPDATE`; a restricted range goes to
  `SetAlphaFromBoolean`).
- **The rest as the party:**
  - capability `raidFrames`;
  - the Cleaner parks `CompactRaidFrameContainer`, and Blizzard's raid
    manager stays until M5f;
  - a mover the size of all 40, and a 40-member preview.
- **Tests:** raid sections in the `groups` suite. The test header now knows
  raids, group filters and state drivers.

## Step 4 as built (2026-12-13)

- **The main tank list** is a third grid (`db.units.maintank`). It is
  `AuroFramesMainTank` with one header, `groupFilter =
  MAINTANK,MAINASSIST`, raid units, in a raid only.
  - **Its cells:** EverSuit's raid cells (104 x 40, auras inside, healers'
    power) in a row growing right, with its own settings.
  - **Docked** (on by default): its container is anchored 8 above AuroUI's
    raid grid (**Gap above the raid**), so it moves with the raid, and
    nothing is written to its saved spot, which fixes EverSuit's fragile
    docking. The mover shows only when it is undocked. If the raid frames
    are Blizzard's, it falls back to its own spot (top left, 22 in, 360
    down) and its mover comes back.
  - It is part of the `raidFrames` capability and has no Cleaner group of
    its own: Blizzard's main tanks are inside its raid frames.
- **Pets** (`showPets`, off by default on the party and the raid) use a pet
  header, `SecureGroupPetHeaderTemplate`, inside the same container.
  - **Pet cells** follow EverSuit's pet config: name, health and two
    debuffs inside the bar, the text 2 smaller, no power bar, role, state or
    private auras, and no aggro or target border.
  - **Beside a party column:** 60 % of a cell. Each pet is one owner's step
    apart (the header's offset is the owner's step less the pet's height),
    so it sits beside its owner while everyone has a pet.
    - **The difference from EverSuit:** the pet header lists only pets that
      exist, so a member without a pet moves the rest up. EverSuit paired
      them with pre-made frames, which could not re-sort in combat.
  - **Below a party row, and the raid's band:** the cell's width and half
    its height. The raid's band is rows of five after the grid, or columns
    to the right when each group is a column.
  - **Without the pet template:** the grid still works and pets are logged
    as not shown.
  - The mover and the preview cover the members, not the pets.
- **Tests:** main tank and pet sections in the `groups` suite. The test
  header now knows pet headers and the main tank filter.

## Step 5 as built (2026-12-13)

- **`AuroFrames/Bosses.lua`:** the bosses are the fourth grid
  (`db.units.boss`, container `AuroFramesBoss`).
  - Their units are fixed, so there is no header. Each of
    `AuroFramesBoss1` to `5` is an engine unit frame inside the container,
    with unit watching, so the client shows and hides it, in combat too.
  - There is no capability: no group addon claims bosses.
- **Defaults** (EverSuit's):
  - top right, 100 in and 275 down; 160 x 26, a 3-high power bar, size 11
    text;
  - the portrait on the right, as Blizzard's boss frames;
  - 3 buffs and 3 debuffs at 12 below; tooltips always;
  - no aggro, mouseover or debuff type border, and no private auras.
- **Cast bars:** each boss casts on a bar to its left, as wide as the frame
  and as high as the module's cast bars. **Cast bars beside the bosses**
  turns them off, and so does the module's cast bar switch.
- **Line up:** the line keeps room for five, and the bosses that are up sit
  at its start, centre (the default), end, or spread along it. This works
  along any growth, a row as well as a column.
  - **Out of combat** (and when a boss appears before the pull, or combat
    ends), AuroUI places them from the client's boss units.
  - **In combat**, EverSuit's state handler takes over: a
    `SecureHandlerStateTemplate` with a frame reference for each boss, every
    slot worked out beforehand, and a driver on `[@bossN,exists]`. AuroUI
    makes it only if secure snippets run, checked live out of combat with
    `engine:SecureSnippetsRun()` (the probe's check). Without them, a boss
    appearing in combat keeps the slot set out of combat, which is the line's
    start when none was up. So question 4 no longer blocks this step.
- **The Cleaner** parks Blizzard's boss frames. **Layout:** a mover the
  size of five, and three sample bosses while unlocked, so the alignment
  shows.
- **Tests:** a boss section in the `groups` suite, where snippets run as
  plain Lua so the handler's moves can be followed.

## Step 6 as built (2026-12-13)

- **The debuff type badge** (`dispelBadge`, an engine option; off on the
  party, raid and main tank cells, as EverSuit's):
  - a square at the top right of the health bar in the debuff type's color,
    outlined in black, a quarter of the frame's height (6 to 10);
  - it sits on the same client-drawn button as the debuff type border. The
    client paints both from the same aura, so it works in combat and shows
    the type while the border shows aggro;
  - untyped debuffs and enemies show none, and **Only debuffs you can
    dispel** applies to both;
  - the health number moves left of it;
  - the badge works with the border off. Each set of parts gets its own
    container, as the filters do (containers cannot be rebuilt), and badges
    made earlier follow a size change;
  - not on pets or bosses. The unlocked preview shows one on the second
    sample.
- **Fitted text** (`fitText`, on everywhere, and `minTextSize`, 10, both
  engine options):
  - the text is sized for the health bar with its power strip, the shortest
    it gets, so it never needs refitting in combat;
  - a short bar shrinks it, never below the smallest size. Too short for
    that, the name and value hide rather than shrink further (EverSuit's
    rule) and the log says why;
  - **compact cells:** with auras inside the bar, the name and health take
    the line above them when the smallest size fits there, as Blizzard's
    raid frames. Otherwise they stay centred over the auras (pet cells).
    EverSuit kept one top line in the same way;
  - fitting off gives the asked size, centred;
  - **dropped:** EverSuit's name-over-health stacking on narrow frames (its
    "Fit text on compact frames" toggle, off by default). Names truncate
    instead, and compact cells never stacked in EverSuit either.
- **Settings** (advanced): **Debuff type badge** on the group cells, and
  **Fit text to the frame** and **Smallest text** on every frame.
- **Tests:** fitted text and badge sections in the `cells` suite; defaults,
  preview and repair in `groups`.

## Open questions

1. **Answered (2026-12-13): client-drawn.** Cells show your own buffs
   (`HELPFUL|PLAYER`) and their debuffs through client containers, which
   update in combat. EverSuit's by-spell own-buff corners and the centre
   boss debuff icon go, unless the probe finds a client filter for boss
   auras.
2. **Answered (2026-12-13): HoT and DoT estimates are not in M5e.** They
   stay deferred (FRM-15b) with their own review.
3. **Answered (2026-12-13): one raid layout**, as EverSuit. The unlocked
   preview shows all 40 (EverSuit's 10 and 20 choices are not built).
4. **`/auro probe` out of combat** (still wanted; the steps no longer wait
   for it, since each falls back on its own): the templates
   (`SecureGroupHeaderTemplate`, `SecureGroupPetHeaderTemplate`,
   `SecureHandlerStateTemplate`) and the new "Secure snippets run" line.
