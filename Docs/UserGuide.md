# AuroUI player guide

This guide covers using AuroUI in game. AuroUI is in development: see
[Status.md](Status.md) for what has been confirmed on a live client.

## First login

A few seconds after your first login with AuroUI, a welcome window opens.
Nothing is on yet, so your game looks the same until you turn modules on. The
welcome walks you through two steps:

1. **Choose modules.** Tick the ones you want, or **Turn on everything**.
2. **Pick a layout.** Aurochs (AuroUI's own), Blizzard Classic or Blizzard
   Modern.

The last page links to this guide and the settings. Finishing or skipping the
welcome stops it showing at login (once per account). Closing it with Escape
does not, so it comes back next time. `/auro welcome` shows it again.

## The settings window

`/auro` opens the window. You can also use the minimap button (left-click
for settings, right-click to move frames), the addon compartment, or
Options > AddOns. `/auro minimap` hides the minimap button.

- **Overview** lists every module. Its tick box turns the module on or off;
  its name opens the module's page.
- The sidebar starts with **Profiles**, **Layout** and **Appearance**, then the
  modules grouped as Frames, Combat, Interface and Tools. A module that is not
  running says so: off, paused, failed, starting or n/a.
- **Search** finds modules, settings and section names.
- **Show advanced settings** in the footer reveals the less common settings.
  The footer also shows the last saved change, how many changes are waiting
  for combat to end, and **Reload UI**.
- Changes apply at once. A change that can't happen in combat waits for combat
  to end.

Turn modules on and off with `/auro enable <module>` and
`/auro disable <module>`, or all of them with `/auro enable all` and
`/auro disable all`. The Overview's **Turn all on** button does the same. `<module>` can be the addon name (AuroFrames), the
page title (Unit Frames) or its command (frames). `/auro modules` lists each
module's state. If another addon does the same job, the AuroUI module pauses;
`/auro allow <module>` lets it run anyway on this character.

## Profiles

New characters share the **Default** profile. The Profiles page and
`/auro profile` can switch profiles (`use <name>`), create one
(`new <name>`), copy the current settings into a new one (`copy <name>`),
copy another profile into this one (`from <name>`), give this character its
own profile (`character`) or go back to Default (`shared`). Deleting a
profile asks first. Profile changes apply without a reload, but not in
combat.

`/auro reset` resets the active profile after asking, and
`/auro reset <module>` restores one module's defaults.

**Dual spec.** Turn on **Switch profile with talent group** (or
`/auro profile spec on`) and pick a profile for each talent group. AuroUI
follows the talent group, because on Forever both groups can report the same
specialization.

**Sharing a profile.** `/auro export` shows the active profile as a code
starting `!AURO1!`, already selected: press Ctrl+C. `/auro import` adds a
pasted code as a new profile. Imports
are read as data only (no code runs) and never overwrite an existing profile.

**Playing on two computers.** Your settings and your Alts records are kept
on each computer separately. To bring them across:

- Settings: `/auro export` on one computer, `/auro import` on the other.
- Alts records: `/auro alts export` on one computer, `/auro alts import` on
  the other (also under Alts settings, **Another computer**). Characters the
  other computer hasn't seen are added, and a character both know keeps the
  record from where it was played last. Nothing is removed. Do it each way
  to keep both computers up to date. Copy the line through anything that
  carries text, such as an email or note to yourself.
- A backup of everything: with the game closed, copy
  `WTF\Account\<account>\SavedVariables\AuroEngine.lua` from the game
  folder. Copying it onto another computer replaces everything there, so
  for keeping two computers in step use the strings above.

`/auro db` says whether the game is keeping AuroUI's settings between
sessions. If the saved settings can't be read, AuroUI doesn't start and
leaves them untouched, and `/auro db` explains why.

## Moving frames

`/auro unlock` (or `/auro layout`) shows a labelled mover for every frame,
with **Grid**, **Snap**, **Align** and **Lock** on a toolbar. Escape locks.

- Dragged frames line up with nearby frames and the screen edges.
- Click a frame to select it, then nudge it with the arrow keys (Shift moves
  10), or type X and Y on the toolbar.
- **Undo** (Ctrl+Z) steps back through up to 50 moves. **Revert** puts back
  everything moved since you unlocked. Right-click a frame to put back just
  that one.
- `/auro grid` toggles the alignment grid. `/auro positions [module]` resets
  every module's positions, or one module's.

Moving is not possible in combat. Entering combat locks the editor.

**Layouts.** AuroUI has three layouts: **Aurochs** (the default), **Blizzard
Classic** and **Blizzard Modern**. Choose one on the Layout page or with
`/auro layout aurochs|classic|modern`. Each layout has its own frame places
and sizes.

**Boxes.** The Layout page's Boxes section draws up to eight flat panels per
profile, for example a backdrop behind the bars. Each box can follow a
frame's edges, show only in or out of combat, and appear in some layouts
only.

## Appearance

The Appearance page sets the look for the whole suite: eleven palettes
(Aurochs, a warm dark brown, is the default), ten accent colors (Gold,
Blizzard's own, is the default) plus class and role colors, surface opacity,
fonts, text outline and shadow, bar texture, icon zoom and the cooldown
swipe. Auro Bevel, a shaded bar, is the default bar texture. Switching
Theme brings that theme's palette and bar texture (Flat: Charcoal and Auro
Smooth), unless you picked others. Modules
with an Appearance section can use the suite's look or their own.

**Theme** at the top is **Aurochs** by default: AuroUI's bull art, each part
with its own switch under it, set to match Blizzard's own marks. **Flat**
is AuroUI's earlier plain look: the Charcoal palette, Amber accent, smooth
bars and no art on frames. The bull icon and the bull behind the settings
show in both. **Reset theme to defaults** brings back
AuroUI's own look (theme, switches, palette, accent and bar) and leaves
your other choices.

- **Horn frames** round the target and focus, by default only on elites
  (gold), rares (silver), rare elites (gold and silver) and bosses (ember).
  Switches pick the frames (player, target, focus) and the unit kinds;
  **Horn frames** picks the metal (match the unit, one metal, or Off).
- **Bull heads on nameplates**: elite, rare and boss nameplates get a
  bull's head on the bar's left end in place of + and R.
- **Badges on unit frames**: a bull badge after the level in place of +, R,
  R+ and B, on frames without horns (horns already say elite, rare or boss).
- **Iron edges**: a crisp dark iron rim round every AuroUI unit frame
  without horns, and a finer one round nameplates (which grow 2 pixels
  taller), windows, menus and the raid tools.
- **Portrait borders**: a thin border round portraits in the unit's metal
  (iron for ordinary units), where no horns frame them.
- **Bull on empty slots**: a faint dark bull behind empty action buttons
  and bag slots; a spell or an item covers it.
- **Bull behind the settings**: a faint charging bull behind every page of
  the settings window, in either theme.

The Scale section is Blizzard's UI scale. AuroUI sizes follow it, so one
setting scales AuroUI with the rest of the interface. **Blizzard fonts**
(off by default) puts AuroUI's font on Blizzard's own text too.

Fonts and bar textures that other addons share (through LibSharedMedia) can
be chosen too. If that addon is missing later, AuroUI shows its default and keeps
your choice.

## When something goes wrong

- `/auro report` builds a bug report to copy: what was happening, each
  module's self-checks, missing client features and this session's
  problems. Character and profile names are left out.
- `/auro report code` gives the same as a code to paste to a
  developer: your client build, which modules are on, your AuroUI
  settings, the names of other addons you have loaded, AuroUI's recent
  problems, a line for each recent error of another addon, and the self-checks AuroUI made while you played (each module
  checks itself a little after login, after combat and when your group or
  zone changes). `/auro report clear` starts the self-checks afresh.
- `/auro bug <what is wrong>` notes a problem the moment you see it, in your
  own words. AuroUI saves the note with what was going on, checks itself and
  takes a screenshot. The note is in the next report code. The words are
  kept as you typed them, so leave out names you don't want to share.
- `/auro logs [errors|warnings|others|<module>]` opens AuroUI's log. When
  another addon fails, **Others** names it.
- `/auro debug` keeps extra detail in the log until you turn it off.
- `/auro probe` lists what this client supports: run it once out of combat,
  and once in combat with an enemy targeted. It is shown, not saved.
- `/auro cpu` shows memory (and CPU time with the profiler on) per AuroUI
  addon.
- `/auro blizzard` lists the Blizzard frames AuroUI can hide on this client.

Nothing is uploaded. Reports and logs stay on your computer until you copy
them somewhere yourself.

## Privacy

AuroUI sends addon messages only in these cases:

- **Version notice.** In a release build, about 20 seconds after login,
  AuroUI asks your guild and group which AuroUI version they run, and tells
  you once a session if a newer one is out. Development builds never ask or
  answer. `/auro version notice` turns the message off.
- **AuroGuild sharing** is off until you turn it on, per guild. With **Auto
  sync** on, or for an hour after **Sync now**, AuroGuild exchanges the
  guild-bank log entries it has recorded with guild members who use
  AuroGuild and share too. Those entries name who deposited or withdrew
  what. Other members may see entries from bank tabs they can't open
  themselves. Records only come from and go to members of the same guild, by
  whisper.
- **AuroNavigation sharing** sends a waypoint only when you pick **Send
  to** on a pin or the arrow. It sends the zone, the coordinates and the
  waypoint's name, in TomTom's format, so TomTom users get it too. Waypoints
  others send you are added unless you turn off **Accept shared
  waypoints**.

Nothing else is sent to other players.

## Compatibility

- **Click casting (AuroClick)** binds AuroUI's and Blizzard's frames, frames
  in the standard `ClickCastFrames` list, and the frame lists published by
  Grid2, oUF, ElvUI and Cell. Clique's header is left alone. In game, it has
  been checked with AuroUI's and Blizzard's frames only. Other addons' frames
  are untested.
- **TomTom (AuroNavigation)** provides the TomTom functions other addons
  call, so addons written for TomTom can use AuroUI's arrow. It also does
  what TomTom players expect: the arrow to your corpse, Ctrl+right-click on
  the world map for a waypoint, sharing waypoints with TomTom users both
  ways, and TomTom's two broker feeds. It stands aside if TomTom itself is
  installed. None of this has been checked in game yet.
- **Quests (AuroNavigation)**: with **Point to your quest** on, the arrow
  points to the quest you focus in Blizzard's quest tracker, or else the
  closest quest you track. It reads the game's own quest markers, so no
  quest addon is needed. A waypoint you set keeps the arrow until you focus
  a quest. Not yet checked in game.
- **Group members (AuroNavigation)**: right-click a party or raid member's
  frame and pick **Navigate to**: the arrow follows them as they move, until
  they leave the group, you pick **Stop navigating**, or you type
  `/auro nav stop`. It works with any unit frames that open the game's own
  right-click menu: Blizzard's, AuroFrames' and most other addons'. You can
  also type `/auro nav <name>` or `/auro nav target`, or set the key binding
  **Navigate to your target** (Key Bindings, under AddOns). The game hides
  group members' positions inside dungeons and raids, so there the arrow
  points to where they were last seen. Not yet checked in game.
- **Routes (AuroNavigation)** are optional. They need two free addons from
  CurseForge, FarstriderLib and FarstriderLib Data. AuroNavigation's
  settings page (under Routes) and `/auro report` show, for each, whether
  it is installed, turned on and loaded, and its version. AuroUI can't
  tell which site an addon was downloaded from; if the addon's TOC names
  its CurseForge project, that ID is shown.
- AuroUI is built for WoW: Forever. It is not tested on other clients.

## Unit frames and action bars

**AuroFrames** replaces Blizzard's player, target, focus, pet,
target-of-target and focus-target frames, plus party, raid and boss frames and
the flag carriers in battlegrounds.
Each frame has a **Frame type**: AuroUI, Blizzard, Both or Hidden. Turning
AuroFrames off gives Blizzard's frames back without a reload. Values the game
hides in combat show as "?". `/auro frames reset` restores the positions,
and `/auro frames values` hides or shows every number.

**AuroBars** puts Blizzard's own action buttons on AuroUI's bars, so your
actions, paging and key bindings stay Blizzard's. It adds per-bar opacity and
fading, the micro menu, bag bar, totem bar and XP, reputation and honor bars.
The **Keybinds** button on its settings page (`/auro bars bind`) opens
Blizzard's Quick Keybind mode.
