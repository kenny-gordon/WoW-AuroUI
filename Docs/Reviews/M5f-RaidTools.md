# M5f review: raid tools and group fading

Part of [M5-AuroFrames.md](M5-AuroFrames.md), the last part of AuroFrames.
It compares EverSuit's raid tools and group fading (tag 0.4.1:
`EverFrames/RaidTools.lua`, 491 lines; the group half of the fader in
`EverFrames/Extras.lua`; the raid tools options in `EverFrames/Options.lua`)
with comparable addons and with what Forever allows. Then it decides what
M5f builds. Rows: FRM-33, and the group part of FRM-18.

## Where AuroUI is today

- **Blizzard's raid manager** (`CompactRaidFrameManager`, the tab at the left
  edge) still shows. The Cleaner already has its group (`raidManager`), and
  M4 left its events alone, so it comes back working.
- **The fader** (M5a, `AuroFrames/Fader.lua`) fades the player and pet, and
  optionally the focus, out of combat. It is event-driven, with no timer.
  The groups do not fade yet.
- **Group frames** (M5e): party, raid, main tanks, pets and bosses on secure
  headers. Each cell is an engine unit frame, so `UnitFrame:SetBaseAlpha`
  already sits under its range fading.
- **The probe's "Secure snippets run" line** and `engine:SecureSnippetsRun()`
  (M5e step 5) say whether secure click handlers can run on this client.

## What EverSuit did

### Raid tools

- **A tab and a drawer:** a small "Raid" tab, 56 x 20, that you can move.
  It opens a drawer toward the centre of the screen (down from a tab at the
  top middle). A chevron points the way the drawer opens.
- **In the drawer**, from the top:
  - a header with the group type and its size ("Raid 12/40");
  - Unit / Ground tabs over one grid of markers: the eight raid icons and
    a clear button, in Blizzard's two rows (skull, cross, square, moon /
    triangle, diamond, circle, star, clear);
    - **Unit:** secure `raidtarget` buttons that toggle the icon on your
      target;
    - **Ground:** secure `worldmarker` buttons. Left-click, then click the
      ground; right-click clears that marker. Each icon maps to Blizzard's
      world marker of the same symbol;
  - Ready (ready check), Roles (role poll) and Pull (left-click starts a
    10-second countdown, right-click cancels it). Each button shows only if
    the client has the function behind it;
  - Leave group, and Leave instance group. Each takes two clicks: the first
    arms it for three seconds.
- **In combat:** the markers are secure buttons, and the tab and the
  Unit / Ground switches are secure click handlers, so all of it works in
  combat.
- **Permissions:** markers need lead or assist in a raid (anyone in a
  party); checks and the countdown need lead or assist. Buttons you cannot
  use dim to 35 % and their icons grey out.
- **Show when:** in a group (the default, by a state driver), when you lead
  or assist, or always.
- **Settings:** marker size 22, pull length 10 s, a panel behind the drawer
  (on), fading the tab out of combat (off), and hiding Blizzard's raid
  manager (on). The manager came back when raid tools were turned off.

### Group fading

- **One switch** (`fader.groups`, off): party, raid and main tank frames
  fade out of combat with the player frame's rules (in combat, a target,
  casting, hurt, hovered). Hovering any cell brings the whole grid back.
- **Range fading on top:** members out of range stay dimmed under the
  fader. Offline members never go above half opacity.
- **A timer:** EverSuit polled every 0.2 s while any fading was on.

### What EverSuit learned (keep the fix, not the bug)

- **Blizzard's manager must come back working:** it is hidden, not
  stripped of its events (M4 already does this).
- **The drawer never resizes in combat:** the Leave instance group row is
  always kept, shown or not.
- **The "lead" mode** decides out of combat: a promotion in combat waits
  until combat ends.
- **The timer:** the 0.2 s poll ran the whole fader five times a second.
  AuroUI's fader is event-driven; only hovering needs watching.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| Blizzard's raid manager | A tab at the left edge: markers, world markers, ready check, role poll, countdown, everyone assist, convert to raid, raid frame options | The set players know. |
