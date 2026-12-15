# M3 review: engine look (media, controls, settings window)

Compares EverCore's look (eversuit/0.4.1-beta: `Widgets.lua`, `Skin.lua`,
`Util.lua`, `Media.lua`, `OptionsWindow.lua`, `ColorPicker.lua`) with what
AuroEngine has today and with comparable addons, then decides what M3 builds.

## Where AuroUI is today

The `/auro` window looks like the stock WoW UI because only its background is
ours:

- **Controls are Blizzard templates:**
  - buttons: `UIPanelButtonTemplate`
  - checkboxes: `UICheckButtonTemplate`
  - sliders: `OptionsSliderTemplate`
  - scroll bars: `UIPanelScrollFrameTemplate`
  - text boxes: `InputBoxTemplate`
  - close button: `UIPanelCloseButton`
  - The log window and the layout toolbar use the same templates.
- **Text** uses `GameFont*` objects, so Friz Quadrata and Blizzard's gold.
- **Borders** come from a `BackdropTemplate` with `edgeSize = 1`. That is one UI
  unit, not one screen pixel, so the border blurs or doubles at most UI scales.

That was deliberate: M1 and M2 made the window work, and M3 ports the look.

## What EverCore did

- **A flat control kit** (`EC.UI`):
  - header, subheader, button, icon button, close button
  - confirm button (click twice), toggle button
  - checkbox row, slider, select (arrows plus a drop list), color swatch
  - text box, labeled input, search box, tooltip, resize grip
- **The look:** solid fills, exact 1px borders, one accent color for state,
  and the suite font.
  - Icons are Material Symbols TGAs (Apache 2.0), tinted by the palette.
- **Pixel helpers:**
  - `GetPixelScale()`: one physical pixel in UI units.
  - `Px(n, region)`: whole-pixel sizes.
  - `Snap(v)`: puts a value on the pixel grid.
  - Texture-drawn borders with pixel snapping turned off.
  - A three-step soft shadow under floating windows.
