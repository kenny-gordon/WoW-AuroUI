# AuroUI

AuroUI is a new modular interface for WoW: Forever, informed by EverSuit.
It is in development and is not ready for use: AuroEngine currently provides
initial profile storage, a module lifecycle and a basic `/auro` window.
AuroFrames has an opt-in early unit-frame preview; it is not feature-complete.
AuroBars has an opt-in native hotkey-formatting preview; it is not
feature-complete.

The planned shared runtime is AuroEngine. Each feature module will require
AuroEngine but not another feature module, whether used alone, with a selection
of modules, or with the complete suite. Settings will start fresh in
`AuroEngineDB`; EverSuit settings are not imported.

The sibling `WoW-LibAuro` directory is the separate library source project.
Neither directory is an installable addon folder. Releases will place addon
folders at the root of their archives.

[Docs/Parity.md](Docs/Parity.md) tracks each EverSuit 0.4.1 feature, the AuroUI
addon that owns it and its status.

The suite and library are separate Git repositories. The suite repository
contains the current `AuroEngine`, `AuroFrames` and `AuroBars` addon folders.
These were copied from the live `AddOns` directory; changes in either location
do not automatically update the other. To install this preview, copy those
three folders into the game's `Interface\AddOns` directory.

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
lua dev\tests\comm.lua
lua dev\tests\runtime.lua engine
lua dev\tests\runtime.lua frames
lua dev\tests\runtime.lua bars
lua dev\tests\runtime.lua both
lua dev\tests\window.lua
lua dev\tests\frames.lua
lua dev\tests\frames.lua both
lua dev\tests\bars.lua
```

Modules register a setup function with `AuroEngine:RegisterModule(name, options)`.
The engine supplies the module's profile table, merging declared defaults
without overwriting saved values. Setup runs after login and, when `secure` is
true, waits for combat to end. Setup failures are reported and mark the module
as failed; they do not prevent other modules from starting.
Modules can declare conflicting addons and a minimum engine API. Conflicting
modules pause by default; `/auro allow <module>` permits that module to run
alongside the conflict for the active profile.
`AuroEngine:WhenSafe(key, work)` runs a change immediately outside combat or
coalesces it by key until combat ends. Deferred failures reach the client error
handler without preventing other queued changes.
Modules can register a unique command and handler under `/auro`; commands are
available only after their module has started successfully.
Modules may register up to three `controls` with `label` and `action`
functions. The options window shows those controls only when the module is
ready; callbacks are owned by the module and must handle combat restrictions.
Modules may also provide a `settings` list for their sidebar page. Supported
entries are `header`, `toggle`, `range`, and `button`; toggles and ranges use
module-owned `get` and `set` callbacks, while buttons use an `action` callback.
Ranges declare `min`, `max`, and `step`; descriptions are optional. Settings
are shown only for ready modules.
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
Receipts and version queries are not yet exposed by this router. AuroComm's W1
wire format is not compatible with EverSuit. No data is shared automatically.

`/auro profile` lists profile commands. Profile switches take effect after a UI
reload so active modules never switch databases midway through a session.
Profile assignments are per character; profiles themselves can be shared.
The Overview page and `/auro profile copy <name>` can copy the active profile
to a new name. Deleting a profile requires confirmation; the Default and active
profiles, and profiles assigned or pending for any character, cannot be deleted.

The early AuroFrames preview shows basic player, target, focus, pet,
target-of-target and focus-target health and power bars, with current and maximum
health text, class/reaction colors and power-type colors. It leaves all Blizzard frames visible to preserve
their information and controls, and shows the standard unit tooltip on hover.
When available, offline, ghost, feign-death and dead states appear in place of
health values, including when numerical health text is disabled.
Raid target markers appear above the preview frames and can be disabled in
the AuroFrames settings.
Optional cast bars show casts, channels, their remaining time and known
interruptibility below the preview frames. Restricted or unavailable progress
is shown as unknown rather than calculated from restricted values. Blizzard's
cast bars remain visible; empowered-stage and interruption-hold displays are
not implemented yet.
Use `/auro frames enable` or `/auro frames
disable`; secure changes wait until combat ends. Group frames, further
configuration, and the rest of EverFrames' functionality are not implemented yet.
Use `/auro frames unlock` to drag independent frame-position overlays, then
`/auro frames lock` to hide them. Positions are stored in the active profile;
`/auro frames reset` restores the default positions. Movers hide during combat,
and protected frame changes wait until combat ends. Frames must be enabled
before movers can be unlocked.
The `/auro` window also provides enable/disable, move/lock and health-text
controls, plus individual visibility, width and height settings for each unit.
Changes to protected frames wait until combat ends. `/auro frames values`
toggles health text for the active profile.

The early AuroBars preview shortens modifier prefixes and common mouse, keypad
and navigation key names on native action-button hotkeys, including localized
key names. Use `/auro bars enable` or `/auro bars disable`; it does not replace or
reposition bars. Other action-bar functionality is not implemented yet.
The preview can also be enabled or disabled from the `/auro` window.
