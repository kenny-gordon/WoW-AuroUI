# More in-game checks

Every detailed in-game check, sorted by the build step that added it. The
essential ones are copied to [InGameChecks.md](InGameChecks.md), and only
those count toward [Status.md](Status.md). The rest are here for a deeper
pass on one module, or when a change touches that area.

Tick a line here when you saw it work, with the client build from
`/auro probe` after the tick. If the same line is in InGameChecks.md, tick
it there too.

## M1: Engine layout editor and appearance

Not yet run.

- [ ] First login with no saved data: no errors, and the welcome opens a few
  seconds later. Its module ticks, Turn on everything and layout buttons
  work inside it. After Done or Skip it stays closed at the next login;
  `/auro welcome` shows it again. `/auro` opens the settings window on the
  Overview page.
- [x] (build 71542) `/auro unlock` shows a labeled mover over each AuroFrames frame and the
  Grid, Snap and Lock toolbar.
- [x] (build 71542) Dragging a mover moves its frame. After `/reload`, the frame is still there.
- [ ] Escape, the Lock button and `/auro lock` each close the editor.
- [ ] `/auro grid` shows the grid while unlocked. Changing the spacing on the
  Layout page redraws it, and Snap lands frames on grid lines.
- [ ] Starting a fight (attack a training dummy) while dragging drops the mover
  back, closes the editor and prints one chat line. `/auro unlock` is refused
  until combat ends.
- [ ] `/auro positions` and the Layout page's reset buttons move frames back to
  their defaults, after a second click to confirm.
- [ ] On the Appearance page, each palette, accent (including Class) and opacity
  repaints frames and the settings window immediately, in and out of combat.
  The settings window stays fully opaque.
- [ ] Settings search finds "palette", "grid" and "snap" and jumps to them.

## M2a: Engine data: AceDB, profiles and dual spec

Not yet run. The first login after updating resets AuroUI's development
settings once, with a chat line saying so.

- [ ] First login: one chat line about the reset, no errors. `/auro db` says
  "First recorded session". After `/reload`, `/auro db` says sessions are
  being kept.
- [ ] `/auro` opens on Overview, and the sidebar starts with Profiles, Layout,
  Appearance.
- [x] (build 71542) Profiles page: create a profile from the Overview (New). The palette and
  frame positions change to defaults at once, with no reload. Switching back
  to Default brings your settings back.
- [ ] "Use a profile just for this character" creates a profile named after the
  character with the same settings. "Use the shared Default profile" returns.
- [x] (build 71542) Log in on a second character: it uses Default.
- [ ] Copy (Overview) makes a new profile with the current settings.
  `/auro profile from <name>` copies another profile into the active one.
- [x] (build 71542) Deleting a profile asks first, and lists any character still using it.
  Default and the active profile cannot be deleted.
- [ ] `/auro reset` asks, then returns the active profile to defaults.
  `/auro reset AuroFrames` restores only AuroFrames.
- [x] (build 71542) Profile changes are refused during combat (training dummy) with one
  chat line.
- [ ] **Dual spec** (needs dual spec bought at a class trainer): turn on
  "Switch profile with talent group", give talent group 2 another profile,
  then switch spec. The profile changes once the switch finishes, with one
  chat line. Switching back returns the first profile.
- [ ] Log out on talent group 2 and back in: that group's profile is active
  from the start.
- [ ] Turning dual spec off returns to the profile used before it was on.
- [ ] Nothing in BugSack during any of the above.

## M2b: Engine module platform

AuroFrames and AuroBars now use the engine's on/off switch. Their old
"enabled" setting carries over the first time each profile is used.

- [ ] `/auro modules` lists AuroFrames and AuroBars as on or off, matching what
  you had before this update.
- [ ] `/auro enable AuroFrames` shows the preview at once; `/auro disable
  AuroFrames` hides it and its movers. The Enable/Disable button on its page
  does the same.
- [ ] On a training dummy, in combat: `/auro disable AuroFrames` says it will
  turn off after combat, and it does when combat ends.
- [ ] `/auro bars enable` shortens hotkeys; `/auro bars disable` restores the
  original text, also after `/reload`. Rebinding a key while on keeps it short.
- [ ] AuroFrames settings (health values, unit width/height, markers, cast
  bars) apply at once out of combat and after combat when changed in combat.
- [ ] New profile: both previews start off. Switching back turns them on again.
- [ ] `/auro logs` opens the diagnostics window with this session's start;
  All, Errors and Warnings filter it; the text can be selected and copied.
  A long log is in parts: **Next** and **Previous** turn them.
  Clear empties it.
- [ ] After `/reload`, `/auro logs` still shows the previous session.
- [ ] `/auro report` and the log window's **Bug report** button open a copy
  window: client build, a "Now:" line (layout, combat, modules on), a
  `[ ok ]`/`[warn]`/`[FAIL]` line per module, the missing client APIs and
  events (send these), and this session's problems with "While:" and "Steps
  before it:". No character or profile name appears in it.
- [ ] After an error or a blocked action in another addon, `/auro logs others`
  has a line that starts with that addon's name.
- [ ] `/auro debug` turns detailed logging on and stays on after `/reload`;
  `/auro debug` again turns it off.
- [ ] `/auro probe`: the "Restricted unit values" part, out of combat and in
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
- [ ] Play a few minutes, fight something and `/reload`: a new code has more
  self-checks, with the place (solo, party, world) beside them.
  `/auro report clear` empties the list.
- [ ] `/auro bug` and a few words says "noted, with a screenshot", and a new
  picture is in the game's Screenshots folder. After `/reload`,
  `/auro logs warnings` still shows your words.
- [ ] With AuroBars on, a second bar addon that takes the micro menu or bag
  bar makes the Bars line warn "... was taken back by Blizzard or another
  addon." instead of failing silently.
- [x] (build 71542) `/auro version` lists AuroEngine, AuroFrames and AuroBars with the same
  version and no warning at login.
- [ ] `/auro help` lists the new commands.
- [ ] Shortcuts (ENG-11): `/abags`, `/abars`, `/aframes`, `/aplates`,
  `/atips`, `/apanel`, `/amaps`, `/achat`, `/ameter`, `/aalts` and `/aclick`
  each do what `/auro <command>` does. With a module off, its shortcut says so.
- [ ] Nothing in BugSack during any of the above.

## M3a: Engine look

New font, icon and Lua files: **restart the game client** (a `/reload` does
not load new files).

- [ ] `/auro` opens a flat window: no gold Blizzard buttons, checkboxes,
  sliders or scroll bars anywhere. Text is Blizzard's Friz Quadrata; numbers
  (cooldowns, counts, values) are Arial Narrow.
- [ ] Borders are one crisp pixel at UI scale 0.64, 0.8 and 1 (System >
  Graphics > UI Scale). Changing the scale with the window open keeps them
  crisp.
- [ ] Sidebar: Setup (Profiles, Layout, Appearance), then Frames (AuroFrames)
  and Combat (AuroBars), with their icons. Search filters it.
- [ ] Toggles, sliders, the arrow choices and the drop-down list work with the
  mouse; the mouse wheel scrolls pages and the sidebar.
- [ ] **Show advanced settings** shows and hides advanced rows. A disabled row
  reads "Unavailable: ..." and cannot be changed.
- [ ] The footer shows "Saved: ..." after a change, and changes waiting for
  combat while on a training dummy.
- [ ] Drag the corner grip: the page reflows. Move the window, `/reload`:
  same size and place. Minimise: a restore bar; click it to restore.
- [ ] Appearance: palette, accent, font and opacity repaint the window live.
  **Retry fonts** is greyed out ("every font loaded").
- [ ] `/auro controls` opens the gallery; every control there works.
- [ ] `/auro logs`: flat window, the active filter has an accent border,
  Clear asks for a second click.
- [ ] `/auro unlock`: movers and toolbar in the same flat style; the grid is
  one pixel wide.
- [ ] Escape closes the window, the log and the gallery.
- [ ] Nothing in BugSack during any of the above.

## M3b: Media and window options

New libraries and textures: **restart the game client**.

- [ ] Appearance page: Colors, Text, Bars and icons, Surfaces, Minimap, Reset.
- [ ] Accent > Custom color, then **Custom accent color**: AuroUI's own color
  picker opens (no Blizzard picker). Hue, saturation, brightness, hex and the
  swatches preview live; Cancel and Escape restore; OK keeps it.
- [ ] Accent > Role color: blue as a tank, green as a healer, red as damage.
  Change specialization (or your group role): the accent repaints at once.
- [ ] **Border color** changes every AuroUI border, including unit frames.
- [ ] Turn on AuroFrames (`/auro enable AuroFrames`). **Bar texture** (try
  Auro Gloss) restyles its health, power and cast bars live. Its text keeps
  Blizzard's small font until AuroFrames is rebuilt (M5).
- [ ] **Text outline** and **Text shadow** restyle the AuroUI window's text
  live. (Number font, bar background and bar text contrast have no user until
  the M5+ modules.)
- [ ] **Icon zoom** crops cast bar icons (cast something on a dummy).
- [ ] With SharedMedia or another media addon installed, its fonts and bar
  textures appear in the lists and work.
