# Release test: 0.3.0

This page covers what is new since the last release (see
[CHANGELOG.md](../CHANGELOG.md)), so a release is checked in game before it
goes out. 0.2.0, 0.2.1 and 0.2.2 went out before these steps were played, so they
stay here until they are. New steps join them as 0.3.0 takes shape. For everything else, use
[TestSession.md](TestSession.md), [InGameChecks.md](InGameChecks.md) and
[MoreChecks.md](MoreChecks.md).

Part 1 is solo, about 115 minutes. Part 2 needs one friend in a party,
about 35 minutes. Steps 1 to 4 matter most: step 1 is what no self-check
can see, and the rest cover what is on by default and the fixes. You can stop after any step and go on later.

## How to run it

- Install a build of `main` with every AuroUI folder, plus BugSack (or
  `/console scriptErrors 1`). Restart the client, not just `/reload`.
- `/auro enable all` turns every module on. Then `/auro report clear`, so
  the self-checks start fresh for this build.
- Before you start, type `/auro report code`: a small window shows a code in
  a one-line box, and Ctrl+C copies it. If it is blank, say so before you
  play on, because every result is sent that way.
- Each step says which section to tick: InGameChecks.md if the line is
  there (same section names), otherwise MoreChecks.md. Tick a line only
  when you saw all of it work, with the client build after the tick.
- If something fails, type `/auro bug` and what you saw, such as
  `/auro bug step 3, trade lines are missing`, and carry on. It saves your
  words with a screenshot, and the report code includes them.

You don't need to run `/auro report` after each step. AuroUI checks itself
while you play, and one `/auro report code` at the end of each part holds:

- your client build, and whether every module is running;
- whether each movable frame has a size and is on screen;
- AuroUI's own errors, and errors in Blizzard's code that no other addon
  is named in, with what you were doing at the time;
- your `/auro bug` notes, and whether chat lines and chat history arrive;
- whether FarstriderLib and FarstriderLib Data are installed and on.

It can't see how things look. So the steps below are the parts that need
your eyes, and BugSack still matters.

## Part 1: Solo

### Step 1. Only your eyes can confirm these (20 minutes)

AuroUI's own checks pass on these, but only you can see whether they look
right. Take a screenshot of anything that doesn't.

- Default layout: the two right-hand bars end level with the bottom of the
  main bars. The chat panel, the player and target frames and the top bar
  row share one top line.
- With damaged gear, the small armored figure sits above the right-hand
  bars, not over them, also after a fight and after a loading screen.
- With more than 14 buffs, the third row stops just above the debuffs, and
  the 30 pixel icons are large enough to read. With more than 21, the
  debuffs step down a row, and go back up later.
- Queue in the group finder: the green eye is icon-sized in the minimap's
  bottom left corner and covers no buffs. Its menu opens.
- Stand in a quest area: the ring on the minimap is square and no round ring
  shows.
- In a group, when a need or greed window comes up: it shows between the
  target frame and the right-hand bars, and its buttons work.
- On a mount or vehicle with seats: the picture of the seats is clear of the
  right-hand bars. Skip this if you have none.
- Click the map once, then the calendar icon and the zone name: the calendar
  and the world map open. Close them, then fight: every
  action button works. A middle click on the map only says where the
  calendar is.
- `/auro logs others`: each entry's message starts with another addon's
  name. No entries is fine too. `/auro logs` shows one line per login for the modules, not
  thirty.
- The player, target and pet frames show current and maximum health, also at
  full health.
- On a druid with Leader of the Pack, change form a few times: its icon shows
  once, in the buff box and on the frames.
- Tick in: M7 (right-hand bars, armor damage, loot rolls, vehicle seats),
  M5a (health text),
  M5d (third row), M9 (group finder, quest area ring, calendar), M2b (other
  addons in the log).

### Step 2. The new look (15 minutes)

- `/auro` opens on the Overview with the AuroUI wordmark. The minimap
  button is the gold bull.
- Target an ordinary mob: no horns. Target an elite or a city guard: horns
  round the target frame at once. Text stays easy to read on every frame.
- Appearance, **Theme** Flat: horns, badges and bulls go without a reload.
  **Reset theme to defaults** (click twice) brings Aurochs back.
