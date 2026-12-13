# M8: AuroClick (EverClick review)

Review of EverClick in EverSuit 0.4.1 (`git show 0.4.1:EverClick/...`) and
comparable addons, before porting. Parity rows: CLK-01 to CLK-10.

## EverClick 0.4.1

Ten files, about 2,900 lines:

| File | Lines | What it does |
| --- | --- | --- |
| `ClickCast.lua` | 525 | Combo parsing; writes secure attributes on registered unit buttons and restores them |
| `Hover.lua` | 164 | Keyboard and wheel bindings while hovering, and the combat / out-of-combat sets |
| `Integration.lua` | 449 | Frame sources, per-spec sets, the Blizzard Click Casting check, `/eclick check`, warnings |
| `Native.lua` | 148 | Importing Blizzard Click Casting bindings |
| `Tooltip.lua` | 166 | Bindings listed in unit tooltips |
| `Header.lua` | 160 | `ClickCastHeader` for group-header addons, frames made in combat |
| `SpellPicker.lua` | 223 | Spellbook reading and a paged spell list |
| `Presets.lua` | 233 | Class starter bindings, filled as you level |
| `Bindings.lua` | 558 | The binding editor: spell picker, click and key capture, custom actions |
| `Core.lua` | 311 | Settings, commands, frame discovery, module registration |

EverClick did not change after 0.4.1.

### What it does

- **Bindings:** mouse buttons 1 to 5 with Shift, Ctrl and Alt; the wheel;
  keyboard keys (letters, numbers, F-keys, navigation, numpad).
- **Actions:** spell, item, macro (saved or text), target, unit menu, focus,
  assist, nothing. Plain left click is Target and plain right click is the
  unit menu unless changed.
- **Sets:**
  - All units (the fallback);
  - Friendly and Hostile, through Blizzard's secure `helpbutton` /
    `harmbutton` remapping, decided at click time, in combat too;
  - In combat and Out of combat, through a secure state driver
    (`[combat] combat; ooc`) that swaps the attributes.
  - Priority: reaction, then combat state, then All units.
- **Keys and wheel:** a hidden secure proxy button per frame;
  `SecureHandlerWrapScript` on `OnEnter` / `OnLeave` / `OnHide` sets and
  clears override bindings (`SetBindingClick`) while the pointer is over the
  frame.
- **Which frames:**
  - frames registered with EverCore's click-frame registry (EverFrames);
  - Blizzard's unit frames (player, target, focus, pet, party, compact party
    and raid, boss, arena), found by name and through hooks on
    `CompactUnitFrame_SetUnit` and similar;
  - the standard `ClickCastFrames` table (oUF and many addons);
  - `ClickCastHeader`, so group-header addons (oUF, ElvUI, Grid2, Shadowed
    Unit Frames) can register frames made in combat;
  - published Grid2, oUF, ElvUI and Cell frame lists;
  - frames can be excluded by name.
- **Per specialization:** optional separate sets per talent group.
- **Presets:** class starter bindings (healer heals, cleanses, shields,
  resurrection, out-of-combat group buffs, purge on enemies), first learned
  spell in a fallback list wins, matched by name so any rank counts.
  Slots never used fill as you level; a binding you cleared stays cleared.
- **Blizzard Click Casting (`C_ClickBindings`):** its bindings act on every
  secure unit button, so EverClick paused while it had custom bindings.
  Import copies them; Import and clear also resets Blizzard's profile.
- **Feedback:** bindings in unit tooltips (what each click does on that unit
  now); `/eclick check` on a hovered frame shows how Blizzard's secure code
  resolves each binding; chat warnings for unlearned spells and for modified
  Target / Unit menu clicks Blizzard ignores.
- **Commands:** `/eclick bind [friendly:|hostile:|combat:|ooc:]<combo>
  <action> [value]`, `unbind`, `import [clear] [replace]`, `check`.
- **Conflicts:** Clique, Clicked, VuhDo, HealBot, Cell.

### What EverSuit learned (keep the fix, not the bug)

