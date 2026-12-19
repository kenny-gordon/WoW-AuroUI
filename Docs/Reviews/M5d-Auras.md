# M5d review: auras and class resources

Part of [M5-AuroFrames.md](M5-AuroFrames.md). Compares EverSuit's aura code
(eversuit/0.4.1-beta: `EverCore/Auras.lua` 725 lines, `EverFrames/PlayerAuras.lua`
353, `EverFrames/ClassPower.lua` 214, the class resource half of
`EverFrames/Extras.lua`, and the dispel highlights in `EverFrames/Indicators.lua`)
with comparable addons, then decides what M5d builds.

## Where AuroUI is today

- There are no auras on the frames, and Blizzard's `BuffFrame` and
  `DebuffFrame` are still shown.
- The Cleaner already has a `buffs` group. It "silences" these frames:
  hiding them also unregisters their aura events, which is the fix for the
  "secret number" error in EverSuit 0.4.0.
- `/auro probe` lists the aura APIs (`C_UnitAuras.*`,
  `C_Secrets.ShouldUnitAuraIndexBeSecret`). No combat probe has been saved
  yet: the saved variables hold only the session counter.
- Open parity rows: ENG-122 (aura rows in the engine), FRM-20 (frame auras),
  FRM-21 (player buff and debuff boxes), FRM-22 (class resources) and FRM-29
  (private auras). FRM-28 (dispel highlights) and ENG-90 (dispel colors) are
  partial.

## What EverSuit did

- **Aura rows on each frame**, buffs and then debuffs, under the frame:
  - **Settings:** icon counts, icon size, cooldown sweep, time text, stacks,
    and only my buffs or only my debuffs.
  - **Defaults:**

    | Frame | Buffs | Debuffs | Icon size | Filter |
    | --- | --- | --- | --- | --- |
    | Player | 3 | 3 | 18 | |
    | Target | 8 | 12 | 18 | Only my debuffs |
    | Focus | 8 | 12 | 18 | |
    | Pet, target of target, focus target | 3 | 3 | 12 | |

  - **Debuff borders** take the dispel type's color; untyped debuffs get a
    plain red border.
  - **Hidden auras:** one list of aura names or spell IDs that no row shows.
- **Two drawing paths:**
  - **Client-drawn (`AuraContainer`):** Forever hides aura data from addons in
    combat, so frame rows hand the work to the client. The client reads,
    sorts, times and colors the auras, and keeps them updating mid-fight.
  - **Its own icons:** for the unlocked preview, clients without containers,
    and nameplates, which need aura data for their filters.
- **Player buff and debuff boxes** in place of `BuffFrame` and `DebuffFrame`:
  - **Layout:** two boxes left of the minimap, 222 x 62 each, 6 icons a row.
    By default they match the minimap's size.
  - **Behavior:** sorted by time, name or order applied; growing left or
    right; weapon enchants included; right-click cancels a buff.
  - All of it is drawn by `AuraContainer`.
- **Dispel highlights** on the solo frames (on by default) and the group
  frames: a border in the debuff type's color, optionally only for debuffs
  you can dispel (`HARMFUL|RAID`). In combat the border is the dispel-type
  texture of a one-button `AuraContainer`, so the client draws it.
- **Private aura anchors** (`C_UnitAuras.AddPrivateAuraAnchor`): on group
  cells only by default.
- **Class resources:**
  - Combo points, holy power, chi, soul shards, arcane charges and essence
    as a strip of flat squares on the player frame. Each square is a status
    bar covering one point, so a restricted value still fills the right
    squares.
  - Runes, totems, stagger and the alternate mana bar stayed Blizzard's. They
    were taken out of Blizzard's player frame and stacked under EverSuit's.

### What EverSuit learned (keep the fix, not the bug)

- **Restricted auras.** In combat, Forever refuses addon queries for auras it
  marks secret. EverSuit's answers work and are kept:
  - check `C_Secrets.ShouldUnitAuraIndexBeSecret` first, and skip a secret
    index so a later readable aura takes its slot;
  - time auras with `C_UnitAuras.GetAuraDuration` duration objects;
  - show stack counts with `GetAuraApplicationDisplayCount`;
  - leave in-combat frame rows to `AuraContainer`.
