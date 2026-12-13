# M5 review: AuroFrames

Compares EverFrames (eversuit/0.4.1-beta: `EverFrames/*`, about 4,500 lines)
and the EverCore code it stands on (`UnitFrame.lua`, `UnitFrameStatus.lua`,
`UnitFrameHealth.lua`, `Auras.lua`, `CastBar.lua`, about 3,400 lines) with
comparable addons, then decides what M5 builds and in what order.

## Where AuroUI is today

AuroFrames is a 670-line preview, off by default. It has:

- six solo frames (player, target, focus, pet and the two targets of targets)
  on `SecureUnitButtonTemplate`;
- health, power, name, status and raid marker, and a cast bar;
- movers on the engine layout service.

Blizzard's frames stay visible beside it. Parity rows FRM-01, 02, 05, 06, 07,
09, 10 and 34 are done for the preview; everything else is open.

## What EverFrames did

- **Solo frames** at Blizzard's sizes: player 187 x 60, target 189 x 58, focus
  141 x 44, pet and targets of targets 115 x 37. They have a portrait, a detail
  row (level, leader, PvP, group, quest boss), and these frame types:
  - **Ever**, **Blizzard**, **Both** or **Hidden**;
  - a Blizzard fallback when Ever cannot draw.
- **Health and power:**
  - eight number formats, including a custom `[cur] / [max] ([perc]%)`
    template whose values go to the font string as format arguments, so
    restricted values still show;
  - class, dark and gradient colors; the gradient is painted by a client
    color curve when health is restricted;
  - a missing-health color;
  - incoming heals, absorbs and heal absorbs.
- **Status:** offline, dead, ghost and feign death; AFK and DND; tapped grey;
  range fade; combat feedback; threat percent.
  - Icons: combat, resting, role, leader, master looter, ready check, summon,
    resurrection, phase, PvP, hunter pet happiness.
- **Cast bars:**
  - on frames, above or at the side (boss);
  - a standalone player cast bar replacing Blizzard's;
  - mirror timers (breath, fatigue).
- **Auras:**
  - rows on each frame;
  - in combat they are drawn by Blizzard's `AuraContainer`, because Forever
    hides aura data from addons in combat;
  - debuff type borders, only-my-debuffs, private aura anchors;
  - player buff and debuff boxes replacing `BuffFrame` and `DebuffFrame`.
- **Class resources:** Blizzard's bars moved under the player frame, or
  EverSuit's flat segments for point resources.
- **Groups:**
  - party, raid (10, 20, 40), main tank and assist, and boss frames, plus
    party and raid pets;
  - compact raid cells with auras and icons inside, sorting, power bars for
    healers only, range opacity;
  - dispel, aggro and target highlights, a boss debuff in the centre and a
    debuff type badge.
- **Raid tools:** a styled drawer in place of Blizzard's raid manager, with
  markers, world markers, ready and role checks, a pull timer and leave group.
- **Fader:** out-of-combat fading for the player and pet, and optionally the
  groups and the focus frame.

### What EverSuit learned (keep the fix, not the bug)

- **Forever restricts values.** Full health, enemy maximum health and every
  aura are hidden from addons in combat. EverSuit's answers work and are kept:
  - status bars take restricted values directly;
  - text gets restricted values as format arguments;
  - the client paints color curves and draws `AuraContainer`s.
  - HoT values can't be read on Forever. EverSuit 3f2814f (after 0.4.1)
    estimates them from spell text instead; see
    [M5d-Auras.md](M5d-Auras.md#eversuit-since-041-reviewed-2026-12-13).
- **Accent repaint error.** Repainting aura buttons the client created raised
  "forbidden object" errors on group and spec changes. Client-created buttons
  are painted once, when created.
- **The Cleaner.** EverFrames' "secret number" buff frame error came from the
  Cleaner; M4a fixed it in the engine.
- **Presets and density** were EverSuit's most fragile part: Ever, Classic and
  Modern presets, settle priorities, native drift and density. D5 already
  drops them. The Ever positions are the defaults.
- **Positions relative to the screen centre** drift on other screen shapes.
  EverFrames anchored to the bottom edge and followed the action bars' height
  through `BottomStackChanged`.
- **Group sorting** moved pre-made secure buttons between cells out of combat,
  so a roster change in combat stayed unsorted until it ended.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| Shadowed Unit Frames | One frame type per unit, tag-based text, secure group headers | Text tags are flexible; most players never write one. |
| PitBull4 | Layouts plus modules, Lua text | Very flexible and heavy to configure. |
| Z-Perl | Blizzard-like art with many options | Closest to "replace Blizzard, keep its feel". |
| ElvUI | oUF frames, tags, smart fade, compact raid | Its defaults and fader are the model EverSuit followed. |
| Grid2 | Statuses mapped to indicators | Powerful, but its indicator model takes a long time to learn. |
| Cell | Compact cells, raid tools, debuff badges, spotlight | EverSuit's compact cells and raid tools follow it. |
| VuhDo | Healer-first: HoT icons, bouquets, click-casting | HoT tracking needs readable auras, which Forever hides in combat. |

The frame addons that use `SecureGroupHeaderTemplate` (SUF, ElvUI via oUF,
Grid2, Cell) let the client sort and fill the group, in combat too. oUF
creates every child button out of combat (`startingIndex`) so nothing is
created mid-fight.

## Decisions

### Keep

- EverFrames' feature set, Blizzard sizes and Ever defaults, as listed above,
  including the restricted-value techniques and client-drawn combat auras.
- The fixed indicator slots (detail row, corner icons, centre icon) rather than
  Grid2's indicator mapping, and number formats plus one custom template
  rather than a full tag language.
- **Frame types per frame** (Ever, Blizzard, Both, Hidden) on the M4a Cleaner:
  - Ever hides Blizzard's frame;
  - Both keeps it;
  - Hidden hides both;
  - turning AuroFrames off gives Blizzard's frames back working.
- Capabilities (M4b): AuroFrames provides `partyFrames` and `raidFrames`.

### Fix

- **The builder moves into the engine (D6).** The unit frame builder, cast bar
  and aura rows go into AuroEngine so AuroPlates (M13) reuses them. Each part
  takes its options from the owning module, never by module name. EverCore's
  `UF.Style(owner)` looked modules up by name.
- **Positions keep their screen edge.** Layout entries may name an anchor
  (`BOTTOM`, `TOPLEFT` ...); the offset is saved from that point, so a frame
  near the bottom stays near the bottom on any screen shape. The defaults sit
  on the bottom stack (M4b) instead of fixed numbers.
- **Groups use `SecureGroupHeaderTemplate`** when the client has it: sorting by
  group, role or name and filling run in combat. Child buttons are made out of
  combat (`startingIndex`, as oUF does), so none is created mid-fight.
  EverSuit's pre-made buttons remain the fallback. `/auro probe` already
  reports whether the template exists.
- **Plain UI units.** Sizes are in UI units, like Blizzard's own frames, and
  borders use `Pixel:Px`. EverSuit's resolution-scaled suite unit (deferred
  from M3) is not used: it made every size depend on screen height.
