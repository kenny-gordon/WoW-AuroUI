# M17: AuroFishing (EverFishing review)

This review covers, before porting:

- EverFishing in EverSuit 0.4.1 (`Core.lua`, `Data.lua`, `Catches.lua`, `Gear.lua`).
- AuroUI as it stands.

Parity rows: FSH-01 to FSH-05.

The build was asked for directly ("yes build AuroGuild and AuroFishing", 2026-12-19). This reverses the 2026-12-14 postponement. The open points below are decided here rather than asked. Each decision says why, and can be changed.

## EverFishing 0.4.1

Four files, about 1,100 lines:

| File | What it does |
|---|---|
| `Data.lua` | The fishing spell IDs, the pole item class and six lures |
| `Core.lua` | Click-to-cast, auto-lure, auto-loot, louder splash, settings, commands |
| `Catches.lua` | A catch log for the session and in total |
| `Gear.lua` | A one-click swap to fishing gear and back |

### Click-to-cast

- A hidden `SecureActionButtonTemplate` button casts Fishing, or uses a lure on the pole first.
- `GLOBAL_MOUSE_DOWN` and `GLOBAL_MOUSE_UP` watch the chosen mouse button (left, right, middle, 4 or 5). On a single click, or on the second click of a double click within the window (0.1 to 0.8 s), an override binding is set so that the press itself clicks the hidden button. The binding is cleared again on release.
- The binding is only set when all of these hold:
  - a fishing pole is in the main hand;
  - the player is not in combat, not moving, not casting or channelling, and has no loot window open;
  - the cursor is over the game world, not a unit.
- A state driver clears the bindings as combat starts.
- `pause` and `resume` stop it by hand.
- EverFishing turns on `WorldFrame:EnableMouseMotion(true)` so the world shows up as the mouse focus.

### Auto-lure

- Smart (default): no lure at maximum skill; below it, the weakest eligible lure.
- Weakest first, or strongest first.
- A lure is used only when the pole has no enchant and the skill meets the lure's minimum.

### Auto-loot

While a pole is in the main hand, `LOOT_OPENED` takes every slot and closes the window. A failure is reported once.

### The rest

- `status` gives the readiness sentence, the settings and the lures in the bags.
- Extras not in the parity rows: a louder splash (sound CVars raised while fishing, restored after), a catch log, and a gear swap.

## AuroUI

The module is **AuroFishing**, command `fishing` (`/auro fishing`, shortcut `/afishing`), in the Tools group, off by default.

**Decision 1: the rows, not the extras.** FSH-01 to FSH-05 are built: click-to-cast, auto-lure, auto-loot, pausing and `status`. The louder splash changes the player's sound settings and has to put them back after a reload or disconnect. The catch log and gear swap are features in their own right. None is in the parity list. They can follow later with their own rows.

**Decision 2: nothing written on Blizzard's frames.** EverFishing's `WorldFrame:EnableMouseMotion(true)` changes a Blizzard frame. AuroFishing treats "no frame under the cursor, or WorldFrame" as the world. Through the engine's `GetMouseFocus` helper, an empty focus list means no UI frame takes the mouse, so the cursor is over the world. Everything else is AuroFishing's own:

- the cast button (`AuroFishingCastButton`);
- the binding owner (`AuroFishingBindings`), whose override bindings are its own.

**Decision 3: secure rules.**

- The binding is set only out of combat.
- The owner's state driver (`[combat] combat; safe`) clears it in the restricted environment as combat starts. A press in combat therefore reaches the game as normal.
- The cast button's type is cleared in its own secure snippet as combat starts, so a stale binding can never cast in combat.
- The button's attributes (spell or lure item) are set out of combat, just before the binding.

**Decision 4: restricted values.** `UnitChannelInfo`, `UnitCastingInfo` and `GetUnitSpeed` are read only out of combat. They still go through `engine.IsSecret` and `engine.SafeNumber`: a restricted value counts as busy, so nothing is cast.

**Decision 5: settings.**

| Section | Setting |
|---|---|
| General | Cast with: Left, Right, Middle, Button 4, Button 5 (default Left) |
| | Click: Double (default) or Single |
| | Double-click window: 0.1 to 0.8 s (default 0.4) |
| Lures | Use lures automatically (on); Lure choice: Smart, Weakest first, Strongest first |
| Loot | Loot automatically while a pole is equipped (on) |

**Decision 6: commands.**

- `/auro fishing` and `/auro fishing status`: readiness and the lures in your bags.
- `pause` and `resume`.
- `enable` and `disable`.

Settings are on the module's page; EverFishing's `button`, `mode`, `delay`, `lure`, `strategy` and `loot` commands are left to the page.

**Decision 7: the lure data.** EverFishing's six lures with their bonus and minimum skill. Pole detection uses item class 2 (weapon), subclass 20 (fishing pole), as Forever's `GetItemInfoInstant` reports it. Subclass 25 is kept too, as EverFishing does.

## Tests

`dev/tests/fishing.lua` covers:

- the readiness rules;
- single and double clicks setting and clearing the binding;
- combat clearing it;
- the lure strategies;
- auto-loot with and without a pole;
- pause, resume and status;
- turning the module off, which clears every binding.