- **Modified Target and Unit menu clicks:** on clients with Blizzard Click
  Casting, `SecureUnitButton_OnClick` reads the type before the help/harm
  remap and drops Target or menu clicks that have no native binding. A
  reaction rule over the default `*type1` target would never cast, so the
  unremapped click gets an empty type and a fallback remap.
- **Nothing is guessed:** unregistered frames are never scanned; click
  timing and registered buttons stay the frame owner's.
- **Attributes are snapshotted** before EverClick writes them, and restored
  on turning off or when a frame is unregistered, after combat.
- **Live test (audit P2):** EverClick reported a Blizzard Click Casting
  conflict and paused. The user's native bindings were never inspected or
  cleared automatically.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| Clique | Binding sets (default, friendly, enemy, out of combat, hovercast and global), `ClickCastFrames` and `ClickCastHeader` (its own standard), a frame denylist, profiles per spec | EverClick's interfaces come from it. 5.0 (June 2026) added a banner when Blizzard's click casting conflicts, and a warning when Target or Show Menu are unbound. It works on Midnight. Its global set binds keys on any mouseover unit, which EverClick never had. |
| Cell | Click casting built into its raid frames, per spec, smart resurrection | Cell's own bindings fight others, so EverClick asked users to clear them. |
| Blizzard Click Casting | Native, per spec, on every secure unit button | Keep it from silently overriding AuroClick, and import from it. |

## AuroUI today

- **ENG-125 is done:** `AuroEngine.ClickFrames`, with `ClickFrameRegistered`
  and `ClickFrameUnregistered`. AuroFrames already registers its solo
  frames, group cells and bosses.
- **ENG-28:** `engine.Specialization` gives the talent group key.
- **Settings pages are declarative** (header, toggle, range, select, text,
  color, button). There is no row type for a binding list or a click
  capture, which EverClick's editor needs (question 1).
- The probe has no click casting area yet.

## Decisions

### Keep

- Every EverClick feature above, with its defaults: All units with
  Friendly, Hostile, In combat and Out of combat sets, keys and wheel on
  hover, per-spec sets (off by default), tooltips, `check`, the commands, the
  Blizzard Click Casting import and pause.
- The secure-only model: attributes and secure snippets, decided by
  Blizzard's code at click time; changes wait for combat to end; nothing
  is written that cannot be undone.
- Every fix above.

### Fix

- **No fields on other addons' or Blizzard's frames:** EverClick wrote
  `frame.EverClickPending`. All state goes in AuroClick's weak tables.
- **Live on and off:** turning AuroClick off restores every attribute,
  removes the hover proxies' bindings and the state drivers.
- **Presets for Forever's nine classes**, with Forever's spell IDs (modern
  classes and their era logic dropped). Checked against the spellbook.
- **The Blizzard Click Casting pause is shown on AuroClick's page**, with
  what conflicts and the import buttons, not only in chat (audit P2).
- **On AuroEngine's contract:** settings, profiles (character profiles,
  Default for new characters), dual spec through `engine.Specialization`,
  `/auro click`, conflicts through the engine's conflict list.
- **One file per part:** Combos, Apply (attributes and sets), Hover,
  Sources (registry, Blizzard, `ClickCastFrames`, `ClickCastHeader`, addon
  lists), Native, Presets, Spells, Tooltip, Editor, Core.

### Add

- **A Click casting area in `/auro probe`:** `C_ClickBindings` and its
  profile size, `SecureHandlerWrapScript`, `SetBindingClick`, the
  registered frame count by source, and whether `ClickCastFrames` /
  `ClickCastHeader` belong to another addon.
- **A warning when Target or Unit menu end up unbound** (Clique 5.0.3).