- Minimap: the zone name, coordinates and icons sit on a strip above the
  map. **Header strip position** Below the map moves it under. **Show
  buttons on mouseover** hides the icons until you point at the map.
- With the Info Panel on, the experience bar runs along the panel and none
  shows above the action bars. Watch a faction: its bar has a colored fill
  and shows the same level and numbers as the reputation window.
  Turn the Info Panel off: the bars come back above the action bars.
- Tick in: M3b (Aurochs theme), M9 (header strip, position, mouseover),
  M10 (who controls the progress bars).

### Step 3. Chat (10 minutes)

- Trade and General lines read `[2. T]` and `[1. G]`.
- Lines from other players keep arriving in every channel you have joined,
  and a line you send in General shows up.
- Alt-click a player's name: they get an invite. A plain click whispers.
- The copy button beside the chat menu button, and **Copy chat** in a chat
  tab's right-click menu, open that window's lines. Ctrl+C, then paste them
  somewhere.
- With **Keep chat history** on (the default), say something, `/reload`,
  then log out and in: each time the last lines come back once, then
  "-- end of chat history --", above this login's own messages.
- Press Enter, then the Up arrow: the last line you sent comes back.
- Tick in: M11 (channel names, Alt-click, copy button, history) and the check
  for **Keep what you typed**.

### Step 4. Bars and auras in combat (10 minutes)

- `/reload`. From the Info Panel's Menu readout, open and close Character,
  Professions and Spellbook, and open the character window from Durability.
  Then fight a training dummy: cooldowns run on the bars, every button
  works, and `/auro logs` has no `taint.blocked` entry.
- On the dummy, press Shift+2, then Shift+1: bar 1 changes page and
  back. If you have forms, stances or stealth, change those in combat too.
- Put a damage over time on the dummy and let it run down: near the end its
  icon under the target frame gets a thin accent edge.
- With a character that has a heal over time, in a dungeon fight: cast it on
  yourself and on a party member. A lighter strip on the right frame shows
  what it will still heal, and shrinks with each tick.
- On a hunter with a pet out: the pet frame shows its happiness icon.
- Tick in: M7 (bar 1 paging), M10 (windows from the panel, then a fight),
  M5b (pet happiness), M5d (heals over time). The
  refresh highlight is ticked in step 12.

### Step 5. Navigation (15 minutes)

- `/way 50 50 Test`: the arrow shows and turns as you turn.
- Ctrl+right-click on the world map: a waypoint where you clicked.
- `/way reset all`, then track two quests in this zone. The arrow points to
  the closer one. Click the other in Blizzard's tracker: the arrow moves to
  it. Note whether a quest in another zone points to the way out of this one.
- Die and release: the arrow points to "Your corpse", and goes once you
  are alive.
- With a broker bar (Titan Panel or ChocolateBar): the TomTom_Coords and
  TomTom_CrazyArrow feeds show. A click on the coordinates opens the
  settings, not the world map.
- Tick in: M19 (map click, corpse, quests, broker bar).

### Step 6. Bags and bank (10 minutes)

- Click **View** and choose By kind: items sit under headings. Right-click a
  bag on the bag bar, choose Consumables and sort: they move into that bag.
- A piece of gear better than what you wear has a green arrow. Search
  `upgrade` keeps only those.
- With a second character recorded, click **Alts**: what they
  hold shows, and a search counts each one's matches.
  `/auro bags alts <name>` opens on that character.
- Search `finished`: each item left has a green check mark, and its tooltip
  says why. With Questie, check two of them against quests you remember doing.
- Tick in: M12 (groups, bag roles, upgrades and other characters; opening the bank).

### Step 7. Nameplates and menus (10 minutes)

- Target a mob, `/auro plates unit color red` and `/auro plates unit size
  1.3`: every copy of that mob turns red and grows.
- `/auro plates unit list` names it; `/auro plates unit clear` puts it back.
- Nameplates page, Blizzard settings: **Show friendly NPC plates** shows
  plates on townspeople, **Stack enemy plates** moves a pack's plates apart,
  and **Keep plates on screen** holds a tall enemy's plate at the edge.
