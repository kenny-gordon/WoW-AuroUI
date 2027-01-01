# In-game checks

The offline tests use a mocked game client, so AuroUI also needs checking
in WoW: Forever. This page is the essential list: the checks that count
toward 1.0. [MoreChecks.md](MoreChecks.md) keeps every detailed check;
those don't count toward [Status.md](Status.md).

1.0 means every **core** module is confirmed here. The **extras** (at the
end) ship as they are and get their turn after 1.0. Until a module's checks
here are ticked, it gets fixes but no new features (see
[CONTRIBUTING.md](../CONTRIBUTING.md)).

How to use it:

1. Turn on only AuroUI's addons and BugSack (or `/console scriptErrors 1`),
   then `/reload`.
2. Work through a module and tick each line you saw work: `- [x]`. Put the
   client build from `/auro probe` after the tick.
3. For anything that fails, `/auro bug` and a few words, then carry on.

`(accepted, build N)` marks a line the maintainer accepted as working from
everyday play on that build, without a test session. Lines marked
`(build N)` were seen step by step.

Each module's checks sit under the build step that added them (M5a, M7 and
so on), the same names [MoreChecks.md](MoreChecks.md),
[TestSession.md](TestSession.md) and [ReleaseTest.md](ReleaseTest.md) use.

## AuroEngine and suite-wide

### M1: Engine layout editor and appearance

- [ ] First login with no saved data: no errors, and the welcome opens a few
  seconds later. Its module ticks, Turn on everything and layout buttons
  work inside it. After Done or Skip it stays closed at the next login;
  `/auro welcome` shows it again. `/auro` opens the settings window on the
  Overview page.
- [x] (build 71542) `/auro unlock` shows a labeled mover over each AuroFrames frame and the
  Grid, Snap and Lock toolbar.
- [x] (build 71542) Dragging a mover moves its frame. After `/reload`, the frame is still there.
- [x] (accepted, build 71619) Starting a fight (attack a training dummy) while dragging drops the mover
  back, closes the editor and prints one chat line. `/auro unlock` is refused
  until combat ends.

### M2a: Engine data: AceDB, profiles and dual spec

- [x] (build 71542) Profiles page: create a profile from the Overview (New). The palette and
  frame positions change to defaults at once, with no reload. Switching back
  to Default brings your settings back.
- [x] (build 71542) Log in on a second character: it uses Default.
- [x] (build 71542) Deleting a profile asks first, and lists any character still using it.
  Default and the active profile cannot be deleted.
- [x] (build 71542) Profile changes are refused during combat (training dummy) with one
  chat line.
- [ ] **Dual spec** (needs dual spec bought at a class trainer): turn on
  "Switch profile with talent group", give talent group 2 another profile,
  then switch spec. The profile changes once the switch finishes, with one
  chat line. Switching back returns the first profile.

### M2b: Engine module platform

- [x] (accepted, build 71619) `/auro logs` opens the diagnostics window with this session's start;
  All, Errors and Warnings filter it; the text can be selected and copied.
  A long log is in parts: **Next** and **Previous** turn them.
  Clear empties it.
- [x] (accepted, build 71619) After `/reload`, `/auro logs` still shows the previous session.
- [x] (accepted, build 71619) `/auro report` and the log window's **Bug report** button open a copy
  window: client build, a "Now:" line (layout, combat, modules on), a
  `[ ok ]`/`[warn]`/`[FAIL]` line per module, the missing client APIs and
  events (send these), and this session's problems with "While:" and "Steps
  before it:". No character or profile name appears in it.
- [x] (accepted, build 71619) `/auro debug` turns detailed logging on and stays on after `/reload`;
  `/auro debug` again turns it off.
- [x] (accepted, build 71619) `/auro probe`: the "Restricted unit values" part, out of combat and in
  combat with an enemy targeted (send the "Widgets take a restricted value"
  line), and the "Module checks", missing APIs and missing events parts.
- [x] (build 71542) `/auro report` with every module on: each module has its own `[ ok ]`
  line (Bars, Unit Frames, Alts, Bags, Chat, Click Casting, Minimap, Damage
  Meter, Info Panel, Nameplates, Tooltips) and no `[FAIL]` line.
- [x] (build 71542) `/auro report` starts with three AuroEngine lines: "N addon(s) match
  AuroEngine v...", version answers on (or the notice turned off) with the
  message types, and "Readability presets: every size of 5 module(s) is a
  valid setting."
- [x] (build 71619) `/auro report code` opens a small window with a code in a one-line box, starting
  `!AURORPT1!`. Pasted to a developer, it decodes
  (`lua dev/tools/report.lua`) with your client build, every module and a
  list of self-checks, and no character or profile name.
