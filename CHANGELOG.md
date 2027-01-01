# Changelog

What changed in each release, newest first. While the top section says
"unreleased", it is still being built on `main`. The release zip's notes on
GitHub come from this file.

## 0.3.0 (unreleased)

### New

- Bags: quest items you have no more use for get a green check mark, and their
  tooltip says why. AuroBags knows this for items that start a quest you have
  finished and, with Questie installed, also for items you were given or
  collected for one. Search `finished` to find them. It is only a hint:
  nothing is sold or deleted for it. Two switches under Bags, Item cues.
- Unit Frames: battleground flag carriers get AuroUI frames under the minimap,
  in place of Blizzard's small ones with the crammed numbers. Each shows the
  carrier's health, side and casts, and turns grey while they are out of
  sight. Settings are under Unit Frames, Edit frame, Flag carriers.

### Changed

- Unit Frames: each raid group is now a column of five, with the next group
  beside it, so a small raid or a battleground takes less of the screen. The
  Classic and Modern layouts keep rows. To choose: Unit Frames, Raid,
  **Arrange**.

### Fixed

- Click Casting: Blizzard's own flag carrier frames are found again.

## 0.2.2 (2027-01-02)

Small fixes for raids and battlegrounds: raid frames, chat history and the
navigation arrow. AuroUI is still an early baseline: most of its in-game checks
were not tested step by step yet. Type `/auro bug` and what you saw when
something is wrong.

### Changed

- Navigation: the arrow hides in battlegrounds, where it can't point anywhere
  and covered the score. Your waypoint is kept, and the arrow comes back when
  you leave.

### Fixed

- Unit Frames: after a login or `/reload` inside a raid or battleground, the
  raid frames ran down the screen like a staircase, and someone who joined
  later could land on top of another player. They are a straight grid again.
- Chat: a battleground can hide the chat window's lines from addons. The chat
  history saved before is now kept instead of being replaced by nothing.

## 0.2.1 (2026-12-31)

Two small fixes, and the first version on CurseForge. AuroUI is still an early
baseline: most of its in-game checks were not tested step by step yet. Type
`/auro bug` and what you saw when something is wrong.

### Fixed

- Alts: this character's recorded gold could stay behind for a while in a
  dungeon group. It is read again a moment after each change and after a fight.
- Self-checks: a loot roll no longer counts as covering the bags or the meter
  while their window is closed.

## 0.2.0 (2026-12-29)

A new look, bags in groups, a navigation arrow for quests, corpses and
friends, and many fixes. AuroUI is still an early baseline: this build has
been played for a week, dungeons included, but most of its in-game checks
are not ticked yet. Type `/auro bug` and what you saw when something is wrong.

### New