- The micro menu has no question mark icon, and the Info Panel's Menu readout
  lists the same buttons as the micro menu.
- After a death, in the meter's Deaths display, click it, then **Open
  Blizzard's recap**: the game's own window opens.
- Tick in: M13 (chosen mobs, friendly plates, on screen), M10 (Menu),
  M14 (recap), M (Legacy and Housing icons).

### Step 8. Fishing (10 minutes)

- Wear your fishing gear, `/auro fishing gear save`. Change back, then
  `/auro fishing gear`: the fishing gear goes on. Again: your own gear
  comes back.
- **Louder splashes** on: the effects get louder while you fish, and your
  levels come back after.
- Catch a few fish, then `/auro fishing log`.
- Tick in: M17 (gear, sound, catch log).

### Step 9. Alts and Guild (15 minutes)

- On a character with a transmute or Mooncloth on cooldown, open the
  profession, then `/auro alts cooldowns`: it is listed.
- **Show in combat** off: item tooltips are short in combat.
- `/auro alts export`, copy the code (Ctrl+C), then on your other computer
  `/auro alts import`: it says how many characters were added, and they
  show in the window. Importing it again adds nothing. Both computers need
  this build.
- At a guild bank, click each tab, then look at the **Contents** tab.
  `/auro guild contents` says when each tab was seen.
- `/auro guild export`: paste the text into a spreadsheet; the columns
  line up.
- Guild settings page: **Open window** opens the guild window.
- Tick in: M15 (cooldowns and tooltip options, another computer), M16
  (contents, export and warnings).

### Step 10. Send the results (2 minutes)

- `/auro report code`: copy the code and send it with your notes and anything
  BugSack caught.

## Part 2: With a friend

Your friend needs this same build. Run `/auro report clear` first.

### Step 11. Raid tools (10 minutes)

- Join a party and open the Raid tab: the drawer sits beside the party
  frames, not over them. Escape closes it, and so does six seconds with
  the mouse away.
- Each party frame shows the whole name on its own line, with the health
  numbers under it, also at full health.
- Set **Drawer layout** to Strip: two rows beside the party frames, with
  nothing cut off. Then turn off its parts one at a time:
  each one goes. Set it back to Block.
- As leader, Ready starts a ready check and closes the drawer.
- Tick in: M5f (drawer beside the frames, strip), M5e (party names and health).

### Step 12. Raid cells (5 minutes)

- Play a priest or druid for this one. As leader, press To raid in the
  raid tools, then cast Fortitude or Mark of the Wild and a heal over time
  on yourself. Your raid cell shows the heal over time and not the long
  buff. Near its end the heal's icon gets the thin accent edge.
- Turn **Only short buffs** off for the raid frames: the long buff shows
  too. Turn it back on, then press To party.
- Tick in: M5d (raid cell buffs, refresh highlight).

### Step 13. Sharing waypoints (10 minutes)

- Right-click the arrow, Send to party: your friend gets the waypoint.
- If your friend runs TomTom, have them send you one back. With **Accept
  shared waypoints** off, nothing arrives.
- Tick in: M19 (sharing).

### Step 14. Navigate to your friend (10 minutes)

- Outdoors, right-click your friend's party frame and pick **Navigate
  to**: the arrow points at them and follows as they move. The menu then
  says **Stop navigating**. Try it with Blizzard's frames too (Frame type
  Blizzard).
- `/auro nav <start of their name>`, then `/auro nav stop`.
- Bind **Navigate to your target** (Key Bindings, under AddOns), target
  your friend and press it twice: it follows, then stops.
- Your friend enters a dungeon while you stay outside: the arrow says
  "(last seen here)". They leave the group: it stops and says so.
- Tick in: M19 (navigate to a group member).

### Step 15. Send the results (2 minutes)

- `/auro report code` again, while you are still in the party.

## Version notice

The newer-version notice only runs on release builds, so check it with the
released zips: in a party with you on 0.2.0 and a friend still on 0.1.2,
about 20 seconds after their login they get one line about the newer
AuroUI. The dungeon finder case can only be seen once a release newer than
0.2.0 exists. Tick in: G (version notice).
