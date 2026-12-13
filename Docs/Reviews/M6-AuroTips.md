# M6 review: AuroTips

This review compares EverSuit's tooltip module with comparable addons and
with what Forever allows. It covers EverTips at tag 0.4.1, which has 1,572
lines:

- `Skin.lua` (368) and `Health.lua` (181);
- `Info.lua` (202), `Inspect.lua` (210) and `Anchor.lua` (307);
- `Core.lua` (304);
- EverSuit's own audit, `dev/docs/evertips-audit.md`.

EverTips did not change after 0.4.1. The review then decides what M6
builds. The Parity rows are TIP-01 to TIP-08, plus two new ones (TIP-09,
TIP-10).

## Where AuroUI is today

- **Tooltips:** nothing styles Blizzard's tooltips. AuroUI's own windows
  and frames use `GameTooltip` as it is.
- **The engine has the pieces:**
  - the skin roles and `Skin:Flat`, with a 1 px border and live repaint;
  - fonts and text styles: `UnitFrame:SetTextStyle`, with Blizzard's font,
    Inter with shadow, Inter outlined or Follow Appearance;
  - value text that works with restricted values (`UnitFrame:SetValueText`);
  - unit colors;
  - the layout editor, with movers and edge anchors;
  - `WhenSafe`, the restricted-value helpers, and Appearance, which lets a
    module follow the suite's look or use its own.
