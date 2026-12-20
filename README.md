# AuroUI

AuroUI is a new modular interface for WoW: Forever, informed by EverSuit.
It is in development and is not ready for use. AuroEngine provides profiles
with dual spec, the module platform, the `/auro` window, the layout editor,
media and appearance, and the Blizzard frame services. Six modules are built,
each off until turned on:

- **AuroFrames:** solo, party, raid, main tank, pet and boss frames, cast
  bars, auras, player buff boxes, class resources and raid tools.
- **AuroTips:** flat tooltips with unit, item and ID details.
- **AuroBars:** Blizzard's action buttons on AuroUI's bars with per-bar
  opacity and fading, the micro menu, bags, the shaman totem bar and XP,
  reputation and honor bars.
- **AuroClick:** click casting on AuroUI's, Blizzard's and other addons'
  unit frames. Bindings are kept per class; the Click Casting page lists them
  set by set under **Bindings**, and the Bindings window changes them.
- **AuroMaps:** a square, flat minimap with zone text, coordinates, flat
  icons and click menus, and a drawer for addon buttons.
- **AuroPanel:** an information bar (bottom edge in Aurochs, top edge in
  Classic and Modern) with an experience strip: zone,
  friends, guild, gold across characters, bags, durability, performance,
  time, menus and other addons' data feeds. AuroBars' experience and
  reputation bars run along it while it is on, and above the action bars
  when it is off.
- **AuroChat:** a flat look for Blizzard's chat windows with flat button
  glyphs, web links, keyword highlights, a repeat filter, chat history, the
  lines you typed kept over a reload, and a copy box.
- **AuroBags:** every bag in one window with search (including equipment
  sets), filter tabs, set markers, junk selling and sorting, and an optional
  bank view beside Blizzard's bank with Deposit, Take and Restock.
- **AuroPlates:** flat nameplates with role-aware threat colors, target
  emphasis, name-only plates, cast bars with the cast's target, and
  Blizzard's auras or an AuroUI aura row with a priority highlight.
- **AuroMeter:** a damage, healing and threat meter over the client's own
  meter data, with past fights, spell breakdowns, death recaps, reports and
  an optional second window.
- **AuroAlts:** gold, items, mail, currencies, professions, recipes and
  lockouts across your characters, with item tooltips that say who holds,
  crafts or can learn what.
- **AuroFishing:** click the water to cast, with a lure put on the pole
  first (smart, weakest or strongest) and the catch looted; never in combat.
- **AuroGuild:** a guild-bank ledger that keeps the bank's gold and item
  logs past Blizzard's short history, with rankings, a seven-day budget
  reminder and optional sharing with guild members.
- **AuroNavigation:** waypoints with an arrow in AuroUI's style, world map
  and minimap pins and `/way`; addons that support TomTom use it instead,
  and with FarstriderLib installed the arrow follows the route, with hints
  such as which flight path or your hearthstone to take.

Release 1.0 waits for the fine-tuning to finish;
[Docs/BuildPlan.md](Docs/BuildPlan.md) lists the rest.

The planned shared runtime is AuroEngine. Each feature module will require
AuroEngine but not another feature module, whether used alone, with a selection
of modules, or with the complete suite. Settings will start fresh in
`AuroEngineDB`; EverSuit settings are not imported.

The sibling `WoW-LibAuro` directory is the separate library source project.
Neither directory is an installable addon folder. Releases will place addon
folders at the root of their archives.

[Docs/Parity.md](Docs/Parity.md) tracks each EverSuit 0.4.1 feature, the AuroUI
addon that owns it and its status.
[Docs/BuildPlan.md](Docs/BuildPlan.md) is the build plan: decisions, milestone
order and the definition of done. [Docs/InGameChecks.md](Docs/InGameChecks.md)
lists what to check in game for each milestone.

The suite and library are separate Git repositories. The suite repository
contains the `AuroEngine`, `AuroFrames`, `AuroTips`, `AuroBars`,
`AuroClick`, `AuroMaps`, `AuroPanel`, `AuroChat`, `AuroBags`, `AuroPlates`, `AuroMeter`, `AuroAlts`, `AuroFishing`, `AuroGuild` and `AuroNavigation` addon folders. To install this preview, copy those folders into
the game's `Interface\AddOns` directory; changes in either location do not
update the other.

To update or verify the engine's embedded LibAuro files from the sibling
`WoW-LibAuro` source directory, run from the suite repository root:

