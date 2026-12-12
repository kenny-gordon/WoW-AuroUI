# M4 review: engine Blizzard services and coordination

Compares EverCore's services that touch Blizzard frames (eversuit/0.4.1-beta:
`Cleaner.lua`, `Layout.lua` native placement and Edit Mode, `ClickFrames.lua`,
`Performance.lua`, `Probe.lua`) with comparable addons, then decides what M4
builds. These services are where EverSuit had its taint bugs, so the review
starts from those bugs.

## What EverSuit got wrong

The changelog and audits name these bugs:

| Bug | Where | Cause |
| --- | --- | --- |
| Edit Mode party-frame error "tainted by EverBars" | `Layout:PlaceNative` | It wrote `frame.ignoreFramePositionManager` and replaced `frame.systemInfo` on Blizzard frames. Edit Mode reads both, so its own code ran tainted. EverSuit's audit says so; its fix only skipped the writes on some clients. |
| Buff frame "secret number ... tainted by EverFrames" on the first combat after login | Cleaner hiding `BuffFrame` and `DebuffFrame` | The hidden aura frames kept running their own updates after addon code had reparented them. 0.4.0 silenced their events, but 0.4.1 still lists it as a known issue "from how the Cleaner hides frames". |
| Bank tab purchase "blocked by EverBags" | EverBags reparenting `BankFrame` to the Cleaner's hidden frame and calling `ShowUIPanel(BankFrame)` from addon code | The panel manager and the bank's purchase path then ran from addon code. Showing Blizzard panels from an addon taints them. |
| Blizzard frames could not be restored in working order | Cleaner `Kill` | `UnregisterAllEvents` on everything except unit frames, the raid manager and buffs. A restored action bar or bag never got its events back, so it never updated again. |
| Chat moved after Edit Mode; frames left at Blizzard's spot after a loading screen | Native placement | Blizzard re-anchors Edit Mode system frames through `SetPointBase`, which bypassed the `SetPoint` hook. 0.4.1 fixed this by hooking the Base methods too. |

Cleaner also wrote `frame.EverKilled` onto every Blizzard frame it touched.

## Comparable addons

| Addon | How it hides Blizzard frames | Notes |
| --- | --- | --- |
| ElvUI | `UnregisterAllEvents`, then `SetParent` to a hidden frame; some frames get `Show` replaced with `Hide` | Turning a part off needs a reload. Replacing `Show` is a known taint source. |
| Bartender4 | Reparents the bars to a hidden frame and unregisters their events | Turning a bar off needs a reload. |
| Shadowed Unit Frames, PitBull4 | Hide the player and target frames and unregister their events | They restore on reload only. |
| Bagnon, Baganator | Keep Blizzard's bank and bag frames working and draw their own on top | Blizzard's purchase buttons and panels are never shown from addon code. |

They mostly accept "reload to restore". AuroUI needs live restore when a
module turns off (M2b's lifecycle), so the Cleaner has to be fully reversible.

## Decisions

### Keep

- **Cleaner groups and names** from EverCore (player, target, target of
  target, focus, focus target, pet, boss, party, raid, cast bar, raid manager,
  buffs, bars, bags, container frames). A name missing on this client is
  skipped and reported by `/auro probe`.
- **One hidden parent.** A hidden frame is parked under it, so it stays laid
  out (positions and sizes can still be measured) but is never drawn.
- **Unit frames keep their events**, so a Blizzard fallback still updates and
  Edit Mode can show them.
- **Target of target and focus target** stay visible when only their parent
  frame is hidden. They are parked on UIParent and returned on restore.
- **Edit Mode handoff (ENG-68):** listen to `EditMode.Enter` and
  `EditMode.Exit` and the manager's show and hide. On entering: lock AuroUI's
  movers, put claimed native frames back at Blizzard's position, and show
  hidden unit frames so Edit Mode can move them. On exit, one frame later:
  re-read Blizzard's positions, place claimed frames again, hide the unit
  frames again, and fire `EditModeChanged` for modules.
- **Native placement (ENG-70):** watch `ClearAllPoints`, `SetPoint` and their
  `Base` variants with `hooksecurefunc`. A position Blizzard sets is
  remembered as its native position. A claimed frame is placed again on the
  next frame, and after combat if it is protected.
- **Combat:** every Cleaner and placement change waits for combat to end
  through `WhenSafe`.

### Fix

- **No writes to Blizzard frames.** All state lives in addon-private tables
  keyed by frame (weak keys). The engine never sets a field or replaces a
  method on a Blizzard frame: no `EverKilled`, no `systemInfo`, no
  `ignoreFramePositionManager`, no `Show = Hide`. A test wraps every Blizzard
  frame and fails on any field write from engine code.
- **Each group has one documented strategy, and both are reversible:**
  - **park:** reparent to the hidden frame, events untouched. Restore puts the
    parent back. This is the default.
  - **silence:** park, then unregister only the events on the group's list,
    recording which were registered and with which units. Restore replays
    exactly those. Only the buff frames use it, for the "secret number" bug.
  - Nothing calls `UnregisterAllEvents`, because it cannot be undone.
- **Owners are counted.** `Cleaner:Hide(owner, group)` and
  `Cleaner:Restore(owner, group)` are per module. A frame stays hidden while
  any module wants it hidden, and a module turning off restores what it hid
  (the engine calls it on disable). EverCore had one shared flag, so turning
  off one module could restore a frame another still replaced.
- **Blizzard panels are never shown or hidden through the panel manager from
  addon code.** The engine has no `ShowUIPanel` or `HideUIPanel` path. The bank
  belongs to AuroBags' review (M12), which must keep Blizzard's bank frame
  working (as Baganator does) rather than parking it.
- **Load-on-demand frames** (raid frames, the raid manager) are applied when
  their Blizzard addon loads, and only for groups still requested.

### Defer

- **Action bars and bags get park only.** Whether silencing their events
  saves enough CPU to justify an event list is measured with `/auro cpu` in
  M7 and M12.
- **Unowned native frames following the panel's insets** (EverCore moved
  every watched Blizzard frame by the inset) come with the insets in M4b, and
  only for anchors on the edge the panel takes.

