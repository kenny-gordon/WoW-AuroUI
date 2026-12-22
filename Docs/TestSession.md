# In-game test session

[InGameChecks.md](InGameChecks.md) has the essential checks, about 180, and
[MoreChecks.md](MoreChecks.md) every detailed one. This page picks the ones
that matter most and puts them in an order you can play through in one
sitting, about two hours, solo, on one character.

It starts with AuroEngine, because every module depends on it, then the
modules that are on screen all the time (unit frames, bars, tooltips, chat,
bags, the info panel), then the combat modules. Group, raid, dual spec and
the smaller modules come in later sessions.

## How to run it

- Go through the steps in order. Each one says what to do, what you should
  see, and which section to tick. InGameChecks.md uses the same section
  names (M1, M5a and so on) under each module; a line that isn't there is
  in MoreChecks.md.
- Tick a line there only when you saw it work. A step often tries only
  part of a line; leave the line open until every part of it has been
  seen. Put the client build from `/auro probe` after the tick.
- If something fails, write down the step number and what you saw, then
  carry on. One `/auro report` at the end of the step catches the error
  for you.
- Stop after any step if you run out of time. The next session starts
  where you stopped.

## Before you start (5 minutes)

- Install the current build, with every AuroUI folder.
- Turn on only AuroUI's addons and BugSack (or `/console scriptErrors 1`).
- Use a character who is not max level, in a city with a training dummy,
  a bank, a mailbox and a merchant close by.
- **Restart the game client** (not just `/reload`), so every file loads.

## Part 1: AuroEngine

### Step 1. First login (5 minutes)

- Log in. Expect no errors, at most one chat line about settings being
  reset, and the welcome window a few seconds after the loading screen.
  Read it: is it clear what to do next? Go through it: tick a module, try
  Turn on everything, pick a layout, then Done. `/reload`: it stays closed.
  `/auro welcome` brings it back.
- `/auro` opens the settings window on the Overview page.
- `/auro probe`: a copy window opens. Copy it and keep it to send with your
  results; it shows what the client offers AuroUI.
- `/auro version` lists the addons with one version and no warning.
- Tick in: M1 (first line), M2a (first line), M4b (`/auro probe` out of
  combat), M2b (`/auro version`).

### Step 2. The safety net: logs and bug reports (5 minutes)

Do this early, so every later problem is easy to report.

- `/auro logs` opens the log window. The filters work and Clear empties it.
- `/auro report` opens a copy window with the client build, one line per
  module and no character or profile name in it.
- `/reload`, then `/auro logs`: the last session is still there.
- Tick in: M2b (`/auro logs`, after `/reload`, `/auro report`).

### Step 3. The settings window (10 minutes)

- The window is flat: no gold Blizzard buttons, checkboxes or sliders.
- The sidebar lists the modules by plain name (Action Bars, Unit Frames
  and so on). Click a few: each page has an On switch at the top right.
- Toggles, sliders, choices and the mouse wheel all work.
- Search for "palette": it finds it and jumps there.
- Drag the corner grip, move the window, `/reload`: same size and place.
- Escape closes it.
- Tick in: M3a (first, toggles, drag, Escape), M1 (search), R1 (On
  switch), T (plain names, two columns).

### Step 4. Profiles (10 minutes)

- On the Profiles page, create a new profile: the look and frame places go
  to defaults at once. Switch back to Default: your settings return.
- Copy the current profile under a new name, then delete it. Deleting asks
  first. Default and the active profile cannot be deleted.
- Start a fight with the training dummy and try to switch profile: it is
  refused with one chat line.
- Tick in: M2a (profiles, copy, delete, combat), R1 (Profiles page).

### Step 5. Look and layout editor (10 minutes)

- Turn on Unit Frames first, so there is something to move:
  `/auro enable AuroFrames`.
- Appearance page: change the palette, accent and opacity. Frames and the
  window repaint at once.
- `/auro unlock`: movers and the toolbar show. Drag the player frame,
  lock, `/reload`: it stays where you put it.
- Unlock again, click a frame and use the arrow keys: it moves by 1 pixel.
  Ctrl+Z undoes it.
- While unlocked, hit the training dummy: the editor closes with one chat
  line, the arrow keys move your character again, and `/auro unlock` is
  refused until combat ends.
- Layout page, reset positions (second click to confirm): frames go back.
- Tick in: M1 (palette, unlock, drag, reset), M4c (select and arrow
  keys, undo, combat while unlocked).

## Part 2: The modules you see all the time

Turn each module on at the start of its step, so a new error points at
that module.

### Step 6. Unit frames (15 minutes)

Unit Frames is already on from step 5.

- Player, target, focus, pet and target of target show. Blizzard's frames
  are gone.
- Target the dummy and hit it: health text and the portrait numbers show
  in combat, with no error.
- Left-click targets, right-click opens the menu, in combat too.
- Cast a spell with a cast time: AuroUI's cast bar shows and Blizzard's
  does not. Move to cancel one: it reads Interrupted.
- Your buffs show left of the minimap. Right-click a buff out of combat:
  it is cancelled. Hover one: its tooltip shows.
- Target something with buffs or your debuffs: icons show under the frame.
- Target a mob with a long name: the name shrinks beside the health
  number instead of running under it.