```powershell
node dev\tools\sync-libauro.js
node dev\tools\sync-libauro.js --check
```

Run LibAuro's tests before updating the embedded copy. The original source
revision is recorded in the sibling library's README; a release pin and
packaging workflow have not yet been established.

Run the suite checks from the suite repository root. The communication test
includes its own copy of the MIT-licensed LibAuro test harness, so the suite
tests do not require a separate library checkout.

```powershell
lua dev\tests\engine.lua
lua dev\tests\platform.lua
lua dev\tests\comm.lua
lua dev\tests\layout.lua
lua dev\tests\fonts.lua
lua dev\tests\fishing.lua
lua dev\tests\guild.lua
lua dev\tests\navigation.lua
lua dev\tests\widgets.lua
lua dev\tests\appearance.lua
lua dev\tests\blizzard.lua
lua dev\tests\coordination.lua
lua dev\tests\editor.lua
lua dev\tests\lockdown.lua
lua dev\tests\runtime.lua engine
lua dev\tests\runtime.lua frames
lua dev\tests\runtime.lua bars
lua dev\tests\runtime.lua tips
lua dev\tests\runtime.lua click
lua dev\tests\runtime.lua maps
lua dev\tests\runtime.lua panel
lua dev\tests\runtime.lua chat
lua dev\tests\runtime.lua bags
lua dev\tests\runtime.lua plates
lua dev\tests\runtime.lua meter
lua dev\tests\runtime.lua alts
lua dev\tests\runtime.lua both
lua dev\tests\window.lua
lua dev\tests\frames.lua
lua dev\tests\frames.lua both
lua dev\tests\cast.lua
lua dev\tests\auras.lua
lua dev\tests\resources.lua
lua dev\tests\groups.lua
lua dev\tests\cells.lua
lua dev\tests\raidtools.lua
lua dev\tests\tips.lua
lua dev\tests\bars.lua
lua dev\tests\click.lua
lua dev\tests\maps.lua
lua dev\tests\panel.lua
lua dev\tests\chat.lua
lua dev\tests\bags.lua
lua dev\tests\plates.lua
lua dev\tests\meter.lua
lua dev\tests\alts.lua
lua dev\tests\menus.lua
lua dev\tests\docs.lua
lua dev\tests\eol.lua
lua dev\tests\lint.lua
```

`runtime.lua` loads the real TOCs and checks the module contract every module
must pass: it starts alone and with the others, turns on and off cleanly in and
out of combat, follows profile switches and leaks no globals. The widget mocks
lock combat as the client does: in combat, frames from secure templates and the
frames holding them refuse to be shown, hidden, moved, resized, reparented or
given attributes, and a blocked call ends the suite with its call path.
`lockdown.lua` checks that lock itself. `lint.lua` needs
`luac` on PATH; it compiles every file, refuses global writes, refuses direct
`issecretvalue`/AuroClient use in module code, and refuses Blizzard UI templates
and GameFont objects in the engine (secure templates are allowed).
`docs.lua` checks that the slash commands, file names and `AuroEngine` names
quoted in this README, `Docs/Parity.md` and `Docs/InGameChecks.md` exist in the
code, and that this list names every suite. `eol.lua` checks that no tracked
file mixes line endings and that all share the checkout's (CRLF on Windows),
but the files `.gitattributes` keeps LF.

To run every suite (`frames`, `bars`, `click` and `groups` also with `both`):

```powershell
bash dev/tools/run-tests.sh
```

Modules register with `AuroEngine:RegisterModule(name, options)`. Engine API 1
is frozen: later engine versions add to it but do not change it. Set
`minApi = 1`.

`RegisterModule` returns the module's **handle**. Everything registered through
the handle belongs to the module and is removed when it turns off.

**Saved settings** use AceDB-3.0: each module gets its own namespace, and only
values the player changed are written to disk, so improved defaults reach
existing profiles.

- `defaults`, `charDefaults`, `globalDefaults`: defaults for the active profile,
  this character only, and the whole account.
- `setup(db, store)`: runs once after login (after combat when `secure` is
  true). `db` is the active profile's table; `store.char` and `store.global`
  hold the other scopes. Create frames and register movers here; do not turn
  features on yet.
- `onProfile(db, store)`: called with the new table whenever the profile
  changes (switch, copy, reset, or a dual-spec change). Re-read settings and
  re-apply them here, sending protected work through `WhenSafe`. A ready module
  without `onProfile` makes profile switches wait for `/reload`.