- **Paint client buttons once.** The client can make `AuraContainer` buttons
  forbidden without `IsForbidden` saying so. A later skin repaint, such as
  class and role accents changing on a group or spec change, then raised
  "forbidden object" errors.
- **Containers cannot be destroyed** and their groups cannot be removed. A
  changed filter set builds a new container and keeps the old one for reuse
  ("signatures").
- **Class resources broke the rules the Cleaner now keeps.** To move
  Blizzard's resource bars, EverSuit:
  - wrote fields on Blizzard's frames (`EverFramesHooked`, `frame.unit`);
  - hooked their `SetPoint`, `SetParent` and `SetAlpha`;
  - reparented protected frames, which then had to wait for combat to end
    (`classPending`);
  - and, when it could not move them, kept Blizzard's whole player frame
    visible.
- **Following the minimap by polling.** The player aura boxes checked the
  minimap twice a second on `OnUpdate`, and hooked `Layout.Refresh`.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| Blizzard target frame | Buffs then debuffs below; your own debuffs larger; target of target to the lower right | The layout players know. |
| ElvUI (oUF Auras) | Rows per frame; filter and priority lists; player buffs on `SecureAuraHeaderTemplate` with right-click cancel; own class bars (combo points, runes, stagger, alternate mana) | Own class bars are simpler and safer than moving Blizzard's. |
| Shadowed Unit Frames | Buffs and debuffs per frame, anchored above, below, left or right; "curable only"; own runes and totems | Placement is a per-frame choice. |
| PitBull4 | Aura layouts with filter editors | Powerful but slow to set up. EverSuit's counts plus one hidden list are enough. |
| Cell, Grid2 | Dispel borders and debuff badges on cells | Group work for M5e. |

