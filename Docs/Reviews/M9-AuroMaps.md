# M9: AuroMaps (EverMaps review)

Review of EverMaps in EverSuit 0.4.1 (`git show 0.4.1:EverMaps/...`), its
audit (`dev/docs/evermaps-audit.md`) and comparable addons, before porting.
Parity rows: MAP-01 to MAP-08.

## EverMaps 0.4.1

Seven files, about 1,900 lines:

| File | Lines | What it does |
| --- | --- | --- |
| `Core.lua` | 306 | Defaults, client-name lookup, the native show/hide watcher, position and clamp, apply, setup |
| `Map.lua` | 251 | Square mask, blob rings and quest areas, HybridMinimap mask, `GetMinimapShape`, size, border, wheel zoom, clutter |
| `Info.lua` | 271 | Zone text, coordinates, the difficulty badge, ping names |
| `Buttons.lua` | 433 | The addon button drawer, collection rules, square-edge alignment of uncollected buttons |
| `Extras.lua` | 234 | Right and middle click, flat tracking and calendar icons, auto zoom-out, flat mail, day/night badge, clock |
| `Compartment.lua` | 209 | Blizzard's addon compartment: flat on the map, hidden, or handed to EverPanel |
| `Settings.lua` | 201 | Settings, commands (`collect`, `diag`, `toggle`, `coords`), registration, the Ever preset position |

EverMaps did not change after 0.4.1.

### What it does

- **The map:** square mask with a 1px flat border; optional custom size
  (100 to 300); wheel zoom when nothing else zooms; auto zoom-out after 10
  seconds; Blizzard's "Rotate the map" CVar on its page.
- **Clutter:** zoom buttons (only while the wheel zooms), border art and
  compass, the world map button (only while the zone text opens the world
  map), Forever's day/night badge.
- **Text:** zone name colored by PvP status (tooltip with subzone and PvP
  status, click for the world map); coordinates at 0 to 2 decimals, in
  place of Forever's own readout; a flat difficulty badge (`5`, `40`, `10H`,
  `M`) with the name on hover; who pinged the map, in class color.
- **Icons:** flat tracking and calendar icons in the top-left corner (they
  step right of the difficulty badge); right-click tracking menu and
  middle-click calendar on the map, ignored in combat; flat mail icon in the
  bottom-right corner.
- **Clock:** Automatic (hidden while EverPanel shows the time), Show, Hide.
- **Addon compartment:** flat in the top-right corner, hidden, or handed to
  EverPanel's Addons readout.
- **Button drawer:** LibDBIcon buttons, and optionally other addons'
  buttons, gathered behind one toggle in a flat grid that opens away from
  the nearest screen edge and closes with Escape. Uncollected buttons can be
  aligned to the square edge. Yields to HidingBar and MinimapButtonButton.
- **Position:** the cluster is placed on EverSuit's layout (Ever: right edge
  in line with the right-edge action bars, 24 px from the top), with clamp
  insets narrowed to the visible map.
- **Conflicts:** ElvUI, SexyMap, BasicMinimap, Chinchilla.

### What EverSuit learned (keep the fix, not the bug)

From the audit and the changelog:

- **Restore what the client last asked for,** not a snapshot from login.
  Mail that arrived, or a badge that appeared while hidden, must come back
  (audit 2).
- **Blizzard re-sets the blob rings** on zone changes, bringing the round
  glow back on a square map (0.4.1 "Shade quest areas" fix). Rings and areas
  stay zeroed while wanted; Blizzard's new values become the ones restored.
- **Blizzard resets the cluster's clamp insets** after loading screens and
  Edit Mode updates, so the map slid away from the screen edge (0.4.1 fix).
- **LibDBIcon reads `GetMinimapShape` only when it places a button;** after
  the shape changes every button is re-placed (`SetButtonRadius`).
- **LibDBIcon fixes its buttons' strata and level,** which left them drawn
  under the drawer as faint ghosts; its mouseover fade did the same.
- **Mainline's indicator frame re-lays out the mail icon** (audit 11), and
  the cluster re-lays out the compartment after Edit Mode.
- **A size slider with 0 meaning "client size"** produced tiny maps
  (audit 3): a switch plus a 100 to 300 slider.
- **The zoom nudge used to refresh the mask** started the auto zoom-out
  timer (audit 6).
- **Coordinates polled while the map was hidden** (audit 7).
- **Restricted values:** `UnitIsUnit` on pings, names, PvP type and
  instance data are read through the safe helpers (audit 9).
