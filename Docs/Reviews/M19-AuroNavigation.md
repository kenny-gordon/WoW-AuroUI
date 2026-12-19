# M19: AuroNavigation

Date: 2026-12-19. Asked for on 2026-12-19: a waypoint arrow in AuroUI's style
that replaces TomTom, with the route line and travel steps OpenXP's arrow
shows, and with FarstriderLib as a "black box" pathfinder.

## What it replaces

- **TomTom** (Cladhaire, Ludovicus; 4.5.0; "All Rights Reserved"): waypoints
  that other addons set through the global `TomTom` table, the crazy arrow,
  world map and minimap pins, and `/way`. AuroNavigation answers the same
  calls, so Questie and the rest keep working with TomTom removed. No TomTom
  code is copied: only its public names, arguments and table shapes, which
  other addons depend on.
- **OpenXP's arrow** (GPL-3.0): the look players liked (a ring, a pointer,
  the distance and a travel hint such as "Use your Hearthstone (to
  Rog'mar)") and its route line. No OpenXP code, data or art is used:
  AuroUI is MIT and OpenXP is GPL. AuroNavigation draws its own textures.

## The research

- **OpenXP's line is not a Bézier curve.** OpenXP runs A* over a terrain grid
  (Nav/Terrain.lua) and over SoupNav's walk graphs, then rounds the corners
  with two rounds of Chaikin corner cutting (Nav/MapDraw.lua). Chaikin
  cutting converges on a quadratic B-spline. AuroNavigation does the same
  rounding on the corners its pathfinder returns. Chaikin keeps the line
  inside the path's corners, which a Bézier through the same points would
  not.
- **FarstriderLib** (Deathwing; 1.5.1; GPL-3.0) supports Forever (16001)
  and Classic Era (11509). It is a separate addon with a separate data
  addon (FarstriderLib Data). Its API: `FarstriderLib_API.FindTrailTo(map,
  x, y, 0)` and `FindTrail(...)` return the route's steps, the nodes and the
  edges. Steps carry a location and localized text; edges are walking,
  flight paths, portals, boats, zeppelins, items (the hearthstone), spells,
  leaving an instance and the tram. `RegisterRebuildCallback` reports data
  changes.
- **Why not our own A\*:** the walk graphs that make OpenXP's line follow
  roads are GPL data made for OpenXP's guides. FarstriderLib already covers
  every zone and the travel network (flights, boats, hearthstone), so it is
  the better black box. AuroNavigation never embeds it, which keeps AuroUI
  MIT: it is an optional dependency the player installs.

## Decisions

**Decision 1: the TomTom interface.** While AuroNavigation is on and TomTom
is not loaded, the global `TomTom` is AuroNavigation's table. It answers:

- `AddWaypoint(m, x, y, opts)` (x and y 0–1) and the legacy forms
  `AddWaypoint(x, y, desc)`, `AddMFWaypoint(m, f, x, y, opts)`,
  `AddWaypointToCurrentZone(x, y, desc)` (0–100);
- `RemoveWaypoint`, `ClearWaypoint`, `ClearAllWaypoints`, `IsValidWaypoint`,
  `WaypointExists`, `WaypointMFExists`, `SetCustomWaypoint`,
  `SetCustomMFWaypoint`, `HideWaypoint`, `ShowWaypoint`, `SetWaypoint`;
- `GetKey`, `GetKeyArgs`, `GetCurrentPlayerPosition`, `GetCurrentCoords`,
  `GetCZWFromMapID`, `GetDistanceToWaypoint`, `GetDirectionToWaypoint`,
  `GetVectorToWaypoint`, `GetClosestWaypoint`, `SetClosestWaypoint`,
  `GetFormattedDistance`, `RegionIsMetric`;
- the arrow: `SetCrazyArrow`, `IsCrazyArrowEmpty`, `HijackCrazyArrow`,
  `ReleaseCrazyArrow`, `CrazyArrowIsHijacked`, `SetCrazyArrowDirection`,
  `SetCrazyArrowColor`, `SetCrazyArrowTitle`, `ShowHideCrazyArrow`;
- `DefaultCallbacks(opts)` with TomTom's callback shapes: `minimap` and
  `world` with `onclick(event, uid, frame, button)`, `tooltip_show(event,
  tooltip, uid, distance)` and `tooltip_update`; `distance[yards] =
  fn(event, uid, range, distance, lastdistance)`, called on entering each
  range;
- `SuppressFeature` and `ReleaseFeature` as no-ops that return true;
- the fields `waypoints` (by map, then key), `profile` and `db.profile` (the
  arrival, clear-distance, persistence and enable values, kept in step with
  the settings) and `version`.