- `version` and `migrate(db, from)`: bump `version` when saved settings change
  shape; `migrate` runs once per profile, the first time that profile is used
  by the new version. Settings saved by a newer version are refused, not
  changed.
- A saved value whose type no longer matches its default stops only that
  module, with one chat line pointing at `/auro reset <module>`.

**On and off.** Whether a module is on is saved per profile by the engine.
`enabledByDefault = false` starts it off. `onEnable(db, store)` runs when it
turns on (after setup, and again whenever it is turned back on);
`onDisable(db, store)` undoes it, then the engine removes the module's events,
timers, tickers and queued work. A module without `onDisable`, or with
`reloadToDisable = true`, turns off after `/reload`. `secure` modules turn on
and off only out of combat; a change made in combat waits. A failing
`onEnable` leaves the module off and is logged. Use
`AuroEngine:SetModuleEnabled(name, on)` and `IsModuleEnabled(name)` (the saved
choice); `handle:IsEnabled()` says whether it is running now. In game,
`/auro modules` lists each module as on, off or failed, and
`/auro enable <module>` or `/auro disable <module>` turns one on or off.
`<module>` may be the addon name (AuroFrames), the menu title (Unit Frames)
or the module's command (frames). Each module's command also works on its
own as `/a<command>` (`/abags`, `/achat`, ...) unless another addon already
uses that slash command; `shortcut` in `RegisterModule` names a different one
and `shortcut = false` turns it off. An optional `title` in `RegisterModule`
sets the name players see in the settings window, mover labels and chat
messages; the addon name stays the key for saved settings and logs.

**The handle:**

- `RegisterEvent(event, fn)` and `RegisterUnitEvent(event, units, fn)`:
  `fn(event, ...)` runs protected through one shared frame, so one module's
  error never stops another's. An event the client does not have returns
  false. `UnregisterEvent(event)`.
- `After(delay, fn)`: a one-shot timer.
- `Ticker(name, interval, fn)`: repeats until `fn` returns false (it sleeps)
  or errors; calling `Ticker` again wakes it. `StopTicker(name)`,
  `IsTicking(name)`.
- `Coalesce(key, fn, delay)`: a burst of calls runs once, `delay` after the
  first. `Debounce(key, fn, delay)`: runs once the calls stop.
- `WhenSafe(key, work)`: like `AuroEngine:WhenSafe`, dropped if the module
  turns off first.
- `Protect(event, fn, ...)` and `Log(level, event, message)`.

**Restricted values.** Read values the game may restrict through
`AuroEngine.IsSecret(value)`, `AuroEngine.SafeNumber(value, fallback)` and
`AuroEngine.SafeString(value, fallback)`; module code never calls
`issecretvalue` or AuroClient directly (the lint test checks).

Setup failures are reported and mark the module as failed; they do not prevent
other modules from starting. Modules can declare conflicting addons and a
minimum engine API. Conflicting modules pause by default; `/auro allow <module>`
lets that module run alongside the conflict on this character.

**Engine events.** `AuroEngine:On(event, fn)` listens and returns a function
that stops listening; `AuroEngine:Fire` sends. Events: `ProfileChanged`,
`SpecChanged`, `ModuleReady`, `ModuleFailed`, `ModuleEnabled`,
`ModuleDisabled`, `SkinChanged`, `LayoutChanged` and `OptionChanged`. A failing
listener is reported without stopping the others.
`AuroEngine:WhenSafe(key, work)` runs a change immediately outside combat or
coalesces it by key until combat ends. Deferred failures are logged and reach
the client error handler without preventing other queued changes.

**Diagnostics.** `AuroEngine.Log` keeps errors, warnings and actions in its own
saved variable (`AuroEngineLog`, at most 500 entries / 256 KiB, routine entries
pruned first). Repeats are counted, not duplicated. Lua errors from Auro files
are captured through BugGrabber when it is installed, or a chained error
handler otherwise; blocked actions are logged too. `AuroEngine:Protect(module,
event, fn, ...)` runs `fn` and logs a failure instead of stopping the caller.
`/auro logs [errors|warnings|<module>]` opens the log in a window to copy from.
Each error and warning records what was happening (layout, combat, instance,
group, modules on), and each error also keeps the last 20 steps before it
(engine events, addon messages sent and received). A module that keeps
producing new problems is capped at 40 per session so it cannot push the rest
out. A failing `AuroEngine:On` listener or addon-message handler is logged
under its module. A new client build is noted at login. `/auro debug` keeps
detailed entries (such as events this client lacks) until turned off.
`/auro report` (or **Bug report** in the log window) builds one text with a
check of the engine (addon versions match, the message channel opened, the
readability presets hold valid sizes) and of every module (its state, its
frames, and its own `selfTest(add)` checks, such as AuroBars noticing a micro
menu, bag bar or totem bar taken back by another addon), the client APIs AuroUI uses that this client lacks, and this
session's problems. Character and profile names are left out. Nothing is
uploaded.