| ElvUI raid utility | A button at the top of the screen opens a panel: ready check, role check, countdown, everyone assist, markers | A single drawer, as EverSuit's. |
| Forever Unit Frames | A raid tools bar in place of Blizzard's manager: target icons, ready check, role poll, world markers, everyone assist, convert, loot method; its handle folds it in combat too | Forever: a raid manager replacement works, with world markers. |
| Forever Admin Assistant | A marks bar (eight icons, eight world markers: left-click then click the ground, right-click removes), Ready, Set Roles, Pull (right-click cancels); leader and assists only | Forever: world markers are placed with secure buttons, as EverSuit's. |
| Simple Raid Target Icons Forever | A marker ring, a marker bar, a raid tools bar (ready, role check, 10/30/60 s pulls, a break timer, convert, everyone assist) | Forever: "World markers need a group"; marking in a raid needs lead or assist. |

## Research (2026-12-13)

- **World markers work on Forever 1.60.** Forever Admin Assistant and
  Simple Raid Target Icons Forever both place all eight with secure
  buttons: left-click, then click the ground; right-click removes. They
  need a group.
- **Raid target markers:** secure `raidtarget` buttons, in combat too. In a
  raid they need lead or assist.
- **Pull countdowns:** three Forever addons have a pull button with
  right-click to cancel. None says whether it uses Blizzard's countdown
  (`C_PartyInfo.DoCountdown`, which everyone in the group sees) or its own
  timer. AuroUI checks for the function and the probe lists it (question 3).
- **Secure click handlers:** the drawer's tab uses
  `SecureHandlerClickTemplate`, the same snippet path as the boss
  alignment. If snippets do not run, the drawer can still open out of
  combat; in combat it stays as it is.
- **Fading secure frames:** opacity is not protected, so the cells can fade
  and come back in combat.