- `/auro disable AuroFrames`: Blizzard's frames, cast bar and buffs come
  back and work, with no reload. Turn it on again.
- Tick in: M5a (first, health text, clicks, turn off), M5b (portrait
  numbers), M5c (first), M5d (first, right-click, tooltip, turn off),
  Frame auras (first), F (long name).

### Step 7. Action bars (15 minutes)

- `/auro enable AuroBars`.
- Buttons are flat squares with a 1 px border. Hotkeys are short.
- Target the dummy from too far away: the icon turns red, then normal in
  range.
- Use a spell with a 10 second or longer cooldown: it greys out until it is
  ready. The global cooldown greys nothing.
- Shift+2 turns bar 1 to page 2. Change form or stance (if your class has
  one), also in combat: bar 1 follows, with no error.
- The experience bar shows above the bars; hover it for the details.
- Point at the bottom right corner: the micro menu and bag bar fade in.
  Click a game icon and a bag: they open.
- `/auro bars disable`: Blizzard's bars, micro menu, bag bar and status
  bars come back with no reload. Turn it on again.
- Tick in: Buttons (Flat, out of range, cooldown, disable), Bar 1 paging
  (defaults), Progress bars (first, hover), M2 (first, click), R1 (combat
  paging).

### Step 8. Tooltips (5 minutes)

- `/auro enable AuroTips`.
- Hover a mob, an item in your bags and a spell on your bars: each has
  the flat dark panel with a 1 px border.
- Hover a player: class-colored name and border, and item level.
- `/auro tips ids` adds ID lines; again removes them.
- `/auro tips disable`: Blizzard's tooltips come back. Turn it on again.
- Tick in: M6 (hover, player, ids, disable).

### Step 9. Chat (10 minutes)

- `/auro enable AuroChat`.
- Chat windows get a flat panel and flat tabs. Press Enter: the edit box
  is flat with an accent border.
- Whisper yourself a message with www.example.org: it shows as a link, and
  clicking it opens a box to copy it.
- Item and player links look as they do without AuroChat.
- `/auro chat copy` shows the window's lines as plain text.
- `/reload`: the last lines come back, then "-- end of chat history --".
- `/auro chat disable`: Blizzard's chat comes back. Turn it on again.
- Tick in: M11 (first, edit box, links, link look, copy, history, disable).

### Step 10. Bags (10 minutes)

- `/auro enable AuroBags`.
- Press B: one flat window with every bag. Press B again: it closes.
- Right-click gear: it is equipped. Hover items: tooltips and comparison.
- Search "linen" (or any item you carry): the rest dims.
- Visit the merchant: the window opens. Drag a grey item onto the junk
  button, then click Sell: the junk sells and the total prints.
- Visit the bank and the mailbox: the window opens. Right-click an item at
  the bank: it goes into the bank.
- `/auro bags disable`: Blizzard's bags work again. Turn it on again.
- Tick in: M12 (first, right-click, search, merchant, junk, bank, disable).

### Step 11. Info panel (10 minutes)

- `/auro enable AuroPanel`.
- A flat bar runs along the bottom edge with zone, friends, guild, gold,
  bags, durability and time. The action bars sit above it, not under it.
- Hover each readout: a tooltip. Click Zone, Friends, Bags and Time: each
  opens its window.
- `/auro panel disable`: the bar goes and frames move back down. Turn it
  on again.
- Tick in: M10 (first, reserved space, hover and clicks, disable).

## Part 3: Combat modules

### Step 12. Nameplates (10 minutes)

- `/auro enable AuroPlates`, near enemies and friends.
- Plates are flat with the name above the bar.
- Target an enemy: its border brightens. Hit it: a cast bar shows when it
  casts, and nothing errors.
- `/auro plates disable` (out of combat): Blizzard's plates come back at
  once. Turn it on again.
- Tick in: M13 (first, target, casts, disable).

### Step 13. Damage meter (10 minutes)

- `/auro enable AuroMeter`.
- The meter shows bottom left above the chat. Hit the dummy: bars fill and
  update every second, in combat too, with no error.
- Click the header: it changes display. Hover your bar after combat: rank,
  value and top spells.
- `/auro meter disable`: Blizzard's meter comes back. Turn it on again.
- Tick in: M14 (first, in combat, header, hover, disable).

## Part 4: Wrap up (5 minutes)

- With every module on, `/auro report`: each module has an `[ ok ]` line
  and none says `[FAIL]`. Copy it.
- Check BugSack and `/auro logs` for anything blamed on AuroUI.
- Send the probe from step 1, the report and your notes.
- Tick in: M2b (`/auro report` with every module on).

## Later sessions

These need other players, a second spec or a special place, so they are
left out of the first pass. Each has its own section in MoreChecks.md.

1. **Groups**: party, raid, main tanks, bosses and raid tools (M5e, M5f),
   and AuroMeter's threat display. Needs a party or raid.
2. **Dual spec**: profile switching with talent groups (M2a, M5d).
3. **Layouts**: Classic and Modern, side by side with Blizzard's (L4 and
   L5, B, M).
4. **The rest of each module's list**: the settings this pass skipped.
5. **Smaller modules**: AuroAlts, AuroGuild, AuroFishing and
   AuroNavigation (M15, M16, M17, M19).