A uid is `{m, x, y, title = ...}` with the options copied in, as in TomTom.
A waypoint at the same map, position and title returns the existing uid.
`TomTomCrazyArrow` names the arrow frame. When TomTom itself is loaded,
AuroNavigation pauses (the engine's `conflicts`), so the two never fight.
Turning AuroNavigation off removes the global if it is still ours.

Addons that ask `C_AddOns.IsAddOnLoaded("TomTom")` instead of looking for the
global cannot be answered; none of the installed addons do.

**Decision 2: positions.** Waypoints are UI map positions (0–1). Distances and
directions come from world positions: `C_Map.GetWorldPosFromMapPos` for the
waypoint, and the same call on the player's map position for the player;
`UnitPosition` only where the map gives none (instances). On Forever
`UnitPosition` can report another instance id than `GetWorldPosFromMapPos`
for the same place, which made every waypoint look like another continent.
Every instance id in AuroNavigation is the map calls'; `UnitPosition`'s (and
FarstriderLib's world-coordinate steps) are translated, as HereBeDragons
does: by the pairs seen where both answer (logged once at debug), else by the
player's map. With no position at all the arrow says so rather than
"another continent".
Removing goes by key, as in TomTom, so a copy an addon saved before a reload
(Questie's toggle) still removes the waypoint.
Everything goes through `engine.IsSecret` and `pcall`. Another continent
gives no distance: the arrow says so, unless the route has a step.

**Decision 3: the route.** With FarstriderLib loaded and **Use routes** on,
the arrow points at the route's next step, not the waypoint, and shows its
text (the travel hint). The route is found again when the waypoint changes,
the zone changes, a step is reached or the player strays (every two seconds
at most). Every call is wrapped; a failure falls back to the straight arrow
and is logged once. FarstriderLib's shapes are read defensively in one file
(Route.lua), so a library change touches nothing else.

**Decision 4: the arrow.** AuroUI's own: a flat round dial with a thin ring,
the pointer tinted with the accent (warning when facing away), the distance,
the waypoint title and the travel hint, with an optional time to arrive. On
arrival the pointer becomes a pin. It moves with the layout editor. Right
click: clear, next closest, clear all. Settings: scale, ring, distance,
title, hint, time, the arrival distance and the clear distance.

**Decision 5: pins and the line.** World map and minimap pins are
AuroNavigation's own frames over the map canvas and on the minimap, placed
each frame while shown; nothing is written on Blizzard's frames and no data
provider is added. The route line is drawn with line textures on the world
map and the minimap, rounded with Chaikin cutting and clipped to the
minimap's round or square edge. The minimap follows `rotateMinimap` and its
zoom (indoor and outdoor yards per zoom).

**Decision 6: commands.** `/way [#mapID | zone] x y [title]` (x and y as
0–100, with dots or commas), `/way reset [all | zone]`, `/way list`;
`/cway` (the closest), `/wayback` (here). `/tway` too. Each is taken only if
no other addon has it. `/auro nav` and `/anav` open the list and settings.

**Decision 7: off by default.** Like every AuroUI module, it starts off:
`/auro enable nav`. While off, the TomTom name is free.

**Decision 8: saving.** Persistent waypoints are saved per character and
restored at login. TomTom's own saved waypoints are not imported.

**Decision 9: OpenMap's stitched map.** OpenMap keeps Blizzard's world map
frame but draws every zone stitched together over its canvas, past the
rectangle of the map underneath and above it in frame level. AuroNavigation
changes nothing of OpenMap's (AuroUI never edits other addons) and uses only
its public `OpenMapAPI`, feature-detected and called through `pcall`:

- `IsStitched()` says when the stitched map shows. Then every position (pins,
  the route line, the player) goes through `WorldFromMap` and `MapFromWorld`
  on the map underneath, so pins in neighbouring zones and on other
  continents land where OpenMap draws them, and are not limited to the
  rectangle of the map underneath.
- `ArtTopLevel()`: the layer sits above OpenMap's art, as OpenMap asks of
  addons that draw on the canvas.
- The layer is placed every 0.1 s while the map shows, so it follows OpenMap's
  panning and zoom without its callbacks.

Without OpenMap, or with its stitched map off, nothing changes. Not covered:
OpenMap's controller ("pad") view, a separate map that shows other addons'
pins only through HereBeDragons. OpenMap's "TomTom waypoint too" option
reaches AuroNavigation through the TomTom interface (`AddWaypoint` with
`from = "OpenMap"`, `RemoveWaypoint`).

## Tests

`dev/tests/navigation.lua` covers:

- the TomTom table: every call above, keys, duplicates, legacy forms,
  callbacks with distances and clicks;
- distances, directions and the arrow's states (point, arrived, far,
  hijacked);
- the route through a fake FarstriderLib: the step hint, a failure falling
  back, and rebuilding;
- Chaikin rounding and clipping;
- `/way` parsing, `/cway`, `/wayback`, `reset`, `list`;
- OpenMap's stitched map through a fake `OpenMapAPI`: pins past the map's
  rectangle, the layer above its art, the line across continents;
- saving and restoring, the conflict pause, and turning it off.