- [ ] AuroFrames page ends with **Appearance**: rows are greyed out ("follows
  the suite appearance") until **Appearance source** is Custom; then a palette
  change there restyles only AuroFrames. **Reset custom appearance** returns it
  to the suite.
- [ ] Profiles page: **Export this profile** opens a small window
  above the settings with a code in a one-line box, all selected; Ctrl+C, then on
  another character **Import a profile string**, paste, Import: a new profile
  appears and nothing existing changes. A damaged paste is refused.
- [ ] `/auro export` and `/auro import` open the same windows.
- [ ] A bull's-head button on the minimap: left-click opens settings, right-click
  unlocks frames, the tooltip says so. Dragging moves it; the spot is kept
  after `/reload`. **Show AuroUI minimap button** and `/auro minimap` hide and
  show it.
- [ ] The addon compartment (minimap AddOns menu) lists AuroUI and opens it.
- [ ] Esc > Options > AddOns > AuroUI shows a flat page whose button opens
  the AuroUI window.
- [ ] Deleting or resetting a profile asks in a flat AuroUI dialog, not a
  Blizzard popup; Cancel and Escape change nothing.
- [ ] `/auro controls` shows the Dialog button and a color swatch.
- [ ] Nothing in BugSack during any of the above.

### Scale (ENG-91)

- [ ] Appearance > Scale: **Use Blizzard UI scale** matches Blizzard's
  Options > Graphics setting, and the note shows the same percentage.
- [ ] **Larger (+1%)** and **Smaller (-1%)** resize Blizzard's interface and
  AuroUI together; AuroUI's borders stay 1 pixel sharp and the settings window
  stays on screen. The buttons stop at 64% and 100%.
- [ ] In combat the buttons and the toggle are greyed, with the reason.

### Aurochs theme

- [ ] `/auro` and the minimap button open on the Overview, AuroUI's splash,
  even if another page was open last time: the AuroUI wordmark large and
  centred (no dark box round it), "Welcome", a gold "Why Auro?" over the
  story of the name, and Choose modules, Turn all on and Manage profiles with the profile under
  them. Choose modules and Setup > Modules open the module list.
  With the window at its smallest the wordmark shrinks and the profile line
  stays above the footer.
- [ ] The gold square bull badge shows on the minimap button, in the addon
  compartment, the addon list and the settings title bar, sharp and with no
  magenta fringe; the welcome window shows the framed bull portrait.
- [ ] A new profile starts in **Aurochs**. No horns on the player frame or on an
  ordinary target. Targeting an elite, rare, rare elite or boss puts gold,
  silver, gold and silver or ember horns round the target frame at once, the
  head on its outer side, friendly elites such as guards and flight
  masters too (as Blizzard's dragon); an ordinary target takes them away.
- [ ] The switches under Theme work at once: horns on the player frame
  (iron), target, focus, and for ordinary units, elites, rares, rare elites
  and bosses. **Horn frames** Iron, Gold, Silver, Gold and silver, Ember and
  Off restyle them; everything is greyed while Theme is Flat.
- [ ] A faint bull shows behind every settings page (Overview, Appearance, a
  module's page) and never makes the text hard to read. **Bull behind the
  settings** off removes it.
- [ ] The horn runs along the frame's top edge and the neck down its outer
  edge to the bottom: nothing hangs below it into the aura row.
- [ ] A taller player frame (AuroFrames settings) keeps the horns' shape:
  they grow with the frame, never stretch, and past about 145 high stay that
  size, centred on the frame's outer edge.
- [ ] Nameplates (AuroPlates on) are 2 pixels taller and 20 wider in
  Aurochs (room for "Stone Guardian" beside its level), with a fine iron rim; still compact in a crowd. With Level and classification
  on, the name sits above the bar's left end (cut short with "..." before
  the level), and the level above its right end. Elites, rares, rare elites
  and bosses get a small bull's head right of the level, about the text's
  height, facing left; the raid marker stays left of the bar. Health text
  sits at the bar's right end. The cast bar has the same rim, with a clear
  gap between the two rims. The level
  loses its + and R. **Bull heads on nameplates** off brings
  the marks back.
- [ ] An elite target with horns shows just its level, no + and no badge
  (the horns say it). With its horns switched off it shows a square badge
  after the level in place of +, R, R+ and B; **Badges on unit frames** off brings the marks
  back.
- [ ] Every AuroUI unit frame without horns (player, an ordinary target,
  party, raid, bosses) has a crisp dark iron rim (no pale or blurry edge), clear of
  the text; horned frames have none. **Iron edges** off
  removes them.
- [ ] Portraits without horns (the player, an ordinary target, party frames
  with portraits) get a thin, slightly faded iron border hugging the portrait; an elite
  target swaps its border for gold horns. **Portrait borders** off removes
  them.
- [ ] AuroBars on: empty action buttons show a faint dark bull; drag a spell
  onto one and the bull is gone, drag it off and it is back. Empty bag
  slots show it too. **Bull on empty slots** off removes both.
- [ ] Bags, the bank view, Guild Bank and Alts share one title bar: the bull
  icon, the title in the same size and colour, the same close button.
- [ ] Windows, tooltips, bags and chat use the warm dark Aurochs palette,
  and health, power, cast and meter bars the shaded Auro Bevel texture.
- [ ] Change a few theme switches and the palette, then **Reset theme to
  defaults** (click twice): Aurochs and every switch come back, other
  choices stay. **Reset appearance** at the bottom resets the theme too.
- [ ] Back to **Flat**: every horn, badge, border and bull are gone without a
  reload, and the palette and bars go back to Charcoal and Auro Smooth (unless you
  picked others).

### Blizzard fonts (ENG-92)

- [ ] Appearance > Blizzard fonts on: quest text, the game menu, chat, damage
  numbers on the action bar and nameplate names take the AuroUI font at their
  usual sizes. A different **Font** above follows at once.
- [ ] Off: Blizzard's own fonts are back without a reload.
- [ ] Turned on in combat: nothing changes until combat ends, then it applies.
- [ ] Nothing in BugSack during any of the above.
- [ ] After `/reload` the scale is kept, and every frame is where it was.

## M4a: Blizzard frames

`/reload` is enough; no restart. Keep BugSack open throughout.

- [ ] `/auro blizzard` lists every group with its frames, marked `[park]` or
  `[silence]` (buffs). Missing frames say "none on this client".
- [ ] `/auro blizzard hide all`: the player, target, focus, pet, party and
  raid frames, the cast bar, buffs, action bars, bag bar, micro menu and the
  raid manager disappear. Open the bags: Blizzard's bag windows stay hidden.
- [ ] Target something that has a target: with only
  `/auro blizzard hide target`, the target of target frame stays visible.
- [ ] `/auro blizzard restore all`: everything comes back **working**. Health,
  buffs and the cast bar update; action bars page and show cooldowns; the bags
  open; the raid manager opens in a group.
- [ ] Hide `buffs`, fight a target dummy, leave combat, restore `buffs`: no
  "secret number" error, and the buff frame updates again.
- [ ] With `/auro blizzard hide player`, open Edit Mode: the player frame shows
  and can be moved. Close Edit Mode: it hides again. `/auro unlock` is refused
  while Edit Mode is open.
- [ ] Enter combat, then `/auro blizzard hide player`: it hides when combat
  ends.
- [ ] At the bank, buy a bank tab (or open its purchase dialog if you cannot
  afford one): it is not blocked.
- [ ] `/reload` after a hide: everything is back (hiding by hand does not
  persist).

## M4b: Coordination and measuring

`/reload` is enough. Capabilities, shared values, insets and click frames have
no user until the M5+ modules, so they are covered offline; these check the
commands.

- [ ] `/auro cpu` lists AuroEngine and each loaded AuroUI module with memory,
  heaviest first, and says how to turn on CPU profiling.
- [ ] `/console scriptProfile 1`, `/reload`, `/auro cpu reset`, fight a
  dummy, `/auro cpu`: CPU times appear "over the last N s". Then
  `/console scriptProfile 0` and `/reload`.
- [x] (build 71542) `/auro probe` out of combat opens a copy window: client build and
  interface 16001, scale, `[yes]`/`[ no]` APIs and secure templates, dual spec
  (two talent groups), Edit Mode, Blizzard frames and modules. Ctrl+C copies
  it. Paste it to Claude for the module reviews.
- [ ] `/auro probe` in combat with an enemy targeted: templates are skipped,
  and the target's values say `restricted` where Forever restricts them (no
  error).
- [ ] After `/reload`, the probe is in
  `WTF/Account/<account>/SavedVariables/AuroEngine.lua`, in `AuroEngineDB` under `global` then `probe`.

## M4c: Layout editor

`/reload`, then turn on AuroFrames (`/auro enable AuroFrames`) so there are
frames to move, and `/auro unlock`.

- [ ] The toolbar shows Grid, Snap, Align, Undo, Revert and Lock, an info
  line and X and Y boxes.
- [ ] Drag the target frame close to the player frame's edge: accent guide
  lines appear while dragging, and on the drop it sits flush. The info line
  says "aligned with". **Align: off** stops it; with **Snap** on, Align is
  greyed out.
- [ ] Click a frame: it gets a white edge and shows its size. Arrow keys
  move it by 1, Shift+arrow by 10. While a frame is selected, W, A, S and D
  still move the character, and Escape still closes the editor.
- [ ] Type a number in X, press Enter: the frame moves there. Letters are
  refused with a chat message.
- [ ] Drag one frame partly over another: both get an orange edge, and the
  info line says what it overlaps.
- [ ] Ctrl+Z and **Undo** step back through the moves; right-clicking a frame
  returns it to where it was when the editor opened; **Revert** returns
  everything.
- [ ] Lock, unlock: Undo and Revert are greyed out (history is per session).
- [x] (build 71542) Enter combat while unlocked: the editor closes; arrow keys move the
  character again.
- [ ] Layout > **Grid opacity** fades the grid from 100% down to 20%, the
  centre lines too.
- [ ] Unit Frames > Raid > **Preview size** 10 and 20 show only that many
  sample members while unlocked; 40 shows all.

## M5a: Solo unit frames

`/reload`, then `/auro enable AuroFrames`. Blizzard's player frame
is hidden with its class resources (combo points, runes, holy power) and the
target frame with its auras; set a frame's type to **Both** to keep them.

- [ ] Player, target, focus, pet, target of target and focus target frames
  show (player and target 260 x 60): player and target either side of the action
  bars, pet above the player, focus, target of target and focus target
  above the target. Blizzard's frames are gone; no error appears.
- [ ] The names use Blizzard's font with its soft shadow, not an outline.
  **Text style** switches to Inter with shadow, Inter outlined and Follow
  Appearance live.
- [ ] Health text shows current and maximum health (for example
  4708 / 4708), at full health too, in and out of combat. Try each **Health text** choice, and
  Custom with `[cur] / [max] ([perc]%)`, on a target in combat: numbers
  still show (restricted values), never an error.
- [ ] Health color Dark and Green to red work on a mob you are fighting.
- [ ] A dead or offline party member's frame reads Dead or Offline in grey.
- [ ] Left-click targets, right-click opens the unit menu, in combat too.
- [ ] Enter a vehicle (or a mount with a vehicle UI): the player frame shows
  the vehicle and the pet frame shows you; leaving swaps back.
- [ ] Tooltip **While Shift is held**: hovering shows nothing until Shift is
  pressed.
- [ ] Turn on **Fade player and pet out of combat**: with no target and full
  health they fade to 30%; hovering, targeting, casting and combat bring
  them back.
- [ ] Set the target's **Frame type** to Blizzard, Both and Hidden: Blizzard's
  target frame comes back, both show, then neither.
- [ ] `/auro unlock`: movers show at the frames. Move the player frame and
  lock; `/reload`: it stays. **Reset positions** puts it back.
- [ ] Turn AuroFrames off: every Blizzard frame comes back and works (health
  updates, clicks target), with no `/reload`.
- [ ] Switch to a new profile: AuroFrames is off there and Blizzard's frames
  show; switching back brings AuroUI's frames back.

## M5b: Unit frame details

- [ ] The player, target and focus frames have a portrait on their outer
  side (player left, the others right) with no round edge showing. The pet,
  target of target and focus target have none (since 2026-12-19). Change target: the portrait
  follows. **Portrait** off gives the bars the whole frame.
- [ ] Hit a mob and get healed: red and green numbers flash on the portrait
  and fade, in combat too (restricted amounts), with no error.
- [ ] Under the player, target and focus frames: the level (the target's
  colored by difficulty, with Elite or Rare), Leader in a group, Group N in a
  raid, Quest on a quest boss target.
- [ ] Flag for PvP, then unflag: PvP shows under the player with a countdown
  that ticks each second and then goes away.
- [ ] In combat crossed swords show on the bottom inner corner of the
  player's portrait, opposite the level badge (since 2026-12-19; on the top
  edge with the portrait off); in an inn a moon shows instead out of combat.
- [ ] Turn on **Threat** for the target and fight a mob in a group: Threat
  N% shows and changes; turn on **Aggro border**: a red border shows while
  the unit has aggro.
- [ ] Turn on **Role** and **Role icon** in a group with assigned roles: the
  role shows under the frame and as an icon.
- [ ] Turn on **Ready, summon and phase icons** on the target and start
  a ready check with a party member targeted: the ready check icon shows and
  goes away when it ends.
- [ ] A hunter's pet shows its happiness on the pet frame.
- [ ] Receive a heal over time or a heal being cast at you: a green overlay
  shows past your health; a shield shows as a light strip along the top.
  Turn **Health prediction** off: the overlays go, and its parts grey out.
- [ ] Turn on **Mouseover highlight**: the health bar lightens under the
  pointer.

## M5c: Cast bars and timers

- [ ] Cast a spell with a cast time: AuroUI's player cast bar shows above
  the action bars with the icon, name and time left, and Blizzard's cast bar
  does not show. Move and cancel during a cast: the bar turns red and reads
  Interrupted for a moment.
- [ ] Target a mob that casts: its cast bar shows above the target frame.
  A cast that cannot be interrupted is grey with an X, in combat too, with
  no error.
- [ ] Channel a spell (or fish): the bar drains; casts over 10 seconds show
  whole seconds.
- [ ] Spam a spell that is not ready while casting another: the cast goes
  on and does not show Failed.
- [ ] Set **Player cast bar** to Blizzard: Blizzard's cast bar comes back;
  Both shows both; Hidden shows neither. Back to AuroUI.
- [ ] `/auro unlock`: a sample "Player cast bar" and a "Breath" timer show
  with movers. Move them, lock, `/reload`: they stay where they were put.
- [ ] Swim under water: AuroUI's breath bar shows under the top of the
  screen, counts down, and Blizzard's does not show. Surface: it goes.
- [ ] Enter a vehicle that casts: the player cast bar shows the vehicle's
  casts.
