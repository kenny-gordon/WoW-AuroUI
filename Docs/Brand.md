# AuroUI's look

This is how AuroUI looks out of the box. A fresh install, a new profile and
**Reset theme to defaults** all give exactly this. Players can change any of
it on the Appearance page. Change these defaults only on purpose, and update
this page when you do.

## Defaults

| Part | Default |
| --- | --- |
| Layout | **Aurochs**, AuroUI's own. Blizzard Classic and Blizzard Modern are the alternatives. |
| Theme | **Aurochs**, the bull art. **Flat** is AuroUI's earlier plain look, kept for players who prefer it. |
| Palette | **Aurochs**: charcoal warmed towards the art's browns. Flat brings Charcoal. |
| Accent | **Gold**, Blizzard's own (1, 0.82, 0), for titles, headings and the selected item. Flat brings Amber (1, 0.75, 0.25). |
| Bar texture | **Auro Bevel**, shaded to sit with the painted metal. Flat brings Auro Smooth. |
| Fonts | **Friz Quadrata** for text and **Arial Narrow** for numbers, as Blizzard's. |
| Borders | A 1 pixel black line on every surface. In Aurochs, an iron rim drawn in whole screen pixels (black line, then iron lit top and left) goes round unit frames without horns (2 pixels), nameplates, windows, menus and the raid tools (1 pixel). A nameplate's rim carries its mark, one ring only: the threat colour while the unit targets you, gold for your target. |
| Buttons | Gold labels in Aurochs, as Blizzard's; white in Flat. |
| Tool windows | One title bar: the bull icon, the title in the heading size and accent, one close button size. |

## The two themes

The brand is the same in both themes: the bull icon, the wordmark and splash
page, the welcome portrait and the faint bull behind the settings. The theme
only changes the in-game look. Aurochs adds the palette, the shaded bar,
iron rims, horns, badges, nameplate heads and the empty-slot bulls. Flat turns
all of those off and gives exactly the look AuroUI had before the art
(a test in dev/tests/appearance.lua pins it).

## The art and where it goes

- **Icon:** the gold square bull badge. It's used on the minimap button, in the
  addon list and compartment, on the settings title bar and on tool window
  title bars.
- **Wordmark:** the bull and "AuroUI" in metal. It's used only on the settings
  splash (Overview).
- **Framed portrait:** the dark bull in its frame. It's used only in the welcome
  window, because it's too dark to read at icon sizes.
- **Horns:** on the target and focus frames, wherever Blizzard shows its elite
  dragon. That means gold for elites, silver for rares, gold and silver for
  rare elites, and ember for bosses. Friendly elites get horns too. There are
  none on the player frame by default.
- **Badges and nameplate heads:** these replace Blizzard's +, R and B marks, in
  the same metals. A frame with horns shows no badge, because the horns
  already say it.
- **Faint bulls:** behind every settings page, and behind empty action
  buttons and bag slots.
- **Kept out of:** chat, the minimap, the info panel, filled bag slots and the meter.
  People glance at these constantly, so the palette and the title bars are
  enough there.

## Names and colours

- **Names:** players see each module's title, such as Alts, Guild Bank and
  Action Bars. The Auro names (AuroAlts and so on) are for code, slash
  commands and chat prefixes.
- **Colours:** text colours come from the shared skin's roles, never from
  numbers in a module. The palette roles are surfaces, lines and text. The
  status roles are good, bad, caution, dim and silver. Use `Skin:Hex(role)`
  for coloured words and `Skin:RGB(role)` for a font colour. Gameplay colours
  (class, reaction, item quality, difficulty) stay Blizzard's.
