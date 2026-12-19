# M13: AuroPlates (EverPlates review)

Review of EverPlates in EverSuit 0.4.1 (`git show 0.4.1:EverPlates/...`, and
`d064d43`, the last threat fix), Forever's own nameplate code
(Gethe/wow-ui-source, branch `forever`: `Blizzard_NamePlates` and
`Blizzard_UnitFrame/Shared/CompactUnitFrame.lua`) and comparable addons,
before porting. Parity rows: PLT-01 to PLT-12.

The build was asked for directly ("build the AuroPlates module",
2026-12-14), so the open points below are decided here rather than asked;
each decision says why, and can be changed.

## EverPlates 0.4.1

Three files, about 1,650 lines: `Plate.lua` (the overlay, Blizzard art
suppression, target, size, name-only, level, title, execute, mouseover,
events), `Color.lua` (threat, tapped, class and reaction colors, editable
colors) and `Core.lua` (settings, Blizzard's nameplate CVars, commands).

### What it does

- A flat overlay on every nameplate: health bar, name, health text, border,
  raid marker. Blizzard's art under it goes to alpha 0.
- Colors: player class; tapped grey; role-aware threat (tank: green holding,
  orange changing hands, yellow high threat, red lost, purple when another
  tank or your pet holds it; damage and healers: red when they pull);
  otherwise reaction. Health gradient for NPCs. All colors editable.
- Target: a bright border, a size bonus, other plates faded while you have
  a target; the focus in the accent; a mouseover wash.
- Size per kind: friendly, enemy, elite, boss, player-controlled pets.
  The overlay resizes, never scales, so its 1px border stays sharp.
- Name-only friendly plates and idle enemies (out of combat, not targeted),
  with NPC titles from the tooltip (`<Innkeeper>`).
- Level and classification text (difficulty color, `+` elite, `R` rare,
  `??` boss); a quest marker; an execute line and an execute-range tint.
- An outline on enemies targeting you (damage role).
- Cast bars (its own or Blizzard's) with the cast target's name.
- Auras: Blizzard's (the default) or its own row with priority borders.
- Health prediction through the shared renderer.
- Blizzard's nameplate CVars on its page (stacking, distance, minions...).
- Widget-only plates, soft-interact plates and the personal resource
  display stay Blizzard's.

### What EverSuit learned (keep the fix, not the bug)

- **Encounters hide nameplate threat, health, casts and auras.** Status
  bars take hidden values as they are. Detailed threat on the plate unit is
  hidden, but `UnitThreatSituation` and the same unit read through
  `target` stay readable, so every threat stage keeps its color; the last
  resort is the client drawing the hidden tanking flag
  (`SetVertexColorFromBoolean`).
- **Hidden health** draws the gradient and the execute tint through client
  color curves (`UnitHealthPercent` with a curve), never arithmetic.
- **Pixel borders vanished** on plates Blizzard shrinks with distance: the
  overlay ignores its parent's scale and keeps UIParent's.
- **Duplicate level badges:** Blizzard's `PlayerLevelDiffFrame` and the
  overlay's level both showed.
- **PvP classification** (honor rank art) is Blizzard's to show when it
  applies; the overlay drops its own `+`/`R` suffix then.
- EverPlates wrote fields on Blizzard's frames (`plate.EverFrame`) and
  post-hooked `SetAlpha` on every region it walked, so Blizzard could not
  bring art back. AuroUI writes no fields on Blizzard frames.

## Forever's nameplates (Blizzard's source)

- **The C-side plate and a pooled unit frame.** `C_NamePlate` gives a
  base frame per unit (`GetNamePlateForUnit(unit, issecure())`; forbidden
  plates are not returned to addons). `NamePlateDriverFrame` acquires a
  `NamePlateUnitFrameTemplate` button from a pool for each unit added and
  parents it to the base (`plate.UnitFrame`), releasing it when the unit
  leaves. The same unit frame serves different units over time.
- **Its parts** (`Blizzard_NamePlates.xml`): `HealthBarsContainer.healthBar`
  (with heal prediction, selection border, deselected overlay),
  `CastBarsContainer.castBar`, `WidgetContainer`, `RaidTargetFrame`,
  `ClassificationFrame`, `AurasFrame` (debuffs, buffs, crowd control, loss
  of control), `PlayerLevelDiffFrame`, `SoftTargetFrame`, `LevelFrame`,
  `name`, `selectionHighlight`, the aggro flare textures, and
  `behindCameraIcon`.
- **Blizzard never sets the alpha of the parts AuroPlates replaces.**
  `CompactUnitFrame` sets the alpha of the whole unit frame (range);
  nothing in the nameplate code calls `SetAlpha` on a child. So a part set
  to alpha 0 stays hidden with no hook, and its old alpha can be given back.
  The exception, found while building: the aggro flare textures
  (`aggroHighlightBase`, `aggroHighlightAdditive`) fade in and out with
  alpha animations and are re-anchored by Blizzard's setup, so they cannot
  be faded; they follow Blizzard's threat display setting
  (`nameplateThreatDisplay`, the Progressive bit). `selectionHighlight`
  and `aggroFlash` are reparented to the health bar, so fading
  `HealthBarsContainer` covers them.
- Blizzard's auras anchor to `HealthBarsContainer` and the name, so they
  keep their place while those are at alpha 0.
- The personal plate (`player`) carries the class resource bars.

## Comparable addons

- **Plater, KuiNameplates, Platynator:** their own frame on each plate,
  Blizzard's unit frame hidden; widgets and soft-target icons kept.
  Platynator keeps Blizzard's auras by default on clients that hide aura
  data.

## AuroUI today

- The engine's unit frame helpers (D6): unit and reaction colors, the
  health gradient and its curves, value text that takes hidden values,
  display names, status text, raid markers, health prediction (a part that
  draws on any frame with `frame.auro` geometry), and the cast bar
  (`CastBar:Create/Configure/SetEnabled/SetUnit`, not secure).
- `UnitFrame:Create` makes secure buttons and refuses combat; plates come
  and go in combat, so AuroPlates builds plain frames and uses the helpers,
  not the builder.

## Decisions

### Keep

- The overlay and every behavior above, except as below.
- Every fix above.

### Fix

- **No fields and no hooks on Blizzard's plates.** The overlay is
  AuroPlates' own frame on the plate's base frame, found through weak
  tables. Blizzard's replaced parts go to alpha 0 by `SetAlpha`, their old
  alpha recorded and given back when the unit leaves or AuroPlates turns
  off; Blizzard never writes those alphas, so no hook is needed.
- **Pooled unit frames:** the parts are faded per unit added and restored
  per unit removed, so a unit frame Blizzard hands to a skipped plate
  (personal, widgets-only, soft-interact) is never left faded.

### Decided here (would have been questions)

Confirmed by the user on 2026-12-19: keep these decisions as built.

1. **Auras stay Blizzard's.** Forever hides aura data in combat and
   Blizzard's nameplate list is already client-drawn and curated;
   EverPlates' own row was off by default. The priority highlight goes
   with it. **Reversed later at the user's request:** AuroPlates' own row
   and the priority highlight are an option, with Blizzard's display still
   the default (see As built). (PLT-07 done.)
2. **No display choice.** Turning AuroPlates off gives Blizzard's plates
   back live; EverPlates' Hidden display was the same as Blizzard's
   "show enemy plates" setting, which stays on the page.
3. **The cast target's name was not built in M13.** The December gap review
   added it to the engine's cast bar (`showTarget`); AuroPlates turns it on
   with Cast target name. (PLT-06 done.)
4. **The module is secure** (turning on or off waits for combat), as
   EverPlates was: Blizzard's nameplate CVars cannot change in combat.

### Drop or defer

- The cast target name (decision 3).

## Build order

One step: colors and threat, the overlay and Blizzard's parts, target and
size, name-only and titles, level and quest, execute, the cast bar,
prediction, CVars, settings, tests and docs. Rows PLT-01 to PLT-12.

## As built

- **Files:** `Color.lua` (colors, role, threat and its fallbacks),
  `Native.lua` (finding plates, skipped plates, PvP classification, fading
  and giving back Blizzard's parts), `Plate.lua` (the overlay, its parts,
  updates, attaching and detaching), `Core.lua` (defaults, repair,
  settings, Blizzard's nameplate settings, commands, registration and
  events).
- **Blizzard's parts:** `HealthBarsContainer`, `name`, `LevelFrame` and
  `RaidTargetFrame` always; `PlayerLevelDiffFrame` while AuroPlates shows a
  level; `ClassificationFrame` unless Blizzard shows PvP classification
  art; `CastBarsContainer` unless Blizzard's cast bar is the chosen
  style. Each region's old alpha is recorded once in a weak table and given
  back when its overlay lets it go.
- **One claimant:** a base serves one unit and a unit frame one overlay. A
  unit added on a base or unit frame another unit still holds detaches that
  unit first (giving its parts back), so a late `NAME_PLATE_UNIT_REMOVED`
  never gives back parts a newer plate faded.
- **The aggro flare** stays Blizzard's (see above): a toggle for the bit of
  Blizzard's threat display setting sits with the other nameplate
  settings.
- **Engine:** `UnitFrame:PaintHealthGradient(bar, bg, unit)` and
  `UnitFrame:CurveColor(unit, curve)` (client color curves for hidden
  health; `UpdateColor` uses the first) and
  `UnitFrame:ConfigurePrediction(frame)` (the prediction layout for frames
  the builder does not configure).
- **Events:** unit events are registered once through the module handle
  and routed to the overlay of the unit token; nothing else listens.
  Target and focus changes redo every overlay; the mouseover ticker runs
  only while a highlight shows.
- **Auras (PLT-07, decision 1 reversed):** Aura display chooses
  Blizzard's (the default) or AuroPlates' row above the name, drawn by the
  engine's client `AuraContainer` (`Auras:CreateContainer`,
  `StyleButton`), so the client finds, sorts and times auras in combat and
  AuroPlates reads no aura data. The priority highlight is the client's own
  filters rather than EverPlates' reads of aura fields: debuffs your group
  can dispel (`HARMFUL|RAID`) and buffs you can purge or steal
  (`HELPFUL|RAID_PLAYER_DISPELLABLE`) come first in accent borders, then
  the other debuffs (`|!RAID`) with debuff-type borders. A client that
  refuses the negation gets the groups without it; one that refuses the row
  keeps Blizzard's. Only Blizzard's `DebuffListFrame` and `BuffListFrame`
  fade, only while the row shows (not on name-only plates); crowd control
  and loss of control stay. Containers cannot be destroyed, so each
  overlay keeps one per set of groups and hides the others.
- **Not built:** the display choice (decision 2), the cast target name
  (decision 3), EverPlates' status text on the bar (dead, offline, AFK) and custom
  health text.
- **Tests:** `dev/tests/plates.lua` (overlays and skipped plates, fading
  and giving back with Blizzard's old alpha, colors and every threat
  fallback, target, focus, size, opacity and mouseover, the outline,
  name-only plates and cached titles, level, PvP classification, quest and
  raid markers, execute with readable and hidden health, health text,
  prediction, cast styles, pooled unit frames and reused bases, soft
  interact, Blizzard's nameplate settings in and out of combat, commands,
  repair, profiles, turning off after combat; every Blizzard plate and part
  guarded against field writes) and `runtime.lua plates`. Mutations
  checked: giving back, the skipped plates, the level difference and PvP
  classification rules, the threat fallbacks, off-tank, the manual role,
  the scale pin, the hidden-target fade, idle targets, the title cache, the
  hidden tanking flag, detaching, attaching while off, the base and unit
  frame claims, the mouseover drop and ticker, the execute tint, combat-
  locked settings and the shrink setting. One harmless survivor: the
  record-once guard, which the one-claimant rule makes unreachable.
- **Second review (Copilot CLI):**
  - A target change alone now decides whether a soft-interact plate is
    AuroPlates' (it waited for `PLAYER_SOFT_INTERACT_CHANGED`).
  - A plate with no unit frame yet when its unit is added is tried once
    more on the next frame.
  - A readable tanking flag with a hidden status still picks the tanking
    color.
  - `CurveColor` returns a success flag first, so no possibly restricted
    component is compared.
  - The gradient is painted once per full update.
  - A nameplate setting changed after combat started says nothing changed.