- **Appearance**
  - AuroUI has its own icon, a bull's head, on the minimap button, the
    settings title and the welcome window.
  - `/auro` and the minimap button open on the Overview, a landing page
    with the bull and the story behind the name.
  - **Theme: Aurochs** (the default; Flat gives AuroUI's earlier plain look, Amber accent included) adds horn
    frames round elite, rare and boss targets (configurable per frame and
    unit kind), bull's heads on their nameplates, badges on unit frames,
    iron edges and metal portrait borders on frames without horns, a faint bull behind empty
    action buttons, and a faint bull behind every settings page.
- **Self-checks and report code**
  - AuroUI checks itself while you play: each module's checks run a little
    after login, after combat and when your group or zone changes, and the
    results are kept between sessions.
  - `/auro report code` packs those results, your client build, modules,
    settings and AuroUI's recent problems into a code to paste to a
    developer; `dev/tools/report.lua` reads it.
  - `/auro bug <what is wrong>` notes a problem as you see it, with what was
    going on and a screenshot.
  - The checks also notice things that fail without an error: chat lines
    that never show, chat history that was not kept, a copy window with
    nothing to see, nameplates that were missed. Errors in Blizzard's own
    code that name no addon are kept in AuroUI's log too.
  - When another addon fails, AuroUI's log keeps one short line that names
    it: `/auro logs others`, or the **Others** button in the log window.
    The log also reaches further back: a login takes a few lines, not
    thirty.
- **Navigation**
  - The arrow points to your corpse after you release.
  - Ctrl+right-click on the world map adds a waypoint.
  - Waypoints can be sent to your party, raid, guild or a friend, and TomTom
    users can swap waypoints with you.
  - Broker bars (Titan Panel, ChocolateBar) can show your coordinates and a
    small arrow.
  - **Point to your quest** (on by default) points the arrow at the quest
    you focus in Blizzard's tracker, or else the closest quest you track.
  - The Routes settings and `/auro report` say whether FarstriderLib and
    FarstriderLib Data are installed and turned on.
  - **Navigate to** in a party or raid member's right-click menu makes the
    arrow follow them. Also `/auro nav <name>`, `/auro nav target`,
    `/auro nav stop` and a key binding. In dungeons it points to where they
    were last seen.
- **Unit Frames**: the raid tools can be a two-row strip instead of a block,
  and you choose which buttons it holds.
  Raid cells show only short buffs (a minute or less), so your heals over
  time keep their place instead of Fortitude or Mark of the Wild ("Only
  short buffs", on any frame). Your own buffs and debuffs get a thin accent
  edge once recasting them keeps the time left ("Refresh highlight"), on
  unit frames and on nameplates with "Only your debuffs".
  Your own heals over time show as incoming healing on every frame by
  default ("Your heals over time"), in combat too: where the game hides
  auras, AuroUI times them from your own casts. Food and drink are left out.
- **Probe**: `/auro probe` notes your last casts and reports what the game
  tells addons about your heals and damage over time, in and out of combat.
- **Fishing**: swap into your fishing gear and back (`/auro fishing gear`),
  louder splashes while you fish, and a catch log (`/auro fishing log`).
- **Guild**: a Contents tab for the guild bank, export to a spreadsheet
  (`/auro guild export`), a warning for large withdrawals, and an Open
  window button on the settings page.
- **Chat**: shorter channel names (`[2. T]`), and Alt-click a name to invite.
  A copy button beside the chat menu button, and **Copy chat** in a chat
  tab's right-click menu, open the window's lines as text to copy.
- **Bags**: a **View** button groups the grid by kind of item or by bag, and
  orders it by type, quality, item level or name. By kind is the default. In
  the **Groups** window you drag the groups into any order and make your own,
  from a search if you like. Drop an item on a heading to keep it there.
  Food and drink have a group of their own, and small groups sit side by
  side. Grouped by kind, the filter tabs that repeat the groups are gone;
  your saved searches stay. Right-click a bag on the bag bar to choose what Sort
  puts in it (equipment, consumables, junk and so on: Blizzard's own bag
  roles), to leave it out of sorting, or to never sell junk from it. The
  bank view and your other characters' bags are grouped the same way.
- **Bags**: items in a reagent bag or another special bag carry a colored bar
  and a letter, so you see which ones free no normal space. Those bags' free
  slots are counted apart. Empty slots show the same faint bull as empty
  action buttons; in a special bag they show that bag's picture instead
  (**Bag type behind empty slots**).
- **Bags**: when the window changes size, its top edge stays put and it grows
  downward.
- **Bags**: green arrows on upgrades (never on junk,
  lighter armor or gear that only loses stats).
- **Bags**: an **Alts** button shows what your other characters hold in bags,
  bank and mail or wear, all together or one at a time. One search covers all
  of them and counts each one's matches, and hovering an item lists who has
  it. **Open in Alts** continues in AuroAlts' own window.
- **Alts**: with all characters selected, Professions lists each profession
  once, with who has it and the best skill, and each recipe once with who
  knows it. The Recipes tab is now **Recipe items**: the patterns and
  recipes you hold, and who can learn them.
- **Alts**: a Cooldowns tab for transmutes and other profession cooldowns,
  a chat line when one is ready, and an option to keep tooltips short in
  combat. Copy your characters to another computer, or keep a backup, with
  `/auro alts export` and `/auro alts import`.
- **Nameplates**: give a kind of mob its own color and size
  (`/auro plates unit`).
- **Meter**: a menu button at the left of the header, with the display, the
  segment and past fights, report, second window, unlock, reset and settings.
- **Progress bars**: the experience tooltip says how many quests are ready
  to hand in, not only their experience.

### Changed

- **Info Panel**: the numbers on the progress bars use the readouts' font and
  size, with a soft shadow instead of a heavy outline, so they are easier to
  read. **Bags** counts normal and special bags apart, as the bag window
  does: "1/68 free +7 special".
- **Action Bars, Chat**: in the default layout the action buttons are 40
  (were 36). The bars' top edge stays level with the chat window and the unit
  frames; they grow down and to the sides, and the chat window reaches down
  to the same line. Sizes you picked yourself stay.
- **Unit Frames**: in the default layout the player and target frames sit a
  little higher, their tops level with the chat window and the top row of
  the action bars. The pet frame moves up with them. Above the target, the
  focus is now on the right, with the target of target and the focus target
  on the left, so no frame covers another's icons. Frames you moved yourself stay where you put them.
- **Unit Frames**: party frames show the whole name on its own line, in
  slightly smaller text, with the health numbers under it.
- **Unit Frames**: the player, target, focus, pet, target of target, focus
  target and party frames show current and maximum health by default, also at
  full health. Raid, main tank and boss frames still show only what is
  missing. Settings you changed yourself stay.
- **Unit Frames**: room for a third row of your own buffs and of your
  debuffs. The icons are 30 (were 35), seven a row (were six), so three
  rows of buffs fit above the debuffs. Both top rows stay where they were.
  Set **Icons per row** to 6 for the larger icons. When you have more buffs
  than that, the debuffs step down a row until they fit again; in a fight
  they wait until it ends.
- **Minimap**: the zone name, coordinates and the icons (tracking,
  calendar, addon menu, addon buttons) sit on a thin dark **Header strip**
  above the map, so quest pins no longer cover them. **Header strip
  position** puts it below the map instead. Coordinates are on by default
  and sit on the strip as a second line; Blizzard's own make way. It is on by default; turn it off
  to put everything back inside the map's edges. A new **Show buttons on
  mouseover** option hides the icons until you point at the map. The zone
  name no longer runs under the icons.
- The Info Panel controls the progress bars it shows (experience,
  reputation, honor). While any is on, Action Bars' progress bars above the
  action bars step aside and their settings point to the Info Panel. Both
  pages now use the same names: "status bars" and "strips" are now
  **Progress bars**, and the panel's rested and quest experience are two
  settings. Reputation and honor are on by default along the panel too.
- **Action Bars**: the need, greed and pass windows no longer cover the
  action bars. They show right of the target frame, and `/auro unlock` moves
  them. Turn off **Move loot rolls off the bars** for Blizzard's place.
- **Action Bars**: in the default layout the two right-hand bars stand on
  the same bottom line as the main bars. Bars you moved yourself stay put.
- **Action Bars**: the small armored figure that shows damaged gear no
  longer covers the right-hand bars. It sits above them, and `/auro unlock`
  moves it. Turn off **Move armor damage off the bars** for Blizzard's place.
- **Action Bars**: the picture of a vehicle's seats no longer covers the
  right-hand bars either. The layout editor moves it. Turn off **Move
  vehicle seats off the bars** for Blizzard's place.
- **Minimap**: the group finder's green eye is icon-sized in the map's bottom
  left corner. Turn off **Group finder eye in the corner** for Blizzard's
  place and size.
- **Self-checks**: AuroUI notices when the group finder eye, the armor damage
  figure, the vehicle seats or a loot roll covers one of its frames.
- **Minimap, Navigation**: a middle click on the map and a click on the
  coordinates feed no longer open the calendar and the world map, which could
  break the action bars in the next fight. The calendar icon does it safely;
  the feed opens its settings instead.
- Raid tools open beside the group frames instead of over them, and close
  on Escape, after a one-shot button, or after six seconds with the mouse
  away.
- The newer-version notice also works in dungeon finder and battleground
  groups.
- LibAuro 0.2.0-dev is embedded: smaller addon messages and a GROUP route.
  Peers need this version to read the smaller messages.
- Nameplates: Blizzard's options on the page follow Forever's own: friendly
  players and friendly NPCs are separate, and so are stacking enemy and
  friendly plates.

### Removed

- Action Bars' **Place: Along AuroPanel**. The Info Panel shows its own
  progress bars instead.
- Minimap ping names. Forever doesn't tell addons who pinged.
- Code paths for game functions Forever no longer has.

### Fixed

- Unit Frames: health numbers could stay invisible at full health after
  switching **Health text** away from Missing.
- Unit Frames: a druid's Leader of the Pack icon no longer piles up in the buff
  box and on the unit frames when changing form.
- Unit Frames: heals over time noted for a party or raid member no longer show
  on whoever takes their place in the group, and casts that fail are
  forgotten.
- AuroUI's log no longer stops recording errors for the rest of the session
  after an error whose details the game hides from addons. Errors caused by
  another addon inside Blizzard's code are left out of it.
- Minimap: the pale ring that shows while you stand in a quest area is
  square on the square map (**Quest area ring** turns it off), and turning **Shade quest areas** off now works.
- Minimap: the tracking, calendar, addon menu and addon buttons icons
  sometimes opened the world map or did nothing. That happened when the
  pointer crossed the zone text on its way to them. The zone text and
  calendar icon also work again right after a fight without moving the
  pointer away first, and no longer stop working ("that window could not be
  opened from here") after a click on the map or the tracking icon.
- Info Panel: opening a window from the panel (Menu, Durability, Guild and
  the others) no longer breaks the action bars in the next fight, with
  frozen cooldowns, errors and blocked buttons until a reload. The
  minimap's zone text and calendar icon, and Quick Keybind, open safely too.
  `/auro bars bind` now shows the page with the Keybinds button to click.
- Info Panel: Blizzard's reminders for a menu button ("You have unspent
  Talent points.") no longer float over nothing while the panel holds the
  micro menu. The Menu readout names the window in yellow instead, its tooltip gives
  the reminder and the window's row is colored.
- Progress bars: the reputation and honor bars showed no fill (only the
  experience bar did), on the Info Panel and above the action bars.
- Progress bars: a faction with renown levels, a friendship or rewards past
  the top standing shows its own progress and level, as Blizzard's bar does.
- Boxes: turning a box on, fitting it round frames or naming it while frames
  are unlocked updates its mover at once.
- Nameplates: showing friendly plates and minions, stacking plates and **Keep
  plates on screen** were missing from the page on Forever.
- Alts: items in the bank's seventh, eighth and ninth tabs were not counted.
- Meter: **Open Blizzard's recap** was missing for deaths on Forever.
- Info Panel: the Menu readout lists every button Blizzard's menu has
  (Professions, Legacy and Housing were missing) and none it lacks.
- Bars: the Legacy and Housing buttons have game icons in the micro menu, in
  Blizzard's order, instead of a question mark at the end.
- Fishing: swapping gear says when an item isn't in your bags. It used to
  count it as put on.
- Settings: greyed-out settings name the setting to turn on as the page does,
  and every Navigation and Fishing setting has a description.
- Bags: opening the bank no longer shows "AuroBags has been blocked
  from an action only available to the Blizzard UI". The bags window now
  opens a moment after Blizzard's bank instead of during it, so the bank's
  free first tab for a new character goes through.
- Bars: bar 1 kept showing the old page after a form, stance or vehicle
  change in combat, with an "Invalid frame handle" error.
- The minimap's zone color and the Role accent color used game functions
  Forever doesn't have.
- Guild: other members were no longer told "busy" after a ledger send to
  someone who left the guild.
- Bars: no "StatusTrackingManager.lua:228: attempt to call a nil value"
  error when Blizzard's experience or reputation bar changes while AuroBars
  hides them (seen at logout).
- Unit Frames: the pet's happiness icon shows on Forever, with Blizzard's
  happy, content and unhappy icons.
- Guild: hovering an item on the Contents tab no longer raises an error, and
  shows which tabs hold it.
- Chat: your own repeated messages could be hidden from you if your character
  has a surname, and your name was only highlighted when written in full.
- Chat: the highlight sound no longer plays for messages the repeat filter
  hides, or for your own.
- Chat: **Lines to copy** and **History lines** did nothing above 128, the
  number of lines Blizzard's windows keep. The windows now keep as many as
  you set.
- Chat: the saved history comes back above the login messages instead of
  under them, and right-clicking a name in it can no longer pick up another
  player's line.
- Chat: **Keep what you typed** works with the plain Up arrow (Blizzard wants
  Alt held), in new whisper tabs, and right after you turn AuroChat on.
- Chat: with more tabs than fit, the chat buttons no longer move off to a
  hidden tab. Messages from a guild's Discord get links and highlights too.
- Profile, Alts and report codes: the copy window opened with no code to
  see. Codes now have a small window with a one-line box, already selected,
  above the settings. If a code can't be made, it says why.
- The bug report, `/auro probe`, `/auro logs` and Copy chat windows could be
  blank too. Long text is now shown in parts, with Previous and Next.
- Alts codes are less than half as long: item names, which the other
  computer's game knows, are left out. Codes made before still import.
  Profile codes hold only the settings you changed.
- Chat: **Keep chat history** never saved anything. The lines are now saved
  as you leave the world, before the game clears the settings' defaults at
  logout.

## 0.1.2 (2026-12-20)

- The welcome guides you through two steps: pick modules (or turn on
  everything), then pick a layout.
- The welcome opens a few seconds after login, past the loading screen. It
  comes back next login unless you press Done or Skip.
- `/auro enable all` and `/auro disable all`, and **Turn all on** on the
  Overview page.

## 0.1.1 (2026-12-20)

- A welcome window at your first login explains where to start.
  `/auro welcome` opens it again.

## 0.1.0 (2026-12-20)

- First release: AuroEngine and 14 modules, built and tested offline.
  Only AuroClick and AuroMaps were checked through their full in-game lists.