**Versions.** Every addon in a release carries the same TOC `## Version`. A
mismatch (a partial update) is reported once at login; `/auro version` lists
them. About 20 seconds after login AuroUI asks your guild and group which
version they run and says once a session when a newer one is out;
`/auro version notice` turns that message off or on. Only release builds (a
plain `x.y.z` version) ask or answer; development builds such as `0.1.0-dev`
stay quiet.

Modules can register a unique command and handler under `/auro`; commands are
available only after their module has started successfully.
Modules may register up to two `controls` (quick actions) with `label` and
`action` functions and an optional `description` (text or a function) for the
button's tooltip. They show beside the switch at the top of the module's page,
only while the module is on, and the page does not repeat them as buttons; callbacks are owned by the module and must
handle combat restrictions.

**Settings.** Modules may provide a `settings` list for their sidebar page.
Supported entries are `header`, `subheader`, `note`, `toggle`, `range`,
`select`, `color`, `text` and `button`.
A toggle, range or select names a `key`, a dotted path into the module's
profile settings, and the engine reads, checks, saves and applies it:

```lua
{ type = "range", key = "units.player.width", label = "Width", min = 150, max = 400, step = 1,
  apply = function(value, db) MyModule:Refresh() end, safe = true },
```

- `apply(value, db)` runs after the value is saved; `safe = true` waits for
  combat to end; `reload = true` saves the value and asks for `/reload`.
- Ranges snap to `step` and refuse values outside `min`-`max`; selects refuse
  values that are not a choice; toggles take only true or false.
- `advanced`, `disabled` (a boolean or function) and `disabledReason` are
  shown by the window: advanced settings appear only with **Show advanced
  settings** in the footer, and disabled ones stay visible, muted, with
  "Unavailable: <reason>".
- `AuroEngine:SetOption(module, key, value)` and `GetOption(module, key)` do
  exactly what the window does, so scripts and macros can change settings.
  `ResetSettingsSection(module, header)` restores one section's defaults.
- A setting may instead provide its own `get` and `set` (not both styles).

Ranges declare `min`, `max`, and `step`, plus an optional `format(value)` for
the displayed value. Selects declare `choices`, a list (or a function
returning a list) of `{ value, label }`; left-click picks the next choice and
right-click the previous one; the arrows step, and clicking the value
opens the full list. Buttons use an `action` callback; with
`confirm = true` they need a second click within three seconds. Descriptions
are optional, but every control should have one. Settings are shown only for
ready modules.

**Organisation.** Each `header` starts a section.
- A page with two or more sections shows one at a time. The sidebar lists
  them under the page and remembers the open one; the title bar reads
  "Module > Section".
- A `subheader` groups controls inside a section. A `note` is a paragraph:
  its `text` is a string or a function returning one.
- Toggles, ranges, selects, colors and buttons pair up in two columns when
  the page is wide enough.
- A section that hides advanced settings says how many. A search shows every
  match, advanced ones included.
- Section names and order follow Docs/Reviews/Menus-Review-2026-12.md, and
  dev/tests/menus.lua checks them:
  - **General** comes first, then the module's own sections, then the shared
    ones that apply: Text, Colors, Size and layout, Visibility, Blizzard
    settings, Advanced.
  - The engine adds **Appearance** (with `appearance = true`) and **Reset**
    (with `defaults`). Reset offers Reset positions (when the module has
    movable frames) and Reset all settings, both confirmed and applied at once.

