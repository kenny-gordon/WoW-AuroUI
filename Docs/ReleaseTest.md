# Release test: 0.2.0

This page covers only what is new since the last release (see
[CHANGELOG.md](../CHANGELOG.md)), so a release is checked in game before it
goes out. It is rewritten for each release. For everything else, use
[TestSession.md](TestSession.md) and [InGameChecks.md](InGameChecks.md).

Part 1 is solo, about 75 minutes. Part 2 needs one friend in a party,
about 30 minutes. Each step says which section of InGameChecks.md to tick.

## How to run it

- Install a build of `main` with every AuroUI folder, plus BugSack (or
  `/console scriptErrors 1`). Restart the client, not just `/reload`.
- Tick a line in InGameChecks.md only when you saw it work, with the client
  build from `/auro probe` after the tick.
- If something fails, write down the step and what you saw, and carry on.
  `/auro report` at the end of a step catches the error.
- `/auro enable all` turns every module on.

## Part 1: Solo

### Step 1. Navigation (20 minutes)

- `/auro enable nav`, then `/way 50 50 Test`: the arrow shows and turns as
  you turn.
- Ctrl+right-click on the world map: a waypoint where you clicked.
- Track two quests in this zone. The arrow points to the closer one. Click
  the other in Blizzard's tracker: the arrow moves to it. Note whether a
  quest in another zone points to the way out of this one.
- Die and release: the arrow points to "Your corpse", and goes once you
  are alive.
- Navigation settings, under Routes: FarstriderLib and FarstriderLib Data
  are listed with their state.
- With a broker bar (Titan Panel or ChocolateBar): the TomTom_Coords and
  TomTom_CrazyArrow feeds show.
- Tick in: M19 (map click, routes status, corpse, quests, broker bar).

### Step 2. Bags (10 minutes)

- Set **Order** to In sections: items sit under headings.
- A piece of gear better than what you wear has a green arrow. Search
  `upgrade` keeps only those.
- With Alts on and a second character recorded, click **Alts**: their bags
  show. `/auro bags alts <name>` opens on that character.
- Tick in: M12 (sections, upgrades and other characters).

### Step 3. Chat (5 minutes)

- Trade and General lines read `[2. T]` and `[1. G]`.
- Alt-click a player's name: they get an invite. A plain click whispers.
- Tick in: M11 (channel names, Alt-click).

### Step 4. Nameplates (10 minutes)

- Target a mob, `/auro plates unit color red` and `/auro plates unit size
  1.3`: every copy of that mob turns red and grows.
- `/auro plates unit list` names it; `/auro plates unit clear` puts it back.
- Tick in: M13 (chosen mobs).

### Step 5. Fishing (10 minutes)

- Wear your fishing gear, `/auro fishing gear save`. Change back, then
  `/auro fishing gear`: the fishing gear goes on. Again: your own gear
  comes back.
- **Louder splashes** on: the effects get louder while you fish, and your
  levels come back after.
- Catch a few fish, then `/auro fishing log`.
- Tick in: M17 (gear, sound, catch log).

### Step 6. Alts and Guild (15 minutes)

- On a character with a transmute or Mooncloth on cooldown, open the
  profession, then `/auro alts cooldowns`: it is listed.
- **Show in combat** off: item tooltips are short in combat.
- At a guild bank, click each tab, then look at the **Contents** tab.
  `/auro guild contents` says when each tab was seen.
- `/auro guild export`: paste the text into a spreadsheet; the columns
  line up.
- Guild settings page: **Open window** opens the guild window.
- Tick in: M15 (cooldowns and tooltip options), M16 (contents, export and
  warnings).

### Step 7. Wrap up (5 minutes)

- `/auro report`: no `[FAIL]` line. Copy it, and check BugSack.

## Part 2: With a friend

### Step 8. Raid tools (10 minutes)

- Join a party and open the Raid tab: the drawer sits beside the party
  frames, not over them. Escape closes it, and so does six seconds with
  the mouse away.
- Set **Drawer layout** to Strip, then turn off its parts one at a time:
  each one goes. Set it back to Block.
- As leader, Ready starts a ready check and closes the drawer.
- Tick in: M5f (drawer beside the frames, strip).

### Step 9. Sharing waypoints (10 minutes)

- Right-click the arrow, Send to party: your friend gets the waypoint.
- If your friend runs TomTom, have them send you one back. With **Accept
  shared waypoints** off, nothing arrives.
- Tick in: M19 (sharing).

### Step 10. Navigate to your friend (10 minutes)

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

## After the release

The newer-version notice only runs on release builds, so check it once
0.2.0 is out: in a party with you on 0.2.0 and a friend still on 0.1.2,
about 20 seconds after their login they get one line about the newer
AuroUI. The dungeon finder case can only be seen once a release newer than
0.2.0 exists. Tick in: G (version notice).
