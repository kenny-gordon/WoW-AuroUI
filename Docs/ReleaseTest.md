# Release test: 0.2.0

This page covers only what is new since the last release (see
[CHANGELOG.md](../CHANGELOG.md)), so a release is checked in game before it
goes out. It is rewritten for each release. For everything else, use
[TestSession.md](TestSession.md), [InGameChecks.md](InGameChecks.md) and
[MoreChecks.md](MoreChecks.md).

Part 1 is solo, about 95 minutes. Part 2 needs one friend in a party,
about 35 minutes. Steps 1 to 3 matter most: they cover what is on by default
and the fixes. You can stop after any step and go on later.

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
  `/auro bug step 2, trade lines are missing`, and carry on. It saves your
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

### Step 1. The new look (15 minutes)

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

### Step 2. Chat (10 minutes)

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

### Step 3. Bars and auras in combat (10 minutes)

- `/reload`. From the Info Panel's Menu readout, open and close Character,
  Professions and Spellbook, and open the character window from Durability.
  Then fight a training dummy: cooldowns run on the bars, every button
  works, and `/auro logs` has no `taint.blocked` entry.
- On the dummy, press Shift+2, then Shift+1: bar 1 changes page and
  back. If you have forms, stances or stealth, change those in combat too.
- Put a damage over time on the dummy and let it run down: near the end its
  icon under the target frame gets a thin accent edge.
- Cast your heals and damage over time, then `/auro probe`, and keep the
  text. If you are in a dungeon later, do the same there in combat. Send
  both with your results: they decide how your own heals can be shown.
- On a hunter with a pet out: the pet frame shows its happiness icon.
- Tick in: M7 (bar 1 paging), M10 (windows from the panel, then a fight),
  M5b (pet happiness). The refresh highlight
  is ticked in step 11.

### Step 4. Navigation (15 minutes)

- `/way 50 50 Test`: the arrow shows and turns as you turn.
- Ctrl+right-click on the world map: a waypoint where you clicked.
- `/way reset all`, then track two quests in this zone. The arrow points to
  the closer one. Click the other in Blizzard's tracker: the arrow moves to
  it. Note whether a quest in another zone points to the way out of this one.
- Die and release: the arrow points to "Your corpse", and goes once you
  are alive.
- With a broker bar (Titan Panel or ChocolateBar): the TomTom_Coords and
  TomTom_CrazyArrow feeds show.
- Tick in: M19 (map click, corpse, quests, broker bar).

### Step 5. Bags and bank (10 minutes)

- Click **View** and choose By kind: items sit under headings. Right-click a
  bag on the bag bar, choose Consumables and sort: they move into that bag.
- A piece of gear better than what you wear has a green arrow. Search
  `upgrade` keeps only those.
- With a second character recorded, click **Alts**: what they
  hold shows, and a search counts each one's matches.
  `/auro bags alts <name>` opens on that character.
- Open the bank: no "blocked from an action" message. Best on a character
  who has never used the bank, who also gets the free first tab.
- Tick in: M12 (groups, bag roles, upgrades and other characters; opening the bank).

### Step 6. Nameplates and menus (10 minutes)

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

### Step 7. Fishing (10 minutes)

- Wear your fishing gear, `/auro fishing gear save`. Change back, then
  `/auro fishing gear`: the fishing gear goes on. Again: your own gear
  comes back.
- **Louder splashes** on: the effects get louder while you fish, and your
  levels come back after.
- Catch a few fish, then `/auro fishing log`.
- Tick in: M17 (gear, sound, catch log).

### Step 8. Alts and Guild (15 minutes)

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

### Step 9. Send the results (2 minutes)

- `/auro report code`: copy the code and send it with your notes, the probe
  text and anything BugSack caught.

## Part 2: With a friend

Your friend needs this same build. Run `/auro report clear` first.

### Step 10. Raid tools (10 minutes)

- Join a party and open the Raid tab: the drawer sits beside the party
  frames, not over them. Escape closes it, and so does six seconds with
  the mouse away.
- Set **Drawer layout** to Strip, then turn off its parts one at a time:
  each one goes. Set it back to Block.
- As leader, Ready starts a ready check and closes the drawer.
- Tick in: M5f (drawer beside the frames, strip).

### Step 11. Raid cells (5 minutes)

- Play a priest or druid for this one. As leader, press To raid in the
  raid tools, then cast Fortitude or Mark of the Wild and a heal over time
  on yourself. Your raid cell shows the heal over time and not the long
  buff. Near its end the heal's icon gets the thin accent edge.
- Turn **Only short buffs** off for the raid frames: the long buff shows
  too. Turn it back on, then press To party.
- Tick in: M5d (raid cell buffs, refresh highlight).

### Step 12. Sharing waypoints (10 minutes)

- Right-click the arrow, Send to party: your friend gets the waypoint.
- If your friend runs TomTom, have them send you one back. With **Accept
  shared waypoints** off, nothing arrives.
- Tick in: M19 (sharing).

### Step 13. Navigate to your friend (10 minutes)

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

### Step 14. Send the results (2 minutes)

- `/auro report code` again, while you are still in the party.

## After the release

The newer-version notice only runs on release builds, so check it once
0.2.0 is out: in a party with you on 0.2.0 and a friend still on 0.1.2,
about 20 seconds after their login they get one line about the newer
AuroUI. The dungeon finder case can only be seen once a release newer than
0.2.0 exists. Tick in: G (version notice).