The sidebar starts with the engine's **Profiles**, **Layout** and **Appearance**
pages (under Setup), then the modules grouped by their `category`: one of
`Frames`, `Combat`, `Interface` or `Tools` (anything else is refused; none
means **Modules**). Within a group, modules sort by name. The sidebar is text
only (the TOC `IconTexture` stays for Blizzard's addon list); the module's slash
command shows beside its page title, and the sidebar has a word for a module
that is not running: off, paused, failed, starting or n/a. The **Overview**
lists the modules in the same groups and order: a tick box turns each on or
off, and its name and one-line `description` open its page. It names a state
only when the tick box does not say it (paused, could not start, off after a
reload). The footer shows the last saved change,
how many changes wait for combat, **Show advanced settings** and **Reload UI**.
The window remembers its size and position, shrinks to fit small screens, and
minimises to a restore bar.

**The look.** Engine windows and module windows draw with the engine's flat
kit, never Blizzard templates, so everything matches:

- `AuroEngine.Pixel`: `Px(n, region)` is n physical pixels in the region's own
  units, `Snap(value, region)` puts a value on the pixel grid, and
  `RegisterWindow(frame)` keeps a floating window inside the screen. One rule:
  sizes are in the parent's UI units; borders and hairlines use `Px`.
- `AuroEngine.Media`: the font catalog (Blizzard's Friz Quadrata by default,
  Arial Narrow for numbers, and the bundled OFL fonts such as Inter) and the type scale (`small` 9, `body` 11,
  `label` 12, `heading` 13, `title` 16). `Media:SetFont(fontString, size)`
  tracks the string, so it follows the player's font choice. A font a cold
  client refuses is retried at 0.5, 2 and 5 seconds, then falls back to the
  game font with one log line; **Retry fonts** on the Appearance page tries
  again.
- `AuroEngine.Skin`: `Flat(frame, fill, border)` gives a texture-drawn fill
  and an exact 1px border by role name; `Texture`, `Vertex` and `Text` bind
  regions to roles; `Shadow(frame)` adds a soft drop shadow. Everything
  repaints when the palette changes and re-snaps on `ScaleChanged`.
- `AuroEngine.UI`: `Text`, `Header`, `Tooltip`, `Glyph`, `Button`,
  `IconButton`, `CloseButton`, `ConfirmButton`, `ResizeGrip`, `Cycle`,
  `Toggle`, `Slider`, `Select`, `EditBox`, `SearchBox` and `ScrollArea`.
  `/auro controls` opens a gallery of all of them.

**Appearance.** Every visual choice is one key in `AuroEngine.Appearance`:
`palette`, `accent`, `accentColor`, `borderColor`, `font`, `numberFont`,
`outline`, `shadow`, `contrast`, `texture`, `barBackground`, `iconZoom`,
`cooldownSwipe` and `opacity`. `Appearance:Get(owner, key)` gives the value in
effect; `Appearance:Set(owner, key, value)` checks and saves it (owner nil is
the suite). With `appearance = true` in `RegisterModule`, the module's page
ends with an Appearance section (Use suite appearance, or Custom for this
module), and regions given to `handle:SetAppearanceOwner(frame)` follow its
custom look; children inherit their parent's owner.

**Media.** Draw with the engine so choices apply live:

- `Media:SetFont(text, size, flags)` and `Media:SetNumberFont(text, size,
  flags)`; `flags` is the module's own outline, used while Text outline is
  Module default.
- `Media:StyleStatusBar(bar)` or `Media:CreateStatusBar(parent)` for the bar
  texture; `Media:SetBarBackground(texture, r, g, b, a)` for a bar's empty part.
- `Media:SetBarTextColor(text, barR, barG, barB, r, g, b, preserve)` for text
  over a bar (adaptive contrast); `Media:GetContrast(region)`.
- `Media:CropIcon(texture)` and `Media:StyleCooldown(cooldown)`.

Bundled fonts and textures are registered with LibSharedMedia, and media other
addons register there can be chosen. A saved choice whose addon is missing
shows the default and is kept; it applies when the addon registers it.

**More controls.** `UI.ColorSwatch` and `UI.OpenColorPicker` (AuroUI's own
picker), `UI.Confirm` (flat yes/no dialog), `UI.ShowShare` (copy or paste
text) and `UI.Window`. Settings also take `color` ({ r, g, b }) and `text`
(`maxLetters`, `validate(text)`) entries.

**Profiles as text.** `/auro export` (or Export this profile) shows the active
profile as one line starting `!AURO1!`; `/auro import` adds a pasted string as
a new profile. The string is compressed with LibDeflate and checksummed; it is
read as data only (no code runs) with limits on size and depth. Existing
profiles are never overwritten.

**Ways in.** A LibDataBroker launcher and LibDBIcon minimap button (left-click
settings, right-click unlock; `/auro minimap` hides it), an addon compartment
entry, and a page in Options > AddOns.

New engine events: `ScaleChanged` (UI scale or display size changed, once per
change) `MediaChanged` (the font choice changed, or another addon registered media) and
`AppearanceChanged` (owner, or nil for the suite).

**Layout.** Modules never build their own movers. Register each
movable frame once, from setup:

```lua
AuroEngine.Layout:Register("MyModule", "key", {
    label = "Readable name",
    default = { x = 0, y = -100 },               -- centre offset from UIParent's centre
    get = function() return db.positions.key end, -- the module's saved { x, y } table
    size = function() return width, height end,   -- mover size
    isActive = function() return db.enabled end,  -- optional: show a mover only when true
    apply = function() MyModule:Reposition() end, -- run through WhenSafe after a drop or reset
})
```

`Layout:Place(frame, position)` anchors a frame at a saved position.
`Layout:Refresh()` updates movers after a module changes sizes or visibility;
`Layout:Reset(owner)` restores defaults. Positions stay in each module's own
profile settings. `/auro unlock` (or `/auro layout`) shows a labeled mover for
every active frame and a toolbar with **Grid**, **Snap** and **Lock**; Escape
also locks. `/auro grid` toggles the screen-centred alignment grid, whose
spacing (8-64) also sets snapping and whose opacity is 20% to 100%. `/auro positions [module]` resets every
module's positions or one module's. Unlocking and resets are refused in combat;
entering combat closes the editor and discards an unfinished drag.

**Layouts.** AuroUI has three layouts: **Aurochs** (the default), **Blizzard
Classic** and **Blizzard Modern**. A layout is data: a registered frame's
`default` is one position, or positions by layout (`{ aurochs = ..., classic =
..., modern = ... }`, Aurochs required, a missing layout falls back to
Aurochs). Choose one on the Layout page or with `/auro layout
aurochs|classic|modern`. `Layout:ApplyLayout(name)` saves the choice in the
profile, fires `LayoutPresetChanged` so modules can set the layout's sizes,
then puts every frame at its place; `Layout:Reset` uses the active layout.

**Boxes.** The Layout page's Boxes section draws up to eight flat panels per
profile (`AuroEngine/Boxes.lua`), for backdrops behind the bars or frames
around chat. Each box has a size, the suite's surface, panel or accent color
or a custom one, an opacity, a border, a layer (behind everything, behind bars
and frames, or among them) and when it shows (always, in combat, out of
combat) and which layouts show it (every layout, Aurochs, or Blizzard Classic
and Modern). **Fit around** makes a box follow a frame's edges, or a group's (Bottom
action bars), with a margin; a layout entry's optional `inset` is the room
its frame keeps around what it shows. Box 1 starts as the backdrop fitted
around Classic's and Modern's bottom bars. **Reset this box** and **Reset all boxes** bring back the
out-of-box settings and places. Boxes move in the layout editor and keep a
place per layout; a
registered entry with `userPlaced = true` is left alone by choosing a layout
and by Reset all positions, and moved by Reset Boxes.

While editing, a dropped frame aligns with nearby frames and the screen: edges
meet edges and centres meet centres within 8 units, with accent guide lines
while dragging (**Align** toggles it; grid snapping replaces it). Click a
frame to select it: its size shows, arrow keys nudge it by 1 (Shift 10, or a
grid step while snapping), and the toolbar's X and Y boxes take typed
offsets. Frames that partly cover each other get an orange edge, and the
toolbar names the overlap. **Undo** (or Ctrl+Z) steps back through up to 50
moves; **Revert** returns every frame moved since the editor opened, and
right-clicking a frame returns just that one. History ends when the editor
locks, positions are reset or the profile changes.

**Working together.** Modules that could build the same thing declare it,
for example `provides = { raidFrames = 100 }`, and build it only while
`module:OwnsCapability("raidFrames")` is true. The highest weight among
running modules owns it, ties going to the first name alphabetically. When
the owner turns off, the next provider takes over, and `CapabilityChanged`
announces it. `module:Publish(name, value)` shares a value under a name only
that module may set, read with `Layout:GetShared(name)` and announced by
`LayoutShared`. `module:SetBottomStack(top)` reports the top of the
bottom-centre action rows. `module:SetInset("TOP"|"BOTTOM", size)` reserves a
strip along a screen edge (`Layout:GetInset(edge)`, `InsetsChanged`).
Placed Blizzard frames on that edge move with it, and so do Blizzard frames a
module asks about with `module:FollowInsets(frame)`. Unit frame modules
register secure buttons with `module:RegisterClickFrame(frame)` for click
casting. Everything a module published, reserved or registered is cleared
when it turns off. `UI.RememberPosition(window, saved)` keeps a module
window where the player dragged it.

**Measuring.** `/auro cpu` reports memory per AuroUI addon, and CPU time when
the client's profiler is on (`/console scriptProfile 1`, then `/reload`);
`/auro cpu reset` starts a new measuring window. `/auro probe` reports the
client build, scale and fonts, the APIs and secure templates AuroUI uses,
which unit values are restricted (power type, casts, threat, auras, and
whether bars and text accept a restricted value), dual spec, Edit Mode, the
Blizzard frames AuroUI can hide, who owns each capability, the module checks,
and which of the client APIs each AuroUI addon calls (listed in
`AuroEngine/ProbeAPIs.lua`) and which events it asked for are missing. It opens
in a copy window and is saved in AuroEngine's saved variables after `/reload`.
After adding or removing a `C_` API call, regenerate the list with
`lua-language-server dev/tools/api-usage.lua write`; the platform test fails
while it is out of date.

**Blizzard frames.** A module that replaces a Blizzard frame hides it with
`module:HideBlizzard(group)` and gets it back with `module:RestoreBlizzard(group)`.
Groups are `player`, `target`, `targettarget`, `focus`, `focustarget`, `pet`,
`boss`, `party`, `raid`, `castbar`, `raidManager`, `buffs`, `bars`, `bags` and
`containerFrames`. A frame stays hidden while any module wants it hidden, and a
module that turns off gives back everything it hid. Hidden frames are parked
under a hidden parent with their events intact, so they come back working. The
buff frames also have their aura events paused, and the same events are
registered again on restore. AuroUI never writes to a Blizzard frame: no
fields, no replaced methods. Changes wait for combat to end. Unit frames
reappear while Blizzard's Edit Mode is open so it can move them.
`/auro blizzard` lists the groups and their frames on this client;
`/auro blizzard hide|restore <group|all>` tries them by hand until `/reload`.

A module that moves a Blizzard frame instead of rebuilding it calls
`module:PlaceNative(frame, {point, relPoint, x, y})` (anchored to UIParent) and
`module:ReleaseNative(frame)`. `Layout:CaptureNativePosition(frame)` reads the
frame's current position for a default. When Blizzard re-anchors a placed frame
(after a loading screen or an Edit Mode update), it is put back one frame
later, or after combat if it is protected. While Edit Mode is open, placed
frames sit at Blizzard's position and AuroUI's movers stay locked. When it
closes, Edit Mode's position becomes the frame's native one and modules get
the `EditModeChanged(active)` engine event.

**Appearance.** `AuroEngine.Skin:Flat(frame, fill, border)` gives a
`BackdropTemplate` frame a flat fill and an exact 1px border, and
`Skin:Text(fontString, role)` colors text. Roles are `window`, `surface`,
`panel`, `control`, `hover`, `line`, `border`, `text`, `muted`, `accent` and
`opaque` (an always-opaque window fill for settings and editors). Registered
surfaces repaint in place when the palette, accent or surface opacity changes,
including in combat; geometry never changes. Read live colors from
`Skin.colors` and use `Skin:OnChange(fn)` for anything a module paints itself
(it returns a function that removes the listener). The Appearance page offers
ten palettes (Charcoal by default), ten accents plus Class color and Role
color (blue for tanks, green for healers, red for damage; Gold by default)
and surface opacity from 35%. An invalid saved choice shows the
default without overwriting the saved value. The palettes come from EverSuit.
Its Scale section is Blizzard's UI scale (on or off, one percent at a time,
64% to 100%, not in combat): AuroUI sizes are UI units, so that one scale
sizes AuroUI with the rest of the interface on any screen.
**Blizzard fonts**, off by default, puts the chosen font on Blizzard's shared
fonts (game text, numbers, chat, quests, nameplates) at their own sizes; off
gives each its own font back.
The sidebar search matches module names and descriptions, setting labels and
descriptions, and section headings. Matching settings retain their headings;
unavailable modules can be found without evaluating their setting callbacks.