## Build order

1. **M4a, Blizzard frames:**
   - Cleaner (ENG-120) with the park and silence strategies, owner counts,
     combat deferral, load-on-demand frames and the module-off restore;
   - native frames (ENG-70): `WatchNative`, `CaptureNativePosition`,
     `PlaceNative`, `ReleaseNative`;
   - Edit Mode handoff (ENG-68);
   - offline tests, including the no-write test and a mock consumer module.
2. **M4b, coordination and measuring:**
   - capabilities (ENG-07), shared layout values (ENG-09), screen-edge insets
     (ENG-71);
   - click-frame registry (ENG-125), module window helpers (ENG-72);
   - `/auro cpu` (ENG-103) and `/auro probe` (ENG-102).
3. **M4c, layout editor finish:** nearby-frame alignment and guide lines
   (ENG-62), arrow-key nudge, typed offsets and size readout (ENG-63), undo
   and revert (ENG-65).

## M4b decisions

- **Capabilities (ENG-07).** `provides = { partyFrames = 100 }` on
  `RegisterModule`, as in EverCore. `engine:GetProvider(capability)` returns
  the highest weight; equal weights go to the first name in alphabetical
  order. **Fix:** EverCore counted every registered module, so a turned-off
  module still owned its capability and nothing else could build it. Only
  running modules count here. `CapabilityChanged(capability, owner, previous)`
  fires when the owner changes, so the next provider can take over live.
- **Shared layout values (ENG-09).** `Layout:Publish(owner, name, value)` and
  `Layout:GetShared(name)`, with the `LayoutShared` event. **Fix:** EverCore let
  any module overwrite any name. Here a name belongs to whoever published it
  first until they clear it, and a module turning off clears its values.
  EverCore's bottom stack (the top of the bottom-centre action rows) is kept
  as `Layout:SetBottomStack(owner, top)`, the highest one winning.
- **Screen-edge insets (ENG-71).** `Layout:SetInset(owner, "TOP"|"BOTTOM",
  size)` reserves a strip, with the `InsetsChanged` event. Placed Blizzard
  frames anchored to that edge move by the inset. A Blizzard frame nobody
  places (the minimap, buffs) follows only when a module asks with
  `Layout:FollowInsets(owner, frame)`. **Fix:** EverCore moved every Blizzard
  frame it had ever watched. Module frames use centre positions, so they are
  never shifted behind a module's back; modules read `Layout:GetInset(edge)`.
- **Click-frame registry (ENG-125).** Ported, with weak keys (EverCore held
  every frame forever) and an owner, so a module's frames leave the registry
  when it turns off.
- **Window helpers (ENG-72).** `UI.Window` already exists. Added
  `UI.RememberPosition(frame, saved)` so a module window keeps its spot in the
  module's profile.
- **`/auro cpu` (ENG-103).** Ported: memory always, CPU when the client's
  profiler is on, and `/auro cpu reset` to start a measuring window.
- **`/auro probe` (ENG-102).** Covers the client build, scale and fonts, the
  APIs and secure templates AuroUI uses, whether unit values are restricted,
  Edit Mode, dual spec, the Cleaner's frames and module capabilities. It is
  shown in a copy window and saved for reading after `/reload`. EverCore's
  heal-prediction and aura-route probes move to AuroFrames (M5), which
  needs them.

## M4c decisions

EverCore's editor (`Movers.lua`) worked on the real frames and their anchor
points, so each feature had to convert between anchors, scales and Edit Mode
overrides. AuroUI's movers are overlays at centre offsets in UIParent units,
so the same features are plain arithmetic on one rectangle per mover.

- **Keep:**
  - **Alignment (ENG-62).** On a drop, the frame's edges meet other frames'
    edges and the screen's, and centres meet centres, within 8 units. Accent
    guide lines show where while dragging and for a moment after the drop. An
    **Align** toolbar toggle turns it off. Grid snapping wins when it is on.
  - **Selection and nudging (ENG-63).** Click selects a mover; the hovered
    mover, else the selected one, is what the toolbar and keys act on. Arrow
    keys move 1 unit, Shift+arrow 10, or one grid step while snapping. Other
    keys pass through to the game, so Escape still closes the editor. X and Y
    boxes in the toolbar take typed offsets. The selected or hovered mover
    shows its size.
  - **Overlap warning (ENG-64).** A mover that partly covers another gets an
    orange border, and the toolbar names what it overlaps. A frame entirely
    inside another is allowed.
  - **Undo and revert (ENG-65).** Up to 50 steps (drags, nudges, typed
    offsets) with Undo and Ctrl+Z. **Revert** returns every frame moved since
    the editor opened, and right-clicking a mover returns just that one.
- **Fix:**
  - **History ends with the session.** EverCore kept history across a profile
    switch, so an undo could write one profile's position into another. The
    history is cleared on lock, on reset and on a profile change.
  - **Keyboard capture is limited.** Only the selected mover takes keys, and
    only while the editor is open, which never happens in combat (the editor
    closes when combat starts).

## Open questions

None. The fixes remove the causes EverSuit's own changelog and audits name.
The in-game check is the real test for taint: hide and restore every group,
open and close Edit Mode, enter combat and buy a bank tab, with no error.