- [x] (accepted, build 71619) `/auro bug` and a few words says "noted, with a screenshot", and a new
  picture is in the game's Screenshots folder. After `/reload`,
  `/auro logs warnings` still shows your words.
- [x] (build 71542) `/auro version` lists AuroEngine, AuroFrames and AuroBars with the same
  version and no warning at login.

### M3b: Media and window options

- [ ] Profiles page: **Export this profile** opens a small window
  above the settings with a code in a one-line box, all selected; Ctrl+C, then on
  another character **Import a profile string**, paste, Import: a new profile
  appears and nothing existing changes. A damaged paste is refused.
- [x] (accepted, build 71619) A bull's-head button on the minimap: left-click opens settings, right-click
  unlocks frames, the tooltip says so. Dragging moves it; the spot is kept
  after `/reload`. **Show AuroUI minimap button** and `/auro minimap` hide and
  show it.
- [x] (accepted, build 71619) A new profile starts in **Aurochs**. No horns on the player frame or on an
  ordinary target. Targeting an elite, rare, rare elite or boss puts gold,
  silver, gold and silver or ember horns round the target frame at once, the
  head on its outer side, friendly elites such as guards and flight
  masters too (as Blizzard's dragon); an ordinary target takes them away.
- [x] (accepted, build 71619) Back to **Flat**: every horn, badge, border and bull are gone without a
  reload, and the palette and bars go back to Charcoal and Auro Smooth (unless you
  picked others).

### M4b: Coordination and measuring

- [x] (build 71542) `/auro probe` out of combat opens a copy window: client build and
  interface 16001, scale, `[yes]`/`[ no]` APIs and secure templates, dual spec
  (two talent groups), Edit Mode, Blizzard frames and modules. Ctrl+C copies
  it. Paste it to Claude for the module reviews.

### M4c: Layout editor

- [x] (build 71542) Enter combat while unlocked: the editor closes; arrow keys move the
  character again.

### R1: Suite review

- [ ] Each module page has an On switch at the top right. Turn a module off:
  its rows lock, the state line says it is off with a Turn on button, and
  the footer says what happened. Turn it back on from the button.
- [ ] Load an addon that does the same job as an Auro module: the module
  shows Paused with the other addon named. Use anyway runs it.
- [x] (build 71542) On the Profiles page: create a profile, copy the current one under a
  new name, then choose one and delete it.

### G: Gaps from the module review

- [ ] Appearance > Readability: pick Compact, read the preview note, press
  **Apply preset** and confirm: the frames, bags, meter and bar text get
  smaller. Comfortable (default) puts them back. Cancel changes nothing.
- [ ] Version notice: in a guild or group with someone on a newer AuroUI,
  about 20 seconds after login one line says a newer AuroUI is out, once a
  session. `/auro version notice` turns it off (and on again); no message
  while off.

## AuroFrames

### M5a: Solo unit frames

- [x] (accepted, build 71619) Player, target, focus, pet, target of target and focus target frames
  show (player and target 260 x 60): player and target either side of the action
  bars, their top edges level with the chat window and the top bar row, the
  chat window's bottom level with the bottom bar row; pet
  above the player. Above the target: focus on the right, target of target
  and focus target on the left, no frame or aura icon over another.
  Blizzard's frames are gone; no error appears.
- [x] (accepted, build 71619) Health text shows current and maximum health (for example
  4708 / 4708), at full health too, in and out of combat. Try each **Health text** choice, and
  Custom with `[cur] / [max] ([perc]%)`, on a target in combat: numbers
  still show (restricted values), never an error.
- [x] (accepted, build 71619) Left-click targets, right-click opens the unit menu, in combat too.
- [x] (accepted, build 71619) Set the target's **Frame type** to Blizzard, Both and Hidden: Blizzard's
  target frame comes back, both show, then neither.
- [x] (accepted, build 71619) Turn AuroFrames off: every Blizzard frame comes back and works (health
  updates, clicks target), with no `/reload`.

### M5b: Unit frame details

- [ ] Receive a heal over time or a heal being cast at you: a green overlay
  shows past your health; a shield shows as a light strip along the top.
  Turn **Health prediction** off: the overlays go, and its parts grey out.

### M5c: Cast bars and timers

- [x] (accepted, build 71619) Cast a spell with a cast time: AuroUI's player cast bar shows above
  the action bars with the icon, name and time left, and Blizzard's cast bar
  does not show. Move and cancel during a cast: the bar turns red and reads
  Interrupted for a moment.
- [ ] Target a mob that casts: its cast bar shows above the target frame.
  A cast that cannot be interrupted is grey with an X, in combat too, with
  no error.

### M5d: Player buffs and debuffs

- [x] (accepted, build 71619) `/reload` with AuroFrames on: your buffs show in a box left of the
  minimap and your debuffs below it, with no error. Blizzard's buff frame
  does not show. With more than 14 buffs, a third row shows and stops just
  above the debuffs. With more than 21, the debuffs step down a row, and go
  back up as buffs run out. A druid with Leader of the Pack who changes
  between bear, cat and caster form a few times in a fight still has one
  bull icon. (Seen on build 71619: the one bull icon.)
- [x] (accepted, build 71619) Right-click a buff out of combat: it is cancelled. Do it again in
  combat (a buff you can cancel, such as a mount aura or an Intellect buff):
  say whether it is cancelled and whether any error shows.
- [x] (accepted, build 71619) Set **Buffs and debuffs** to Blizzard: Blizzard's buff frame comes back
  and updates when you gain a buff. Both shows both; Hidden shows neither.
  Back to AuroUI.
- [ ] Target a friend with buffs and a mob you have debuffed: icons show
  under the frames, below the level line. On the mob only your debuffs show.
  Hover one: its tooltip shows.
- [ ] In a raid, a raid cell shows your heals over time inside the bar but
  not Fortitude or Mark of the Wild. Turn **Only short buffs** off: the long
  buffs come back.
- [ ] A rogue (or a druid in cat form): five squares above the player frame,
  2 px above the bars. They fill as you gain combo points, in combat
  too, with no error. A talent that adds a point adds a square.

### M5e: Groups

- [x] (build 71542) Out of combat, `/auro probe`: the Templates part lists
  `SecureGroupHeaderTemplate` and `SecureGroupPetHeaderTemplate`, and the
  "Secure snippets run" line. Send that part.
- [ ] Join a party: AuroUI's party frames show at the top left, you first,
  in a column growing down; Blizzard's party frames are gone. Leave the
  party: they go (Show while solo is off).
- [ ] Someone joins or leaves in combat: the frames update at once, with no
  error and no "blocked action" message.
- [ ] Left-click a member to target, right-click for the menu, in and out
  of combat. Click-casting (if set up) works on them.
- [ ] Join a raid: the party frames hide and the raid frames show.
- [ ] Join a raid: AuroUI's raid frames show at the top left, below where
  the party sits, each group a column of five. Blizzard's raid frames are gone;
  its raid manager on the left stays.
- [ ] Someone joins, leaves or changes group in combat: the frames follow
  at once, with no error and no "blocked action" message.
- [x] Someone in the middle of a group leaves in combat: every frame after
  theirs shows its new member at once (name, class color, health and auras),
  not the one who left. The same in a party, and for pets.

### M5f: Raid tools and group fading

- [x] (build 71542) Out of combat, `/auro probe`: send the "Raid tools" area and the
  `SecureHandlerClickTemplate` line.
- [ ] In a party, open the drawer: it sits beside the party frames, not
  over them, and nothing covers it. Escape closes it. Ready (as leader)
  closes it; so does moving the mouse away for six seconds. In combat it
  stays open until you close it. Turn off **Close the drawer on its own**:
  it stays open until the tab or Escape closes it.
- [ ] As leader: Ready starts a ready check, Roles a role check, Pull a
  countdown everyone sees (right-click cancels). If Pull is missing, send
  the probe's Raid tools area.

## AuroBars

### M7: AuroBars

- [x] (build 71542) Out of combat, `/auro probe`: send the "Action buttons" area (the
  ActionButton1 regions and methods, the cooldown reading, the hooks).
- [x] (accepted, build 71619) **Button style** Flat: square buttons with a 1 px border and cropped
  icons. No round frame, slot art or mask. The pet and stance buttons match.
- [x] (accepted, build 71619) Target a mob out of range: the icon turns red, and turns normal again
  in range. **Out of range** Hotkey: only the hotkey turns red, as with
  Blizzard's. Out of mana stays blue.
- [x] (accepted, build 71619) Use a spell with a cooldown of 10 seconds or more: the icon greys out
  until the cooldown ends. The global cooldown never greys anything. Note
  whether it also works for a cooldown started in combat (the client may
  hide those values).
- [ ] The extra action button (in a quest or boss fight that has one) and
  the vehicle and possess buttons get the flat style. Turn off **Style
  Blizzard's extra buttons**: Blizzard's art comes back.
- [x] (accepted, build 71619) Defaults: bar 1 pages as Blizzard's: Shift+2 turns to page 2; a
  druid's cat and bear forms and a rogue's stealth show their own page; a
  vehicle shows its actions.
- [x] (accepted, build 71619) In combat with all 12 buttons on bar 1: a form, stance or vehicle
  change turns bar 1's icons to the new page, with no "Invalid frame
  handle" error.
- [ ] Below the level cap: a purple experience bar above the action bars (your
  class color with **Class-colored experience**),
  rested experience lighter blue behind it. Watch a faction: a reputation
  bar above it, in its standing's color. Blizzard's own tracking bars are
  gone, and AuroFrames' bottom frames sit above AuroBars' bars.
- [ ] Blizzard's micro menu and bag bar sit in the bottom right corner and
  no longer cover bar 1. `/auro unlock`: both move; **Micro menu scale**
  and **backdrop** change live. Enter a vehicle: the micro menu goes onto
  the vehicle bar, and comes back afterwards.
- [x] (build 71542) `/auro bars disable`: Blizzard's bars, buttons, micro menu, bag bar
  and tracking bars all come back without a reload.

### R1: Suite review

- [ ] In combat, change action bar pages (stance or form, vehicle, possess,
  override bar). The bars follow every change, and `/auro logs` and
  `Logs/taint.log` show no new AuroBars `taint.blocked` entries, including
  for the gamepad bars, MainActionBar and the stance bar.

### M2: Micro menu and bag bar fade by default (2026-12-19)

- [x] (accepted, build 71619) With the micro menu faded, click a game icon: its window opens. Click
  a bag with the bag bar faded: it opens the bag.
- [x] (accepted, build 71619) Aurochs with the Info Panel on: the micro menu and bag bar are gone
  from the bottom right, and the panel shows Menu and Bags (both clickable).
  Info Panel > Micro menu and bags in the panel off: they come back.

## AuroTips

### M6: AuroTips

- [x] (build 71542) Out of combat, `/auro probe`: send the "Tooltips" area.
- [ ] Hover a mob, an item in your bags, a spell on your bars and a quest
  with a progress bar: each has the flat dark panel with a 1 px border and
  no stone edges, and the bar has AuroUI's texture.
- [ ] Open a chat link (ItemRef) and compare two items (shopping
  tooltips): both styled. Open a library tooltip (a minimap button): styled;
  turn off **Style addon tooltips**: it goes back to Blizzard's.
- [ ] Hover a player: class border and class-colored name, Rank, and Item
  level (another player's appears within a second or two, out of combat).
  Your own item level matches the character sheet.
- [ ] A mob targeting you shows Target: YOU. In a group, out of combat,
  have a member target it: Targeted by shows them, and changes while you
  keep hovering. In combat the line is left out.
- [x] (build 71542) `/auro tips ids`: Item, Spell and NPC ID lines appear; again: gone.
- [ ] **Hide in combat** World units: in combat a mob under the cursor
  shows no tooltip; hold Shift and hover it again: it shows. Unit frames
  still show.
- [x] (build 71542) `/auro tips disable`: Blizzard's tooltips, fonts, bar and position
  come back without a reload.

## AuroClick

### M8: AuroClick

- [x] Out of combat, `/auro probe`: send the "Click casting" API list and
  area (Blizzard's binding count, who owns `ClickCastFrames` and
  `ClickCastHeader`, AuroClick's frames by source).
- [x] With Blizzard Click Casting at its defaults, turn AuroClick on: chat
  lists the class bindings it added. A priest at low level: Shift-left
  Lesser Heal, Shift-right Renew, Middle Power Word: Shield. Shift-left on a
  party member's AuroUI frame and on Blizzard's party frame heals them.
- [x] Plain left click still targets and right click opens the unit menu,
  on AuroUI's and Blizzard's frames.
- [x] Hover a frame: the tooltip lists the bindings for that unit
  (friendly ones on friends, hostile ones on enemies, unlearned in grey).
- [x] `/auro click`: the editor opens. Click the record button with
  Ctrl-right, type a spell (the list shows learned spells), click it: the
  binding is added and works. Drag a spell from the spellbook onto the
  record button. Remove a binding.
- [x] Hostile set: bind Ctrl-left to a damage spell; on an enemy frame
  (target or focus) it casts that, on a friend it does the All units action.
- [x] In combat and Out of combat: bind Alt-left differently in each; check
  both in and out of a fight.
- [x] Record a key (for example F) in All units: with the pointer on a unit
  frame, F casts on that unit; away from frames F does its normal job.
  The wheel the same way.
- [x] Anywhere: bind a key, then hover a mob or player in the world and
  press it: it casts on them. Mouse clicks are refused for Anywhere.
- [x] Join a group or raid: new members' frames are bound without a reload,
  also when they join during combat (AuroFrames' raid frames come from a
  header).
- [x] Bindings per talent group: switch groups and the bindings
  follow; turning the option off brings back the shared ones.
- [x] Frames view: exclude a frame; its clicks become its own after combat.
  Include it again.
- [x] Blizzard Click Casting: add a custom binding there. AuroClick says it
  is paused, and its page and editor show Import and Import and clear.
  Import and clear: the binding moves into AuroClick and Blizzard's resets.
- [x] Remove the plain left Target (Clear in the editor): chat warns that
  Target is on no mouse click. Remove that to bring it back.
- [x] `/auro click check` while hovering a frame lists what Blizzard reads
  for each binding.
- [x] `/auro click disable`: every frame's own clicks come back without a
  reload, and Anywhere keys do their normal job again.

### F: Frames display pass (2026-12-19)

- [ ] Click Casting page: **Set up class bindings** fills free clicks with
  your class's spells; the editor header reads "Druid bindings" (plus the
  talent group with Bindings per talent group on). With Blizzard Click
  Casting at its defaults the page shows a note, not a button.
- [ ] Bindings section, **Add a binding**: choose Click, Modifier, Action
  (Spell offers your learned spells; Item and Macro take a typed name) and
  Applies to, then **Add binding**: the line under the button says what was
  bound, the set's list shows it and it works on a frame at once. A mouse
  click in Anywhere is refused with a reason.

## AuroMaps

### M9: AuroMaps

- [x] Out of combat, `/auro probe`: send the Minimap area (which of
  Forever's minimap parts and APIs exist).
- [x] Turn AuroMaps on: the map is square with a 1px border, no compass
  ring, no zoom buttons; the wheel still zooms, and the map zooms out again
  after 10 seconds.
- [x] The map sits in the top-right corner, 24 from both edges, and does
  not move when mail arrives, the clock loads or the zone name changes
  length. `/auro unlock`: the Minimap mover matches the map; drag it,
  lock, `/reload`: it stays. Drag it against a screen edge: nothing stops
  it short of the edge.
- [x] Edit Mode: the minimap moves back to Blizzard's spot and Edit Mode
  can move and resize it; closing Edit Mode puts it back on AuroUI's spot.
  Change Edit Mode's minimap size: the mover still matches.
- [x] Zone text inside the top edge, colored by PvP status, without an
  outline (Blizzard's soft shadow, since 2026-12-19); hovering shows
  the zone and subzone; clicking opens the world map. Blizzard's zone
  button is invisible and cannot be clicked.
- [x] Coordinates on: they show inside the bottom edge and Blizzard's own
  are gone; `/auro maps coords` toggles them. In an instance they hide.
- [x] In a dungeon: a badge such as 5 or 5H in the top-left corner; the
  tracking and calendar icons step right of it.
- [x] Tracking icon and right click on the map: Blizzard's tracking menu
  opens at the cursor and its choices work. Calendar icon: the calendar
  opens. In combat right click does nothing; left click pings.
- [x] Mail: the mail icon sits in the bottom-right corner, also after new
  mail arrives; its tooltip lists senders.
- [x] The addon menu button (top-right) shows how many addons have entries
  and opens Blizzard's addon menu (AuroUI's entry included). Hidden:
  the button and Blizzard's are gone.
- [x] With LibDBIcon addons (Details, DBM, ...): their buttons gather in
  the drawer (the apps button beside the addon menu button); it opens away
  from the screen edge, Escape closes it, the icons are flat and fully
  visible, and their tooltips do not cover the map. AuroUI's own button
  joins the drawer.
- [x] Also gather other buttons: their buttons join; gathering
  and quest pins stay on the map. Turning it off gives them back where they
  were, without a reload.
- [x] AuroFrames on with its buff boxes at their default spot: they sit
  just left of the map, and follow it when the map moves or changes size.
  Drag a box sideways: it stays put from then on; Reset position: it
  follows again.
- [x] `/auro maps disable`: Blizzard's round minimap, compass, zoom
  buttons, zone button, tracking, calendar, clock, mail, day/night badge,
  compartment and every collected button come back without a reload, at
  Blizzard's position. LibDBIcon buttons circle the round edge again.
- [x] Taint: after a session with AuroMaps on (combat, Edit Mode, a
  dungeon), `/auro logs` and BugSack show nothing blamed on AuroUI.
- [ ] Header strip (on by default, 2026-12-21): a thin dark strip sits on
  top of the map with the zone name in the middle, the tracking and calendar
  icons on the left and the addon menu and drawer icons on the right. Quest
  pins near the map's top edge no longer cover them, and a long zone name
  stops short of the icons. `/auro unlock`: the mover covers the map and
  the strip, and the strip stays on screen in the top-right corner. Turn it
  off: everything goes back inside the map's top edge.
- [ ] Header strip icons after the zone text: rest the pointer on the zone
  name, slide straight onto each icon (tracking, calendar, addon menu,
  drawer) and click. Each opens its own window, never the world map. Then
  click the map itself and try the calendar icon and the zone name again.
  (Seen on build 71619: the calendar icon after a click on the map.)
- [ ] Header strip position Below the map: the strip and everything on it
  move under the map; the map's top stays where it was. Coordinates (on
  by default, and turned on once for existing settings) show as a second
  line on the strip under the zone name in both positions, the strip grows
  to fit, and Blizzard's own coordinates under the map are gone. Player
  coordinates off: no coordinates while the strip is on. `/auro unlock`: the mover still
  covers the map and the strip.
- [ ] Show buttons on mouseover: the four icons are hidden; pointing at the
  map or the strip shows them, and they go again shortly after the pointer
  leaves (not while the drawer is open). The zone name stays.

## AuroPanel

### M10: AuroPanel

- [ ] Turn AuroPanel on: a flat bar across the bottom of the screen (the
  Aurochs layout) with Zone, Friends, Guild, Gold, Bags, Durability,
  Performance and Time, and the experience bar above it; a hunter also
  sees Ammo, a warlock Soul shards. In Classic and Modern the panel sits on
  the top edge and its progress bars stay hidden (Action Bars' show progress).
- [ ] Reserved space: AuroBars' bars (if on) and every AuroUI frame anchored
  to the bottom edge sit above the bar and strip, not under them, 44 up.
  Chat stays where it is. Turn Reserve space off: they go
  back down.
- [ ] Screen edge Top: the bar and strip move to the top; the bottom frames
  go back down; the minimap, buffs and debuffs, the objective tracker and the
  top-centre widgets sit just below the bar. With AuroMaps on, its map moves
  down by the bar too, and its mover matches.
- [ ] Hover each readout: the tooltip opens away from the bar (below a top
  bar, above a bottom one) and updates while it shows. Clicks: Zone opens
  the world map, Friends the friends list, Guild the guild window, Bags all
  bags, Durability the character window, Time the calendar (right-click:
  the stopwatch), Performance frees addon memory and says how much.
- [ ] Gold: log in two characters; the tooltip lists both, in class
  colors, with this session's change and a total.
- [ ] Turn on Menu: the list has the same buttons as Blizzard's micro menu, in
  the same order (Professions, Legacy and Housing included when Blizzard
  shows them). Clicking a row opens that Blizzard window; in combat it says
  to wait.
- [ ] After a `/reload`, open and close Character, Professions and Spellbook
  from the panel's Menu, and the character window from Durability. Then
  fight, changing form or stance: cooldowns run on the bars, and `/auro logs`
  has no `taint.blocked` or "tainted by 'AuroPanel'" entry.
- [ ] Turn on Progress bars > Experience: a thin bar hangs under the panel, the
  frames below move down by its height, and hovering it shows level, rested
  and quest experience. With Text on Always, its
  numbers match the readouts' font and size, without a heavy outline.
- [x] (build 71542) `/auro panel disable`: the bar goes and every moved frame returns to
  the top edge without a reload.
- [ ] Taint: after a session with AuroPanel on (combat, Edit Mode, a
  dungeon), `/auro logs` and BugSack show nothing blamed on AuroUI.
- [ ] In Aurochs with the Info Panel on and Progress bars > Experience on:
  the experience bar runs along the panel and none shows above the action
  bars. Action Bars > Progress bars are greyed with "The Info Panel shows the
  progress bars"; the Info Panel's own settings all work. Both pages use the
  same names (Experience, Rested experience, Quest experience, Reputation,
  Honor, Text, Text format, Bar height).
- [ ] Turn off every Info Panel progress bar (or the Info Panel itself):
  Action Bars' progress bars come back above the action bars, flat, at bar
  1's width, without a reload, and their settings work again. No Blizzard
  tracking bar shows at the bottom centre.

## AuroChat

### M11: AuroChat

- [ ] Turn AuroChat on: every chat window gets a flat dark panel, flat
  tabs (the shown one with an accent line), a thin scroll bar and the
  AuroUI font at the same size as before. Blizzard's chat art is gone.
- [ ] Type a message with https://example.com and one with www.example.org
  in a channel or a whisper to yourself: both show as links; a click opens
  a box with the address selected; Ctrl+C copies it.
- [ ] Item, quest and player links, raid icons and colored text look exactly
  as without AuroChat. A Battle.net whisper shows its name.
- [ ] `/auro chat copy`: the shown window's lines as plain text; type in
  the search to keep matching lines. Long chats are in parts, newest shown.
- [ ] The copy button (two sheets, beside the chat menu button) and
  **Copy chat** in a chat tab's right-click menu open the same box for that
  window. Select the text, Ctrl+C, then paste it anywhere with Ctrl+V.
- [ ] `/reload`, then log out and in: the main window's last lines come
  back once, followed by "-- end of chat history --", above this login's
  own messages.
- [ ] Chat buttons On mouseover: the menu button shows only while the mouse
  is over the main chat; Hidden: the menu, channel and voice buttons go;
  Always: they stay. The menu button and the scroll-to-bottom arrow are
  flat glyphs.
- [x] (build 71542) `/auro chat disable`: Blizzard's chat art, font, tabs, edit box,
  buttons and fading come back without a reload.
- [ ] Channel names (CHT-11): Trade and General lines read `[2. T]` and
  `[1. G]`, keep their colors, and clicking the channel name still opens a
  message to that channel. Lines you send and lines from others both show.
  **Number only** shows `[2. ]`; **Blizzard's** brings the full names back. Guild
  and party lines are unchanged.
- [ ] Alt-click a player's name in chat (CHT-12): they get a group invite.
  A plain click still opens a whisper, a right-click Blizzard's menu. Turn **Alt-click a name to invite**
  off: Alt-click does no more than Blizzard's click.
- [ ] Taint: after a session with AuroChat on (combat, a dungeon, whispers,
  a new whisper tab, Edit Mode), send a message in every chat type; no
  `ADDON_ACTION_BLOCKED` or errors blamed on AuroUI in `/auro logs` or
  BugSack.

## AuroBags

### M12: AuroBags

- [ ] Turn AuroBags on and press B: one flat window at the bottom right
  with every bag; Blizzard's bag frames never show. Press B again: it
  closes. The backpack button and bag buttons on the action bar open and
  close it too.
- [ ] Close it with its X or Escape, then press B: it opens. Click AuroPanel's
  Bags readout: it toggles the window.
- [ ] Visit a merchant, the bank, a mailbox and a trade: the window opens.
  Leaving the merchant closes it if the merchant opened it.
- [ ] Right-click a potion in combat: it is used. Right-click gear out of
  combat: it is equipped. Shift-click links an item in chat, Ctrl-click
  shows it on the dressing room, Shift-drag splits a stack. The tooltip
  and comparison show on hover.
- [ ] Search "linen": other items dim. Try "gear", "rare+", "ilvl>20",
  "boe", "junk", "quest".
- [ ] Loot in combat: new items show in their slots; the layout reorders
  only after combat.
- [x] (build 71542) `/auro bags disable`: Blizzard's bags work again without a reload.
- [ ] Taint: after a session with AuroBags on (combat, a dungeon, a vendor,
  the bank, using items from the bags in combat), no
  `ADDON_ACTION_BLOCKED` or errors blamed on AuroUI in `/auro logs` or
  BugSack.
- [ ] Turn on **Bank view** and open the bank: an AuroUI window beside
  Blizzard's bank shows every purchased tab. Switch Blizzard's bank to the
  warband bank: the view's title and slots follow within a moment.
- [ ] Buying a bank tab in Blizzard's bank works with the view open, and
  `taint.log` has no AuroBags entries.
- [ ] With AuroBags on, open the bank on a character that has never used
  it: no "blocked from an action" message, no AuroBags `taint.forbidden`
  entry in `/auro logs`, and the bank has its free first tab. Opening the
  bank on any character shows no block message either.
- [ ] **View** > By kind (the default): headings (Equipment, Food and drink, Consumables,
  Trade goods, Quest, Other, Junk, Empty), small groups side by side.
  Loot something in combat: the slots hold still and regroup after combat.

## AuroPlates

### M13: AuroPlates

- [ ] Turn AuroPlates on near enemies and friends: flat plates with a 1px
  border, the name above the bar; Blizzard's bars, names and level art
  never show under them. Blizzard's debuffs, crowd control and widgets
  (objective bars, vehicles) are still there.
- [ ] Damage role: pull an enemy, its bar turns red; high threat yellow.
  As a tank (or `/auro plates role tank`): green while holding, orange
  changing hands, red when lost, purple when another tank or your pet
  holds it.
- [ ] In a boss encounter (threat hidden): bars still change color with
  threat; `/auro logs` shows no threat errors.
- [ ] Target an enemy: bright border, larger with Target size above 1;
  other plates fade with Other plates' opacity below 1. Focus another: the
  accent border. Hover a plate: it brightens until the cursor leaves.
- [ ] Level badges: difficulty color, `+` elite, `R` rare, `??` boss; no
  second level icon of Blizzard's beside it. In a battleground, honor
  rank art shows and AuroPlates' `+`/`R` marks drop.
- [ ] Casts: AuroUI's cast bar under the plate; switch to Blizzard's and it
  comes back with the cast target; turn Cast bars off and none show.
- [x] (build 71542) `/auro plates disable` (out of combat): Blizzard's plates come back
  whole, at once, without a reload.
- [ ] Taint: after a session with AuroPlates on (combat, a dungeon, a
  battleground), no `ADDON_ACTION_BLOCKED` or errors blamed on AuroUI in
  `/auro logs` or BugSack.
- [ ] Aura display AuroUI: a row of icons above enemy names; Blizzard's
  auras on those plates fade. In combat the row keeps updating.
- [ ] Target an enemy mob, `/auro plates unit color red` and
  `/auro plates unit size 1.3`: its bar turns red and grows, and so does
  every other copy of that mob. **Color my target** on the page picks any
  color. Tapped copies still show grey.
- [ ] In a dungeon, in combat: chosen mobs keep their color, or show the
  usual one if the game hides who they are. No errors.

# Extras

These modules ship as they are. Their checks count, but they come after the core modules.

## AuroNavigation (extra)

### M19: AuroNavigation

- [ ] `/way 50 50 Test`: a waypoint in this zone, said in chat. The arrow
  shows under the screen top with the distance and the name, and turns as
  you turn. Walking in shows a pin, then the waypoint goes.
- [ ] Ctrl+right-click on the world map: a waypoint where you clicked, and
  the map does not zoom out. A plain right-click still zooms out. On
  OpenMap's stitched map nothing changes (OpenMap's own pins do this).
- [ ] Die and release: the arrow points to "Your corpse". It stays when you
  reach the corpse, and goes once you are alive; the arrow then points where
  it did before. Dying in one zone and arriving as a ghost in another
  points once you reach the corpse's zone.
- [ ] Quests, without Questie: track two quests in this zone. The arrow
  points to the closest, named after it. Click a quest in Blizzard's tracker
  to focus it: the arrow moves to it. As objectives finish, it follows the
  quest's marker, then the turn-in. Focus a quest in another zone: the arrow
  points to the way there (or says it is elsewhere). `/way 50 50` keeps the
  arrow until you focus a quest again. Remove the quest waypoint from the
  arrow's menu: it stays gone until you focus another quest. Untick "Point
  to your quest": it goes. Note in the report whether the arrow pointed to
  a zone exit for the other-zone quest.
- [ ] `/auro disable nav`: the arrow and pins go; Questie's TomTom entries
  disappear (no TomTom).

## AuroAlts (extra)

### M15: AuroAlts

- [ ] Turn AuroAlts on: a bag button appears on the minimap (AuroMaps
  collects it into its drawer when that is on). `/auro alts` opens the
  window with this character listed, its gold, level, zone and bags.
- [ ] Open the bank, the mailbox and each profession window once, then
  look at Inventory and Professions: bank and mail items, recipes with
  "Can make" counts. Close and reopen the bank: nothing is lost. With more
  than six bank tabs, items in the last ones are listed too.
- [ ] Hover an item both characters hold: per-character counts and where.
  Hover a crafted item: Craftable by, with materials. Hover a recipe
  pattern: who can learn it. With four or more characters the tooltip is
  compact; hold Shift for the full list (it redraws without moving).
- [x] (build 71542) Log out and back in: gold and experience are right (not zero).
- [ ] `/auro alts disable`: the window and minimap button go, tooltips have
  no AuroAlts lines, without a reload. Records stay for when it is on again.

## AuroGuild (extra)

### M16: AuroGuild

- [ ] Open the guild bank. A moment later the status line says the logs
  scan; the gold log and each tab you may view are read. A **Guild ledger**
  button sits under the bank and opens the dashboard.
- [ ] Overview: the balance, gold in and out, net, a chart and the top
  contributors match the bank's own log tabs.
- [ ] Close and reopen the bank: nothing is counted twice.
- [ ] `/auro disable guild`: the button and window go; opening the bank does
  nothing.

## AuroFishing (extra)

### M17: AuroFishing

- [ ] With a fishing pole equipped, standing by water: double-click the water
  with the left mouse button. Fishing is cast. Ordinary single clicks still
  move the camera and select things.
- [ ] A catch is looted at once with the pole equipped. With a weapon
  equipped instead, the loot window stays.
- [ ] `/auro disable fishing`: clicks on the water do nothing special.
- [ ] Catch a few fish, then `/auro fishing log`: the zone, the catches and
  each fish with its share. `log all` lists every zone, `log clear` empties
  it. A chest or mob's loot is not counted.

## AuroMeter (extra)

### M14: AuroMeter

- [ ] Turn AuroMeter on: the meter shows bottom left above the chat in Aurochs,
  top left in Modern;
  Blizzard's meter windows disappear (after combat if you are fighting).
  Fight something: bars fill in class colors, your bar marked, values
  and per-second values update every second in combat.
- [ ] In combat the values still show (abbreviated by the client) and
  nothing errors in `/auro logs` or BugSack; after combat they read as
  AuroMeter's own format.
- [ ] `/auro meter disable`: the meter goes and Blizzard's comes back,
  without a reload. Reset meter data clears both.