The aura addons made for Forever (Tempus, and EverSuit's own boxes) all use
`AuraContainer`, because it is the only thing that works in combat.

## Research (2026-12-13)

### Which classes Forever has

- **Classes:** WoW Forever (product `wowf`, client 1.60.1) has the nine
  classic classes: druid, hunter, mage, paladin, priest, rogue, shaman,
  warlock and warrior. There are no death knights, monks, demon hunters or
  evokers. The classes are reworked with new baseline spells and talents.
- **What that means for class resources:**
  - **Combo points:** rogues, and druids in cat form. Forever adds new
    combo point sources, such as Shank and a paladin talent.
  - **Holy power:** paladins have it on Forever. It now raises Holy spells'
    critical healing.
  - **Soul shards** stay bag items, not a power, so there is no bar for them.
  - **Totems:** shamans. The saved data also shows that EverSuit had a totem
    bar for placing totems. That is Blizzard's `MultiCastActionBarFrame`,
    and placing totems belongs to AuroBars (M7). The active totems and
    their timers belong here.
  - **Druid mana while shapeshifted.**
  - **No runes, chi, stagger, essence or empowered casts.** AuroUI builds for
    Forever only (D7), so these are dropped. The empowered-cast code in the
    M5c cast bar stays, because it is detected, not assumed.
- **AnotherHUD,** a Forever unit frame addon:
  - draws its own segmented class resource bar;
  - leaves totems to a separate secure totem bar;
  - draws frame auras with two client `AuraContainer`s.

  That matches the decisions below.

### Right-click cancelling of buffs

- **EverSuit's history:**
  - EverSuit first built its player buffs on `SecureAuraHeaderTemplate`, the
    usual way to keep right-click cancel working in combat (82365dd,
    2026-11-03).
  - The same day, "Fix Forever player aura widget initialization" (b2e6372)
    replaced the header with `AuraContainer` and
    `SetCancelAuraButtons("RightButtonUp")`.
  - EverSuit's README then says right-click cancels a buff or weapon
    enchant "including in combat". No recorded in-game check confirms it.
- **Other Forever addons disagree:**
  - **KstyleUI** (PR #52) and **Elkano's BuffBars 3** (its Forever version)
    say cancelling through `AuraContainer` works, in combat too. Elkano's
    older secure-frame version could cancel only out of combat.
  - **ReskinBlizzardBuffFrame** says addon displays built on `AuraContainer`
    cannot show tooltips or cancel ("the mouse disabled"), so it moves and
    scales Blizzard's own buff frame instead.

  Nobody publishes an in-game test, so this can only be settled in game.
- **The other buff issue EverSuit had:** Blizzard's hidden buff frame
  reported "secret number ... tainted by EverFrames" (a known issue in
  0.4.0). M4a fixed it in the Cleaner: the `buffs` group silences the
  frame's events and gives them back on restore.
- **What KstyleUI also found:**
  - restyling aura buttons must wait until combat ends;
  - a mouseover hook that reaches into child frames can touch aura buttons.

  That agrees with EverSuit's rule to paint each button once.
- **A fallback that always works:** a `/cancelaura` macro.

Sources:
[wowstats.io](https://wowstats.io/guides/wow-forever-races-classes-guide-every-combination-explained),
[warcraftforever.games](https://warcraftforever.games/classes),
[Icy Veins, November 2 notes](https://www.icy-veins.com/wow-forever/news/class-power-and-enemy-hp-increased-in-massive-class-tuning-wow-forever-development-notes-november-2nd/),
[kami-labs podcast summary](https://kami-labs.fr/en/wow-forever/refonte-du-voleur-classes-podcast-wow-forever/),
[AnotherHUD](https://github.com/mxhes/AnotherHUD),
[KstyleUI PR #52](https://github.com/korallis/KstyleUI/pull/52),
[ReskinBlizzardBuffFrame](https://github.com/ericeslinger/ReskinBlizardBuffFrame),
[Elkano's BuffBars](https://www.curseforge.com/wow/addons/elkbuffbars),
[Forever Buffed](https://www.curseforge.com/wow/addons/forever-buffed).

## Decisions

### Keep

- EverSuit's aura feature set and its defaults, as in the table above.
- Both drawing paths: client-drawn `AuraContainer` rows, and AuroUI's own
  icons for the preview and as the fallback.
- The restricted-aura rules listed above, buttons painted once, and reusing
  containers by signature.
- Debuff type borders, dispel highlights on the solo frames (border, on by
  default, all debuffs), and the hidden-aura list.
- Player buff and debuff boxes on `AuraContainer`, with:
  - right-click cancel;
  - weapon enchants;
  - sorting and growth direction;
  - Blizzard's frames silenced through the existing Cleaner `buffs` group.
- Flat squares for point resources, filled the EverSuit way so a restricted
  value still fills correctly.

### Fix

- **Aura rows become an engine builder part** (`UnitFrame:AddPart`, as
  portraits and prediction did in M5b), in `AuroEngine/UnitFrameAuras.lua`
  (D6):
  - options come from the owning module;
  - EverSuit's `UF.Style(owner).auraContainers` lookup by module name goes;
  - the hidden list is passed in by AuroFrames and saved in its profile,
    instead of EverSuit's separate pseudo-module.
- **No polling and no hooks on the engine.** The player boxes:
  - sit on screen-edge anchors (top right) as movable layout entries;
  - follow the minimap through a shared value once AuroMaps (M9) reports
    one.
- **Class resources are AuroUI's own bars** (answered: own bars). Nothing is
  written to, hooked on or reparented from Blizzard's frames. Blizzard's bars
  stay available through Blizzard's player frame (frame type Blizzard or
  Both). For Forever's classes:
  - **Flat squares for point resources:** combo points (rogue, cat druid)
    and holy power (paladin). They are read by power type, and the number of
    squares comes from `UnitPowerMax`. A point power Forever adds later then
    works with no new code.
  - **A thin druid mana bar** under the player frame while shapeshifted.
  - **Totem timers** for shamans: one icon per active totem with its time
    left. Right-click destroys it through a secure button. Placing totems
    stays with AuroBars (M7).
- **Player buffs get a frame type** like the cast bar (AuroUI, Blizzard,
  Both, Hidden), so Blizzard's cancellable buff frame is always one choice
  away. Buttons keep the mouse enabled, set
  `SetCancelAuraButtons("RightButtonUp")`, and are painted once.
- **Plain UI units** for icon and box sizes. EverSuit's suite unit and
  pixel-grid icon maths go.
- **Simple-first settings:**
  - **Each frame's page:** buff count, debuff count, icon size and only my
    debuffs at the top; time text, stacks and sweep under advanced.
  - **Module-wide:** the player boxes and the hidden list.
  - **Dropped:** EverSuit's "text size (0 = automatic)" sliders. Text is
    fitted to the icon.

### Defer or drop

- **Auras inside compact cells, the debuff badge, and the boss debuff in
  the centre:** with the group frames (M5e).
- **Private aura anchors:** built as an engine part now, but used by the
  group cells (M5e). Off on the solo frames, as in EverSuit.
- **Match the minimap size** for the player boxes: with AuroMaps (M9). Until
  then the boxes use EverSuit's sizes.
- **Configurable dispel colors** (ENG-90): fixed Blizzard-style colors now;
  configurable later with the other unit colors.

## Build order

Each part ends with tests, its Parity rows and in-game checks. M5d is
committed when all three are done.

1. **Player buff and debuff boxes first (built 2026-12-13),** so
   right-click cancel can be checked in game before the rest is built on the
   same client buttons:
   - the engine's `AuraContainer` button styling, painted once;
   - Blizzard's frames silenced;
   - sorting, growth, cancel and weapon enchants;
   - movers and the frame type.
   - Row FRM-21.
2. **Frame auras (built 2026-12-13):**
   - the engine aura part, `AuroEngine/UnitFrameAuras.lua`;
   - the Ever defaults, filters and debuff borders;
   - dispel highlights on the solo frames;
   - room in the layout: the frames below make room.
   - Rows ENG-122, FRM-20 and the dispel part of FRM-28. What changed from
     this plan while building is under "Part 2 as built" below.
3. **Class resources (built 2026-12-13):** combo points, holy power, druid
   mana and totem timers. Row FRM-22. See "Part 3 as built" below.

## Part 2 as built (2026-12-13)

- **Rows:** each solo frame has one client container under its detail row.
  Buffs come first, then debuffs, left to right from the frame's left edge,
  with a 1-unit gap. The frame's width decides how many fit a row, as in
  EverSuit.
- **Containers:** each filter set gets its own container, kept for reuse.
  A filter set is the buff and debuff counts plus "only my buffs" and "only
  my debuffs".
- **Buttons:**
  - painted once;
  - debuffs have a type border, red when untyped;
  - the timer sweep is made wherever the client drives one, and the setting
    shows or hides it;
  - stacks and time sit on their own layers.
- **Debuff type border:** one client button per frame whose four 2-pixel
  edges line the frame. Its colors are Blizzard's (magic, curse, disease,
  poison), and untyped debuffs draw none. It shows on friendly units only:
  an enemy's debuffs are your own. "Only debuffs you can dispel" uses
  `HARMFUL|RAID` and falls back to every debuff if the client refuses that.
- **Room for the rows.** Frames still in their default slot move by the
  height of the most rows the settings allow:
  - the pet moves down below the player's rows;
  - the target of target moves down below the target's rows;
  - **the focus lifts by its own rows, and the focus target beside it lifts
    with it.** The answer to question 1 said the focus target moves down.
    But the focus sits above the target, and its rows (three at the default
    8 + 12) would cover the target's cast bar. So the pair lifts instead.

  `auraShift` in the profile remembers the room each frame was given, so a
  later settings change moves it again. A frame moved by hand stays where it
  was put, and Reset gives it the room again.
- **Defaults** follow EverSuit's table above. The debuff type border is on
  for every solo frame, for all debuffs. Time text is off; stacks and the
  sweep are on.
- **Dropped or moved while building:**
  - **The hidden-aura list:** dropped. The client draws the rows and takes
    no list of names to skip. EverSuit's list reached only its own icons,
    which Forever never used for frame rows.
  - **AuroUI's own icons** (the unlocked preview, and clients without
    containers): dropped. Forever has containers (the probe confirms them,
    and AuroUI targets Forever only, D7). A client without them gets no
    frame rows and logs it once. The movers show the frames, and the room
    shows in where the frames below sit.
  - **Private aura anchors:** moved to M5e with the group cells that use
    them. Building them now would be untested code with no user.

## Part 3 as built (2026-12-13)

In `AuroFrames/ClassResources.lua`, on AuroUI's player frame. Everything
fades and hides with that frame.

- **Point strip:** combo points for rogues, and for druids in cat form;
  holy power for paladins.
  - The number of squares comes from `UnitPowerMax`, so a talent that adds a
    point adds a square.
  - Each square is a status bar spanning one point. The power value goes to
    every square as it is, so a restricted value still fills correctly.
  - It is 8 high (4 to 20), above the frame, and clear of the top-edge icons
    (combat, resting, role, state, happiness).
  - Colors are Blizzard's `PowerBarColor` where the client has them.
  - It hides in a vehicle.
- **Druid mana:** a 6-high bar in any form but caster. It sits next to the
  frame, with the combo points above it in cat form. A restricted power
  type keeps the last form.
  - **Change from the plan: it is above the frame, not under it.** Under
    the frame are the detail row and the aura rows (part 2).
- **Totems:** four secure buttons in Blizzard's order (earth, fire, water,
  air), each 22 square (14 to 40).
  - **Display:** the client draws each totem's countdown on its cooldown, so
    a restricted time still shows.
  - **Destroying:** right-click destroys the totem
    (`type2 = destroytotem`). The buttons register both the up and down
    right-click: Forever's secure action handler ignores mouse-up clicks
    while `ActionButtonUseKeyDown` is on, as EverSuit found.
  - **In combat:** secure buttons cannot be shown or hidden then, so they
    stay in place while totems are on, and an empty slot hides only its
    face. Size and on or off changes wait for combat to end.
- **Blizzard's bars are untouched:** nothing is written, hooked or
  reparented. They belong to Blizzard's player frame, which the Cleaner
  parks, and they come back with it (frame type Blizzard or Both).
- **Settings:** under Class resources:
  - on or off;
  - druid mana;
  - shaman totem timers;
  - advanced: the strip's height and the totem icon size.

  Everything is off unless the player frame is AuroUI's.
- **Paladin combo points** (a Forever talent): not shown. A paladin's strip
  is holy power. If the talent's combo points need their own strip, that
  waits for an in-game check.
- `/auro probe` lists the class resource APIs.

## Open questions

1. **Answered (2026-12-13): the target's and focus's auras go below the
   detail row.** The pet, target of target and focus target move down to
   leave room for the most rows the settings allow. Frames moved by hand stay
   where they are.
2. **Answered (2026-12-13): class resources are AuroUI's own bars.**
   Forever's classes, from the research above, decide which bars are built.
3. **Answered (2026-12-13): AuroUI's boxes by default.** They sit at
   EverSuit's spot left of the minimap (top right, 170 in and 30 down,
   debuffs below). The first in-game check is right-clicking a buff in and
   out of combat. If cancelling fails there, the default becomes Blizzard's
   buff frame in a follow-up fix.
4. **Partly answered (2026-12-13): `/auro probe` in combat.** The user ran it
   with an enemy targeted:
   - the player's health, power and absorbs are restricted, but the player's
     maximum health is readable; all of the target's values are restricted;
   - the aura APIs are present;
   - the talent group globals are missing on Forever 1.60. AuroUI's dual
     spec read "nil", so dual spec profiles never switched. The engine now
     falls back to `C_SpecializationInfo` (`GetNumSpecGroups`,
     `GetActiveSpecGroup`, `GetSpecialization`, `GetSpecializationInfo`) and
     also listens to `ACTIVE_PLAYER_SPECIALIZATION_CHANGED` and
     `TRAIT_CONFIG_UPDATED`;
   - `GetSpellInfo` is missing (only `C_Spell`), and so is
     `InterfaceOptions_AddCategory`.

   The probe now also reports the `AuraContainer` template, the aura enums
   and `C_Secrets.ShouldAurasBeSecret`. Running it again, out of and in
   combat, is in the M5d in-game checks.

## EverSuit since 0.4.1 (reviewed 2026-12-13)

EverSuit 0.4.1 is now the tag `0.4.1` (615c967); the `eversuit/0.4.1-beta`
branch is gone. One new commit is on `main`:

- **3f2814f, "Add HoT and DoT prediction overlays".** It estimates heals and
  damage over time from the spell descriptions (English text) and its own
  cast tracking, not from aura values. It is off by default and can share
  estimates with the group. This overturns the M5 review's line that HoT
  prediction is not possible on Forever: an estimate is possible, a reading
  is not.
- **AuroUI's decision:** not in M5d. It belongs with the health overlays
  (FRM-15) or AuroPlates, and needs its own review. Parsing English text
  breaks on other client languages, so a port would need a per-spell table
  instead. It is recorded as FRM-15b.

## HoT and DoT estimates (FRM-15b) review (2026-12-15)

**What EverSuit does (3f2814f).** `EverFrames/HotPrediction.lua` and
`EverCore/DotPrediction.lua` watch your own casts (`UNIT_SPELLCAST_SENT` and
`UNIT_SPELLCAST_SUCCEEDED`) of a fixed list of spells (Rejuvenation,
Regrowth, Renew; Corruption, Immolate, Shadow Word: Pain and others), find
the target by name, and read the amount from the spell description with
English patterns ("X every N sec", "X over N sec"). Ticks are every 3
seconds. Heals show after incoming heals, less heal absorbs; damage shows
on the target and focus as a half-height bar eating back from the health's
end. A 0.25 s `OnUpdate` repaints them, and estimates can be shared with the
group by addon message. Off by default; Forever (16001) only.

**Risks on Forever.**

- **Restricted aura values.** With `C_Secrets.ShouldAurasBeSecret` on, aura
  data (spell id, expiration) can be restricted in combat. A restricted
  value must not be compared or calculated; the estimate cannot be made
  from it, so it shows nothing rather than a guess.
- **Spell text per locale.** Description patterns are English. Other client
  languages give no match or a wrong one (number order, "sec"). Text can
  also be empty until the spell is loaded.
- **Base values only.** The description gives the spell's base amount:
  healing and spell power bonuses, talents, crits, overheal, resists and
  early removal are not counted. It is an estimate, labeled as one.
- **CPU.** Parsing text and scanning auras on every update is costly on
  raid frames. Text must be read once per spell id and cached; repaints
  must be throttled.
- **Cast tracking and sync.** Name-based target lookup is ambiguous (same
  names, pets), and group sync takes unverified numbers from other players.

**AuroUI's decision.** Built in AuroEngine (`UnitFrameEstimates.lua`), off
by default per frame (Your heals over time; Your damage over time on the
target, focus, their targets and bosses):

- Effects come from the frame unit's own auras (`HELPFUL|PLAYER`,
  `HARMFUL|PLAYER`), not cast tracking, so there is no name lookup and no
  fixed spell list. Effects over 60 seconds are ignored.
- A restricted aura, spell id or expiration is skipped; the maximum health
  goes to the bar as it is, as the health prediction does.
- The description is read and parsed once per spell id and cached; an empty
  one is retried three times. Heals need "heal" in the text, damage
  "damage". English clients (enUS, enGB) only; others show nothing and log
  one warning.
- Repaints at most every 0.5 s from one shared driver, and on aura changes
  (marked, read on the next repaint); the driver stops with no frames on.
- No group sharing.