- **Unit frame tooltips** (AuroFrames' tooltip modes, FRM-31) stay
  AuroFrames'. AuroTips only styles and places the tooltip.

## What EverSuit did

EverTips styled Blizzard's own tooltips. It never removed or rewrote a
native line, and never replaced a Blizzard function; it used post-hooks
only. It recorded the native look first, so turning it off gave Blizzard's
tooltips back without a reload.

- **Skin:**
  - a flat 1 px-bordered panel over Blizzard's NineSlice, kept through
    Blizzard's backdrop and layout refreshes;
  - padding as the larger of Blizzard's request and EverSuit's minimum, so
    embedded rewards and progress bars still fit;
  - a known list of Blizzard and library tooltips (ItemRef, shopping,
    Friends, Ace, LibDBIcon and others);
  - other addons' tooltips, found through `SharedTooltip_SetBackdropStyle`;
    embedded tooltips stay native;
  - **Keep surfaces opaque** (off); **Tooltip scale** (0.5 to 1.5), for
    Blizzard's tooltips only.
- **Fonts:** it replaced the three tooltip font objects with Inter outlined,
  size 12, with a 14 title and 10 for small text.
- **Units:**
  - a class (players) or reaction border, and class-colored player names;
  - a target line, "YOU" when it targets you;
  - the guild rank;
  - the player's average item level. Other players need an inspect: only
    out of combat, never with the inspect window open, at most every 1.5 s,
    and cached for ten minutes. The line is added when the result arrives.
- **Health bar:** Blizzard's bar restyled. Class or reaction color, optional
  health text (formats, short or full numbers), and a taller bar while the
  text shows (12).
- **Items and spells:**
  - an item quality border (common items stay neutral);
  - the item level on gear, unless the client already prints one;
  - ID lines for items, spells, auras and NPCs (from creature GUIDs only),
    on by default.
- **Content hooks:** `TooltipDataProcessor` post-calls for units, items,
  spells and auras (the `OnTooltipSet*` scripts on older clients). Lines are
  added once per population. A restricted data table is treated as missing.
- **Anchor:**
  - Blizzard's default, Cursor for world units, Cursor, or a fixed screen
    point (nine points with offsets);
  - cursor modes keep Blizzard's automatic placement, or one of eight
    directions with a distance;
  - only the main tooltip on Blizzard's default anchor moves, through a
    post-hook on `GameTooltip_SetDefaultAnchor`.
- **Combat:** hide never, world units, all units or all tooltips, with a
  Shift, Ctrl or Alt override. A restricted modifier state never reveals it.
- **Commands:** `/et` with toggles, `ids`, and `scan` (a manual rescan).

### What EverSuit learned (keep the fix, not the bug)

From its own audit:

- **Padding:** overwriting Blizzard's padding made embedded rewards overlap
  the edge. The larger of the two wins, and the latest native value comes
  back when the module is off.
- **Never replace `SetOwner` or `GameTooltip_SetDefaultAnchor`.** That taints
  secure anchoring, Edit Mode included. Post-hooks only.
- **Restricted data:** unit names, GUIDs, health and whole tooltip data
  tables can be restricted. Everything is read through the secret helpers
  and skipped when unreadable, never guessed.
- **Native lines are never rewritten:** their text can be restricted, and
  matching it is locale-specific.
- **Health bar recolors:** Blizzard recolors the bar on updates. The native
  color is recorded, and the unit color applied again.
- **Not adopted:**
  - "targeted by" group lists, because `UnitIsUnit` can be restricted in
    combat and the list goes stale while the tooltip stays open;
  - talents and inspect data beyond the item level.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| TipTac Forever (203k downloads, Forever 1.60.1) | Anchors per type (normal, mouse, parent) for units and others, in frames or the world; per-addon anchor exclusions; health and power bars; target and group targeting; average item level and talents (TipTacTalents); chat link tooltips (TipTacItemRef) | The most-used Forever tooltip addon. Per-addon exclusions answer the "other addons place their own" problem. |
| TinyTooltip - 4ever (Forever 1.60.1) | Class-colored borders and wash, health bar (top or bottom, height, class or smooth color, text), target line and who in your group targets the unit, guild and rank, IDs (always or with a modifier), anchors per type, skins dropdowns and the friends tooltip | The only one that documents Forever's restrictions (below). |
| TipTac, TinyTooltip, idTip (live) | EverSuit's references: an anchor matrix, combat hiding, borders, `TooltipDataProcessor` ID lines with restricted-data guards | EverSuit's model, kept. |
| ElvUI tooltips | Suite skin, health text, class colors, cursor anchor | Shared palette and live repaint. |

## Research (2026-12-13)

- **What Forever hides,** from TinyTooltip - 4ever:
  - Forever "carries over Midnight's combat restrictions, where some unit
    information is hidden from addons";
  - when a unit's name is hidden, the addon leaves Blizzard's text in
    place and only applies colors;
  - creature health is often hidden, so NPC health text shows Blizzard's
    raw value, and smooth coloring falls back to class or reaction;
  - spell IDs on buff tooltips are unavailable in combat.

  This matches EverSuit's approach, and AuroUI's restricted health text
  (`SetFormattedText` with restricted arguments) can show restricted health
  as it is.
- **Item level on Forever:** TipTac Forever's talents add-on shows other
  players' average item level, so inspects work on Forever. iLevelPeek
  Forever does the same as a separate addon.
- **No Forever page mentions** `TooltipDataProcessor`, NineSlice, Edit Mode
  taint or "secret" errors. The probe will list the tooltip APIs (question
  5).

Sources:
[TipTac Forever](https://www.curseforge.com/wow/addons/tiptac-forever),
[TinyTooltip - 4ever](https://www.curseforge.com/wow/addons/tinytooltip-4ever),
[CurseForge: Forever tooltip addons](https://www.curseforge.com/wow/search?search=tooltip%20forever).

## Decisions

### Keep

- **EverTips' design:** style Blizzard's tooltips with post-hooks only.
  Record the native look first, so turning the module off gives Blizzard's
  tooltips back live. Never rewrite a native line.
- **Every EverTips feature and default,** except the ID lines, which are off
  by default (question 4):
  - the skin (padding rule, known list, addon tooltips found through
    `SharedTooltip_SetBackdropStyle`, opaque, scale);
  - class and reaction borders, class-colored names, the target line,
    guild rank;
  - item level (inspect rules and cache), quality borders, item level on
    gear, ID lines;
  - the health bar options, the cursor anchors, and combat hiding with its
    override.
- **The restricted-data rules** above, plus TinyTooltip - 4ever's on top:
  a hidden name keeps Blizzard's text with only the color applied.

### Fix

- **Restricted health text:** tooltip health text uses the engine's value
  text, so restricted health still shows as text, as on the unit frames.
  EverSuit left it out. The bar's color comes from class or reaction, which
  stays readable.
- **The fixed position is a layout mover** (`AuroTips:anchor`, plain UI
  units, edge anchors), as every AuroUI frame. EverSuit used nine points and
  offsets because it did not want another Edit Mode mover; AuroUI has its
  own layout editor (question 2).
- **Fonts follow AuroUI's text styles** instead of EverSuit's fixed Inter
  outlined (question 1).
- **The skin follows Appearance:** the suite's palette, or AuroTips' own
  look. Opaque keeps working.
- **One module file per part,** as EverTips (Skin, Health, Info, Inspect,
  Anchor, Core), on AuroEngine's module contract, with settings and
  `/auro tips`.

### Add

- **Targeted by** (question 3): a line naming the group members who target
  the unit, in class colors, out of combat only. It is updated when a
  member's target changes while the tooltip shows. Row TIP-04.

### Defer or drop

- **Rewriting native lines** (the PvP or faction line, level line
  formats): dropped, as EverSuit.
- **Talents and spec lines** (TipTacTalents): deferred. They need more
  inspect data and their own review.
- **Chat link tooltips** (TipTacItemRef): ItemRefTooltip is styled already,
  and nothing more is planned.
- **Per-addon anchor exclusions** (TipTac): not needed while only
  `GameTooltip` on Blizzard's default anchor moves. Other addons that set
  their own anchor are left alone.
- **`/et scan`:** becomes `/auro tips scan`.

## Build order

M6 is committed when all parts are done.

1. **Module, skin and fonts:**
   - the AuroTips addon (a new folder and a junction for live testing);
   - the skin and padding, the known and addon tooltips;
   - scale, opaque, fonts and live restore.
   - Rows TIP-01, TIP-02, part of TIP-07.
2. **Content:** borders, class names, the target line, Targeted by, guild
   rank, item level, quality borders, item level on gear, IDs, the health
   bar. Rows
   TIP-03, TIP-04, TIP-05, TIP-09, TIP-10.
3. **Placement and combat:** the anchors, the mover, combat hiding with its
   override, and the scan command. Rows TIP-06, TIP-07, TIP-08.

## Open questions

1. **Answered (2026-12-13): Blizzard's font** by default, as the unit
   frames. A Text style setting offers Inter with shadow, Inter outlined and
   Follow Appearance.
2. **Answered (2026-12-13): a layout mover** (`/auro unlock`).
3. **Answered (2026-12-13): add "Targeted by"**: group members targeting
   the unit, out of combat only, where the comparison is readable. In combat
   the line is left out.
4. **Answered (2026-12-13): ID lines off by default**; one toggle turns them
   on.
5. **The probe:** AuroTips adds a Tooltips area to `/auro probe`
   (`TooltipDataProcessor`, `SharedTooltip_SetBackdropStyle`, the inspect
   calls). It will be wanted after step 1.

## As built (2026-12-13)

AuroTips is a new addon, `AuroTips/`, on AuroEngine's module contract. It is
off until turned on, as AuroUI's other modules: `/auro tips enable`, or Use
AuroTips on its page. It has one file per part:

- **`Skin.lua`:**
  - the flat skin on the known tooltips and on addon tooltips found through
    `SharedTooltip_SetBackdropStyle`; embedded tooltips stay native;
  - NineSlice, backgrounds, arrows and backdrops kept hidden through
    Blizzard's refreshes, with post-hooks only;
  - padding as the larger of Blizzard's latest request and AuroUI's
    minimum;
  - inset progress bars from the tooltips' bar pools;
  - scale for Blizzard's tooltips, and opaque;
  - gameplay border colors, which a clear resets.

  The engine gained `Skin:SetSurfaceShown`, `Skin:SetBorderColor` and
  `Skin:SetFillAlpha` for it.
- **`Info.lua`:**
  - class and reaction borders, class-colored names (Blizzard's color back
    on a clear or with the option off), the target line, Targeted by,
    quality borders and ID lines;
  - lines added once per population;
  - a restricted data table is treated as missing (the new
    `AuroEngine.CanAccessTable`).

  The content comes from `TooltipDataProcessor` post-calls, or the
  `OnTooltipSet*` scripts on clients without them.
- **`Inspect.lua`:**
  - guild rank;
  - players' average item level, following EverSuit's inspect rules; your
    own uses `GetAverageItemLevel`'s equipped value;
  - the item level on gear.
- **`Health.lua`:**
  - Blizzard's bar with the suite's texture, in a flat frame flush under
    the tooltip whose edges follow the tooltip's border;
  - the class or reaction color, kept through Blizzard's recolors;
  - value text through `UnitFrame:SetValueText`, so restricted health shows;
  - a taller bar while text shows.
- **`Anchor.lua`:**
  - Blizzard's, cursor for world units, or cursor (Blizzard's cursor
    anchor, or one of eight sides with a distance, followed while it moves);
  - a fixed position at a layout mover (`AuroTips:anchor`, default above
    the bags);
  - combat hiding (never, world units, all units, all tooltips) with a
    Shift, Ctrl, Alt or no override.

  Only GameTooltip on Blizzard's default anchor moves, through a post-hook
  on `GameTooltip_SetDefaultAnchor`. Blizzard's anchor and clamping come
  back when it is released.
- **`Core.lua`:** settings (General, Text, Placement, Combat, Units, Items
  and spells, Health bar), repair, profiles and `/auro tips enable`,
  `disable`, `ids`, `scan` and `find`. `find` reports, 3 seconds later,
  the visible tooltips addons can reach, whether each is styled, and what
  is under the mouse.

## Known limits

- **Client-drawn aura buttons keep Blizzard's tooltip.** AuroFrames' player
  buff boxes and unit frame aura rows use the client's AuraContainer
  buttons (D6). The client shows their tooltip itself, on a forbidden
  tooltip: `/auro tips find` over one reports no reachable tooltip and
  nothing readable under the mouse, while GameTooltip stays hidden and
  styled. No addon can style that tooltip. Blizzard's own buff frame uses
  GameTooltip and is styled. Decision: leave it. Replacing the client's
  tooltip with an addon one would work only out of combat, when aura data
  is readable, so it was not done.

Tests: `lua dev/tests/tips.lua`. The `tips` runtime check loads the addon
alone; `both` loads every module.