- **One settings page per frame**, simple first. Size, frame type, text and
  health color sit at the top; the rest goes under the advanced toggle.

### Defer or drop

- **Density presets and layout presets:** dropped (D5). Each grid has its own
  size settings.
- **HoT and DoT prediction:** values can't be read on Forever. EverSuit's
  later estimate from spell text is deferred (FRM-15b).
- **Turning AuroFrames on by default** is decided at release (M18). Until then
  it stays opt-in, so testing never surprises a player.

## Build order

Each part ends with tests, its Parity rows and an in-game checklist, and is
committed.

1. **M5a, engine builder and solo frames (done; in-game check pending):**
   - the engine unit frame builder (bars, text, colors, name, status, range,
     vehicle swap, tooltip modes);
   - the six solo frames at Blizzard sizes on the Ever layout, with screen-edge
     anchors;
   - frame types (Ever, Blizzard, Both, Hidden) through the Cleaner;
   - health and power formats and custom template, health colors and the
     missing-health color, name length;
   - the out-of-combat fader.
   - Rows FRM-01 to 05, 10 to 13, 18, 19, 31.
2. **M5b, details (done; in-game check pending):**
   - portraits and combat feedback;
   - the detail row, status icons, role icons and threat;
   - health prediction (heals, absorbs, heal absorbs);
   - solo highlights (aggro and mouseover; dispel highlights need auras, M5d).
   - Rows FRM-14 to 17, part of 28.
3. **M5c, cast bars (done; in-game check pending):**
   - the engine cast bar: empowered stages, "Interrupted" feedback;
   - the standalone player cast bar replacing Blizzard's;
   - mirror timers: AuroUI's own bars, with Blizzard's parked by the
     Cleaner. EverSuit restyled Blizzard's bars in place, and that could
     not be undone when the module turned off.
   - Rows FRM-07, 08, 35.
4. **M5d, auras (done; in-game check pending)** (review:
   [M5d-Auras.md](M5d-Auras.md)):
   - the engine aura rows and the `AuraContainer` path in combat;
   - debuff type borders and filters;
   - player buff and debuff boxes;
   - class resources.
   - Rows FRM-20, 21, 22. Private aura anchors (FRM-29) moved to M5e.
5. **M5e, groups (done; in-game check pending)** (review:
   [M5e-Groups.md](M5e-Groups.md)):
   - party, raid, main tank and boss frames, and pets;
   - private aura anchors on the group cells (FRM-29, moved from M5d);
   - compact cells, sorting, power filter, range opacity;
   - highlights, debuff badge, fitted text (the centre boss debuff was
     dropped).
   - Rows FRM-23 to 30, 32.
6. **M5f, raid tools (done; in-game check pending)** (review:
   [M5f-RaidTools.md](M5f-RaidTools.md)): the drawer, and group fading.
   Rows FRM-33, FRM-18.

## Open questions

1. **Unit frame text style: answered (2026-12-12).** The default is
   **Blizzard's font**: Friz Quadrata with Blizzard's soft shadow and no
   outline, as the preview shows. EverSuit used Inter outlined, which you
   disliked in M3b. AuroFrames gets a **Text style** setting with Blizzard's
   font, Inter with shadow, Inter outlined, and Follow Appearance, so the
   other looks stay available. Bar textures and colors still follow
   Appearance.
2. **`/auro probe` on Forever**, in combat with an enemy targeted, before M5d
   and M5e. It confirms which values are restricted and whether
   `SecureGroupHeaderTemplate` is available. M5a to M5c do not wait for it.
