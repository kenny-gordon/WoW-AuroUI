# In-game checks

Offline tests use a mocked client, so each milestone also gets checked in WoW:
Forever. Run a milestone's list after `/reload` with only AuroUI addons enabled
and BugSack (or `/console scriptErrors 1`) on. Tick each line, and note any
failure with what you did and the error text.

## M1: Engine layout editor and appearance

Not yet run.

- [ ] First login with no saved data: no errors, and `/auro` opens the settings
  window on the Overview page.
- [ ] `/auro unlock` shows a labeled mover over each AuroFrames frame and the
  Grid, Snap and Lock toolbar.
- [ ] Dragging a mover moves its frame. After `/reload`, the frame is still there.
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

Written when M2a is finished.

## M2b: Engine module platform

Written when M2b is finished.