- **Not adopted, still right:** other shapes, a replacement clock (AuroPanel
  has one), hiding `ExpansionLandingPageMinimapButton`, calling
  `LibDBIcon:Lock` (it writes other addons' saved variables).

### Open in EverSuit

- **Suite audit P2:** EverFrames' buff boxes docked to the minimap by reading
  Blizzard's geometry, a cross-module dependency. AuroFrames now uses a fixed
  `TOPRIGHT -170` spot instead, which assumes Blizzard's map width: a custom
  map size overlaps the boxes (question 4).
- **Collected buttons came back only after a reload.**
- **Untested in the mock:** native coordinate suppression, the difficulty
  badge's restricted cases, the combat click guard, the mail hook,
  HybridMinimap, the day/night badge, the LibDBIcon creation callback and
  yielding to another collector. These were left to in-game checks.

## Comparable addons

| Addon | Approach | Takeaway |
| --- | --- | --- |
| [BasicMinimap](https://github.com/funkydude/BasicMinimap) | Square mask plus `GetMinimapShape`, wheel zoom, auto zoom-out, tracking menu, HybridMinimap mask, Diel handling, clicks ignored in combat. Lists 16001. | EverMaps' base. Its difficulty handling runs on retail only, so Forever has no flat difficulty there. |
| [SexyMap](https://github.com/funkydude/SexyMap) | Many shapes, borders, ping names, coordinates, files split by concern. Lists 16001. | Issue [#366](https://issues.ecosyste.ms/hosts/GitHub/repositories/funkydude%2Fsexymap/issues?page=1): the minimap resized after a cutscene. A custom size must be reapplied when the client resets it. |
| [ElvUI](https://github.com/tukui-org/ElvUI) minimap | Flat square map, three-era tracking lookup, HybridMinimap hook on `ADDON_LOADED`, flat difficulty text | Late Blizzard parts are reapplied when they load. |
| [MinimapButtonButton](https://www.curseforge.com/wow/addons/minimapbuttonbutton) | One button that shows and hides every collected button; Alt or middle drag moves it | Among the [most recommended Forever addons](https://mein-mmo.de/en/wow-forever-the-10-most-important-addons-and-how-to-install-them,1593699/11/), so yielding to it matters. |
| [HidingBar](https://www.curseforge.com/wow/addons/hidingbar) | A bar for DataBroker objects and grabbed minimap buttons | Its derivative Glass Minimap Bar warns that two collectors fight over the same buttons: yield, never compete. |
| [MinimapButtonHub](https://www.curseforge.com/wow/addons/minimapbuttonhub) | Collector, successor of MinimapButtonBag | Another collector to yield to. |
| [Forever Minimap](https://www.curseforge.com/wow/addons/forever-minimap) | Forever only: replaces the minimap with a larger map drawn from map tiles; square, rounded or round; an optional button tray | A replacement, not a skin: it is a conflict, and its tray is another collector. Its folder name needs checking in game. |

## AuroUI today

- **Native frames (ENG-70):** `PlaceNative`, `ReleaseNative`, Edit Mode
  hand-off, and `FollowInsets` (a minimap nobody places already moves with
  AuroPanel's inset). There is no clamp handling.
- **The Cleaner (ENG-120):** parks frames on a hidden parent and restores
  them; groups, state and `Describe` all key on global names. Its rule, as
  for native placement: no fields, replaced methods or Edit Mode metadata on
  a Blizzard frame. Calling a frame's own API (a mask, a size) is allowed.
- **Shared values (ENG-09):** `panelClock` and `panelAddons` are reserved
  for AuroPanel; AuroMaps reads them.
- **The launcher (ENG-52):** AuroUI's own LibDBIcon button with its own
  ring style, plus an entry in Blizzard's addon compartment. In the drawer,
  the drawer's flat style wins; the launcher stops restyling a collected
  button.
- **AuroFrames' buff boxes** sit at a fixed spot left of Blizzard's map.
- **The probe** has no minimap area yet.

## Decisions

### Keep

- Every EverMaps feature above, with its defaults, except where questions
  2 and 3 change them.
- Every fix above.
- **Secure module,** changes wait for combat; clicks on the map that open
  menus are ignored in combat.
- **A native part is hidden only while something does its job** (zoom
  buttons while the wheel zooms, the world map button while the zone text
  opens it, tracking and calendar while their flat icons work).

### Fix

- **Hidden frames go through the Cleaner,** not EverMaps' own `Show` /
  `Hide` / `SetShown` hooks. A parked frame keeps its own shown state, so
  restoring it gives back exactly what the client last asked for (mail,
  badges) by construction. The Cleaner learns to resolve dotted paths
  (`MinimapCluster.Tracking`) wherever it now reads `_G[name]`, and gains
  minimap groups (`minimapZoom`, `minimapWorldMap`, `minimapTracking`,
  `minimapCalendar`, `minimapDiel`, `minimapClock`, `minimapZone`,
  `minimapCoords`, `minimapDifficulty`, `compartment`).
  - `Minimap` and `MinimapCluster` are never parked.
  - Before a part is added to a group, its Forever layout is checked: a part
    other frames anchor to, or one inside a layout frame that re-flows its
    siblings, stays in AuroMaps with the EverMaps watcher instead. The in-game
    check lists each part.
  - **Art textures** (border, compass, north tag) are not parked: AuroMaps
    sets their alpha to 0 and gives back the saved alpha.
- **No fields on Blizzard's or other addons' frames:** `EverMapsCollected`,
  `EverMapsFlat`, `EverBG` and similar move into AuroMaps' weak tables. Our
  flat fills on collected buttons and the compartment are our own child
  frames behind them, removed on restore.
- **No replaced scripts:** the wheel handler is added with `HookScript`, only
  when `Minimap` has no wheel script of its own, and is gated on AuroMaps
  being on; `EnableMouseWheel` is given back as it was. `GetMinimapShape` is
  the standard global addons define; AuroMaps writes it only while square,
  and on restore puts back what was there only if the global is still
  AuroMaps' (another addon's later definition is left alone). One lint
  exception covers it.
- **Collected buttons come back without a reload:** parent, points, size,
  strata, level and alpha are saved before collecting and put back on
  restore; LibDBIcon buttons are then re-placed by the library
  (`Refresh`). A reload is asked for only if a button refuses.
- **Custom size is reapplied** when the client or Edit Mode resets it, and
  after cutscenes and loading screens (SexyMap #366).
- **Clamp insets** go into the engine's native placement as an option
  (`PlaceNative` with visible bounds), so the cluster's invisible margins
  stop clamping. `SetClampRectInsets` is watched like `SetPoint`, so
  Blizzard's resets after loading screens and Edit Mode are put right, and
  the write waits for combat to end like any placement. EverMaps' Ever
  preset math becomes the default position.
- **On AuroEngine's contract:** declarative settings, live profile
  switches, `onEnable` / `onDisable` giving everything back, the layout
  mover, `/auro maps`, the engine's conflict list, engine media and
  appearance.
- **Hiding the compartment** also hides the launcher's entry in it; the
  setting says the launcher is then on its minimap button (or in the
  drawer).
- **Remove `/emap diag`;** it was a debugging aid for the drawer ghosting
  fixed above.
- **One file per part:** Core, Map, Info, Extras, Compartment, Buttons.

### Add

- **A Minimap area in `/auro probe`:** `Minimap`, `MinimapCluster` and its
  parts by name, `HybridMinimap`, `C_Map.GetPlayerMapPosition`,
  `GetMinimapZoneText`, `GetZonePVPInfo`, `GetInstanceInfo`,
  `GetDifficultyInfo`, `MenuUtil.CreateContextMenu`, `ToggleCalendar`,
  `AddonCompartmentFrame`, LibDBIcon and its button count, and which
  collectors are loaded.
- **Yield to every collector found:** HidingBar, MinimapButtonButton, MBB,
  MinimapButtonBag, MinimapButtonHub, Glass Minimap Bar and Forever
  Minimap's tray. **Conflicts:** ElvUI, SexyMap, BasicMinimap, Chinchilla,
  Forever Minimap.
- **Offline tests for everything the EverSuit mock left to in-game checks**
  (list above).

### Drop or defer

- **Other shapes:** square is the AuroUI identity, as before.
- **A replacement clock:** AuroPanel (M10).
- **The "in the panel" compartment option** is built now but only takes
  effect once AuroPanel publishes `panelAddons`; until then it stays on the
  map and the page says so, as in EverMaps.

## Build order

M9 is committed when all parts are done.

1. **The map (M9a):**
   - engine: Cleaner paths and minimap groups, clamp insets in native
     placement, the probe area;
   - AuroMaps: square mask, blobs, HybridMinimap, `GetMinimapShape`, border,
     custom size, wheel zoom, auto zoom-out, clutter, rotate, the Ever
     position on a mover;
   - zone text, coordinates, difficulty badge, ping names;
   - tracking, calendar and mail icons, click menus, day/night badge,
     clock, the compartment.
   - Rows MAP-01, MAP-02, MAP-04 to MAP-08.
2. **The drawer (M9b):** collection and its rules, flat buttons, square-edge
   alignment, yielding, live restore. Row MAP-03.

## Answers (2026-12-13)

1. **Position:** AuroMaps places the minimap on the Ever spot with a layout
   mover; Edit Mode moves it while open; a setting hands positioning back
   to Blizzard.
2. **Collection:** LibDBIcon buttons by default; other addons' buttons are
   opt-in.
3. **Square-edge alignment:** opt-in (not asked; the default follows
   answer 2, since it also guesses which buttons are addon buttons).
4. **Buff boxes:** follow the map. AuroMaps publishes `minimapLeft`;
   AuroFrames' boxes at their default spot keep their gap from it.

## Questions as asked

1. **Who positions the minimap.** EverMaps placed the cluster on the Ever
   layout by default, with Edit Mode taking over while it is open.
   Alternative: AuroMaps only restyles, and Edit Mode keeps the position.
2. **Other addons' buttons.** EverSuit 0.4.1 collected LibDBIcon buttons
   and, by default, other addons' buttons found by name and size. The second
   is a guess that can catch the wrong button. Collect both by default, or
   LibDBIcon only with the rest opt-in.
3. **The square-edge alignment of uncollected buttons** (on in EverSuit).
   It rewrites other addons' anchors while they are on the map. Keep it on,
   make it opt-in, or drop it.
4. **The buff boxes and a custom map size.** AuroMaps can publish the map's
   left edge as a shared value (`minimapLeft`), and AuroFrames' buff boxes,
   while at their default spot, keep their gap from it. Alternative: the
   boxes stay put and a larger map is the player's to rearrange.
