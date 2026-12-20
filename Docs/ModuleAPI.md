# AuroUI module API

How a module plugs into AuroEngine. This is the reference for engine API 1.
For setting up, running the tests and the rules for changes, see
[CONTRIBUTING.md](../CONTRIBUTING.md).

Engine API 1 is frozen. Later engine versions may add to it but won't change
or remove anything. A module declares `minApi = 1`. The API number goes up only
if a published part of the contract has to break.

## Registering a module

A module is its own addon folder that depends on AuroEngine. Its `Core.lua`
registers it once:

```lua
local addonName, my = ...
local engine = AuroEngine

my.handle = engine:RegisterModule(addonName, {
    title = "My Module",            -- the name players see
    minApi = 1,
    version = 1,                    -- the shape of its saved settings
    enabledByDefault = false,
    category = "Tools",             -- Frames, Combat, Interface or Tools
    command = "mine",               -- the word after /auro, and /a<word>
    description = "One line for the Overview.",
    defaults = { size = 32 },
    setup = function(db, store) --[[ create frames, register movers ]] end,
    onEnable = function(db) --[[ start ]] end,
    onDisable = function(db) --[[ undo everything onEnable did ]] end,
    onProfile = function(db) --[[ re-read db and re-apply ]] end,
})
```

`RegisterModule` returns the module's **handle**. Everything registered through
the handle belongs to the module and is removed when it turns off.

Saved settings use AceDB-3.0: each module gets its own namespace, and only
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

## Turning on and off

Whether a module is on is saved per profile by the engine.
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

## The handle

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

## Restricted values and failures

Read values the game may restrict through
`AuroEngine.IsSecret(value)`, `AuroEngine.SafeNumber(value, fallback)` and
`AuroEngine.SafeString(value, fallback)`; module code never calls
`issecretvalue` or AuroClient directly (the lint test checks).

Setup failures are reported and mark the module as failed; they do not prevent
other modules from starting. Modules can declare conflicting addons and a
minimum engine API. Conflicting modules pause by default; `/auro allow <module>`
lets that module run alongside the conflict on this character.

## Engine events

`AuroEngine:On(event, fn)` listens and returns a function
that stops listening; `AuroEngine:Fire` sends. Events: `ProfileChanged`,
`SpecChanged`, `ModuleReady`, `ModuleFailed`, `ModuleEnabled`,
`ModuleDisabled`, `SkinChanged`, `LayoutChanged` and `OptionChanged`. A failing
listener is reported without stopping the others.
`AuroEngine:WhenSafe(key, work)` runs a change immediately outside combat or
coalesces it by key until combat ends. Deferred failures are logged and reach
the client error handler without preventing other queued changes.

More events: `ScaleChanged` (UI scale or display size changed, once per
change) `MediaChanged` (the font choice changed, or another addon registered media) and
`AppearanceChanged` (owner, or nil for the suite).

## Diagnostics and versions

`AuroEngine.Log` keeps errors, warnings and actions in its own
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

Every addon in a release carries the same TOC `## Version`. A
mismatch (a partial update) is reported once at login; `/auro version` lists
them. About 20 seconds after login AuroUI asks your guild and group which
version they run and says once a session when a newer one is out;
`/auro version notice` turns that message off or on. Only release builds (a
plain `x.y.z` version) ask or answer; development builds such as `0.1.0-dev`
stay quiet.

After adding or removing a `C_` API call, regenerate the list with
`lua dev/tools/api-usage.lua write`; the platform test fails
while it is out of date.

## Commands and quick actions

Modules can register a unique command and handler under `/auro`; commands are
available only after their module has started successfully.
Modules may register up to two `controls` (quick actions) with `label` and
`action` functions and an optional `description` (text or a function) for the
button's tooltip. They show beside the switch at the top of the module's page,
only while the module is on, and the page does not repeat them as buttons; callbacks are owned by the module and must
handle combat restrictions.

## Settings pages

Modules may provide a `settings` list for their sidebar page.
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

### Organisation

Each `header` starts a section.
- A page with two or more sections shows one at a time. The sidebar lists
  them under the page and remembers the open one; the title bar reads
  "Module > Section".
- A `subheader` groups controls inside a section. A `note` is a paragraph:
  its `text` is a string or a function returning one.
- Toggles, ranges, selects, colors and buttons pair up in two columns when
  the page is wide enough.
- A section that hides advanced settings says how many. A search shows every
  match, advanced ones included.
- Section names and order follow these rules, and dev/tests/menus.lua checks
  them:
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

## Drawing

Engine windows and module windows draw with the engine's flat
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

### Appearance

Every visual choice is one key in `AuroEngine.Appearance`:
`palette`, `accent`, `accentColor`, `borderColor`, `font`, `numberFont`,
`outline`, `shadow`, `contrast`, `texture`, `barBackground`, `iconZoom`,
`cooldownSwipe` and `opacity`. `Appearance:Get(owner, key)` gives the value in
effect; `Appearance:Set(owner, key, value)` checks and saves it (owner nil is
the suite). With `appearance = true` in `RegisterModule`, the module's page
ends with an Appearance section (Use suite appearance, or Custom for this
module), and regions given to `handle:SetAppearanceOwner(frame)` follow its
custom look; children inherit their parent's owner.

`AuroEngine.Skin:Flat(frame, fill, border)` gives a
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
default without overwriting the saved value.

### Media

Draw with the engine so choices apply live:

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

### More controls

`UI.ColorSwatch` and `UI.OpenColorPicker` (AuroUI's own
picker), `UI.Confirm` (flat yes/no dialog), `UI.ShowShare` (copy or paste
text) and `UI.Window`. Settings also take `color` ({ r, g, b }) and `text`
(`maxLetters`, `validate(text)`) entries.

## Frame positions

Modules never build their own movers. Register each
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

AuroUI has three layouts: **Aurochs** (the default), **Blizzard
Classic** and **Blizzard Modern**. A layout is data: a registered frame's
`default` is one position, or positions by layout (`{ aurochs = ..., classic =
..., modern = ... }`, Aurochs required, a missing layout falls back to
Aurochs). Choose one on the Layout page or with `/auro layout
aurochs|classic|modern`. `Layout:ApplyLayout(name)` saves the choice in the
profile, fires `LayoutPresetChanged` so modules can set the layout's sizes,
then puts every frame at its place; `Layout:Reset` uses the active layout.

A layout entry's optional `inset` is the room its frame keeps around what it
shows; a box set to **Fit around** a frame uses it. A registered entry with
`userPlaced = true` (the Boxes) is left alone by choosing a layout and by
Reset all positions.

## Working with other modules

Modules that could build the same thing declare it,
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

## Blizzard frames

A module that replaces a Blizzard frame hides it with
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

## Addon messages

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
used only by the engine's version notice. No data is shared automatically.