- **Type scale:**
  - steps of 9, 11, 12, 13 and 16, named small, body, label, heading and title;
  - Inter as the default font, plus seven more OFL fonts (since 2026-12-15
    the default is Blizzard's Friz Quadrata; Inter stays a choice);
  - a font fallback when the client rejects a file on a cold start, with a
    retry.
- **The window:**
  - title bar, then a sidebar grouped by category, with search;
  - breadcrumb, footer status line, Reload UI when needed;
  - resizable, remembers its size and position, fits the screen, minimises to
    a restore bar;
  - an entry in Blizzard's AddOns options and the addon compartment.

### What EverSuit learned (keep the fix, not the bug)

- **Two size systems.** Widgets had to ask "am I inside a scaled window?"
  (`UI.Dim`, `InScaledWindow`, `unitRoots`). The same comment is repeated in
  every widget, a sign the rule was hard to follow.
- **Pages were rebuilt on every resize** ("Pages are sized when built, so a
  resize rebuilds them"). Anchoring rows to both edges reflows them for free.
- **Window scale had to follow UI scale changes by hand** (`FitWindow` on
  `UI_SCALE_CHANGED`), and borders had to be re-snapped (finding F2).

## Comparable addons

| Addon | Settings UI | Notes |
| --- | --- | --- |
| Bartender4 | AceConfigDialog, unskinned | Looks native, which is how AuroUI looks now. |
| ElvUI | AceConfigDialog and AceGUI, re-skinned by ElvUI | Consistent, but it depends on Ace3's GUI stack and on reskinning Blizzard templates. |
| WeakAuras | AceGUI plus many custom widgets | Powerful; the look comes from AceGUI. |
| Details!, Plater | DetailsFramework, their own widget library | Flat and consistent; a large shared framework. |
| EllesmereUI | Its own flat window, sidebar and search | Closest to EverSuit's direction: modern, flat, its own controls. |

The addons that look like a product (EllesmereUI, Details, Plater) draw their
own controls; the ones that look native use AceConfig. D12 already chose our
own window. M3 confirms it: port EverCore's kit rather than skin Blizzard
templates.

## Decisions

### Keep

- EverCore's control kit, look and behavior: hover shows the accent border,
  pressed controls sink to the panel color, and disabled controls turn muted.
- Texture-drawn 1px borders, the soft shadow, and the Material Symbols icons
  with their license and SOURCES.
- The type scale, Inter as the default (Friz Quadrata since 2026-12-15), the OFL fonts with their licenses
  (D4), and the font fallback and retry.
- Selects show < and > arrows; clicking the value opens the full list.
  Left/right-click cycling (today's select) goes.
- The window layout: title bar, grouped sidebar, search, footer, resize,
  remembered size and position, minimise.

### Fix

- **One size rule.** Controls take sizes in their parent's UI units. Borders
  use `Pixel:Px(1, region)`, which accounts for the region's effective scale.
  Engine windows are scaled as a whole by one helper. Nothing asks "am I in a
  scaled window?".
- **Rows anchor to both edges**, so resizing reflows pages without rebuilding
  them. Page controls are pooled by type and reused on refresh.
- **`ScaleChanged` engine event.** One listener re-snaps every border and
  shadow and refits windows when the UI scale or display size changes.
  Modules listen to the same event.
- **`Skin:Flat` works on any frame**, not only `BackdropTemplate` frames, and
  takes role names, as today.
- **No Blizzard templates or `GameFont*` objects in engine UI.** Tooltips keep
  using `GameTooltip`, so a tooltip addon's skin still applies. A test checks
  for templates.

### Defer

- **The suite size unit** (EverSuit's resolution-scaled `Px` for HUD frames)
  is decided with AuroFrames in M5. It changes module geometry, not the
  window.
- **Density presets and layout presets** were EverSuit's most fragile part
  (D5), so they are not planned.

## Build order

M3 is large, so it is built in two parts, each with a checkpoint commit:

1. **M3a, the look:**
   - pixel helpers, `ScaleChanged`, the new `Skin:Flat` and the shadow;
   - fonts and the type scale;
   - the control kit, plus a control gallery for in-game checking;
   - the `/auro` window, log window and layout toolbar rebuilt on it;
   - the grouped sidebar, advanced toggle, disabled reasons, footer, resize,
     remembered position, and minimise.
2. **M3b, the rest:**
   - media options (number font, outline, shadow, bar textures, bar
     background, icon zoom, adaptive bar text) with LibSharedMedia;
   - color picker, custom accent and border colors, per-module appearance
     source;
   - profile strings (LibDeflate);
   - minimap launcher (LibDataBroker, LibDBIcon), Blizzard Options panel and
     the addon compartment.

## M3b decisions

- **Color picker:** AuroUI draws its own (hue, saturation, brightness, hex,
  twelve swatches, before/new preview) instead of restyling Blizzard's
  ColorPickerFrame as EverCore did. EverCore needed about 260 lines to hide
  and later restore Blizzard's regions; our own picker needs none of that and
  keeps the no-templates rule.
- **Profile strings:** EverSuit's data-only serializer and its limits are
  kept; LibDeflate (as WeakAuras and ElvUI use) replaces base64, so strings
  are much shorter. The encoded text is capped at 256 KiB before
  decompressing. EverSuit strings are recognized and refused with a clear
  message, since AuroUI's settings are shaped differently.
- **Per-module appearance** lives in the engine's profile
  (`moduleAppearance`), so it follows profile copy, reset and export without
  the module doing anything. Regions find their owner through their parents,
  and only when some module uses a custom look.
- **LibSharedMedia:** files the client does not know yet (added without a
  restart) are not registered, avoiding LibSharedMedia's error reports;
  AuroUI's own list still has them.
- **Compartment:** registered at runtime, as EverCore did, so it needs no
  global function and reads AuroUI.
- **Confirmations:** StaticPopup is gone; `UI.Confirm` is a flat dialog where
  Escape and close mean Cancel.

## Open questions

None. EverSuit's design is the target; the fixes above remove problems
EverSuit hit itself.