- **Anywhere** (Clique's global hovercast): keys on any mouseover unit, the
  world included (question 4: built in M8).

### Drop or defer

- **Arena frames:** Forever has no arenas in its current content; the
  discovery names stay, at no cost.

## Build order

M8 is committed when all parts are done.

1. **Engine of AuroClick:**
   - combos, actions, sets and the attribute writer with snapshots;
   - friendly / hostile remapping with the Target and menu fix;
   - combat / out-of-combat state driver;
   - hover keys and wheel;
   - frames from AuroEngine's registry, Blizzard's frames, `ClickCastFrames`,
     `ClickCastHeader` and the addon lists; exclusions;
   - per-spec sets, the Blizzard Click Casting check and import, commands,
     the probe area.
   - Rows CLK-01 to CLK-03, CLK-06 to CLK-10.
2. **Editor and help:**
   - the binding editor (question 1): the list, the spell picker, click and
     key capture, custom actions;
   - presets and Add missing class spells;
   - tooltips, `check` and the warnings.
   - Rows CLK-04, CLK-05.

## Answers (2026-12-13)

1. **The binding editor:** AuroClick's own editor window, opened from its
   page.
2. **Blizzard Click Casting with custom bindings:** pause and offer import,
   as EverClick did.
3. **Which frames:** EverClick's full set.
4. **Global hovercast:** built in M8.

## Questions as asked

1. **The binding editor.** EverClick built its own editor inside the
   settings page. AuroEngine's pages have no row for a list of bindings or
   for capturing a click. Either AuroClick opens its own editor window
   (AuroUI's flat window and widgets) from a button on its page, or the
   engine gets a "custom" row type that modules can fill.
2. **Blizzard Click Casting with custom bindings.** EverClick paused and
   offered import. Alternative: AuroClick works anyway, accepting that
   Blizzard's bindings also fire on every unit button.
3. **Which frames.** EverClick's full set (AuroUI's frames, Blizzard's,
   `ClickCastFrames`, `ClickCastHeader`, Grid2/oUF/ElvUI/Cell lists), or
   AuroUI's frames only.
4. **Global hovercast** (Clique): bind keys that work on any unit under the
   mouse, the world included. New in AuroClick, or later.

## As built

Eleven files in `AuroClick/`, in load order:

| File | What it does |
| --- | --- |
| `Bindings.lua` | Combos, key names, labels, actions, the sets and the binding profile (shared or per talent group), Bind, Unbind, repair |
| `Apply.lua` | The attribute writer with saved originals, the help / harm remap and its fix, the combat state driver, Sync |
| `Hover.lua` | The hover proxy for keys and the wheel; Anywhere on `AuroClickGlobal` |
| `Header.lua` | `ClickCastHeader` (only when no other addon made one), with the In combat bindings as a restricted snippet |
| `Sources.lua` | Frames and their sources, exclusions, Blizzard's frames, `ClickCastFrames`, addon lists |
| `Native.lua` | The Blizzard Click Casting check, pause, plan and import |
| `Spells.lua` | The spellbook reader, the known-spell index and the spell search |
| `Presets.lua` | Forever's nine classes |
| `Tooltip.lua` | Binding lines on unit tooltips |
| `Editor.lua` | The editor window: Bindings and Frames views, the pause banner |
| `Core.lua` | Settings, commands, talent groups, warnings, `check`, registration |

- **Off by default,** as AuroUI's other modules, and `secure`: it turns on
  and off out of combat only, and any change in combat waits for the end
  of combat.
- **One pass for every change:** `Sync` puts every frame's attributes back,
  then writes the current bindings where AuroClick acts. Turning off,
  pausing, a profile switch and a talent group switch all go through it.
- **Anywhere** binds keys and the wheel only; mouse clicks in the world
  stay the game's. A unit frame's own hover keys win while the pointer is
  on it (priority bindings).
- **Presets** use classic spell IDs and match by name, so the highest rank
  is cast; spells a Forever client lacks are skipped.
- **Shared globals:** `AuroClick` (with `RegisterFrame` / `UnregisterFrame`)
  and `ClickCastFrames` (made only when no addon has it).
- **Engine:** the probe's Click casting area (API list, Blizzard's binding
  count, who owns `ClickCastFrames` and `ClickCastHeader`, AuroClick's frames
  by source).
- **Tests:** `dev/tests/click.lua`; `runtime.lua click`.