- [ ] Turn AuroFrames off: Blizzard's cast bar and breath timer come back
  and work.
- [ ] An Evoker (if Forever has empowered spells): an empowered spell fills
  up with a mark between each stage.

## M5d: Player buffs and debuffs

- [ ] `/reload` with AuroFrames on: your buffs show in a box left of the
  minimap and your debuffs below it, with no error. Blizzard's buff frame
  does not show.
- [ ] Right-click a buff out of combat: it is cancelled. Do it again in
  combat (a buff you can cancel, such as a mount aura or an Intellect buff):
  say whether it is cancelled and whether any error shows.
- [ ] Hover a buff: its tooltip shows. Debuffs have a border in their type's
  color (red with no type), and a weapon enchant (poison, oil or a shaman
  weapon) shows in the buffs box with a purple border; right-click cancels it.
- [ ] Change **Icons per row**, **Sort by** and (advanced) **Grow toward**,
  **Box width** and **Time left on each icon**: the boxes change at once.
- [ ] Set **Buffs and debuffs** to Blizzard: Blizzard's buff frame comes back
  and updates when you gain a buff. Both shows both; Hidden shows neither.
  Back to AuroUI.
- [ ] `/auro unlock`: "Player buffs" and "Player debuffs" movers show. Move
  them, lock, `/reload`: they stay where they were put.
- [ ] Change spec with dual spec, with a different profile on each spec: the
  profile switches (it did not before this fix).
- [ ] `/auro probe` out of combat and again in combat with buffs on you and
  an enemy targeted; send both. They show whether auras are restricted now,
  the `AuraContainer` template and the `C_SpecializationInfo` talent lines.
- [ ] Turn AuroFrames off: Blizzard's buff and debuff frames come back and
  work.

### Frame auras

- [ ] Target a friend with buffs and a mob you have debuffed: icons show
  under the frames, below the level line. On the mob only your debuffs show.
  Hover one: its tooltip shows.
- [ ] Pull a mob and keep the target in combat: the rows keep updating and
  their timers keep sweeping, with no error.
- [ ] The pet sits above the player. Above the target, clear of its cast
  bar: the focus on the right, the target of target on the left with the
  focus target above it. Nothing overlaps, aura rows included.
- [ ] Change **Buff icons**, **Debuff icons** and **Aura icon size** on the
  target: the rows change and the frames around it stay where they are.
- [ ] Get a magic, curse, disease or poison debuff (or target a friend with
  one): the frame has a border in its color, in combat too. An enemy's
  frame has none.
- [ ] Enter a vehicle: the player frame's auras are the vehicle's.
- [ ] In a raid, a raid cell shows your heals over time inside the bar but
  not Fortitude or Mark of the Wild. Turn **Only short buffs** off: the long
  buffs come back.
- [ ] Put a damage over time on the target with **Only my debuffs** on: its
  icon gets a thin accent edge near the end, when recasting keeps the time
  left, in combat too. Same for your heals over time on raid cells and your
  debuffs on AuroUI nameplate rows. Turn **Refresh highlight** off: no edge.
- [ ] FRM-15b (English client): **Your heals over time** is on by default.
  Cast a heal over time on yourself: a lighter strip after incoming heals
  shows what it will still heal, shrinking with each tick. Do it again in
  combat, on yourself, on a party member you target and on one you don't
  (mouseover or click cast): the strip shows on the right frame and shrinks.
  Recast before it ends: the strip grows by the new cast plus a little carried
  over. Turn on **Your damage over time** on the target and put a damage over
  time on an enemy, in and out of combat: a strip along the bottom of the
  health bar shows what it will still do. Both disappear when the effect
  ends. Nothing in BugSack; `/auro cpu` shows no jump with raid frames on.

### Class resources

- [ ] A rogue (or a druid in cat form): five squares above the player frame,
  2 px above the bars. They fill as you gain combo points, in combat
  too, with no error. A talent that adds a point adds a square.
- [ ] A paladin: holy power fills its squares in Blizzard's holy power color.
- [ ] A druid: bear, cat and travel form show a thin mana bar over the
  bottom of the rage or energy bar, inside the frame (since 2026-12-19); it
  drains as you spend mana; caster form hides it. In cat form the combo
  points sit above the frame.
- [ ] A shaman: drop totems. Each shows above the player frame with its time
  counting down, in combat too. Right-click one: it is destroyed, in and out
  of combat. Try it with "Cast action keybinds on key down" both on and off
  (Options, Combat).
- [ ] Set the player frame to Blizzard: Blizzard's own combo points, holy
  power or totems show with it, and AuroUI's go.