Sources:
[Forever Unit Frames](https://www.curseforge.com/wow/addons/forever-unit-frames),
[Forever Admin Assistant](https://www.curseforge.com/wow/addons/forever-admin-assistant-ffa),
[Simple Raid Target Icons Forever](https://www.curseforge.com/wow/addons/simple-raid-target-icons-forever),
[Naglet's Toolkit](https://www.curseforge.com/wow/addons/naglets-toolkit).

## Decisions

### Keep

- **The tab and drawer**, and EverSuit's layout, contents, sizes and
  defaults:
  - markers, world markers, Ready, Roles and Pull;
  - two-click Leave group and Leave instance group;
  - shown in a group;
  - Blizzard's manager hidden while the tools are on, and back when they
    are off.
- **Permissions:** dimmed buttons you cannot use, as EverSuit's.
- **Secure markers and a secure tab**, so the tools work in combat.
- **Group fading:** off by default. It covers the party, raid and main tank
  grids (and their pets), and hovering any cell brings back the whole grid.
  Range fading stays under it.

### Fix

- **The tab without snippets:** the tab opens the drawer through a secure
  handler only if `engine:SecureSnippetsRun()` passes. Otherwise a plain
  click opens it out of combat, and in combat it stays open or closed. The
  markers still work.
- **The spot:** a mover in the layout editor (`AuroFrames:raidTools`), as
  every other AuroUI frame, instead of EverSuit's drag-to-move tab. It has
  plain UI units and edge anchors (M5a). The default spot is EverSuit's,
  top left, 24 in and 210 down.
- **Event-driven group fading:** the fader's events, plus `OnEnter` and
  `OnLeave` on the cells, instead of a 0.2 s timer.
- **Permissions follow events** (`GROUP_ROSTER_UPDATE`,
  `PARTY_LEADER_CHANGED`), not hovering.
- **Text:** Blizzard's font, no outline, as the unit frames. EverSuit used
  Inter outlined.

### Defer or drop

- **EverSuit's layout presets** for the tools' spot: dropped (D5).
- **Raid frame options from Blizzard's manager** (show the frames, filters):
  AuroFrames' own settings replace them.

## Build order

M5f is committed when both parts are done.

1. **Raid tools (built 2026-12-13):** the tab, the drawer, markers and
   world markers, checks, pull and leave; permissions; the mover;
   Blizzard's manager through the Cleaner; the probe line for the
   countdown. Row FRM-33.
2. **Group fading (built 2026-12-13):** the party, raid and main tank grids
   on the fader. Row FRM-18.

See "As built" below.

## As built (2026-12-13)

- **`AuroFrames/RaidTools.lua`:** the tab `AuroFramesRaidTools` (56 x 20,
  top left, 24 in and 210 down, a layout mover `AuroFrames:raidTools`) and
  its drawer. The drawer opens toward the screen centre, or down from a tab
  at the top middle, and is laid out out of combat with every row kept, so
  it never resizes in combat.
  - **Markers:** secure `raidtarget` buttons (toggle on your target) and
    `worldmarker` buttons (left-click then the ground; right-click clears),
    in Blizzard's order, each with a clear button.
    - **Found while porting:** EverSuit's world grid gave its clear button
      the type "world", which is no action type, so it did nothing. Here it
      is `worldmarker` with `clear`.
    - Without `PlaceRaidMarker` there is no Ground grid or Unit / Ground
      row.
  - **The tab and Unit / Ground:** secure click handlers when
    `engine:SecureSnippetsRun()` passes, so they work in combat. Otherwise
    they are plain buttons that work out of combat only; the markers still
    work in combat.
  - **Tools:** Ready, Roles, Pull (Blizzard's `C_PartyInfo.DoCountdown`;
    left-click starts the set length, right-click cancels; no button
    without it), then **To raid / To party** and **All assist** for the
    leader (questions 1 to 3), then two-click Leave group and Leave instance
    group (the latter only in an instance group).
  - **Permissions,** by group events and also in combat: markers need lead
    or assist in a raid, world markers a group; checks and pull lead or
    assist; convert the leader; everyone assistant the raid leader. A
    button you cannot use is dimmed to 35 % and does nothing. The layout
    editor lights them all and shows the tab.
  - **Show the tab:** in a group (the default, a state driver, in combat
    too), when you lead or assist (decided out of combat), or always.
  - **Settings:** Raid tools on/off, Show the tab, Pull countdown (3 to 30,
    10 s); advanced: Marker size (16 to 36, 22), Panel behind the drawer,
    Fade the tab out of combat (off), Hide Blizzard's raid manager (on).
  - **Text:** Blizzard's font by default, following AuroFrames' Text style.
  - **The probe:** a Raid tools area lists the countdown, checks, world
    markers, convert, everyone assistant and leave calls, and the templates
    list `SecureHandlerClickTemplate`.
- **Group fading** (`fader.groups`, **Fade party and raid frames out of
  combat**, off): the party, raid and main tank grids, their pets included,
  fade with the player frame's rules. Hovering any cell brings back its
  whole grid (the cells now tell the fader on enter and leave). It sets each
  cell's base opacity, so range fading stays under it. The fader listens
  while either switch is on.
- **Tests:** a new `raidtools` suite, run on a full client and on a bare one
  (no snippets, world markers or countdown); a group fading section in
  `groups`.

## Open questions

1. **Answered (2026-12-13): add both.** **Everyone is assistant** and
   **Convert to raid / party** join the drawer, for the leader only, so it
   covers everything Blizzard's manager does.
2. **Answered (2026-12-13): one length**, as EverSuit's: left-click starts
   it, right-click cancels, and the length is a setting (10 s).
3. **Answered (2026-12-13): hide the Pull button** if the client has no
   `C_PartyInfo.DoCountdown`. A countdown only AuroUI users see would
   mislead the rest of the group. The probe reports it.
4. **Answered (2026-12-13): in a group**, as EverSuit's default. "When you
   lead or assist" and "Always" stay as choices.