Modules can register a unique wire type with
`AuroEngine:RegisterMessageType(owner, type, definition)`. The definition
requires `maxBytes` (1-262144), `authorize(peer, context)` and
`onMessage(payload, context)`. Only ready modules can receive. Authorization is
checked by AuroComm for each packet and again before dispatch; payloads are
subject to both the endpoint-wide and type-specific limits. Registration opens
the shared `AUROUI` protocol-1 endpoint on demand; unregister the type with
`UnregisterMessageType(owner, type)` when it is no longer needed.

`SendMessage(owner, type, payload, route, options)` requires `onComplete` and
`canSend` callbacks. Consent is rechecked as each packet is sent, and removing
the type or stopping its module cancels unsent work. The transport's `onError`,
`onProgress`, `priority`, `deadline` and `single` options are also supported.
`receipt = true` on a whisper completes with `delivery = "received"` once
the peer has the message; other routes refuse a receipt. Version queries are
used only by the engine's version notice. AuroComm's W1
wire format is not compatible with EverSuit. No data is shared automatically.

**Profiles.** New characters use the shared **Default** profile. Every profile
change applies immediately, without a reload, and is refused during combat.
The Profiles page and `/auro profile` can:

- switch profiles (`use <name>`), create one (`new <name>`), or copy the current
  settings into a new one (`copy <name>`);