- [x] (build 71542) `/auro probe` lists the Class resources APIs: send that part.
- [ ] **Class resource position** Below: the combo points (or holy power, or
  the shaman's totems) sit 2 px under the player frame; Above puts them back.
  Changed in combat, it applies when combat ends.

## M5e: Groups

Step 1 (the engine pieces) shows only through the groups that use it.

### Party

- [x] (build 71542) Out of combat, `/auro probe`: the Templates part lists
  `SecureGroupHeaderTemplate` and `SecureGroupPetHeaderTemplate`, and the
  "Secure snippets run" line. Send that part.
- [ ] Join a party: AuroUI's party frames show at the top left, you first,
  in a column growing down; Blizzard's party frames are gone. Leave the
  party: they go (Show while solo is off).
- [ ] Party members' names show in full on the top line ("Landcare
  Australia"), with current and maximum health under them at the right, at
  full health too (seen on build 71619). A very long name gets smaller text. Party pets, raid,
  main tank and boss frames keep one line and show only missing health.
- [ ] Set the party's **Health text** to Missing, then back to Current /
  maximum while everyone is at full health: the numbers show at once.
- [ ] Someone joins or leaves in combat: the frames update at once, with no
  error and no "blocked action" message.
- [ ] Each frame shows everyone's buffs below it (up to 6) and debuffs
  after them; the next frame sits below them. Target a member: a white
  border. Hover one: a lighter health bar, and a tooltip only out of combat.
- [ ] Left-click a member to target, right-click for the menu, in and out
  of combat. Click-casting (if set up) works on them.
- [ ] Change **Grow toward**, **Sort** (By role, By name), **Include
  yourself** and **Spacing**: the frames follow at once. Change one in
  combat: it applies when combat ends.
- [ ] `/auro unlock`: five sample members show where the party goes; move
  it, then lock. The party stays there after `/reload`.
- [ ] Set the party to Blizzard: Blizzard's party frames come back working;
  set it back to AuroUI.
- [ ] Join a raid: the party frames hide and the raid frames show.
- [ ] With a boss that uses private auras: the client draws them in the
  frame's centre.
- [ ] Walk away from a member: their frame fades; come back: it returns.

### Raid

- [ ] Join a raid: AuroUI's raid frames show at the top left, below where
  the party sits, each group a column of five. Blizzard's raid frames are gone;
  its raid manager on the left stays.
- [ ] `/reload` inside a raid or battleground: the raid frames stay a straight
  grid, and someone who joins after that gets a place of their own.
- [ ] Your own heals over time and the debuffs show inside each frame's
  health bar. Members out of range fade.
- [ ] Healers (or, without roles, mana users) have a thin power bar; the
  others' health fills the frame. Change a role: the bar follows.
- [ ] Someone joins, leaves or changes group in combat: the frames follow
  at once, with no error and no "blocked action" message.
- [x] Someone in the middle of a group leaves in combat: every frame after
  theirs shows its new member at once (name, class color, health and auras),
  not the one who left. The same in a party, and for pets.
- [ ] Set **Arrange** to columns and **Sort** to By role, then By name and
  back to Groups together: the frames follow each time.
- [ ] `/auro unlock`: forty sample members show; move the raid, then lock.
- [ ] Left-click to target and right-click for the menu, in combat too.

### Main tanks and pets

- [ ] In a raid, set someone as main tank (raid menu, Set Main Tank): they
  show in a row just above the raid frames, in combat too. Move the raid in
  `/auro unlock`: the row moves with it and has no mover of its own.
- [ ] Turn off **Dock above the raid** on Main tanks: the row goes to its
  own spot and gets a mover.
- [ ] Turn on **Pets** for the party: pets show in a column beside the
  party, each beside its owner. A hunter dismissing or calling a pet in
  combat updates it.
- [ ] Turn on **Pets** for the raid: pets show in a band below the raid.

### Bosses

- [ ] A boss encounter (or any fight with boss units): AuroUI's boss frames
  show at the top right with their portraits; Blizzard's are gone. Each
  boss's casts show on a bar to its left.
- [ ] With one or two bosses, they sit centred in the room for five, also
  when they appear mid-fight. If they sit at the top instead, send
  `/auro probe` out of combat (the "Secure snippets run" line).
- [ ] Set **Line up** to Start, End and Spread out of combat: they move.
- [ ] Click a boss frame to target it, in combat too.
- [ ] `/auro unlock`: three sample bosses show where the line goes.

### Flag carriers

- [ ] In Warsong Gulch, when someone takes a flag: AuroUI's frame shows them
  under the minimap with a Horde or Alliance badge; Blizzard's small frames
  are gone. Both carriers show, one under the other.
- [ ] An enemy carrier nobody near you can see: a grey frame with the name
  and "Out of sight" takes its place. It turns back when they are seen.
- [ ] Click a carrier to target them, in combat too.
- [ ] The flag is dropped or captured: the frame goes. Leave the
  battleground: none stay.

### Indicators and text

- [ ] Raid frames: the name and health sit on the line above the auras
  inside the bar, not over them.
- [ ] Turn on **Debuff type badge** on the raid: a member with a magic,
  curse, disease or poison debuff shows a small square in its color at the
  top right of the health bar, outlined in black, in combat too. The health
  number moves left of it. `/auro unlock` shows one on the second sample.
- [ ] With the badge and an aggro border on the same member: the badge
  still shows the debuff's type.
- [ ] Lower a frame's **Height** until its text shrinks; lower it further:
  the text hides rather than going below **Smallest text**. Turn off **Fit
  text to the frame**: the text is the asked size again.

## M5f: Raid tools and group fading

- [x] (build 71542) Out of combat, `/auro probe`: send the "Raid tools" area and the
  `SecureHandlerClickTemplate` line.
- [ ] Join a group: a Raid tab shows at the top left; Blizzard's raid
  manager tab at the left edge is gone. Leave the group: the tab goes.
- [ ] Click the tab: the drawer opens toward the screen centre, with the
  group and its size at the top. Click again: it closes. Do both in combat.
- [ ] In a party, open the drawer: it sits beside the party frames, not
  over them, and nothing covers it. Escape closes it. Ready (as leader)
  closes it; so does moving the mouse away for six seconds. In combat it
  stays open until you close it. Turn off **Close the drawer on its own**:
  it stays open until the tab or Escape closes it.
- [ ] Set **Drawer layout** to Strip: the drawer is two rows beside the
  tab, markers over the other buttons, with short labels, and both rows end
  at the same edge. Turn off **World markers**, **Checks
  and pull**, **Group commands** and **Leave buttons** one at a time: each
  part goes and the rest fill the strip. Set it back to Block.
- [ ] Unit markers: target a mob and click a marker; click it again to take
  it off; the clear button removes it. In combat too.
- [ ] Ground: click Ground, click a marker, then the ground: it is placed.
  Right-click it: gone. The clear button removes them all.
- [ ] As leader: Ready starts a ready check, Roles a role check, Pull a
  countdown everyone sees (right-click cancels). If Pull is missing, send
  the probe's Raid tools area.
- [ ] As leader: To raid turns the party into a raid; To party back; All
  assist makes everyone an assistant and back.
- [ ] As a plain raid member: markers and checks are dimmed and do
  nothing; Leave group still works on a second click.
- [ ] `/auro unlock`: move the tab to the right side of the screen; the
  drawer then opens to the left.
- [ ] Turn off **Hide Blizzard's raid manager**: Blizzard's tab comes back
  working. Turn off **Raid tools**: AuroUI's tab goes.
- [ ] Turn on **Fade group frames out of combat**: out of combat
  with no target, the group frames fade; hovering one brings its group
  back; entering combat brings them all back. Out-of-range members stay
  dimmer.

## M6: AuroTips

AuroTips is a new folder: restart the client (not just `/reload`) once so it
loads. Then `/auro tips enable`.

- [x] (build 71542) Out of combat, `/auro probe`: send the "Tooltips" area.
- [ ] Hover a mob, an item in your bags, a spell on your bars and a quest
  with a progress bar: each has the flat dark panel with a 1 px border and
  no stone edges, and the bar has AuroUI's texture.
- [ ] Open a chat link (ItemRef) and compare two items (shopping
  tooltips): both styled. Open a library tooltip (a minimap button): styled;
  turn off **Style addon tooltips**: it goes back to Blizzard's.
- [ ] A quest reward tooltip with an embedded item: nothing overlaps the
  edge.
- [ ] **Tooltip scale** and the text sizes change the tooltip live. **Text
  style** Inter outlined, then Blizzard's font: Friz Quadrata with its soft
  shadow comes back.
- [ ] Hover a player: class border and class-colored name, Rank, and Item
  level (another player's appears within a second or two, out of combat).
  Your own item level matches the character sheet.
- [ ] A mob targeting you shows Target: YOU. In a group, out of combat,
  have a member target it: Targeted by shows them, and changes while you
  keep hovering. In combat the line is left out.
- [ ] An epic item has a purple border and an Item level line, unless the
  client prints one already. A common item keeps the neutral border.
- [x] (build 71542) `/auro tips ids`: Item, Spell and NPC ID lines appear; again: gone.
- [ ] `/auro tips find`, then hover a buff in Blizzard's buff frame: the
  report names GameTooltip, styled. Over an AuroFrames buff box it reports
  no reachable tooltip: that tooltip keeps Blizzard's look (known limit).
- [ ] The health bar sits flush under the tooltip, in the class or
  reaction color. Set **Health text** to Current: the number shows on
  mobs, also in combat, when the client hides their health.
- [ ] **Tooltip position** Cursor, side Right: the tooltip follows the
  cursor. Fixed position: `/auro unlock`, move the Tooltips mover, lock:
  tooltips show there. Reset position puts it back above the bags.
- [ ] **Hide in combat** World units: in combat a mob under the cursor
  shows no tooltip; hold Shift and hover it again: it shows. Unit frames
  still show.
- [x] (build 71542) `/auro tips disable`: Blizzard's tooltips, fonts, bar and position
  come back without a reload.

## M7: AuroBars

Step 1 (bars, paging, layout) was checked in game on 2026-12-13. Step 2
added `AuroBars\Buttons.lua`: a new file, so restart the client once.

### Buttons (step 2)

- [x] (build 71542) Out of combat, `/auro probe`: send the "Action buttons" area (the
  ActionButton1 regions and methods, the cooldown reading, the hooks).
- [ ] **Button style** Flat: square buttons with a 1 px border and cropped
  icons. No round frame, slot art or mask. The pet and stance buttons match.
- [ ] Equip a trinket or a fishing pole onto a bar: the flat border turns
  green. Turn off **Green border on equipped items**: it goes back to the
  normal border.
- [ ] Target a mob out of range: the icon turns red, and turns normal again
  in range. **Out of range** Hotkey: only the hotkey turns red, as with
  Blizzard's. Out of mana stays blue.
- [ ] Use a spell with a cooldown of 10 seconds or more: the icon greys out
  until the cooldown ends. The global cooldown never greys anything. Note
  whether it also works for a cooldown started in combat (the client may
  hide those values).
- [ ] Empty buttons show faint (bar 1 fainter than the others). Pick up a
  spell from the spellbook: every empty button shows fully. Set **Empty
  buttons** to 0: they hide as Blizzard's do, and show while you drag.
- [ ] A button with no key bound shows no dot, and shows red when you are
  out of range. **Show hotkeys** and **Show macro names** off, then on.
- [ ] The text sizes (Advanced) change live. **Cooldown numbers** Show and
  Hide override Blizzard's option. Blizzard's setting follows Options >
  Action Bars.
- [ ] The extra action button (in a quest or boss fight that has one) and
  the vehicle and possess buttons get the flat style. Turn off **Style
  Blizzard's extra buttons**: Blizzard's art comes back.
- [ ] With Masque installed, **Button style** Masque: each bar is a Masque
  group. Without Masque the choice is not offered.
- [ ] **Button style** Blizzard's, then `/auro bars disable`: Blizzard's
  round art, mask, fonts and hotkey place come back without a reload.

### Bar 1 paging (BAR-18)

- [ ] Defaults: bar 1 pages as Blizzard's: Shift+2 turns to page 2; a
  druid's cat and bear forms and a rogue's stealth show their own page; a
  vehicle shows its actions.
- [ ] In combat with all 12 buttons on bar 1: a form, stance or vehicle
  change turns bar 1's icons to the new page, with no "Invalid frame
  handle" error.
- [ ] **Follow the action bar page** off: Shift+2 no longer turns bar 1.
  **Stance and form pages** off: forms keep page 1.
- [ ] **Alt held** Page 2 (advanced): holding Alt shows page 2, releasing
  returns, in combat too.
- [ ] **Custom paging** `[combat]3;1`: page 3 in combat, page 1 out; the rule
  toggles are greyed while it is set. Clearing it brings the rules back.
- [ ] Changed in combat, the paging applies when combat ends.

### Progress bars, menus and fading (step 3)

New files again (`Status.lua`, `Menus.lua`, `Fade.lua`, and the engine's
`Progress.lua`): restart the client once.

- [ ] Below the level cap: a purple experience bar above the action bars (your
  class color with **Class-colored experience**),
  rested experience lighter blue behind it. Watch a faction: a reputation
  bar above it, in its standing's color. Blizzard's own tracking bars are
  gone, and AuroFrames' bottom frames sit above AuroBars' bars.
- [ ] Hover a bar: the text and a tooltip (level, to go, rested, and how
  many quests are ready to hand in with their experience, e.g. "3 quests to
  hand in: 26,900"). **Text** Always and each **Text format**.
- [ ] Gain experience: the bar moves without a reload. Hand in a quest that
  levels you: a short flash.
- [ ] **Follow your latest reputation**: kill a mob of
  another faction; the reputation bar switches to it.
- [ ] Watch a faction with renown levels or a friendship: the bar and its
  tooltip show the same level and numbers as the reputation window.
- [ ] Turn off **Show progress bars**: nothing of AuroBars' shows, and Blizzard's
  bars stay hidden (they would sit over bar 1 at the bottom centre).
- [ ] Blizzard's micro menu and bag bar sit in the bottom right corner and
  no longer cover bar 1. `/auro unlock`: both move; **Micro menu scale**
  and **backdrop** change live. Enter a vehicle: the micro menu goes onto
  the vehicle bar, and comes back afterwards.
- [ ] Turn off **Place Blizzard's micro menu**: it goes back to Blizzard's
  place.
- [ ] Bar 2 **Fade** On mouseover, Faded opacity 0: it fades after a
  moment; hovering it brings it back, and its keys and clicks work while
  faded. Pick up a spell: every faded bar shows. In combat or on mouseover:
  it shows as combat starts. Fade the progress bars and the micro menu too.
- [ ] Loot rolls (new file `LootRolls.lua`: restart the client once): need,
  greed and pass windows show between the target frame and the right-hand
  bars, further rolls above the first, also when they start in combat. Need,
  Greed and Pass work. `/auro unlock` moves **Loot rolls**.
- [ ] Default layout: the two right-hand bars end level with the bottom of
  the main bars and stay clear of the Info Panel.
- [ ] Armor damage: with damaged gear, the small armored figure sits above
  the right-hand bars, not over them, also after dying and after a fight.
  Its tooltip shows. `/auro unlock` moves **Armor damage**. Turn off **Move
  armor damage off the bars**: it goes back over the bars.
- [ ] Vehicle seats: on a vehicle or a mount with seats, the picture of the
  seats stays clear of the right-hand bars and its seats can be clicked.
  `/auro unlock` moves **Vehicle seats**. Turn off **Move vehicle seats off
  the bars**: it goes back to Blizzard's place.
- [ ] **Free bag slots on the backpack**: the backpack shows the free slot
  count.
- [ ] `/auro bars bind` opens the Action Bars page; its Keybinds button opens
  Blizzard's Quick Keybind mode, which binds AuroBars' buttons. In combat it
  says to wait. Afterwards fight: `/auro logs` has no `taint.blocked` entry.
- [x] (build 71542) `/auro bars disable`: Blizzard's bars, buttons, micro menu, bag bar
  and tracking bars all come back without a reload.

## M8: AuroClick

AuroClick is a new addon folder: add a junction `AddOns\AuroClick` to this
repo's `AuroClick` folder, then restart the client. It starts off: turn it
on from its page under Frames, or `/auro click enable`.

Checked in game on 2026-12-13: all works.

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

## M9: AuroMaps

The `AddOns\AuroMaps` junction is in place (2026-12-19). AuroMaps starts
off: turn it on from its page under Interface, or `/auro maps enable`.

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
- [x] Interface options, "Rotate Minimap" on and off (or the page's Rotate
  the map): the map stays square and the compass ring stays hidden.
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
- [ ] Group finder: while queued, the green eye is icon-sized in the
  bottom-left corner, covers no buffs, and its tooltip and menu work. Turn
  off **Group finder eye in the corner**: Blizzard's place and size.
- [x] The day/night badge is gone; turning the setting off brings it back.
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
- [x] Install or enable HidingBar or MinimapButtonButton: AuroMaps lets go
  of the buttons and the Collect setting says why.
- [x] AuroFrames on with its buff boxes at their default spot: they sit
  just left of the map, and follow it when the map moves or changes size.
  Drag a box sideways: it stays put from then on; Reset position: it
  follows again.
- [x] Custom map size 220: the map grows, the mover matches, and it keeps
  the size after a loading screen and a cutscene.
- [ ] Quest areas off: the shaded areas go; markers stay. On again: they
  come back (check again: the setting was fixed on 2026-12-23).
- [ ] Walk into a quest's area with the square map: a pale square ring shows
  just inside the map's edge, under the pins, and goes when you leave. No
  round ring, and the area is still shaded. **Quest area ring** off: no ring.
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

## M10: AuroPanel

AuroPanel is a new addon folder: add a junction `AddOns\AuroPanel` to this
repo's `AuroPanel` folder, then restart the client. It starts off: turn it
on from its page under Interface, or `/auro panel enable`.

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
- [ ] Guild: the tooltip shows the message of the day and who is online.
  In combat hover it: no `ADDON_ACTION_BLOCKED` in `/auro logs` or BugSack,
  and the last message still shows.
- [ ] Durability under 50%: yellow; under 25%: red. Bags with few free
  general-purpose slots: yellow, then red; a quiver's free slots do not
  count.
- [ ] Turn on Menu: the list has the same buttons as Blizzard's micro menu, in
  the same order (Professions, Legacy and Housing included when Blizzard
  shows them). Clicking a row opens that Blizzard window; in combat it says
  to wait.
- [ ] With unspent talent points and the micro menu in the panel: no popup
  floats at the lower right; Menu reads Talents in yellow, its tooltip says
  why, and Talents is colored in the list. Spend the points: Menu reads Open.
  Turn **Micro menu and bags in the panel** off with points left: the popup
  points at Blizzard's Talents button again.
- [ ] After a `/reload`, open and close Character, Professions and Spellbook
  from the panel's Menu, and the character window from Durability. Then
  fight, changing form or stance: cooldowns run on the bars, and `/auro logs`
  has no `taint.blocked` or "tainted by 'AuroPanel'" entry.
- [ ] AuroMaps' Addon menu button set to In the Info Panel: the panel's Addons
  readout comes on by itself, AuroMaps' button goes, and the menu lists
  every addon with a compartment entry or launcher once; clicking an entry
  works like Blizzard's menu. The AuroMaps clock hides while the panel
  shows the time (clock Automatic).
- [ ] `/auro panel feeds` with a LibDataBroker addon (Details, a broker
  plugin): tick a feed; it shows on the bar, updates, and its tooltip and
  click work. `/reload`: it is still there.
- [ ] Turn on Progress bars > Experience: a thin bar hangs under the panel, the
  frames below move down by its height, and hovering it shows level, rested
  and quest experience. With Text on Always, its
  numbers match the readouts' font and size, without a heavy outline.
- [ ] In combat change the bar height: the bar resizes at once; the frames
  below move when combat ends.
- [ ] Edit Mode: the bar hides but frames stay where they are; closing
  Edit Mode brings it back.
- [ ] Value color Class and Fit content widths: values turn the class
  color (warnings keep theirs); short readouts shrink, long ones get room.
- [x] (build 71542) `/auro panel disable`: the bar goes and every moved frame returns to
  the top edge without a reload.
- [ ] Taint: after a session with AuroPanel on (combat, Edit Mode, a
  dungeon), `/auro logs` and BugSack show nothing blamed on AuroUI.

### Who controls the progress bars (PNL-09)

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
- [ ] A profile from before this (Action Bars' bars placed Along AuroPanel):
  after the first load the Info Panel shows its own progress bars with its
  own settings, and Action Bars has no Place setting.

## M11: AuroChat

AuroChat is a new addon folder: add a junction `AddOns\AuroChat` to this
repo's `AuroChat` folder, then restart the client. It starts off: turn it
on from its page under Interface, or `/auro chat enable`.

- [ ] Turn AuroChat on: every chat window gets a flat dark panel, flat
  tabs (the shown one with an accent line), a thin scroll bar and the
  AuroUI font at the same size as before. Blizzard's chat art is gone.
- [ ] The edit box (press Enter): flat, inside the panel under the window,
  with an accent border while typing. Edit box above the window: it opens
  above the tabs. Turn both off: it opens where Blizzard puts it.
- [ ] Edit Mode: move and resize the main chat; the panel and edit box
  follow. The combat log's filter bar sits inside its panel.
- [ ] Type a message with https://example.com and one with www.example.org
  in a channel or a whisper to yourself: both show as links; a click opens
  a box with the address selected; Ctrl+C copies it.
- [ ] Someone says your name (or a listed keyword): it shows in the accent;
  with Sound on a highlight, one sound, not one per window.
- [ ] Item, quest and player links, raid icons and colored text look exactly
  as without AuroChat. A Battle.net whisper shows its name.
- [ ] Trade chat: the same message from the same player within 30 seconds
  shows once, and with a keyword and Sound on a highlight, sounds once.
  Your own repeats always show and never sound.
- [ ] `/auro chat copy`: the shown window's lines as plain text; type in
  the search to keep matching lines. Long chats are in parts, newest shown.
- [ ] The copy button (two sheets, beside the chat menu button) and
  **Copy chat** in a chat tab's right-click menu open the same box for that
  window. Select the text, Ctrl+C, then paste it anywhere with Ctrl+V.
- [ ] `/reload`, then log out and in: the main window's last lines come
  back once, followed by "-- end of chat history --", above this login's
  own messages.
- [ ] Set Lines to copy to 1000 and chat for a while: scrolling up and Copy
  chat go back further than 128 lines.
- [ ] Open enough whisper tabs that Blizzard's arrow shows at the end of the
  tab row: the chat buttons sit right of the arrow.
- [ ] Chat buttons On mouseover: the menu button shows only while the mouse
  is over the main chat; Hidden: the menu, channel and voice buttons go;
  Always: they stay. The menu button and the scroll-to-bottom arrow are
  flat glyphs.
- [ ] Change the message size from AuroChat's page and from the chat tab's
  Font Size menu: both work and the AuroUI font stays.
- [ ] Tab text size (CHT-10): with Flat tabs and AuroUI font on, the tab
  names change size from 8 to 16 at once; turn either off and the slider
  greys out.
- [ ] Timestamps, Class-colored names and Whispers on the page match
  Blizzard's own chat settings both ways.
- [ ] Shift+wheel over chat jumps to the top or bottom.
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

## M12: AuroBags

AuroBags is a new addon folder: add a junction `AddOns\AuroBags` to this
repo's `AuroBags` folder, then restart the client. It starts off: turn it
on from its page under Interface, or `/auro bags enable`.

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
- [ ] At the bank, right-click an item: it goes into the bank tab Blizzard
  shows (character or account).
- [ ] Item levels on gear, quality borders, a gold border on quest items, a
  coin on poor items, a glow on new items (gone after closing the window).
  Herb, enchanting, soul and ammo bags: tinted slots with a letter.
- [ ] Search "linen": other items dim. Try "gear", "rare+", "ilvl>20",
  "boe", "junk", "quest".
- [ ] Tabs: By kind, only All and your saved searches show, and none without a
  saved search. With No groups: Junk shows only junk. Type a search and click +: a new tab;
  right-click it to remove it.
- [ ] Settings: Collapse empty slots, the By type order, slots per row, slot
  size and the keyring change the window at once.
- [ ] Hover a bag on the bag bar: its slots light up. Drag a bag onto it out
  of combat: they swap.
- [ ] Drag an item onto the junk button: it is junk (the coin shows) and
  goes back to its slot. At a merchant, click Sell: every junk item sells,
  one at a time, and the total prints. Sell junk at merchants sells on
  arrival.
- [ ] Sort: the bags tidy up (Blizzard's cleanup). Not in combat.
- [ ] Loot in combat: new items show in their slots; the layout reorders
  only after combat.
- [ ] Drag the window somewhere else, `/reload`: it stays there.
  `/auro bags reset` puts it back. The layout editor moves it too.
- [x] (build 71542) `/auro bags disable`: Blizzard's bags work again without a reload.
- [ ] Taint: after a session with AuroBags on (combat, a dungeon, a vendor,
  the bank, using items from the bags in combat), no
  `ADDON_ACTION_BLOCKED` or errors blamed on AuroUI in `/auro logs` or
  BugSack.

### Bank view, moving and restock (BAG-09 to BAG-11)

- [ ] Bank view off (default): opening the bank is exactly as before.
- [ ] Turn on **Bank view** and open the bank: an AuroUI window beside
  Blizzard's bank shows every purchased tab. Switch Blizzard's bank to the
  warband bank: the view's title and slots follow within a moment.
- [ ] Right-click, drag and tooltips on bank slots behave as Blizzard's.
- [ ] Search "cloth" in the bags and press **Deposit**: only cloth moves to
  the bank, one item at a time; the chat line counts them. **Take** with a
  search brings matching items back. With no search and the All tab,
  nothing moves and a chat line says why.
- [ ] Deposit in combat, or with a merchant or mailbox open: nothing moves,
  with the reason.
- [ ] `/auro bags restock <item> 20`, then **Restock**: stacks come from the
  bank until the bags hold 20, the last split into an empty slot. Turn on
  **Restock when the bank opens**: it happens on its own next visit.
- [ ] Buying a bank tab in Blizzard's bank works with the view open, and
  `taint.log` has no AuroBags entries.
- [ ] With AuroBags on, open the bank on a character that has never used
  it: no "blocked from an action" message, no AuroBags `taint.forbidden`
  entry in `/auro logs`, and the bank has its free first tab. Opening the
  bank on any character shows no block message either.

### Groups, bag roles, upgrades and other characters (BAG-14 to BAG-20)

- [ ] With a reagent or profession bag equipped, items in it have a colored
  bar along the bottom and a letter (R for reagent), grouped or not. The
  footer counts its free slots apart ("+4 special"), and its tooltip names the
  bag's kind. **Mark special bags** off removes the marks.
- [ ] Switch tabs or **View** groupings with the bags open: the top edge stays
  put and the bottom moves. Dragged close to the bottom of the screen, a
  taller window stays on screen, and back at its old size it is where you
  left it.
- [ ] Empty slots in that bag show the bag's own picture, faint, over its
  color. **Bag type behind empty slots** off shows the bull there instead.
- [ ] **View** > By kind (the default): headings (Equipment, Food and drink, Consumables,
  Trade goods, Quest, Other, Junk, Empty), small groups side by side.
  Loot something in combat: the slots hold still and regroup after combat.
- [ ] The header buttons show their whole names (Alts, View, Sort) at every
  font size. **View** opens beside the window, not over the grid. With No
  groups, **Small groups side by side** is grey.
- [ ] **View** > By bag: each bag under its name. The Order choices order the
  items inside each group. **Small groups side by side** makes the window
  shorter, with no slot or heading over another.
- [ ] Click a heading: **Move up** and **Move down** move the group and the
  menu stays open.
- [ ] **View** > **Arrange groups** opens the Groups window beside the bags.
  Drag a row somewhere else, or use its arrows: the grid follows at once.
  It closes with the bags.
- [ ] Search "potion", then **View** > **New group: potion** and **Add group**: a
  group with your potions, first in the list; the X removes it. `/auro bags group Raid` makes an empty one:
  pick up an item, click **Group** (the View button) and choose Raid.
- [ ] Drop an item on a heading: it goes back to its slot and shows in that
  group, also after `/reload`. On Junk it gets the coin; moved to another
  group, the coin goes.
- [ ] Bread and water sit in Food and drink, potions in Consumables.
- [ ] Right-click a bag on the bag bar and choose Consumables, then **Sort
  bags now**: food and potions move into that bag. The role shows in the
  bag's tooltip, and on Blizzard's bag menu with AuroBags off.
- [ ] **Leave out when sorting** keeps a bag as it is when you sort. **Never
  sell junk from it**: at a merchant, Sell keeps that bag's junk.
- [ ] Gear with a higher item level than what you wear shows a green arrow.
  Equip it: the arrow goes. Armor heavier than your class wears and a
  one-hander while you hold a two-hander show none, and neither does junk
  (grey gear, or gear you marked as junk), armor of a lighter type than the
  piece you wear, or gear whose comparison shows only losses. Search `upgrade` keeps
  only the arrowed items.
- [ ] An item that starts a quest you have finished shows a green check mark
  instead of the yellow "!", and its tooltip says so. One for a quest you
  haven't done keeps the "!". Search `finished` keeps only the marked items.
  **Finished quest marks** off brings the "!" back.
- [ ] With Questie installed, an item you were given or collected for a quest
  you have finished gets the check mark too, a moment after the bags first
  open. An item for a quest you haven't done gets none. **Use Questie's quest
  list** off removes only those marks; without Questie it is grey.
- [ ] With AuroAlts on and a second character recorded (bags, and its bank
  opened once), click **Alts**: your characters in a list, and everything
  they hold added up beside it, in the same groups, order and slot size as
  your bags. Click a character to see only theirs; switch Everywhere to Bank.
  No scroll bar shows when all of it fits. Changing **View** or the Groups
  window changes this window too.
- [ ] Search there: the list counts each character's matches and greys the
  ones without any. Hover an item: every character who holds it, and where.
  **Open in Alts** shows the same search in AuroAlts' Inventory tab.
- [ ] `/auro bags alts <name>` opens on that character. With AuroAlts off the
  window says to turn it on.

## M13: AuroPlates

AuroPlates is a new addon folder: add a junction `AddOns\AuroPlates` to this
repo's `AuroPlates` folder, then restart the client. It starts off: turn it
on from its page under Interface, or `/auro plates enable`.

- [ ] Turn AuroPlates on near enemies and friends: flat plates with a 1px
  border, the name above the bar; Blizzard's bars, names and level art
  never show under them. Blizzard's debuffs, crowd control and widgets
  (objective bars, vehicles) are still there.
- [ ] Walk away from a group of plates so Blizzard shrinks them: the border
  stays one pixel on every side.
- [ ] Your own plate (personal resource display), a widget-only plate and a
  mailbox or herb under the soft-target cursor stay Blizzard's. Target the
  mailbox: it gets AuroPlates' plate; clear the target: Blizzard's again.
- [ ] Damage role: pull an enemy, its bar turns red; high threat yellow.
  As a tank (or `/auro plates role tank`): green while holding, orange
  changing hands, red when lost, purple when another tank or your pet
  holds it.
- [ ] In a boss encounter (threat hidden): bars still change color with
  threat; `/auro logs` shows no threat errors.
- [ ] Tapped enemies are grey; edited colors on the page apply at once.
- [ ] Target an enemy: bright border, larger with Target size above 1;
  other plates fade with Other plates' opacity below 1. Focus another: the
  accent border. Hover a plate: it brightens until the cursor leaves.
- [ ] An enemy targeting you (damage role) has an orange outline.
- [ ] Name-only idle enemies: out-of-combat wolves show only a name; they
  get their bar back when they fight you or you target them. Friendly
  name-only: an innkeeper shows `<Innkeeper>` under the name.
- [ ] Level badges: difficulty color, `+` elite, `R` rare, `??` boss; no
  second level icon of Blizzard's beside it. In a battleground, honor
  rank art shows and AuroPlates' `+`/`R` marks drop.
- [ ] Quest objectives show the quest marker; raid markers sit left of the
  bar (above the name on name-only plates).
- [ ] Execute line at 20%: a line on enemy bars; Color bars in execute
  range tints them at or below it, in a boss fight too.
- [ ] Casts: AuroUI's cast bar under the plate; switch to Blizzard's and it
  comes back with the cast target; turn Cast bars off and none show.
- [ ] Health text and prediction: heals and absorbs show on the bar.
- [ ] Blizzard's nameplate settings on the page change the game's own (check
  Interface options); they are locked in combat. Blizzard's aggro flare
  off: no flare above enemies' plates.
- [ ] Friendly plates: Show friendly player plates, Show friendly NPC plates
  and Show friendly minions each show and hide their own kind. Stack enemy
  plates on: plates of a pack move apart; off, they overlap.
- [ ] Keep plates on screen (PLT-13): on, a flying or tall enemy's plate
  stops at the edge of the screen; off, it leaves the screen.
- [x] (build 71542) `/auro plates disable` (out of combat): Blizzard's plates come back
  whole, at once, without a reload.
- [ ] Taint: after a session with AuroPlates on (combat, a dungeon, a
  battleground), no `ADDON_ACTION_BLOCKED` or errors blamed on AuroUI in
  `/auro logs` or BugSack.

### Aura row (PLT-07)

- [ ] Aura display AuroUI: a row of icons above enemy names; Blizzard's
  auras on those plates fade. In combat the row keeps updating.
- [ ] Priority highlight on: debuffs your group can dispel and buffs you can
  purge or steal come first, in the accent border.
- [ ] Only mine, the counts and the size change the row at once. Aura
  display Blizzard brings Blizzard's auras back.

### Chosen mobs (PLT-14)

- [ ] Target an enemy mob, `/auro plates unit color red` and
  `/auro plates unit size 1.3`: its bar turns red and grows, and so does
  every other copy of that mob. **Color my target** on the page picks any
  color. Tapped copies still show grey.
- [ ] `/auro plates unit list` names it; `/auro plates unit clear` (with it
  targeted) puts it back. Targeting a player says it can't be chosen.
- [ ] In a dungeon, in combat: chosen mobs keep their color, or show the
  usual one if the game hides who they are. No errors.

## M14: AuroMeter

AuroMeter is a new addon folder: add a junction `AddOns\AuroMeter` to this
repo's `AuroMeter` folder, then restart the client. It starts off: turn it
on from its page under Combat, or `/auro meter enable`.

- [ ] Turn AuroMeter on: the meter shows bottom left above the chat in Aurochs,
  top left in Modern;
  Blizzard's meter windows disappear (after combat if you are fighting).
  Fight something: bars fill in class colors, your bar marked, values
  and per-second values update every second in combat.
- [ ] In combat the values still show (abbreviated by the client) and
  nothing errors in `/auro logs` or BugSack; after combat they read as
  AuroMeter's own format.
- [ ] Click, right-click and wheel the header: every display in turn,
  Deaths and Enemy damage taken included. Click the segment: Current,
  Overall, then your past fights by name; right-click goes back.
- [ ] Click the menu button at the left of the header: a menu opens with
  Display, Segment (past fights too), Report, Second window, Unlock, Hide,
  Reset (asks first) and Settings, and each one works, in combat too. The
  second window's button changes only that window's display and segment.
- [ ] Hover a bar out of combat: rank, value, per second, share and the
  top spells. Click it: the breakdown panel beside the meter; the same bar
  again closes it.
- [ ] Die (or watch a death) and open Deaths: click the death for the
  recap, killing blow on top with the health left; Open Blizzard's recap
  opens the game's own window.
- [ ] Threat: target an enemy in a group; the tank on top with the red
  mark; pull threat as damage and your value turns red at 90%. Target a
  friend who targets the enemy: still that enemy's threat.
- [ ] Show In combat: the meter appears when combat starts and goes about
  8 seconds after it ends. In a group / In instances follow the group and
  the zone. `/auro meter toggle` hides and shows it.
- [ ] `/auro meter unlock`: drag the header to move, the corner grip to
  resize (whole bars); `/auro meter lock`. The layout editor moves it too.
- [ ] `/auro meter report`: solo prints for you only; in a party it posts
  to party chat. `/auro meter report 3 say` and
  `/auro meter report whisper "Name"` work; in combat it says to try
  after combat when values are restricted.
- [ ] Hide Blizzard's meter off: Blizzard's meter comes back working,
  with its data; on again hides it. Blizzard's meter data keeps recording
  while hidden (check in its window after turning the setting off).
- [ ] `/auro meter disable`: the meter goes and Blizzard's comes back,
  without a reload. Reset meter data clears both.

### Second window (MTR-01)

- [ ] **Show a second window**: a second meter under the first (Aurochs),
  showing Healing by default; its display and segment change on its own.
- [ ] It moves in the layout editor, follows the same visibility rule, and
  hides again when turned off.

## M15: AuroAlts

AuroAlts is a new addon folder: add a junction `AddOns\AuroAlts` to this
repo's `AuroAlts` folder, then restart the client. It starts off: turn it
on from its page under Interface, or `/auro alts enable`.

- [ ] Turn AuroAlts on: a bag button appears on the minimap (AuroMaps
  collects it into its drawer when that is on). `/auro alts` opens the
  window with this character listed, its gold, level, zone and bags.
- [ ] Open the bank, the mailbox and each profession window once, then
  look at Inventory and Professions: bank and mail items, recipes with
  "Can make" counts. Close and reopen the bank: nothing is lost. With more
  than six bank tabs, items in the last ones are listed too.
- [ ] Log in on a second character with AuroAlts on. Mail it something from
  the first: the alt's Inventory shows the items in mail at once.
- [ ] Hover an item both characters hold: per-character counts and where.
  Hover a crafted item: Craftable by, with materials. Hover a recipe
  pattern: who can learn it. With four or more characters the tooltip is
  compact; hold Shift for the full list (it redraws without moving).
- [ ] Professions with All characters: each profession once, with its
  characters and the best skill. Open one: each character's skill, then each
  recipe once with who knows it. The skill numbers stand clear of the bars.
  Click a character there: only their professions show.
- [ ] Recipe items tab: patterns on the account, Can learn only filters them.
  Lockouts tab after a raid: saved characters, bosses and reset time.
- [ ] Select a character: Hide takes it out of the account gold and
  tooltips; Unhide brings it back. Forget asks for a second click and
  removes it; shift-right-click in the sidebar asks in AuroUI's dialog.
- [ ] Move and resize the window, switch tabs and sort, `/reload`: it opens
  where you left it, on the same tab.
- [ ] `/auro alts gold`, `find linen`, `hide <name>`, `minimap` (twice),
  `recipes` and `lockouts` do what they say.
- [x] (build 71542) Log out and back in: gold and experience are right (not zero).
- [ ] `/auro alts disable`: the window and minimap button go, tooltips have
  no AuroAlts lines, without a reload. Records stay for when it is on again.

### Cooldowns and tooltip options (ALT-08)

- [ ] On a character with a cooldown recipe (a transmute, Mooncloth), make
  it and reopen the profession: the **Cooldowns** tab lists it with the time
  left. `/auro alts cooldowns` opens that tab. All seven tabs fit the window.
- [ ] Log in after a cooldown is up: one chat line says it is ready again,
  once. **Say when cooldowns are ready** off: no line.
- [ ] **Show in combat** off: in combat, item tooltips have no AuroAlts
  lines; after combat they come back.

### Another computer (ALT-09)

- [ ] `/auro alts export` shows a code in a one-line box starting `!AURO1!`; Ctrl+C copies
  it. Alts settings, **Export characters**, shows the same.
- [ ] On the other computer, `/auro alts import`, paste, **Import**: it says
  how many characters were added and updated, and they show in the window
  and item tooltips. Importing the same code again adds nothing.
- [ ] Pasting a profile string, or a cut-off code, says what is wrong and
  changes nothing.

## M17: AuroFishing

AuroFishing is a new addon folder: add a junction `AddOns\AuroFishing` to
this repo's `AuroFishing` folder, then restart the client. It starts off:
`/auro enable fishing`.

- [ ] With a fishing pole equipped, standing by water: double-click the water
  with the left mouse button. Fishing is cast. Ordinary single clicks still
  move the camera and select things.
- [ ] Without a pole, moving, with the cursor on a unit or a window, or in
  combat: double-clicking does nothing special, and `/auro fishing` says
  why.
- [ ] **Click** Single: one click on the water casts. **Cast with** Right
  mouse: the right button casts; the left behaves as normal.
- [ ] With lures in your bags and skill below its maximum: the first click
  puts a lure on the pole, the next one casts. With a lure already on, it
  casts at once. **Lure choice** Strongest first picks the best lure.
- [ ] A catch is looted at once with the pole equipped. With a weapon
  equipped instead, the loot window stays.
- [ ] Enter combat right after arming a click (first click of a double):
  the second click does not cast and nothing errors.
- [ ] `/auro fishing pause` stops casting; `resume` starts it again.
- [ ] `/auro disable fishing`: clicks on the water do nothing special.
- [ ] Nothing in BugSack during any of the above.

### Gear, sound and catch log (FSH-05 to FSH-07)

- [ ] Wear your pole and fishing clothes, `/auro fishing gear save`: it says
  how many items. Change into your usual gear (weapon too), then
  `/auro fishing gear`: the fishing gear goes on. Again: your usual gear
  and weapon come back. In combat it refuses and nothing moves. With one
  piece left in the bank, it says 1 could not be found in your bags.
- [ ] **Louder splashes** on: cast, and the effects volume goes up while
  music and ambience go quiet (check the game's Sound settings). About 20
  seconds after the last cast, or as soon as combat starts, your own levels
  come back. `/reload` mid-cast: your levels come back at login.
- [ ] Catch a few fish, then `/auro fishing log`: the zone, the catches and
  each fish with its share. `log all` lists every zone, `log clear` empties
  it. A chest or mob's loot is not counted.

## M16: AuroGuild

AuroGuild is a new addon folder: add a junction `AddOns\AuroGuild` to this
repo's `AuroGuild` folder, then restart the client. It starts off:
`/auro enable guild`.

- [ ] Open the guild bank. A moment later the status line says the logs
  scan; the gold log and each tab you may view are read. A **Guild ledger**
  button sits under the bank and opens the dashboard.
- [ ] Overview: the balance, gold in and out, net, a chart and the top
  contributors match the bank's own log tabs.
- [ ] Members, Ledger and Items list what the logs show. The period, source,
  gold or items and search controls filter them; clicking a member shows only
  them, clicking again shows everyone.
- [ ] Close and reopen the bank: nothing is counted twice.
- [ ] Click a log tab in Blizzard's bank during a scan: the scan stops with a
  message and nothing errors.
- [ ] `/auro guild budget 100`: the budget card shows what is left or over.
  `0` turns it off.
- [ ] With a second account or a guild member using AuroUI, both press **Sync
  now**: each gets the other's entries, marked Shared; Local only hides them.
- [ ] **Scan when the bank opens** off: opening the bank does not scan;
  Refresh does.
- [ ] `/auro disable guild`: the button and window go; opening the bank does
  nothing.
- [ ] Nothing in BugSack during any of the above.

### Contents, export and warnings (GLD-06 to GLD-08)

- [ ] Open the guild bank and click each tab. The **Contents** tab lists
  every item with its total and the tabs it is in. Hovering an item shows
  the item and the count in each tab. `/auro guild contents` says when each
  tab was seen. Tabs you can't view are not listed.
- [ ] Move an item between tabs, then look at both tabs again: the counts
  follow.
- [ ] **Export** in the footer (or `/auro guild export`): a box with the view
  as comma-separated text. Paste it into a spreadsheet and the columns line
  up. `/auro guild export ledger` exports the Ledger.
- [ ] **Warn about withdrawals over** 10 g, then take out more than that and
  reopen the bank: one chat line names who took it, once. Set it back to
  Off and nothing is said.

## M19: AuroNavigation

AuroNavigation is a new addon folder: add a junction `AddOns\AuroNavigation` to
this repo's `AuroNavigation` folder, then restart the client. It starts off:
`/auro enable nav`.
TomTom is removed (2026-12-19); with TomTom installed, AuroNavigation pauses.
For routes, install FarstriderLib and FarstriderLib Data from CurseForge.

- [ ] `/way 50 50 Test`: a waypoint in this zone, said in chat. The arrow
  shows under the screen top with the distance and the name, and turns as
  you turn. Walking in shows a pin, then the waypoint goes.
- [ ] `/way Stormwind City 60 70` (or another zone by name, and `#mapID`):
  the waypoint is in that zone; the world map shows its pin there.
- [ ] Questie: Ctrl-click a quest icon on the map, or the tracker's TomTom
  entry: AuroNavigation's arrow points there. Ctrl-click again removes it,
  also after a `/reload`.
- [ ] World map and minimap pins: hovering shows the name, zone and
  distance; click points the arrow. Right-click removes when you are alone;
  in a group or guild it opens a menu with Remove, Point the arrow here and
  Send to. Past the minimap's edge the pin sits on the edge. A rotating
  minimap keeps pins right.
- [ ] Ctrl+right-click on the world map: a waypoint where you clicked, and
  the map does not zoom out. A plain right-click still zooms out. On
  OpenMap's stitched map nothing changes (OpenMap's own pins do this).
- [ ] With FarstriderLib: a waypoint in another zone. The arrow points
  along the route and shows its hint (a flight path, a boat, your
  hearthstone); the purple line shows on the world map and the minimap.
  Without FarstriderLib the arrow points straight and nothing errors.
- [ ] Routes status: Navigation settings, under Routes, and `/auro report`
  list FarstriderLib and FarstriderLib Data with their versions and
  "installed, turned on and loaded", then "Routes are ready". Untick
  FarstriderLib Data on the AddOns screen and log in: it says "turned off"
  and that routes need both, free on CurseForge. Re-tick it afterwards.
- [ ] Another continent: the arrow says so instead of pointing. A waypoint
  in the zone you stand in always points with a distance (never "another
  continent"), also after `/reload` and inside a dungeon.
- [ ] OpenMap's stitched map: a waypoint in a neighbouring zone and one on
  another continent show their pins where OpenMap draws those zones, over
  its art; with FarstriderLib the route line runs across the stitched map.
  They follow panning and zoom. OpenMap's own pin with "TomTom waypoint
  too" sets AuroNavigation's arrow, and clearing the pin removes it.
  OpenMap's stitched map off: pins only on the zone shown, as before.
- [ ] `/way list`, `/cway`, `/wayback`, `/way reset all`. Right-click the
  arrow: its menu works.
- [ ] Log out and in: kept waypoints come back.
- [ ] Enter a battleground with a waypoint set: the arrow goes, and the score
  at the top is clear. Leave: the arrow is back on the same waypoint.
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
- [ ] Navigate to a group member, in a party outdoors: right-click their
  party frame, with AuroFrames and then with Blizzard's frames (Frame type
  Blizzard), and pick Navigate to. The arrow points at them, named after
  them, and follows as they move; their frame's menu now says Stop
  navigating. Your own waypoint gets the arrow back when you stop. Also try
  a raid frame, `/auro nav <start of their name>`, `/auro nav stop`, and the
  key binding "Navigate to your target" (press it twice: follow, then
  stop). They enter a dungeon you are outside of: the arrow says "(last seen
  here)". They leave the group: it stops and says so. Note any unit frame
  addon whose right-click menu lacks Navigate to.
- [ ] Sharing, with a party member: right-click the arrow, Send to party.
  They get the waypoint with your name in chat. A friend running TomTom
  gets it too, and a waypoint they send from TomTom (right-click its pin,
  Send waypoint to, Party) reaches you. With "Accept shared waypoints" off,
  nothing arrives.
- [ ] A broker bar (Titan Panel or ChocolateBar): the TomTom_Coords feed
  shows your coordinates, and TomTom_CrazyArrow a small arrow that turns
  with the waypoint and the distance. Hovering shows the waypoint.
- [ ] The layout editor moves the arrow; Arrow size and the text options
  apply at once.
- [ ] `/auro disable nav`: the arrow and pins go; Questie's TomTom entries
  disappear (no TomTom).
- [ ] Nothing in BugSack during any of the above.

## R1: Suite review

Run this before the module lists above: it changes AuroBars paging and how
every module is turned on and off.

- [ ] In combat, change action bar pages (stance or form, vehicle, possess,
  override bar). The bars follow every change, and `/auro logs` and
  `Logs/taint.log` show no new AuroBars `taint.blocked` entries, including
  for the gamepad bars, MainActionBar and the stance bar.
- [ ] Change a bar's button count and its "show empty buttons" setting out of
  combat: the right buttons show, and empty ones follow the setting.
- [ ] Open the micro menu, `/reload`, and open it again: no Lua error.
- [ ] Each module page has an On switch at the top right. Turn a module off:
  its rows lock, the state line says it is off with a Turn on button, and
  the footer says what happened. Turn it back on from the button.
- [ ] Turn a module off in combat and on in combat: the footer says when it
  takes effect (after combat, or after a reload), and it does.
- [ ] AuroBars off: press-and-hold casting and free bag slots still work
  and stay unlocked.
- [ ] Load an addon that does the same job as an Auro module: the module
  shows Paused with the other addon named. Use anyway runs it.
- [ ] AuroBars and AuroFrames list their sections under their sidebar entry;
  clicking one shows that section (changed by T: menus).
- [ ] The Overview lists the modules under the sidebar's headings, in the
  sidebar's order. A tick box turns each on or off; hovering the rest of the
  row lights it, and a click opens the module's page. No "On" or "Off" words
  and no buttons on the rows; a paused module says so. Manage profiles opens
  the Profiles page. (Changed 2026-12-19.)
- [ ] A module page shows its quick actions beside the On switch while the
  module is on (Bindings, Sort, Report, Keybinds, Move and so on), with their
  full labels; they go when it is off.
- [x] (build 71542) On the Profiles page: create a profile, copy the current one under a
  new name, then choose one and delete it.

## T: Menus

- [ ] A module page with two or more sections shows one at a time. The
  sidebar lists the sections under the page, the open one is lit, and the
  title bar reads "Module > Section". Change page and come back: the same
  section is open.
- [ ] Search for a setting: matches from every section show together,
  advanced ones included, with no section list. Escape returns to the page.
- [ ] Turn off Show advanced settings. A section with hidden advanced
  settings ends with "N advanced settings are hidden here".
- [ ] At the default window size, toggles, sliders, choices and buttons sit
  in two columns; headings and notes span the page. Narrow the window: one
  column. No text overlaps or is cut off.
- [ ] The module's slash command shows beside its title (e.g. /auro bags).
- [ ] Every module page ends with Appearance, then Reset. Reset positions shows
  only for modules with movable frames. Each reset asks for a second click
  and applies without a reload; the footer says what happened.
- [ ] The sidebar is text only (since 2026-12-19); section names under an
  open page are indented a little.
- [ ] A module that is off reads "off" at the right of its sidebar row,
  muted; a paused one reads "paused".
- [ ] Modules are listed by name within Frames, Combat, Interface and Tools
  (Alts).
- [ ] Gaps pass (2026-12-19): hovering a quick action at the top of a page
  shows what it does. No page repeats a quick action as a button further
  down (Alts, Bags, Action Bars, Chat, Click Casting, Damage Meter, Info
  Panel, Nameplates).
- [ ] A module's Appearance section, while it uses the suite appearance,
  shows only the choice and Open the Appearance page (which opens it).
  Choose Custom for this module: its colors, fonts and textures appear, and
  Reset custom appearance with them.
- [ ] Click Casting's settings are one General section, with Blizzard Click
  Casting under it when the client has it. Minimap's General holds the map
  settings and Rotate the map. Damage Meter's threat warning is under Bars.
  Alts' Hide or forget a character is under General.
- [ ] Action Bars: the status bars', micro menu's, bag bar's and totem bar's
  fade help speaks of pointing at them, not of dragging spells.
- [ ] No label is cut off in two columns; the shortened ones read well
  (Follow your latest reputation, Gather buttons in a drawer, Align other
  buttons to the edge, Fade group frames out of combat).
- [ ] Modules show plain names without the Auro prefix: Action Bars, Alts,
  Bags, Chat, Click Casting, Damage Meter, Info Panel, Minimap, Nameplates,
  Tooltips and Unit Frames. The sidebar, Overview, page title, breadcrumb,
  footer, layout mover labels and chat messages all use them, and none is cut
  off in the sidebar or the Overview switch.
- [ ] `/auro disable minimap`, `/auro disable maps` and `/auro disable
  AuroMaps` all turn off the same module; `/auro modules` lists
  "Minimap (maps) - on". Saved settings from before the rename are kept.

## M: Micro menu and bag looks (2026-12-19)

- [ ] In every layout (Aurochs, Classic, Modern), the micro menu shows game
  icons by default: the character portrait, spellbook, talents, quest log,
  faction crest and so on, as square buttons in an even row. They are 28 px
  (Menu and bag button size), 2 px apart, with the same 1 px border and no
  Blizzard background art, in Aurochs, Classic and Modern alike.
- [ ] The bag bar shows flat squares of the same size, backpack first.
- [ ] Classic and Modern: the bottom row is even. The micro menu starts one
  gap after bar 1's last button, the keyring ends where bar 3 and the status
  bars end, and the buttons sit level with bar 1's (a little smaller is
  fine, as Blizzard's are).
- [ ] Hovering a micro button lights it; a disabled one (talents before level
  10) is grey. Blizzard's notification glows still show (talent points,
  new mail in the store, and so on).
- [ ] Change portrait (equip a helm or shapeshift): the portrait button
  follows.
- [ ] Legacy and Housing, when Blizzard shows them, have their own icons (a
  rune and a key) in Blizzard's order. No button shows a question mark
  except Help.
- [ ] No micro button shows Blizzard's icon over the game icon (Professions,
  spellbook, talents, quest log), after opening and closing their windows,
  levelling or a /reload.
- [ ] Action Bars > Micro menu: "Micro button look" offers Game icons, Flat
  and Blizzard; "Bag button look" offers Flat and Blizzard. Blizzard gives
  back Blizzard's buttons and art at once, without a reload, and the scale
  slider returns.
- [ ] "Match bar 1's buttons" is off by default, in every layout. Turn it on:
  both rows take bar 1's size and spacing. With it off, show advanced
  settings: "Menu and bag button size" and "spacing" change both rows at once.
  They are greyed out while matching, and with both looks on Blizzard.
- [ ] Aurochs, with a profile saved before this change: the menus move to 28 px
  once (Match bar 1's buttons goes off). Turn it on and /reload: it stays on.
- [ ] Classic and Modern: the row sizes follow "Match bar 1's buttons" as in
  Aurochs (off gives 28 px). Check the new size is still in line with bar 1.
- [ ] Open a vehicle, then leave it: the row comes back even, not in
  Blizzard's places.
- [ ] Switch talent group and character profile: each keeps its own looks.

## M2: Micro menu and bag bar fade by default (2026-12-19)

- [ ] Aurochs, with AuroBars on and no changes to the menus: the micro menu
  and bag bar are not visible at the bottom right. Point at where the icons
  are: both fade in within a moment. Move away: they fade out after half a
  second. When they show, check they do not cover the target frame or bars
  1 to 3 (the bags sit in the corner, the micro menu 13 above them), at
  1920x1080 and at your own resolution.
- [ ] With the micro menu faded, click a game icon: its window opens. Click
  a bag with the bag bar faded: it opens the bag.
- [ ] Action Bars > Micro menu: **Fade** reads On mouseover and **Faded
  opacity** 0. Set Always shown: the micro menu stays visible. Do the same
  for the bag bar.
- [ ] Blizzard Classic and Modern: the micro menu and bag bar always show,
  as Blizzard's own, and light up under the pointer. Back in Aurochs they
  fade again (each menu's Fade setting is kept).
- [ ] Aurochs with the Info Panel on: the micro menu and bag bar are gone
  from the bottom right, and the panel shows Menu and Bags (both clickable).
  Info Panel > Micro menu and bags in the panel off: they come back.
- [ ] `/auro unlock` shows both menus at once; locking them lets them fade
  again. Enter a vehicle and leave it: no Lua error, the micro menu comes back.
- [ ] A profile saved before this change keeps its own Fade (Always shown).
  Choosing On mouseover in Action Bars > Micro menu and Bag bar gives the
  new behaviour.

## B: Boxes (2026-12-19)

Needs a client restart (a new engine file).

- [ ] Choose Blizzard Classic, then Modern: Box 1 ("Bar backdrop") is a dark
  panel behind the bottom bars, 4 px out from bar 2's left edge, bar 3's and
  the bags' right edge, the top of bars 2 and 3 and the bottom of bar 1, the
  same on every side. Aurochs has no backdrop.
- [ ] Box 1's **Fit around** reads Bottom action bars; change **Fit margin**:
  every side moves together. Turn off the bag bar: the backdrop still covers
  the rest. Width, height and its mover are greyed out while fitted.
- [ ] Box 2, **Fit around** Chat (or Damage Meter): it frames that window and
  follows it when you move or resize it.
- [ ] `/auro`, Layout, Boxes: choose Box 2 and turn on **Show this box**. A
  dark box appears near the screen's centre with a 1 px border.
- [ ] **Unlock frames**: the box has a mover labelled "Boxes: Box 1"; drag it
  behind the action bars, resize it with **Box width** and **Box height** so
  it frames them. Name it: the mover label follows.
- [ ] With frames unlocked, change **Show this box**, **Fit around** and **Box
  name**: the mover comes, goes and is renamed at once.
- [ ] **Box color** Accent, then Custom color with a color of your choice;
  **Box opacity** changes how see-through it is; **Box border** off removes
  the edge.
- [ ] **Box layer**: Behind everything sits under the bars; Among bars and
  frames can cover them.
- [ ] **Show box** In combat: hidden now, shown when you enter combat, hidden
  after. Unlock frames still shows it to move.
- [ ] Choose Blizzard Classic: the box starts at the centre there; move it.
  Back to Aurochs: the box is where you left it. Reset all positions leaves
  it; **Reset Boxes** puts it back at the centre.
- [ ] **Show in layouts** Aurochs hides Box 2 in Classic and Modern.
- [ ] Change Box 1 (width, color, off), then **Reset this box**: the backdrop
  is back as it started. Change several boxes, then **Reset all boxes**:
  Box 1 is the backdrop again and the others are off. Both ask first.
- [ ] Switch character profile or talent group profile: each has its own
  boxes. A new profile starts with the backdrop.

## L4 and L5: Classic and Modern in Blizzard's places

Classic and Modern copy Blizzard's places, sizes and scales. They keep AuroUI's
flat look: no Blizzard bar art, gryphons or unit frame art.

- [ ] `/auro layout classic`: with no reload, the bars move to Blizzard's
  places in your chosen button skin, with no bar frame art, page arrows or
  end caps.
- [ ] Classic: buttons are Blizzard's size (45, 2 apart); bars 4 and 5 are
  columns; pet and stance buttons look the right size beside Blizzard's
  (30 is an estimate). The bar shape settings are greyed out and say why.
- [ ] Shift-scroll and Shift-number paging still work, in and out of combat.
- [ ] Classic: player, target, focus, pet, target of target and focus target
  are AuroUI's flat frames at Blizzard's places. Compare with Blizzard's own
  frames (AuroFrames off, Edit Mode on Classic), side by side: each flat
  frame covers the portrait and bars of Blizzard's (player 187 x 60, target
  and focus 189 x 60, the small ones 115 x 37), and no frame covers another.
- [ ] Party cells are 120 x 53, flat, at Blizzard's party spot.
- [ ] Click each frame (target, menu), see auras, and cast: the cast bar
  still works. Only the width and height settings are greyed out and say why.
- [ ] Do the same in `/auro layout modern`.
- [ ] `/auro layout aurochs`: with no reload, bars and unit frames go back to
  their Aurochs places and your own sizes.
- [ ] Switch layouts in combat: the size changes wait for combat to end.
- [ ] After switching layouts and paging in combat, `taint.log` has no
  AuroBars or AuroFrames entries.
### Side by side with Blizzard's Modern

Take a 1920x1080 screenshot of Blizzard's Modern (AuroUI off) and one of
`/auro layout modern` at the same spot, and compare them.

- [ ] Main bar row: the micro menu and bag bar are Blizzard's size, beside
  bar 1, so the row runs from bar 1 to the bag bar.
- [ ] Bars 2 and 3 line up with the row below: bar 2's left edge is on bar 1's
  left edge, bar 3's right edge on the status bars' right edge. Stance starts
  at the same left edge; the pet bar ends at bar 2's right edge.
- [ ] With the flat skin, the micro menu and bag bar have no gold frame: each
  button is a flat square with a 1px border, the bag icons are cropped with no
  round mask, hover is a white wash and an open bag shows the accent. Change a
  bag and open and close bags: the look stays. Switch the skin to Blizzard's,
  or /auro layout aurochs: Blizzard's art comes back.
- [ ] The experience and reputation bars sit above bar 1 at Blizzard's place
  and width (about x 365 to 1540), as AuroUI's flat rows. Blizzard's own
  tracking bars stay hidden.
- [ ] AuroPanel sits on the top edge with no progress bars. The minimap is in the
  top right corner and the buffs and debuffs left of it, as in Aurochs, both
  just below the panel. Move the map with /auro unlock: the boxes follow.
  `/auro layout aurochs` puts the panel back on the bottom with its progress bar.
- [ ] Chat: the window is at x 35 to 335, y 760 to 960 (300 x 170; Classic
  300 x 120), clear of bar 2, the stance row and Modern's player frame. The voice and chat menu buttons are shown in Blizzard's column
  at x about 15. Aurochs puts the window back at 380 x 92 with the buttons in
  the tab row.
- [ ] Meter: AuroMeter is at the top left (x 5 to 385, y 5 down) in Modern.
  In Classic it sits at the left edge under the party, clear of the player
  frame and above the chat's friends button. Nothing covers the chat in either.
- [ ] `/reload` in Modern: everything above stays. No Lua errors, and
  `taint.log` has no new entries.
## G: Gaps from the module review

New files (`AuroEngine\Readability.lua`): restart the client once.

- [ ] AuroBars: set a bar's **Opacity** to 50%: it shows half see-through;
  with fading on it fades below that and comes back to 50%, not 100%.
- [ ] **Class-colored experience** on Action Bars' and the Info Panel's
  progress bars: the experience bar takes your class color; off gives
  purple back. Level up: the bar flashes.
- [ ] Appearance > Readability: pick Compact, read the preview note, press
  **Apply preset** and confirm: the frames, bags, meter and bar text get
  smaller. Comfortable (default) puts them back. Cancel changes nothing.
- [ ] AuroBags: **Equipment set markers** on: items in an equipment set show
  a marker bar; search `set`: only those items stay lit. Change a set: the
  markers follow without reopening the bags.
- [ ] AuroChat: **Keep what you typed** on: type a few lines, `/reload`,
  press Up in the edit box: the lines come back (up to 32). Off: they don't.
- [ ] AuroPlates: **Cast target name** on: a mob casting at you shows your
  name under its cast bar; off hides it. No errors in instances.
- [ ] Shaman: **Place Blizzard's totem bar** on: the totem bar sits in the
  bar stack above the status bars and its buttons work, also after combat;
  off gives it back to Blizzard. Other classes: no totem row, no gap.
- [ ] AuroFrames > Colors: **Choose my own colors** on, change Hostile and
  Mana: target a hostile mob and watch your mana bar: both change at once.
  Class colors stay. Off: Blizzard's colors come back.
- [ ] Version notice: in a guild or group with someone on a newer AuroUI,
  about 20 seconds after login one line says a newer AuroUI is out, once a
  session. `/auro version notice` turns it off (and on again); no message
  while off.

## F: Frames display pass (2026-12-19)

- [ ] Target a mob with a long name and lose some health: the name shrinks
  beside the health number instead of running under it, in combat too.
- [ ] The pet, target of target and focus target frames have no portrait;
  their names get the whole width. **Portrait** on brings one back.
- [ ] A druid in bear or cat form: the mana bar lies over the bottom of the
  rage or energy bar with a thin dark line on top; the frame keeps its shape
  and nothing under it moves. The combo points sit just above the bars, not
  over the portrait, with no wasted space.
- [ ] Buffs under the player and target frames sit right under the frame
  when the row under it is empty (no leader, PvP or group text); becoming
  group leader moves them down for the "Leader" line, and back up after.

AuroClick review (2026-12-19):

- [ ] Bindings per class: log in the druid that had paladin spells (Blessing
  of Protection, Blessing of Kings): they are gone from its tooltip, and the
  free Middle slot takes Swiftmend once learned. Log in a paladin on the same
  profile: it has its own bindings, Blessing of Protection included.
- [ ] `/auro`, Click Casting, **Bindings** in the sidebar: the page lists
  each set's clicks (All units with its Left Target and Right Unit menu
  defaults, Friendly units, and so on; empty sets left out), unlearned
  spells marked. Change a binding in the Bindings window: the list follows
  without leaving the page.
- [ ] Click Casting page: **Set up class bindings** fills free clicks with
  your class's spells; the editor header reads "Druid bindings" (plus the
  talent group with Bindings per talent group on). With Blizzard Click
  Casting at its defaults the page shows a note, not a button.
- [ ] Bindings section, **Add a binding**: choose Click, Modifier, Action
  (Spell offers your learned spells; Item and Macro take a typed name) and
  Applies to, then **Add binding**: the line under the button says what was
  bound, the set's list shows it and it works on a frame at once. A mouse
  click in Anywhere is refused with a reason.
- [ ] **Remove a binding** lists your own bindings ("Ctrl-Middle: Target
  unit (Friendly units)"); **Remove binding** takes the chosen one away. With
  none, the group is hidden. The Bindings window, if open, follows.

- [ ] Anywhere with a modifier: bind Ctrl+G (or Shift+G) to a spell in
  Anywhere, hover a mob or player in the world and press it: it casts. Before
  this fix only plain keys worked.
- [ ] With Grid2 or another oUF layout, a key binding in AuroClick: join a
  group in combat so a new raid frame appears: no Lua error, the new frame
  shows the player and its clicks work; after combat its keys work too.
- [ ] Player, target and focus: the name is on the top line of the health
  bar, uncut ("Landcare Australia" in full), and the health number on the
  bottom line at the right, in combat too. **Name and health on two lines**
  off gives one line back.
- [ ] The level sits on a small badge at the portrait's bottom outer corner,
  the status icons at the inner one, coloured by difficulty, with + for elite, R for rare, R+ for rare
  elite and ?? for a boss. The row under the frame no longer shows the
  level; **Portrait** off puts it back there.
