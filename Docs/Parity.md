# EverSuit parity checklist

This is the traceable feature inventory called for by step 1 of the
[ecosystem plan](AuroUI-Ecosystem-Plan.md). It lists what EverSuit 0.4.1 does,
which AuroUI addon owns each capability, and how far AuroUI has got. Use it to
choose what to build next and to record deliberate differences before a feature
is dropped or redesigned.

**Reference:** [WoW-EverSuit](https://github.com/kenny-gordon/WoW-EverSuit) tag `0.4.1` (commit `615c967`); later commits on `main` are reviewed in the module reviews.
(EverCore README, module READMEs and `dev/docs`). In this workspace, read the
reference with `git -C <AddOns> show eversuit/0.4.1-beta:<path>`.

The latest module-by-module check is [EverSuit-Parity-2026-12.md](Reviews/EverSuit-Parity-2026-12.md), with a ranked work list.

A row's ID (for example `ENG-12`) stays fixed. Cite it in commits, tests and
acceptance notes. Add new rows at the end of a section; do not renumber.

## Status key

| Status | Meaning |
| --- | --- |
| **Done** | Implemented in AuroUI with offline tests. Not yet validated in game unless noted. |
| **Partial** | Some of the behavior exists; the note says what is missing. |
| **—** | Not started. |
| **Differs** | AuroUI intentionally behaves differently; the note gives the reason. |
| **Decide** | Needs a decision before work starts (see [Decisions and build order](#decisions-and-build-order)). |
| **Dropped** | Deliberately not carried over. |

No row is **Done** in the release sense until it passes the real Forever
checks in [Acceptance](#acceptance).

## Module map

| EverSuit | AuroUI | Status | Summary of the gap |
| --- | --- | --- | --- |
| EverCore | AuroEngine | Partial | Layouts Aurochs, Classic and Modern (L1 to L5). Engine complete for M2a to M4 (profiles and dual spec, module platform, look, media, Blizzard services); the unit frame, cast bar and aura builders moved in with M5. Open rows are listed in its section. |
| EverFrames | AuroFrames | Partial | Six solo frames with health, power, casts, markers, movers, portraits, details, prediction, auras, player buff boxes and class resources. Party, raid, main tank, pet and boss frames on secure group headers (M5e); raid tools and group fading (M5f). HoT and DoT estimates deferred (FRM-15b). |
| EverBars | AuroBars | Done | M7, with BAR-09's micro and bag looks (2026-12-19). |
| EverClick | AuroClick | Done | M8, checked in game 2026-12-13. |
| EverPlates | AuroPlates | Done | M13: every EverPlates feature on AuroPlates' own overlay, the aura row with the priority highlight as an option (PLT-07, Blizzard's display by default); no display choice (turning AuroPlates off is Blizzard's display). Off until turned on. |
| EverBags | AuroBags | Done | M12: one window over Blizzard's item button template that follows Blizzard's bag state; an optional bank view beside Blizzard's bank with Deposit, Take and Restock (BAG-09 to BAG-11); buying tabs stays Blizzard's. Off until turned on. |
| EverTips | AuroTips | Done | Every EverTips feature (M6), plus Targeted by and restricted health text; the fixed position is a layout mover. Off until turned on. |
| EverPanel | AuroPanel | Done | M10: every EverPanel feature, AuroBars' status bars along the panel included (`progressEdge`, PNL-09). Off until turned on. |
| EverMaps | AuroMaps | Done | M9: every EverMaps feature, square-edge alignment of uncollected addon buttons included (MAP-03). Off until turned on. |
| EverChat | AuroChat | Partial | M11: Blizzard's chat windows dressed through message filters and their own methods; the main window placed bottom left (or left to Edit Mode) and the chat shortcut menu styled. No short channel names (they need Blizzard's chat calls hooked). Off until turned on. |
| EverMeter | AuroMeter | Done | M14: every EverMeter display, segment, tooltip, breakdown, death recap and report, and the second window (off by default); Blizzard's meter parked through the engine Cleaner instead of hooks. Off until turned on. |
| EverAlts | AuroAlts | Done | M15: every EverAlts record, tab, tooltip line and command; records in the module's account-wide store, a LibDBIcon button instead of its own, tooltips through the data processor only. Off until turned on. |
| EverGuild | AuroGuild | Done | M16 (2026-12-19, postponement reversed): bank-log scans, the dashboard, the budget and opt-in sharing through the `AUROUI` router. Off until turned on. |
| EverFishing | AuroFishing | Done | M17 (2026-12-19, postponement reversed): click-to-cast through AuroFishing's own cast button and binding owner, auto-lure, auto-loot, pausing and status. The louder splash, catch log and gear swap are not in the rows and are not built. Off until turned on. |
| LibEverComm | LibAuro (AuroComm etc.) | Partial | Renamed library embedded; real-client validation outstanding. |

## AuroEngine (EverCore)

### Lifecycle and modules

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ENG-01 | Module registration; setup runs once after login, in load order | Done | `AuroEngine:RegisterModule` |
| ENG-02 | `secure` setups wait for combat to end | Done | |
| ENG-03 | A failing setup is reported and does not stop other modules | Done | |
| ENG-04 | Known conflicting addons pause a module; **Run alongside** per profile | Done | `/auro allow <module>` |
| ENG-05 | Minimum core API per module; mismatches refuse to start with a clear message | Done | |
| ENG-06 | `ApplyWhenSafe(key, fn)`, coalesced by key until combat ends | Done | `AuroEngine:WhenSafe` |
| ENG-07 | Capability ownership with weights (`provides`, `GetProvider`, `OwnsCapability`) | Done | M4b: only running modules own (EverCore counted turned-off ones); `CapabilityChanged` hands over live. |
| ENG-08 | Engine events for other addons (`ModuleReady`, `ModulePaused`, `MediaChanged`, `SkinChanged`, `GeometryChanged`, `MoverSaved`, `LayoutShared`, `LayoutInsetsChanged`) | Done | `engine:On`/`Fire` on CallbackHandler (D2): `ProfileChanged`, `SpecChanged`, `ModuleReady`, `ModuleFailed`, `ModuleEnabled`, `ModuleDisabled`, `SkinChanged`, `LayoutChanged`, `OptionChanged`. Media, mover-saved and shared-layout events come with M3/M4. M5a: `LayoutUnlocked`. 2026-12: `ModulePaused` (name, conflicting addon); `MediaChanged`, `LayoutShared`, `ScaleChanged` and `InsetsChanged` fire; a saved mover fires `LayoutChanged` (owner, key), which stands for EverSuit's `MoverSaved` and `GeometryChanged`. |
| ENG-09 | Named shared layout values (`Layout:Publish/GetShared`) so modules coordinate without reading each other's frames | Done | M4b: a name belongs to its publisher until cleared; cleared when the module turns off. Bottom stack kept (`SetBottomStack`). |
| ENG-10 | Modules that load on demand start immediately | Done | Registration after login runs setup at once. |
| ENG-11 | Module shortcut slash commands (`/ef`, `/eb`, ...) and command aliases | Done | Finish review (2026-12): each module with a command also answers `/a<command>` (`/abags`, `/abars`, `/aframes`, `/aplates`, `/atips`, `/apanel`, `/amaps`, `/achat`, `/ameter`, `/aalts`, `/aclick`), through the same path as `/auro <command>`. `shortcut` names another or `false` turns it off. A slash command another addon already registered is left to it. In-game check pending. |
| ENG-12 | Restricted-value helpers in one place (`IsSecret`, `SafeNumber`, `SafeString`, restricted tables) | Done | `AuroEngine.IsSecret`, `SafeNumber`, `SafeString`. `dev/tests/lint.lua` refuses direct `issecretvalue`/AuroClient use in module code. Restricted tables come with the modules that need them. |

### Profiles and saved data

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ENG-20 | Fresh saved variables with a schema marker; reject unknown or future schemas without overwriting | Done | AceDB-3.0 with baseline `AuroUI`, format 1. Unknown, future or damaged data is left unchanged; AuroUI does not start and `/auro db` explains why. Pre-baseline development data starts fresh. |
| ENG-21 | Per-character profile assignment; shared profiles | Done | New characters use the shared Default (D11). One click gives a character its own profile. |
| ENG-22 | Switching, creating or copying a profile takes effect after reload | Differs | Applies live through each module's `onProfile`. Only a module without `onProfile` makes a switch wait for reload. |
| ENG-23 | Delete a profile with confirmation; protect Default, active and assigned profiles | Done | Characters and dual-spec entries using it move to Default (or a chosen replacement); the confirmation names them. |
| ENG-24 | Reset active profile (`/ever reset`) | Done | `/auro reset` and the Profiles page, confirmed, applies live. |
| ENG-25 | Per-module reset of all settings, confirmed, reload required | Done | `/auro reset <module>`, live. Also recovers a module stopped by an invalid saved value. |
| ENG-26 | Profile changes refused in combat or while a reload is pending | Done | Refused in combat. With live switching there is no general reload lock. |
| ENG-27 | Specialization / dual-spec profile assignment, applied at login, queued on change | Done | Per character, by talent group. Applied at login and live on spec change; waits for combat to end. See [review](Reviews/M2-Engine-Profiles.md). M5d: Forever 1.60 has no talent group globals, so the engine falls back to `C_SpecializationInfo` (found by the in-combat probe). In-game check pending. |
| ENG-28 | Shared specialization service and change event | Done | `engine.Spec:Active()/Choices()`, `SpecChanged` event. Ported from EverCore. |
| ENG-29 | Account-wide stores for module data (gold history, alts, guild ledgers) separate from profiles | Done | Each module namespace has `char` and `global` scopes (`charDefaults`, `globalDefaults`). |
| ENG-30 | `/ever db` persistence status | Done | `/auro db`, with a session-count canary. |
| ENG-31 | Per-module settings versions and migrations; settings saved by a newer version are refused | Done | AuroUI addition (M2a): `version` and `migrate(db, from)`, run once per profile. |
| ENG-32 | Module on/off owned by the engine, saved per profile; turning off removes everything registered through the module handle | Done | AuroUI addition (M2b, AceAddon-style): `onEnable`/`onDisable`, `enabledByDefault`, `reloadToDisable`; `/auro enable\|disable <module>`. |
| ENG-33 | Per-module event and timer service: protected dispatch, unit filters, timers, sleeping tickers, Coalesce, Debounce | Done | AuroUI addition (M2b). Replaces each module's own event frame. |
| ENG-34 | Profile export and import as one pasted line | Done | EverSuit's data-only serializer plus LibDeflate and a checksum; imports only as a new profile. `/auro export`, `/auro import`. |

### Settings window

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ENG-40 | `/auro` toggles a flat settings window | Done | |
| ENG-41 | Sidebar grouped Setup / Frames / Combat / Interface / Tools, using TOC icons and `order` | Done | Module `category` option (validated); modules without one go under Modules. Modules sort by name within a group; there is no `order` field ([Menus review](Reviews/Menus-Review-2026-12.md)). Since 2026-12-19 (user): the sidebar is text only, the Overview uses the same groups and order with a tick box and a row that opens the page, quick actions sit on the module page, and Alts is under Tools. |
| ENG-42 | Search across labels, descriptions, headings and module names | Done | No "back to results" or highlight of the matching control. |
| ENG-43 | Option types `header`, `toggle`, `range`, `button` | Done | |
| ENG-44 | Option types `select`, `color`, `text`, `custom` | Done | `select`, `color` (AuroUI's own color picker), `text` (`maxLetters`, `validate`) and `custom` (`build(row)` makes the control once per setting, `height`, optional `refresh(control, enabled)`; the control saves its own values). |
| ENG-45 | Advanced settings hidden until **Show advanced settings** | Done | Footer toggle, saved account-wide. Headers left empty are hidden too. |
| ENG-46 | Disabled controls explain why | Done | Muted, with "Unavailable: <reason>"; `SetOption` refuses them. |
| ENG-47 | Footer: last change, changes queued for combat, **Reload UI** when needed | Done | |
| ENG-48 | Window remembers size/position, fits the screen, minimises to a restore bar | Done | Saved account-wide; refits on `ScaleChanged`. |
| ENG-49 | Destructive buttons need a second click within three seconds | Done | `confirm = true` on button settings. |
| ENG-50 | `SetOption(module, key, value)` for scripts, applying exactly as the widget does | Done | Keyed settings: the engine validates, saves, applies (`safe` waits for combat, `reload` asks for /reload) and fires `OptionChanged`. `GetOption`, `ResetSettingsSection`. |
| ENG-51 | Settings entry in Blizzard **Options > AddOns** and the addon compartment | Done | Compartment entry registered at runtime (no global function). |
| ENG-52 | Minimap launcher (LibDataBroker + LibDBIcon): left-click settings, right-click move mode | Done | EverSuit's ring style; `/auro minimap` and an Appearance toggle hide it. |

### Layout and movers

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ENG-60 | Shared layout service owns every module's positions (`Place`, `BeginMove`, `FinishMove`, `Save`, `Forget`) | Done | `AuroEngine.Layout:Register/Place/Refresh/Reset`; positions stay in each module's profile. AuroFrames uses it. M5a: positions can name an anchor (`point`, `relPoint`) and follow the bottom action stack (`stack`); the editor converts to and from centres. |
| ENG-61 | `/auro unlock` / `lock` for all modules; toolbar; Escape to finish | Done | Toolbar has Grid, Snap and Lock; also `/auro layout`. |
| ENG-62 | Alignment grid, grid snapping, alignment with nearby frames and guide lines | Done | Grid (8-64, accent centre lines) and snapping; M4c: edges and centres align within 8 units with guide lines, **Align** toggle. In-game check pending. |
| ENG-63 | Select and nudge with arrow keys; typed X/Y offsets; size readout | Done | M4c: only the selected mover takes keys; other keys reach the game. In-game check pending. |
| ENG-64 | Overlap warnings | Done | M4c: orange edge and a toolbar note for partial overlaps; a frame inside another is allowed. |
| ENG-65 | Undo (50 steps) and revert | Done | M4c: Undo, Ctrl+Z, Revert, right-click revert. History ends on lock, reset and profile change (EverCore kept it across profiles). |
| ENG-66 | Reset all positions or one module's (`/ever positions`) | Done | `/auro positions [module]`, Layout page buttons (confirmed). |
| ENG-67 | Layout presets: Ever, Classic (Blizzard), Modern (Blizzard) | Done | D5 reversed: Aurochs (default), Blizzard Classic and Blizzard Modern on the Layout page and `/auro layout <name>`; Classic and Modern also take Blizzard's bar and unit frame art ([Layouts-2026-12.md](Reviews/Layouts-2026-12.md), L1 to L5). In-game check pending (L6). |
| ENG-68 | Native Edit Mode handoff: lock movers, restore native frames, reapply on exit | Done | M4a: `EditMode.Enter/Exit` plus the manager's show and hide; exit waits one frame; hidden unit frames show for Edit Mode; `EditModeChanged` event. In-game check pending. |
| ENG-69 | Combat cancels drags without saving; protected roots restore after combat | Done | Combat closes the editor and discards the drag; applies go through `WhenSafe`. |
| ENG-70 | Capture and place native frames (`CaptureNativePosition`, `PlaceNative`, `ReleaseNative`) | Done | M4a: one owner per frame; Base methods watched; no Edit Mode metadata writes (the EverSuit taint). Unowned frames following insets come with ENG-71. In-game check pending. |
| ENG-71 | Screen-edge insets reserved for the panel; supported native anchors offset | Done | M4b: `SetInset`; placed native frames on that edge move; unplaced Blizzard frames only when a module asks (`FollowInsets`). M10: module frames whose saved position is anchored to that edge move too, in the layout editor as well. |
| ENG-72 | `RegisterWindow` / `FitWindow` for floating windows | Done | `Pixel:RegisterWindow/FitWindow`, `UI.Window(name, w, h, title, strata)` and M4b's `UI.RememberPosition` for module windows. |

### Appearance and media

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ENG-80 | Palettes (Charcoal, Graphite, Obsidian, Slate, Steel, Midnight, Forest, Crimson, Mocha, Plum) | Done | Values carried over from EverCore. |
| ENG-81 | Accents incl. class, role and custom color; border color | Done | Ten accents, class color, role color (the assigned group role, else the specialization's; repaints on role and spec changes), custom accent color and border color. In-game check pending. |
| ENG-82 | Surface opacity 35–100% | Done | Settings and editor windows use an always-opaque role. |
| ENG-83 | Flat skin helpers: 1px borders, role colors that repaint live, soft shadows, hover/pressed states | Done | Texture-drawn `Skin:Flat` with physical-pixel borders that re-snap on `ScaleChanged`; `Shadow`, `Texture`, `Vertex`; hover/pressed states in the `UI` kit. |
| ENG-84 | Font catalogue: bundled OFL fonts, Blizzard fonts, LibSharedMedia; number font | Done | EverCore's eight OFL fonts, Friz Quadrata and Arial Narrow, anything in LibSharedMedia (same file listed once), a number font. |
| ENG-85 | Text outline and shadow settings | Done | Module default / none / thin / thick / monochrome; shadow only without outline / always / never. |
| ENG-86 | Bar textures and bar background mode | Done | EverCore's seven textures (Auro Smooth default), Solid, two Blizzard ones and LibSharedMedia; flat or textured background. |
| ENG-87 | Icon zoom and cooldown sweep darkness | Done | Blizzard's later swipe colors keep their hue at the chosen opacity. |
| ENG-88 | Per-module appearance source: suite or custom | Done | `appearance = true`; custom starts from the suite values, switching back keeps them. AuroFrames uses it. Since 2026-12-19: while a module follows the suite its section is the choice and "Open the Appearance page"; its own rows show only for a custom look. |
| ENG-89 | Bar text contrast (adaptive black/white, adaptive background) | Done | Adaptive text in Media; adaptive background is drawn by unit and group frames (M5). |
| ENG-90 | Unit colors: reaction (8 levels), power, secondary power, dispel | Done | December gap review: AuroFrames' Choose my own colors sets hostile, neutral and friendly reaction colors (levels 1-3, 4, 5-8) and mana, rage, energy, focus and runic power colors (engine `UnitFrame:SetCustomColors`); off keeps Blizzard's. Class colors and tapped gray stay Blizzard's; dispel colors are Blizzard's debuff types. In-game check pending. |
| ENG-91 | Blizzard UI scale −1% / +1% controls | Done | Appearance > Scale: Use Blizzard UI scale (`useUiScale`), Smaller and Larger by one percent between 64% and 100% (`uiScale`), the current scale in the note; greyed in combat. In-game check pending. |
| ENG-92 | Restyle Blizzard shared fonts (opt-in) | Done | Finish review (2026-12): Appearance > Blizzard fonts, off by default. Blizzard's shared Font objects (`GameFont*`, `SystemFont*`, `NumberFont*`, `ChatFont*`, `QuestFont*`, `NamePlateFont*`) take the suite font at their own size and flags and follow font changes; off gives each its own font back unless something else changed it since. Waits for combat to end. In-game check pending. |
| ENG-93 | Font load failure handling: retry, fallback, warning, **Retry fonts** | Done | Edit-box loader, retries at 0.5/2/5 s, game-font fallback, one log warning. |
| ENG-94 | Readability presets: Compact / Comfortable with preview | Done | December gap review: the engine's Readability presets (Comfortable, the default, and Compact) on the Appearance page list the sizes they set for modules that declare a `readability` field (AuroFrames, AuroBags, AuroMeter, AuroBars); Apply preset sets them through the normal settings checks. In-game check pending. |
| ENG-95 | Flat icon glyphs (Material Symbols, MDI) and `UI.IconButton`, `UI.SearchBox` | Done | Material Symbols close, search and chevrons; the full `UI` kit and `/auro controls` gallery. More glyphs come with the modules that need them. |
| ENG-96 | Suite scale: scale with screen resolution, or a set percentage, apart from Blizzard's UI scale | Differs | AuroUI sizes are UI units, not EverSuit's physical pixels, so AuroUI keeps its proportions on any screen and Blizzard's UI scale (ENG-91) sizes it with the rest of the interface. A scale of its own would change how saved positions are measured; not planned ([December parity review](Reviews/EverSuit-Parity-2026-12.md), P1). |
| ENG-97 | Layout editor previews: which group frames, raid preview size, density; grid opacity | Done | Finish review (2026-12): **Grid opacity** (20% to 100%) on the Layout page; **Preview size** (10, 20 or 40) in Unit Frames' raid settings. The density preview is the readability presets (ENG-94); party and raid preview together, so no group choice is needed. In-game check pending. |

### Diagnostics, version and communication

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ENG-100 | Retained diagnostics log (500 entries / 256 KiB) in its own saved variable; viewer with filter and copy | Done | `AuroEngineLog`; `/auro logs [errors\|warnings\|module]` window. Ported from EverCore. A damaged log is left alone. |
| ENG-101 | `Log:Action/Warn/Error/Debug`, `Protect`; BugGrabber integration | Done | BugGrabber observed when present, otherwise a chained error handler. Blocked/forbidden actions logged. |
| ENG-102 | `/ever probe` API/frame report; `/ever probe heals` | Done | M4b: `/auro probe` (client, scale, APIs, secure templates, restricted values, dual spec, Edit Mode, Cleaner, capabilities), saved for reading after reload. The heals and aura probes come with AuroFrames (M5). M5d: aura APIs and enums, the `AuraContainer` template, `C_Secrets.ShouldAurasBeSecret`, and the `C_SpecializationInfo` talent calls. M5e and M5f: the group and pet header templates, "Secure snippets run", `SecureHandlerClickTemplate`, and a Raid tools area (countdown, checks, world markers, convert, everyone assistant, leave). M6: a Tooltips area (data post-calls, shared backdrop style, default anchor, the health bar, fonts, inspect and item calls). 2026-12: EverSuit-style restricted-value samples (power type, incoming heals, casts, threat, GUID, `UnitIsUnit`, first aura) and whether bars and text take a restricted value; module checks; the client APIs each addon calls (generated `ProbeAPIs.lua`) and requested events that are missing. `/auro report` builds a bug report (context, trail, module self-tests). In-game check pending. |
| ENG-103 | `/ever cpu` memory/CPU per addon | Done | M4b: `/auro cpu [reset]`. In-game check pending. |
| ENG-104 | Local version mismatch check between engine and modules | Done | TOC `## Version`; one chat line at login on mismatch; `/auro version`. |
| ENG-105 | Peer version notices (guild/group), opt-out | Done | December gap review: the `AUROUI` endpoint answers version queries for the session; 20 seconds after login the engine asks its guild and group, and a newer release in a reply prints "a newer AuroUI (x) is out" once per session. `/auro version notice` turns the notice off (per account); answering stays on. In-game check pending. |
| ENG-106 | Shared communication transport | Done | Typed router on `AUROUI` protocol 1 (`RegisterMessageType`, `SendMessage`). |
| ENG-107 | Receipts and version queries in the router | Done | Version queries: ENG-105. Finish review (2026-12): `SendMessage(..., { receipt = true })` on a whisper completes with `delivery = "received"` once the peer confirms; other routes refuse a receipt. |

### Blizzard UI services

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ENG-120 | Cleaner: hide/restore named Blizzard frames safely | Done | M4a: per-module requests; park (default) or silence (buffs, listed events only); never writes to Blizzard frames or calls UnregisterAllEvents; `/auro blizzard`. AuroFrames adopts it in M5. M11: the `chatButtons` group. In-game check pending. |
| ENG-121 | Shared unit-frame builder (health, power, details, portrait, prediction) | Partial | M5a: `AuroEngine.UnitFrame`: bars, value text and custom text, colors, names, status, raid marker, range fading, vehicle, tooltip modes, base alpha for faders. Options come from the owner (cfg, shared, defaults), never by module name (D6). M5b: parts (`UnitFrame:AddPart`) add the portrait and combat feedback, the detail row, status icons, highlights and health prediction (`UnitFrameDetails.lua`, `UnitFramePrediction.lua`); each part's events are registered only where the client has them. Auras come with M5d. M5e step 1: `UnitFrame:Adopt` builds on secure buttons made by a group header (no unit of its own, no unit watching), and part events no longer block the frame's own update. M5e steps 3 and 6: `powerFilter` (healers only), fitted text (`fitText`, `minTextSize`) and the debuff type badge (`dispelBadge`). |
| ENG-122 | Shared aura rows / AuraContainer service | Partial | M5d part 1: `AuroEngine.Auras` creates client-drawn `AuraContainer`s and paints each client button once (edges, zoomed icon, count, time on its own layer): right-click cancel, debuff type borders (red when untyped), purple weapon enchants, sort and growth. A client that refuses containers keeps Blizzard's frame. M5d part 2: the unit frame part (`UnitFrameAuras.lua`): rows under the detail row, one container per filter set kept for reuse, a timer sweep where the client drives one, the debuff type border; `UnitFrame:AuraRoom` for layouts. M5e step 1: auras inside compact cells (debuffs left, buffs right). In-game check pending. |
| ENG-123 | Shared cast bar | Done | `AuroEngine/CastBar.lua` (M5c, D6), used by AuroFrames and AuroPlates (M13). |
| ENG-124 | Shared progress bars (XP, reputation, honor) | Done | M7: `AuroEngine.Progress` readers (experience with rested and finished-quest experience, the watched faction, honor), number and text formats, the faction named in a reputation gain and watching it. Restricted values read as nothing. AuroBars draws them; AuroPanel (M10) will reuse them. |
| ENG-125 | Click-frame registry (`ClickFrames:Register/Unregister`) | Done | M4b: owned per module, weak keys, `ClickFrameRegistered/Unregistered` events. |
| ENG-126 | Boxes: custom flat panels (new in AuroUI) | Done | 2026-12-19 (Docs/Reviews/Boxes-2026-12.md): eight per profile on the Layout page, moved in the layout editor with a place per layout, kept by layout changes and Reset all positions; size, suite or custom color, opacity, border, layer, combat condition and which layouts show it. Fit around: a box follows a frame or a group's edges with a margin (Bottom action bars: bars 1 to 3, status bars, micro menu and bags), hidden frames left out. Box 1 starts as the backdrop fitted around Blizzard Classic's and Modern's bottom bars, off in Aurochs. Reset this box and Reset all boxes bring back the out-of-box settings and places. No scripts or anchoring to other frames. In-game check pending. |

## AuroFrames (EverFrames)

Review: [M5-AuroFrames.md](Reviews/M5-AuroFrames.md) (build order M5a to M5f); auras and class resources: [M5d-Auras.md](Reviews/M5d-Auras.md); groups: [M5e-Groups.md](Reviews/M5e-Groups.md); raid tools: [M5f-RaidTools.md](Reviews/M5f-RaidTools.md).

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| FRM-01 | Player, target, focus, pet, target-of-target, focus-target frames | Done | M5a: on the engine builder. Player and target 260 x 60 in every layout (L2); Classic and Modern place them at Blizzard's spots in AuroUI's style (L5). In-game check pending. |
| FRM-02 | Health and power bars; class/reaction and power-type colors | Done | M5a: restricted values go to the bars directly. In-game check pending. |
| FRM-03 | Health text formats incl. current / percentage, abbreviated | Done | M5a: Hidden, Missing (default), Current, Maximum, Current / maximum, Percentage, Current / percentage, Custom (`[cur] [max] [missing] [perc]`); short or full numbers. Restricted values are format arguments; restricted full health fades by a client curve. In-game check pending. |
| FRM-04 | Power text | Done | M5a: the same formats on power bars 8 or more high. In-game check pending. |
| FRM-05 | Offline / dead / ghost / feign death status | Done | M5a: also AFK and DND; dead and offline grey the text, offline dims the frame. M5b: resurrection pending shows as a status icon. In-game check pending. |
| FRM-06 | Raid target markers | Done | M5a: beside the frame, away from the screen centre (EverSuit's side rule). In-game check pending. |
| FRM-07 | Cast bars: casts, channels, time, interruptibility | Done | M5c: the engine cast bar (AuroEngine/CastBar.lua, D6) above the target and focus frames, in the frames' text style; empowered casts fill up, include the hold at the last stage and mark each stage; red "Interrupted" or "Failed" for 0.75 s (a queued spell failing leaves the cast alone); restricted interruptibility drawn by the client. Height setting. In-game check pending. |
| FRM-08 | Standalone player cast bar replacing Blizzard's | Done | M5c: 220 x 18, 24 above the action stack, movable; AuroUI, Blizzard, both or hidden through the Cleaner; Blizzard's stays when the client has no cast API. Follows the vehicle. Width, height, icon and time settings. In-game check pending. |
| FRM-09 | Movers and position reset | Done | On the engine layout service (ENG-60). |
| FRM-10 | Per-frame visibility, width and height | Done | M5a: frame type, width, height and power bar height per frame. In-game check pending. |
| FRM-11 | Display mode Ever / Blizzard / Both / Hidden | Done | M5a: per frame, through the Cleaner; a frame that cannot draw health brings Blizzard's back until the next change. Turning AuroFrames off restores every Blizzard frame. In-game check pending. |
| FRM-12 | Health color modes: class, dark, gradient; missing-health color | Done | M5a: class or reaction, dark, gradient (painted by client curves when health is restricted); missing-health color darker, near black or dimmed class. In-game check pending. |
| FRM-13 | Name length limit and ellipsis | Done | M5a: UTF-8 aware; a restricted name shows whole. In-game check pending. |
| FRM-14 | 2D portraits, portrait combat feedback | Done | M5b: a square portrait on the outer side (player left, target and focus right; the small frames have none since 2026-12-19, so their names have room), cropped inside Blizzard's circle, with the level on a badge at its bottom corner (Blizzard's place, ElvUI's short elite and rare marks); damage, healing and miss feedback for 1.2 s. Restricted amounts go to the client as format arguments. In-game check pending. |
| FRM-15 | Health overlays: incoming heals, shields, heal absorbs, max-health loss | Done | M5b: the client's heal prediction calculator where it exists (restricted amounts go to the bars as they are), readable arithmetic otherwise; shields as a strip along the top; lost maximum health narrows the bar. Each overlay can be turned off. In-game check pending. |
| FRM-16 | Level, leader, PvP (with timer), combat and resting icons | Done | M5b: a detail row under the frame: level by difficulty with Elite, Rare or Boss; Leader, Assist, Looter; raid group; quest boss; PvP or FFA with the player's countdown; threat. Combat and resting icons on the player; ready check, summon, resurrection and phase icons; pet happiness. In-game check pending. |
| FRM-17 | Group role icons and role text | Done | M5b: role text (with main tank and main assist) in the detail row and a role icon on the top edge, both off by default. In-game check pending. |
| FRM-18 | Out-of-combat fader | Done | M5a: player and pet, optionally focus; event-driven (EverSuit polled every 0.2 s). M5f: group fading (`fader.groups`, off): party, raid and main tank grids with their pets, by the same rules; hovering any cell brings the whole grid back; range fading stays under it; in combat too. In-game check pending. |
| FRM-19 | Vehicle switching | Done | M5a: secure attribute driver on the player and pet frames; cast bars follow the unit. In-game check pending. |
| FRM-20 | Unit-frame auras (client-drawn AuraContainer in combat); only-my-debuffs | Done | M5d: EverSuit's counts and sizes on the six solo frames, only my debuffs on the target, only my buffs, time text, stacks and sweep. The pet and target of target move down to make room; the focus and its target lift. Frames moved by hand stay put. No hidden-aura list: the client draws the rows. In-game check pending. |
| FRM-21 | Player buff and debuff boxes replacing BuffFrame/DebuffFrame | Done | M5d: two boxes left of the minimap, AuroUI by default, frame type Ever / Blizzard / Both / Hidden through the Cleaner (Blizzard's buff frame silenced, then given back working). Icons per row, sort (time left, name, order gained), growth, box size, time text; movers; weapon enchants on the buffs box. In-game check pending (right-click cancel in and out of combat). |
| FRM-15b | HoT and DoT estimates (EverSuit after 0.4.1, 3f2814f) | Done | `AuroEngine/UnitFrameEstimates.lua`, off by default per frame (Your heals over time, Your damage over time; advanced). From the unit's own auras, not cast tracking; amounts from the spell text, read once per spell id, English clients only; restricted auras show nothing; no group sharing. Review: [M5d-Auras.md](Reviews/M5d-Auras.md#hot-and-dot-estimates-frm-15b-review-2026-12-15). In-game check pending. |
| FRM-22 | Class resources: native reparenting and flat segments | Done | M5d: AuroUI's own bars, no reparenting: flat squares for combo points (rogue, cat druid) and holy power (paladin) that fill from restricted values, druid mana while shapeshifted (since 2026-12-19 over the bottom of the power bar, an overlay, so the frame keeps its shape); the point strip sits over the bars' side, 2 px above the frame when the corner icons stay over the portrait, and shaman totems on secure buttons (right-click destroys, the client draws the countdown). Above the player frame; Blizzard's bars come back with Blizzard's player frame. In-game check pending. |
| FRM-23 | Party grid | Done | M5e step 2: on Blizzard's secure group header (the client fills, sorts, shows and hides members, in combat too); five buttons made out of combat and adopted by the engine builder; EverSuit's spot and 136 x 40 cells; growth, spacing (room for aura rows), sort (group order, role, name), include yourself, show while solo; hidden in a raid; capability `partyFrames`; the Cleaner hand-off; mover and sample preview. Pets: M5e step 4 (FRM-27). In-game check pending. |
| FRM-24 | Raid grid (10/20/40), compact cells, sorting, layout options | Done | M5e step 3: one layout for every raid size (question 3). Eight secure group headers, one a raid group, each a row of five stacked down (or a column each, side by side), while groups stay together; one header for all 40 when sorted by raid order, role or name (its 40 buttons made out of combat on first use). EverSuit's spot and 104 x 40 compact cells: your own buffs and the debuffs inside the health bar; capability `raidFrames`; Blizzard's raid frames parked (the raid manager stays until M5f); mover and a 40-member preview. Pets: M5e step 4 (FRM-27). In-game check pending. |
| FRM-25 | Main tank / assist list | Done | M5e step 4: a secure group header with `groupFilter = MAINTANK,MAINASSIST`, filled by the client in combat too (EverSuit's out-of-combat fallback dropped); on by default, in a raid only; raid cells in a row, docked 8 above AuroUI's raid grid by an anchor, so nothing is written to its saved spot. Its mover shows only when undocked, or when the raid is Blizzard's. In-game check pending. |
| FRM-26 | Boss frames with side cast bars | Done | M5e step 5: boss1 to boss5 as engine unit frames with unit watching, in a column at Blizzard's spot (EverSuit's 160 x 26, portrait on the right), cast bars to their left as wide as the frame. The line keeps room for five; bosses sit at its start, centre (default), end or spread along it. In combat a secure state handler moves them, used only when a live out-of-combat check finds secure snippets run; otherwise the out-of-combat slots stay. The Cleaner parks Blizzard's boss frames. Mover and a 3-boss preview. In-game check pending. |
| FRM-27 | Party and raid pets | Done | M5e step 4: `SecureGroupPetHeaderTemplate`, off by default (as Blizzard's "Display pets"). Pet cells as EverSuit's (name, health, two debuffs inside; no power, icons or borders but the debuff type's). Party pets: a column beside the party, one owner's step apart, so each sits beside its owner while everyone has a pet (the client lists only existing pets, so a member without one shifts the rest up; EverSuit paired them with pre-made frames). Below a party row, and the raid's band after the grid, at cell width and half height. In-game check pending. |
| FRM-28 | Dispel/aggro/target highlights; debuff type badge; boss debuff in centre | Done | M5b: aggro border and mouseover highlight on the solo frames. M5d: the debuff type border on the solo frames, client-drawn so it works in combat, on friendly units, optionally only for debuffs you can dispel. Target highlight and the badges with the group frames (M5e). In-game check pending. M5e step 1: target border (`highlightTarget`, white), with aggro first and the debuff type border drawn above both. M5e step 6: the debuff type badge (`dispelBadge`, off, group cells only): a black-outlined square at the health bar's top right, client-painted from the border's aura, so it works in combat; the health number moves left of it. The centre boss debuff icon is dropped (question 1). |
| FRM-29 | Private aura anchors | Done | M5e step 1: the engine part (`privateAuras`): slots centred on the health bar, made again when the unit changes, removed while hidden. Used by the group cells (M5e): 2 on party, raid and main tank cells; off on the solo frames, pets and bosses, as in EverSuit. In-game check pending. |
| FRM-30 | Power bars for all or healers only; out-of-range opacity | Done | M5e step 3: the engine's `powerFilter` ("healers": the bar only on healers; without assigned roles, mana users; an unreadable role keeps it; the health bar takes the strip, also in combat, and roles are followed by `PLAYER_ROLES_ASSIGNED`). Party: everyone, raid: healers only. Out-of-range members at 45 % on both (`rangeAlpha`, the client's range event; restricted range goes to `SetAlphaFromBoolean`). In-game check pending. |
| FRM-31 | Per-frame tooltip mode (always, out of combat, Shift, never) | Done | M5a: always, out of combat, with Shift, never; follows Shift and combat while hovered. In-game check pending. |
| FRM-32 | Fit text on compact frames; minimum text size | Done | M5e step 6: the engine's `fitText` (on) and `minTextSize` (10). Text sized for the health bar with its power strip; never below the minimum, hidden (and logged) when even that does not fit. Compact cells with auras inside put name and health on the line above them. EverSuit's name-over-health stacking is back for the solo frames since 2026-12-19 (`twoLineText`): the name on the top line, the value under it on the right, where the health bar has room for both; group cells keep one line. In-game check pending. |
| FRM-33 | Raid tools drawer (markers, ready/role check, pull timer) | Done | M5f: a Raid tab (top left, 24 in, 210 down, a layout mover) opening a drawer toward the screen centre, in place of Blizzard's raid manager (parked by the Cleaner, back when the tools or the setting are off). Secure raid target and world marker buttons in Blizzard's order, in combat too; the tab and Unit / Ground switches are secure click handlers when snippets run, else they work out of combat only. Ready check, role check, Pull (Blizzard's group countdown, right-click cancels; hidden if the client lacks it), Convert to raid / party and Everyone is assistant (leader), two-click Leave group and Leave instance group. Buttons you cannot use are dimmed. Shown in a group (or when you lead or assist, or always); marker size, pull length, panel, tab fading. EverSuit's world clear button used an invalid type; fixed. In-game check pending. |
| FRM-34 | Commands: `enable`, `disable`, `unlock`, `lock`, `reset`, `values` | Done | `values` toggles every frame's health and power text. |
| FRM-35 | Mirror timers (breath, fatigue, feign death) | Done | M5c: AuroUI's own bars at Blizzard's spot, movable, with time left; Blizzard's parked by the Cleaner (EverSuit restyled Blizzard's bars in place, which could not be undone). AuroUI, Blizzard, both or hidden. In-game check pending. |
| FRM-36 | Class resources kept with the player frame, and their position | Done | AuroFrames draws its own flat class resources on the player frame (FRM-22), so they always stay with it. Finish review (2026-12): **Class resource position**, above (default) or below the player frame, for the point strip and the totem row. In-game check pending. |

## AuroBars (EverBars)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| BAR-01 | Short localized hotkeys (modifiers, mouse 4–31, wheel, numpad, navigation) | Done | M7: on Blizzard's buttons on AuroBars' bars; hotkeys and macro names can be hidden. |
| BAR-02 | Flat 1px button skin, cropped icons, hide bar art | Done | M7 step 2: laid over Blizzard's own buttons (no round frame, slot art or mask), or Blizzard's art; every change is saved and given back live. Empty buttons at an opacity (shared 50 %, bar 1 35 %), shown fully while something is on the cursor. In-game check pending. |
| BAR-03 | Range tint (icon or hotkey) and out-of-power tint | Done | M7 step 2: icon or hotkey red out of range (hooked on Blizzard's range helper, `ACTION_RANGE_CHECK_UPDATE` when it is missing); out of power stays Blizzard's blue; long cooldowns desaturated, never the global cooldown. Restricted values are left alone. In-game check pending. |
| BAR-04 | Equipped-item border; hide unbound dot; cooldown number font | Done | M7 step 2: the flat border turns green (Blizzard's ring with its style); the unbound range dot is hidden; hotkey, count, macro name and cooldown number sizes in UI units; cooldown numbers follow Blizzard's option or are always shown or hidden. In-game check pending. |
| BAR-05 | Compact centered layout (rows, button size, spacing, bottom offset) | Done | M7 step 1: the Ever layout, stacking as sizes change, the bottom stack for AuroFrames. Checked in game 2026-12-13. |
| BAR-06 | Position individual native bars with the layout editor | Done | M7 step 1: every bar, the status bars, the micro menu and the bag bar are movers; a moved part stays put. Checked in game 2026-12-13 (bars). |
| BAR-07 | Fading per group (always, mouseover, combat, target) with timing | Done | M7 step 3: per bar, status bars, micro menu and bag bar; mouseover, combat, target or a custom condition; shared fade times and delay; the cursor and the layout editor show bars at once. The opacity here is the faded opacity; a bar's own Opacity (BAR-16) is its shown opacity. Opacity only: clickable and in combat. The driver sleeps when fades settle. In-game check pending. |
| BAR-08 | XP, reputation and honor bars (above bars or along the panel) | Done | M7 step 3: above the action bars in the stack, rested and finished-quest experience, text on hover or always, formats, tooltips, a level-up flash, honor at the level cap, watching the last faction gained. On by default in Aurochs: AuroBars owns them, along AuroPanel's edge while it is on (PNL-09) and above the action bars when it is off, so no Blizzard status bar sits over bar 1. On in Classic and Modern, where they sit in the bar stack as Blizzard's do. Blizzard's status tracking bars stay parked while AuroBars holds the bars. In-game check pending. |
| BAR-09 | Skin and position micro menu and bag buttons; game-icon micro buttons | Done | M7 step 3: Blizzard's micro menu and bag bar in AuroBars' movers (no more covering bar 1), scale, an optional backdrop and fading; left on the vehicle bar during vehicles; free bag slots through Blizzard's option. 2026-12: in Classic and Modern with the flat skin, flat micro and bag buttons (AuroUI plates, accent highlight, flat dividers; `AuroBars/Menus.lua`). 2026-12-19: a look choice per menu in every layout. The micro menu offers game icons (the default: each button shows its game icon, the character portrait or faction crest, desaturated while disabled), flat or Blizzard. The bag bar offers flat (the default) or Blizzard. Game icons and flat put the buttons in an even row of square buttons, sized and spaced like bar 1's buttons (Match bar 1's buttons, off by default, so Menu and bag button size and spacing (28, 2) apply; on, bar 1's), and Blizzard's notification glows stay. In Classic and Modern the two rows share bar 1's line: the micro menu one gap after bar 1, the bags ending where bar 3 and the status bars end, centred on bar 1's buttons, the buttons a little smaller when bar 1's size does not fit. Blizzard's look gives back Blizzard's buttons, art, scale and spots. 2026-12-19 (later): the micro menu and bag bar default to Fade On mouseover at faded opacity 0 (clickable), in every layout, and keep Aurochs' corner. Saved profiles keep their own Fade. 2026-12-19 (later): Match bar 1's buttons defaults to off in every layout, so the rows are 28 px as EverSuit's were; profiles saved before get it off once, a later choice sticks. In-game check pending. |
| BAR-10 | Skin vehicle/override/possess/extra-action/zone buttons | Done | M7 step 2: the extra action, zone ability, override and possess buttons get the button style where Blizzard puts them. In-game check pending. |
| BAR-11 | Quick Keybind entry (`bind`) | Done | M7 step 3: `/auro bars bind` and a button on AuroBars' page open Blizzard's Quick Keybind mode (not in combat). In-game check pending. |
| BAR-12 | Masque support | Done | M7 step 2: one Masque group per bar, offered only while Masque is loaded. In-game check pending. |
| BAR-13 | Edit Mode handoff and post-combat layout reconciliation | Done | M7 step 1: Blizzard's bars come back while Edit Mode is open; Blizzard's re-anchoring is undone after combat. Checked in game 2026-12-13. |
| BAR-14 | Press-and-hold casting option | Done | M7 step 1: Blizzard's own buttons keep it; the setting is a shortcut to Blizzard's option. Checked in game 2026-12-13. |
| BAR-15 | Totem bar placement | Done | December gap review: AuroBars adopts Blizzard's `MultiCastActionBarFrame` as the Totem bar, on the layout editor, in the bottom stack above the action bars (Classic and Modern: Blizzard's spot); a mover only while the class has totem slots; Place Blizzard's totem bar off gives it back. In-game check pending (shaman). |
| BAR-16 | Per-bar opacity | Done | December gap review: an Opacity setting (0-100%) per action bar; fading works below it. In-game check pending. |
| BAR-17 | Class-colored earned experience | Done | December gap review: Class-colored experience on the status bars (engine `Progress:XPColor`); also on AuroPanel's strip (PNL-10). In-game check pending. |
| BAR-18 | Paging: vehicle, stance and form, action bar page, modifier and custom paging | Done | Finish review (2026-12): bar 1 pages through AuroBars' state driver, built from its options: vehicle, possess and override actions; follow the action bar page; stance and form pages (all on, which is Blizzard's driver exactly); a page while Alt, Ctrl or Shift is held; or custom macro conditions in place of the rules (advanced). Bars 2 to 8 keep their fixed pages, as Blizzard's. In-game check pending. |

## AuroClick (EverClick)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| CLK-01 | Bind mouse 1–5 with modifiers on registered unit frames | Done | M8: secure attributes in Blizzard's alt-ctrl-shift order, each one saved before it is written and put back exactly when AuroClick turns off, pauses, a frame leaves or is excluded (after combat). Plain left Target and right Unit menu by default. Nothing is written as a field on another addon's or Blizzard's frame. Checked in game 2026-12-13. |
| CLK-02 | Friendly / hostile / in-combat / out-of-combat / fallback sets via secure remapping | Done | M8: Friendly and Hostile through Blizzard's help and harm remap, with EverClick's fix for Blizzard Click Casting dropping modified Target and menu clicks (an empty type plus a fallback remap); In combat and Out of combat through a `[combat] combat; ooc` state driver. Reaction over combat state over All units. Checked in game 2026-12-13. |
| CLK-03 | Keyboard and wheel bindings while hovering a unit frame | Done | M8: a hidden secure button inside each frame and secure OnEnter / OnLeave / OnHide wrappers that set priority override bindings only while the pointer is on the frame; the combat sets swap keys too. Checked in game 2026-12-13. |
| CLK-04 | Spell picker, key capture, custom actions (item, macro, target, menu, focus, assist, nothing) | Done | M8: AuroClick's own editor window (question 1); since 2026-12-19 the settings page also lists every set's bindings in a Bindings section, and adds a binding from choices (click, modifier, action, learned spell or typed name, set) or removes one, without the window; keys still need the window's recording: the set in view and its bindings with Remove (a default is cleared by Do nothing), recording a click, the wheel or a key, every action type, a spell search over learned spells (one row per spell, highest rank cast), and spells, items and macros dropped from the spellbook, bags and macro window. Checked in game 2026-12-13. |
| CLK-05 | Class healing starter presets; add missing heals | Done | M8: Forever's nine classes with classic spell IDs, learned spells only, matched by name. A new empty set gets them once; spells learned later fill slots never used, so a removed binding stays removed. Set up class bindings (was Add missing class spells) fills every free slot. Checked in game 2026-12-13. Since 2026-12-19 bindings are kept per class inside a profile (`classes.DRUID`), so characters of different classes on the Default profile never share spells; bindings saved before go to the class whose starter spell they are. |
| CLK-06 | Separate bindings per specialization | Done | M8: optional sets per talent group through `engine.Spec` (Forever's two groups can report the same specialization). Off by default; turning it off brings back the shared bindings unchanged. Character profiles each have their own bindings. Checked in game 2026-12-13. |
| CLK-07 | `ClickCastFrames`, `ClickCastHeader`, Grid2/oUF/ElvUI/Cell discovery | Done | M8 (question 3, the full set): AuroEngine's registry (AuroFrames), Blizzard's unit frames by name and through Blizzard's frame setup functions, `ClickCastFrames` (new entries at once, removals polled each second), AuroClick's `ClickCastHeader` when no other addon has one (frames made in combat get the In combat bindings, keys included), Grid2, oUF, ElvUI and Cell lists, and `AuroClick:RegisterFrame`. Nothing else is scanned. Checked in game 2026-12-13. Fixed 2026-12-19: a frame made in combat no longer calls WrapScript from restricted code (Blizzard's handles have none; the error stopped the header's own setup); it gets Clique's `clickcast_onenter` / `clickcast_onleave` snippets instead. |
| CLK-08 | Per-profile frame exclusions | Done | M8: by frame name, in the editor's Frames view or `/auro click exclude <name>`; the header snippet skips excluded names too. Checked in game 2026-12-13. |
| CLK-09 | Guard against other casting engines and native click bindings | Done | M8 (question 2): paused while Blizzard Click Casting has custom bindings, shown on AuroClick's page and in the editor with Import and Import and clear (which resets Blizzard's only when everything was imported). Conflicts: Clique, Clicked, VuhDo, HealBot, Cell. `/auro probe` has a Click casting area. Checked in game 2026-12-13. |
| CLK-10 | Chat commands: `bind`, `unbind`, `bindings` with context prefixes | Done | M8: `/auro click bind [all:|friendly:|hostile:|combat:|ooc:|anywhere:]<combo> <action> [value]`, `unbind`, `bindings`, `import [clear] [replace]`, `check`, `presets`, `exclude`, `include`, `editor`, `frames`. Checked in game 2026-12-13. |
| CLK-11 | Bindings in unit tooltips; `check` and silent-binding warnings (new row) | Done | M8: tooltips list what each click does on that unit now (unlearned spells and clicks Blizzard ignores in grey); `/auro click check` resolves the hovered frame's bindings as Blizzard's secure code does; one chat line for unlearned spells, ignored clicks, and Target or Unit menu left on no mouse click (Clique 5.0.3). Checked in game 2026-12-13. |
| CLK-12 | Anywhere: keys on the unit under the mouse, the world included (new in AuroClick, Clique's global set) | Done | M8 (question 4): a set of keys and wheel combos bound as override bindings on AuroClick's own secure button with unit `mouseover`. A unit frame's own hover keys still win over it there. Mouse clicks are refused. Checked in game 2026-12-13. Fixed 2026-12-19: Shift, Ctrl and Alt keys write their modifier into the attribute name, as Blizzard's lookup needs (they did nothing before). |

## AuroPlates (EverPlates)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| PLT-01 | Flat plates; display Ever / Blizzard / Hidden | Done | M13: AuroPlates' own frame on each plate's base frame (found through a weak table, no fields or hooks on Blizzard's), keeping UIParent's scale so the 1px border stays sharp, resized never scaled. Blizzard's health, name, level, marker, classification and (with AuroUI's cast bar) cast parts go to alpha 0 and get their alpha back when the unit leaves or AuroPlates turns off, pooled unit frames included. Your own, widget-only and untargeted soft-interact plates stay Blizzard's. Blizzard and Hidden displays: turn AuroPlates off, and Blizzard's Show enemy plates setting is on the page (review decision 2). In-game check pending. |
| PLT-02 | Target highlight, target size, other plates' opacity, mouseover highlight | Done | M13: target border (text color), focus in the accent, target size, other plates faded only while the target is known not to be them, a mouseover wash polled only while shown. In-game check pending. |
| PLT-03 | Role-aware threat colors, off-tank color, tapped gray; editable colors | Done | M13: EverPlates' order (class, tapped, threat, gradient, reaction) and colors, all editable. Hidden detailed threat falls back to `UnitThreatSituation`, then the unit read through `target`, then the client drawing the hidden tanking flag (`SetVertexColorFromBoolean`). Role automatic (group role, then specialization), tank or damage; `/auro plates threat` and `role`. In-game check pending. |
| PLT-04 | Health gradient; execute marker and execute-range color | Done | M13: hidden health shaded and tinted through client color curves (the engine's `PaintHealthGradient` and `CurveColor`), never read. In-game check pending. |
| PLT-05 | Level/classification badge | Done | M13: difficulty-colored level, `+` elite, `R` rare, `??` boss; Blizzard's level difference icon only while AuroPlates shows no level; no marks of its own while Blizzard shows PvP classification art. Quest marker and raid markers too. In-game check pending. |
| PLT-06 | Cast bars (Ever or Blizzard style), cast target name | Done | M13: the engine's cast bar under the plate, Blizzard's, or none (both hidden). December gap review: Cast target name (on by default) puts the cast's target name under the engine's bar: the casting unit's target when the cast starts. In-game check pending. |
| PLT-07 | Auras: Blizzard display or Ever row; priority highlight | Done | Aura display: Blizzard (default) or AuroUI: a row above the name in the client's own AuraContainer, so AuroPlates reads no aura data and it works in combat; debuffs and buffs counts, only mine, size; the priority highlight puts dispellable debuffs and stealable buffs first in the accent border, from the client's filters. Blizzard's auras fade only while the row shows. Reversed M13 decision 1 at the user's request. In-game check pending. |
| PLT-08 | Health overlays (shared prediction renderer) | Done | M13: the engine's prediction part on the overlay (`UnitFrame:ConfigurePrediction`), off on name-only plates. In-game check pending. |
| PLT-09 | Outline enemies targeting you | Done | M13: four strips outside the border, damage role only; a hidden comparison counts as not targeting. In-game check pending. |
| PLT-10 | Name-only idle enemies; NPC titles | Done | M13: name-only friendly plates and idle enemies (out of combat, not targeted; a hidden combat state keeps the bar), NPC titles from tooltip data cached by GUID. In-game check pending. |
| PLT-11 | Client nameplate CVar settings | Done | M13: show enemies, friends, minions and minor enemies; stacking and its spacing; distance; distant shrinking; opacity behind walls; and Blizzard's aggro flare (a bit of `nameplateThreatDisplay`). Hidden when the client lacks one, locked in combat. In-game check pending. |
| PLT-12 | Native widgets, PvP classification, soft-target and CC kept | Done | M13: auras (crowd control and loss of control included), widgets, the soft-target and behind-camera icons, PvP classification art and the aggro flare are never faded. In-game check pending. |
| PLT-13 | Keep plates on screen (client setting) | Done | December parity review (P8): a toggle in Blizzard settings with PLT-11. On holds plates at the top edge with Blizzard's margins (`nameplateOtherTopInset` 0.08, `nameplateLargeTopInset` 0.1); off lets them leave the screen, as EverPlates. Hidden when the client lacks it, locked in combat. In-game check pending. |

## AuroBags (EverBags)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| BAG-01 | One-window bags on native item buttons; follows Blizzard open/close | Done | M12: `ContainerFrameItemButtonTemplate` buttons under one bag frame per bag (the template reads the bag from its parent's ID), no fields written on them. The window follows Blizzard's parked bag frames' open state and shows the opposite only after its own close, Escape or toggle; Blizzard's open-all, a close-all that closed the bags, and the merchant, bank, mail, trade and auction house line them up again. AuroBags never calls Blizzard's bag functions; AuroPanel's Bags readout uses the published `bagToggle`. |
| BAG-02 | Search with keywords (type, quality, ilvl) | Done | M12: plain words through Blizzard's search (`C_Container.SetItemSearch`), with a name fallback; keywords (gear, weapon, armor, consumable, trade, reagent, recipe, ammo, container, quest, key, misc, junk, bound, boe, quality words with `+`, `ilvl>N`, `ilvlA-B`, `ilvl=N`, `set` for equipment-set items) through AuroBags' matcher. The rest dims. |
| BAG-03 | Filter tabs and saved-search tabs | Done | M12: All, Gear, Consumables, Trade, Quest and Junk hide what does not match; "+" keeps the search as a tab (per profile), right-click removes it. A tab and the search last until the window closes. |
| BAG-04 | Compression, collapse empty slots, by-type order | Done | M12: items first, empty slots folded to one per bag kind with the free count, By type order (EverBags' ranks, junk last). Display only; the order holds still in combat. |
| BAG-05 | Specialty bag tints; item level; quality, quest, junk, new-item cues | Done | M12: quiver, ammo, soul, herb, enchanting, reagent and other profession bags tinted with a mark on empty slots; item level on gear; quality and quest borders; junk coin; new-item glow (seen items stop being new when the window closes). |
| BAG-06 | Footer bag bar, counts, money | Done | M12: bag bar (hover lights a bag; click or drag swaps bags out of combat), general-purpose free count with a per-bag tooltip, item count, money. |
| BAG-07 | Junk selling (manual and automatic), marking, `/protect` | Done | M12: one item per 0.2 s step at a merchant, counted only once it leaves its slot, stopping when the merchant closes or combat starts; items whose quest state cannot be read are kept. Drop an item on the junk button to mark or unmark it; `/auro bags junk <item>`, `/auro bags protect <item ID>`. |
| BAG-08 | Sort via Blizzard cleanup | Done | M12: `C_Container.SortBags`, with Sort right to left; not in combat. |
| BAG-09 | Classic bank window, bank bag bar, buy slot | Done | Forever's bank is tabbed (`C_Bank`): an optional bank view (off by default) beside Blizzard's bank shows every purchased tab of the bank type it shows, character or warband, in one grid on the item button template, following the bag search, tabs and order. No bag bar or slot purchase on Forever; buying tabs and tab settings stay in Blizzard's bank, which AuroBags only reads. In-game check pending. |
| BAG-10 | Move shown items between bags and bank | Done | Deposit and Take (view buttons, `/auro bags deposit`, `withdraw`) move what the bag search or tab shows, one item per 0.2 s step, out of combat and only with no merchant, mail, trade or auction window open; a move counts once the item leaves its slot. In-game check pending. |
| BAG-11 | Restock list from the bank | Done | Per character (`/auro bags restock <item> <count>`, `list`, `clear`); the Restock button, or on bank open with Restock when the bank opens. Whole stacks smallest first, the last split into an empty bag slot. In-game check pending. |
| BAG-12 | Keyring option | Done | M12: Show the keyring adds its slots after the bags when the client has one. |
| BAG-13 | Equipment set markers and search | Done | December gap review: Equipment set markers puts a thin accent bar on items in a Blizzard equipment set (refreshed on `EQUIPMENT_SETS_CHANGED`); the `set` keyword finds them and `sets` lists the sets. In-game check pending. |

## AuroTips (EverTips)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| TIP-01 | Flat tooltip skin that survives native refreshes; covers load-on-demand tooltips | Done | M6: post-hooks only; NineSlice and backdrops hidden through Blizzard's refreshes; padding is the larger of Blizzard's and AuroUI's; inset progress bars styled; addon tooltips found through `SharedTooltip_SetBackdropStyle`, embedded ones left native; follows Appearance. Off gives Blizzard's look back live. Known limit: tooltips on AuroFrames' client-drawn aura buttons (player buff boxes, unit frame aura rows) keep Blizzard's look. The client shows them on a forbidden tooltip that no addon can style; accepted, not worked around. |
| TIP-02 | Keep tooltip surfaces opaque | Done | M6. The health bar's frame follows it too. |
| TIP-03 | Class/reaction and item-quality borders; class-colored names | Done | M6. A hidden name keeps Blizzard's text with only the color. Common items stay neutral. |
| TIP-04 | Target line; item/spell/NPC ID lines (`ids`) | Done | M6. ID lines are off by default (`/auro tips ids`). New: Targeted by, group members in class colors, out of combat only, updated while the tooltip shows. |
| TIP-05 | Health bar visibility, formats and height | Done | M6: the unit frames' formats and number styles; restricted health still shows as text (fixed from EverSuit). Class or reaction color, kept through Blizzard's recolors. |
| TIP-06 | Anchor: follow cursor or one of nine fixed points with offsets | Done | M6: Blizzard's, cursor for world units, cursor (eight sides and a distance, or Blizzard's), or a fixed position moved with `/auro unlock` (`AuroTips:anchor`) instead of nine points and offsets. |
| TIP-07 | Hide in combat by type with modifier override; scale; title size | Done | M6: never, world units, all units or all tooltips; Shift, Ctrl, Alt or none. A restricted modifier never shows it. Scale for Blizzard's tooltips; text style (Blizzard's font by default) and three sizes. |
| TIP-08 | Manual rescan (`scan`) | Done | M6: `/auro tips scan`. New: `/auro tips find` reports, 3 seconds later, which tooltips are showing, whether each is styled, and what is under the mouse. |
| TIP-09 | Guild rank and players' item level (inspect) | Done | M6: inspects only out of combat, never with the inspect window open, at most every 1.5 s, cached ten minutes. Your own uses the client's equipped average. |
| TIP-10 | Item level on gear | Done | M6: not when the client prints one; none for shirts, tabards, bags and ammo. |

## AuroPanel (EverPanel)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| PNL-01 | Top or bottom bar; height, font, labels, value color; fit-content widths | Done | M10: top by default; accent, class or white values (warnings keep green, yellow and red); equal or fit-content widths. AuroUI's own frame, not secure: it updates in combat. Hidden while Edit Mode is open. |
| PNL-02 | Readouts: zone, XP, friends, guild, gold, bags, durability, performance, time | Done | M10: plus ammo (hunters, or a projectile in the ammo slot) and soul shards (warlocks). The guild message of the day is read out of combat only; bag warnings count general-purpose slots; a failing readout shows Unavailable and reports once. |
| PNL-03 | Menu and Addons readouts | Done | M10: one flat menu that closes on a click elsewhere or Escape. Addons lists the compartment and LibDataBroker launchers, each addon once, and comes on when AuroMaps asks (`minimapAddons`); Menu clicks Blizzard's micro buttons out of combat. |
| PNL-04 | Hover tooltips and click actions per readout | Done | M10: tooltips open away from the panel's edge and refresh while shown; windows open out of combat only. |
| PNL-05 | Gold per character, account-wide | Done | M10: the module's global store, keyed by character, with the class for colored names; the session's change and a total. |
| PNL-06 | LibDataBroker feeds (opt-in) | Done | M10: a small window lists every data source and launcher as they appear (`/auro panel feeds`); chosen feeds are saved per profile. |
| PNL-07 | Reserve screen-edge space | Done | M10: the bar, its strips and a gap; only the inset waits for combat and it is kept in Edit Mode. AuroUI's frames on that edge move (ENG-71); the minimap, buffs, debuffs, objective tracker and top-centre widgets follow; chat and bag frames do not. |
| PNL-08 | Progress strips (XP, reputation, honor) | Done | M10: the engine's readers; off by default because AuroBars shows the same bars. 2026-12: AuroBars' status bars can run along the panel instead (`progressEdge`, PNL-09). |
| PNL-09 | Shared values: `panelClock`, `panelAddons`, `panelEdge`, `progressEdge` | Done | M10: `panelClock`, `panelAddons` and `panelEdge`. 2026-12: `progressEdge`: AuroBars' status bar option Place Along AuroPanel (Aurochs) publishes a provider; AuroPanel lays its rows on its inner edge in place of its strips, counts them in its inset and greys its strip settings with a reason (`AuroBars/Status.lua`, `AuroPanel/Strips.lua`). In-game check pending. |
| PNL-10 | Strip level-up flash; class-colored earned experience | Done | December gap review: the experience strip flashes on level-up (engine `Progress:Flash`) and takes the class color with AuroPanel's Class-colored experience. In-game check pending. |

## AuroMaps (EverMaps)

Review: [M9-AuroMaps.md](Reviews/M9-AuroMaps.md).

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| MAP-01 | Square minimap, flat border, wheel zoom, auto zoom-out | Done | M9: the square mask comes back after "Rotate minimap" resets it; quest rings go with the round shape, quest areas have their own setting; `GetMinimapShape` only while square. Wheel zoom is Forever's own; the zoom buttons are parked while hidden. |
| MAP-02 | Zone text, coordinates, difficulty badge | Done | M9: the zone text opens the world map; Forever's own coordinates make way for AuroMaps'; Forever has no difficulty frame, so the badge is the only one. |
| MAP-03 | LibDBIcon button drawer; optional collection of other buttons | Done | M9: LibDBIcon buttons by default, other addons' opt-in; given back live (no reload); yields to HidingBar, MinimapButtonButton, MBB, MinimapButtonBag, MinimapButtonHub, Glass Minimap Bar and Forever Minimap. Uncollected buttons line up on the square edge (on by default, a setting). |
| MAP-04 | Flat tracking, calendar, mail icons; right/middle-click menus | Done | M9: menus are Blizzard's own, rebuilt from their generators; ignored in combat. Blizzard's buttons are faded, not hidden, so the cluster keeps its size. |
| MAP-05 | Ping names | Done | M9. |
| MAP-06 | Minimap clock (automatic with panel) | Done | M9: Automatic reads `panelClock`. |
| MAP-07 | Addon compartment button: minimap, hidden or in panel | Done | M9: Blizzard's own button, reparented flat into the map's corner (as EverMaps), opens its menu; given back on turn-off. In AuroPanel waits for `panelAddons` (M10). |
| MAP-08 | Rotate map; custom size; position with layout editor | Done | M9: the cluster is placed so the visible map lands on the mover, and again when the cluster resizes or a panel inset changes; clamping is off while placed; Edit Mode moves Blizzard's position while open. AuroFrames' buff boxes follow `minimapLeft`. |

## AuroChat (EverChat)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| CHT-01 | Docked main chat panel with reserved edit-box area | Done | M11: a flat panel behind every chat window (opacity, padding) with room for the scroll bar, the combat log's filter bar and the edit box; Blizzard's art cleared and given back. The main window placed bottom left at 380 x 80 (Aurochs), on the layout editor, with width and height settings; Edit Mode gets Blizzard's position while open, and Place the chat window off hands it back (review decision 1, reversed). |
| CHT-02 | Flat tabs, edit box, scroll bar and buttons (Material Symbols) | Done | M11: tab plates with an accent marker on the dock's selection; the edit box with an accent border while typing, below or above the window; thin scroll bar fills; menu, scroll and scroll-to-bottom glyphs. The AuroUI font at Blizzard's message size. The social, channel, voice and menu buttons get flat glyphs over Blizzard's buttons (the voice glyphs follow voice state); they sit in the tab row while AuroChat places the main window, and in Blizzard's button column otherwise. The chat shortcut menu in the AuroUI look (EverChat's Menu.lua). |
| CHT-03 | Short channel names; URL links; copy window | Partial | M11: web links as Blizzard `addon` links that open a copy box; the copy box with a search (`/auro chat copy [text]`). Short channel names are not built: Forever offers no way without replacing AddMessage (review decision 2). Rechecked 2026-12-19 (Finish review): the fixed types' prefixes are global strings the chat handler reads, so changing them would taint the chat frames; numbered channels are built inline. |
| CHT-04 | Timestamps; class-colored names | Done | M11: Blizzard's own settings (`showTimestamps`, `chatClassColorOverride`, and `whisperMode`) on AuroChat's page. |
| CHT-05 | Keyword highlighting with sound | Done | M11: the player's name and listed words, whole words only, in the accent; Blizzard's markup untouched; a Blizzard or LibSharedMedia sound once per line, at most every 3 seconds. Plus the repeat filter (channels, say, yell; your own messages always show). |
| CHT-06 | Message fading; sticky channels; Shift+wheel to top/bottom | Done | M11: fading and its time recorded and given back; Shift+wheel jumps to the ends. Sticky channels are Blizzard's defaults (review decision 3): writing `ChatTypeInfo` would taint the edit box. |
| CHT-07 | Per-character chat history (100 lines) | Done | M11: read from the main window's buffer at logout or reload, added back once at login with a marker; restricted lines and Battle.net name tokens are never kept. No AddMessage hook. |
| CHT-08 | Chat buttons on mouseover / always / hidden | Done | M11: mouseover drives docked windows' button columns (Blizzard fades undocked ones); hidden parks the menu, channel and voice buttons through the Cleaner (`chatButtons`). |
| CHT-09 | Main chat message size | Done | M11: Blizzard's own size (`FCF_SetChatWindowFontSize`), saved by the game; the AuroUI font follows any size Blizzard's menu sets. |
| CHT-10 | Tab text size | Done | December parity review (P8): 8 to 16, default 11, for flat tabs in the AuroUI font; needs Flat tabs and AuroUI font. In-game check pending. |
| CHT-11 | Typed-message history across reloads | Done | December gap review: Keep what you typed saves the last 50 lines typed in the edit box per character and adds them back to the Up/Down history at login. In-game check pending. |

## AuroMeter (EverMeter)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| MTR-01 | Window over `C_DamageMeter`: damage, healing, absorbs, taken, avoidable, interrupts, dispels | Done | M14: plus deaths and enemy damage taken (documented enum values as fallbacks). Restricted values go to bars and text untouched and are formatted by the client; readable data is sorted. Click, right-click or wheel the header to switch. The second window (off by default): its own display, segment and spot, a second instance of the window. In-game check pending. |
| MTR-02 | Threat display with tank marker and aggro warning | Done | M14: on the target, or the target's target when it is friendly; status colors; your value red at the warning share unless you tank. |
| MTR-03 | Current, overall and past segments | Done | M14: the header's segment label steps Current, Overall, then past fights newest first; a fight the client drops falls back to Current. |
| MTR-04 | Spell-breakdown tooltips; pinned own bar; scrolling | Done | M14: plus the click-a-bar breakdown panel (25 spells) and, in Deaths, the death recap with Blizzard's own recap one click away. |
| MTR-05 | Visibility rules; resize; background opacity; hide Blizzard meter | Done | M14: always, in a group, in instances, in combat (8-second linger); `/auro meter unlock` drags and resizes, and the layout editor moves it. Blizzard's meter is parked by the engine Cleaner (`damageMeter`) after combat, never hooked, and comes back working. |
| MTR-06 | `report [count] [channel]` | Done | M14: auto, self, say, party, raid, instance, guild, officer, whisper (quoted names); readable values only; shift-click the header. |

## AuroAlts (EverAlts)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| ALT-01 | Per-character records: gold, currencies, bags, bank, worn, mail, professions, recipes | Done | M15: plus experience and rest, zone and hearthstone, lockouts, and mail sent to an alt (SendMail hook). Kept in `store.global` (ENG-29). A failed or partial read keeps the last record; repair sets damaged records aside, never wipes them. |
| ALT-02 | Tracker tabs: Overview, Inventory, Currencies, Professions, Recipes, Lockouts | Done | M15: searchable and sortable; place, size, tab and character sort kept account-wide. |
| ALT-03 | Item tooltips: counts per character, who can craft, recipe learnability | Done | M15: through `TooltipDataProcessor` only, acting only while on; compact above three characters, Shift for all; current faction only as an option. |
| ALT-04 | Hide and forget characters | Done | M15: Forget asks in AuroUI's dialog or with a two-click button; never the character being played from the window. |
| ALT-05 | Gold history (90 days) | Done | M15: one reading a day; 7-day change in the overview and banners. |
| ALT-06 | Commands: `recipes`, `lockouts`, `hide`, `gold`, `find`, `minimap`, `delete` | Done | M15: under `/auro alts`; no `/ea`. |

## AuroGuild (EverGuild)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| GLD-01 | Guild-bank log scanning (auto on bank open, manual refresh) | Done | M16: the gold log, then each tab the player may view, 0.75 s after the bank opens (a setting) or with Refresh and `/auro guild scan`. Overlap with the last read is removed and gaps are marked; restricted or unknown entries stop the read and keep the records; a query from anything else stops the scan. In-game check pending. |
| GLD-02 | Dashboard: Overview, Members, Ledger, Items | Done | M16: cards, a cash-flow chart, rankings; period, source, gold or items, search and member filters; the engine's list (moved from AuroAlts). A Guild ledger button is AuroGuild's own, anchored under the bank. |
| GLD-03 | Advisory seven-day gold budget | Done | M16: the footer box or `/auro guild budget <gold>`; advice only. |
| GLD-04 | Opt-in guild sharing of ledger snapshots | Done | M16: four router message types on `AUROUI` (ENG-106); an announce on GUILD, the request and the ledger by whisper in pages of up to 200,000 bytes. Members only; Auto sync per guild or a one-hour Sync now. |
| GLD-05 | Per-guild history, 10,000 entries | Done | M16: one record per guild in the account-wide store (ENG-29), trimmed to the newest 10,000. |

## AuroFishing (EverFishing)

| ID | EverSuit behavior | Status | Notes |
| --- | --- | --- | --- |
| FSH-01 | Click-to-cast: button, single/double click, delay | Done | M17: left, right, middle, 4 or 5; single or double click, window 0.1–0.8 s. The press is bound to AuroFishing's hidden cast button only out of combat, and a secure state driver clears the binding as combat starts. The world is "no frame under the cursor, or WorldFrame"; nothing is written on Blizzard's frames. In-game check pending. |
| FSH-02 | Auto-lure with smart / weakest / strongest strategy | Done | M17: EverFishing's six lures; none while the pole has one; Smart saves them at full skill. |
| FSH-03 | Auto-loot while a rod is equipped | Done | M17: takes every slot and closes the window; a failure is said once. |
| FSH-04 | Pause in combat, while moving or looting; `pause` / `resume` | Done | M17: also while casting or with the cursor on a unit or a window; `/auro fishing pause` and `resume`. |
| FSH-05 | `status` command | Done | M17: `/auro fishing` (or `/afishing`) says what stops a cast or what the next click does, and the lures in your bags. |

## Acceptance

Each delivered module must pass these offline before it is called done, and
in game on Forever before a release.

| ID | Case |
| --- | --- |
| ACC-01 | First run with no `AuroEngineDB`: engine alone starts, `/auro` opens, nothing errors. |
| ACC-02 | Engine plus each single module, alone. |
| ACC-03 | Representative pairs and the full suite. |
| ACC-04 | Add and remove a module across reloads; the others keep working and keep their settings. |
| ACC-05 | Settings persist across `/reload` and a full logout. |
| ACC-06 | Secure changes made in combat apply when combat ends; nothing taints or is blocked. |
| ACC-07 | Default positions do not overlap in standalone and full-suite layouts at 1080p. |
| ACC-08 | No collisions with EverSuit names: saved variables, globals, frame names, slash commands, prefixes. |
| ACC-09 | Two-client communication test for any feature that sends data. |

## Decisions and build order

The open decisions D1 to D7 are settled in [BuildPlan.md](BuildPlan.md#decisions),
which also sets the milestone order. Rows marked **Decide** above follow those
decisions.