- copy another profile into the active one (`from <name>`);
- give this character its own profile (`character`) or return to Default
  (`shared`);
- delete a profile after confirming. Default and the active profile cannot be
  deleted; characters and talent groups using a deleted profile move to
  Default.

`/auro reset` resets the active profile after confirming, and
`/auro reset <module>` restores one module's defaults.

**Dual spec.** Turn on **Switch profile with talent group** (or
`/auro profile spec on`) and choose a profile for each talent group. AuroUI
switches when you change spec; during combat it waits until combat ends.
Forever reports talent groups and specializations side by side, and both groups
can report the same specialization, so AuroUI follows the talent group.
Choosing a profile by hand while dual spec is on assigns it to the current
group. Turning dual spec off returns to the profile in use before it was
turned on.

`/auro db` reports the saved-data format, the active profile and whether the
game is keeping AuroUI's settings between sessions. If saved settings cannot
be read, AuroUI does not start, leaves them unchanged, and `/auro db`
explains why.

AuroFrames replaces Blizzard's player, target, focus, pet, target-of-target
and focus-target frames. It is off by default: turn it on with
`/auro frames enable` (or `/auro enable AuroFrames`); the choice is saved per
profile, and turning it off gives Blizzard's frames back without a reload.
The player and target frames are 260 x 60 and sit around the action bars, measured from
the bars' top so they follow it. Each frame has a **Frame type** (AuroUI,
Blizzard, Both or Hidden), size, health text (missing health by default, seven
other formats or a custom text such as `[cur] / [max] ([perc]%)`) and health
color (class or reaction, dark, or green to red). Advanced settings add power
text, number style, the missing-health color, power bar height, text size,
name length and the tooltip mode (always, out of combat, with Shift, never).
Text uses Blizzard's font by default; **Text style** offers Inter with a
shadow, Inter outlined or the Appearance font. Restricted values still show in
combat; anything that cannot be shown reads "?". The solo frames put the name
on the top line and the health number on the bottom one (**Name and health on
two lines**; a health bar too short for two keeps one). With **Fit text** on, a
long name shrinks toward **Smallest text** before it is cut. The player and pet frames
follow vehicles. **Fade player and pet out of combat** fades them while nothing
needs them. Cast bars show above the target and focus frames.
The player, target and focus frames have a portrait with combat feedback;
every frame has health prediction (incoming heals, absorbs, heal absorbs,
lost maximum health). The player,
target and focus frames show their level on a badge at the portrait's bottom
corner (in the row under the frame when the portrait is off), and leader and
PvP under the frame (the
player's PvP timer counts down; the player also shows its raid group, target
and focus quest bosses), and the player shows combat and resting icons.
Advanced settings add threat, role text and icon, ready check, summon,
resurrection and phase icons, pet happiness, an aggro border and a mouseover
highlight.
Move the frames from **Layout** or with `/auro unlock`; `/auro frames reset`
restores the positions, and `/auro frames values` hides or shows every number.
Secure changes wait until combat ends. **Choose my own colors** sets the
reaction and power colors; class colors stay Blizzard's.

AuroBars puts Blizzard's action buttons on AuroUI's bars, with short hotkey
names, per-bar opacity and fading, the micro menu, bags, status bars and, for
shamans, the totem bar. Use `/auro bars enable` or `/auro bars disable` (off
by default, saved per profile), or the `/auro` window. The micro menu and bag
bar fade out until the pointer is over them, in every layout; their Fade
settings change that.
