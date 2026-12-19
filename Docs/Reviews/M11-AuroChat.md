# M11: AuroChat (EverChat review)

Review of EverChat in EverSuit 0.4.1 (`git show 0.4.1:EverChat/...`), Forever's
own chat code (Gethe/wow-ui-source, branch `forever`:
`Blizzard_ChatFrameBase`, `Blizzard_UIPanels_Game` ItemRef handlers) and
comparable addons, before porting. Parity rows: CHT-01 to CHT-09.

The build was asked for directly (2026-12-13), so the open points below are
decided here rather than asked; each decision says why, and can be changed.

## EverChat 0.4.1

Nine files, about 2,400 lines:

| File | Lines | What it does |
| --- | --- | --- |
| `Shared.lua` | 157 | Defaults; alpha and Show hooks that keep Blizzard art hidden; the AddMessage post-hook (history) and the opt-in AddMessage replacement (short channels) |
| `Messages.lua` | 324 | Web links (addon link type), keyword highlights and sound, short channel names, the message filter, Blizzard's timestamps setting, plain text for copy |
| `Filters.lua` | 76 | The repeat (spam) filter, decided once per line ID |
| `Skin.lua` | 431 | Flat panels behind chat windows, flat tabs, edit box, scroll bar, combat log filter bar, shared font, Shift+wheel |
| `Buttons.lua` | 219 | Flat icons on the chat buttons; shown, mouseover or hidden; sticky channels |
| `Extras.lua` | 468 | Class-colored names (writes `ChatTypeInfo`), fading, the bottom-left dock (moves ChatFrame1, its clamp, button column and button row), history saved per character |
| `Copy.lua` | 201 | The copy window: links, and recent lines with a filter |
| `Menu.lua` | 181 | Flat styling of Blizzard's chat shortcut menu |
| `Core.lua` | 372 | Apply, the Whispers tab, the default font size, settings, commands, registration |

### What it does

- **Look:** a flat, translucent panel behind every chat window (with room for
  the scroll bar and the combat log's filter bar), flat tabs with an accent
  marker on the selected one, a flat edit box with an accent border while
  typing, a thin scroll bar, flat icons on the chat buttons, the AuroUI font.
- **Text:** web addresses become links that open a copy box; the player's
  name and extra keywords are highlighted, optionally with a sound; Blizzard's
  timestamps and class-colored names are offered on the page; short channel
  names were opt-in.
- **Spam:** repeated public messages (say, yell, numbered channels) from the
  same player within 30 seconds are hidden.
- **History:** the main window's last 100 lines come back after a reload or
  relog, per character.
- **Copy:** `/ech copy [text]` shows recent lines, optionally only matching
  ones, in a resizable window with a filter.
- **Buttons:** shown, shown on mouseover, or hidden.
- **Dock:** the main window placed bottom-left at a saved size.
- **Conflicts:** ElvUI, Prat-3.0, Chatter, Glass, GlassChat.

### What EverSuit learned (keep the fix, not the bug)

- **Replacing AddMessage** ran every chat line through addon code; restricted
  lines then raised Blizzard errors, and chat links and menus failed. 0.4.1
  moved text changes into Blizzard's message filters and made short channel
  names opt-in for that reason.
- **Replacing a chat frame's hyperlink click** made "Copy name" in a player's
  menu blocked as tainted. The addon link type avoids it.
- **The dock fought Blizzard:** Edit Mode, the chat clamp, the button column
  and button row are re-anchored by Blizzard, so EverChat hooked SetPoint,
  SetSize, the clamp and three FCF functions to put them back.

## Forever's chat (Blizzard's source)

- **Message filters** (`ChatFrameUtil.AddMessageEventFilter`) run through
  `securecallfunction`, may change the message text, and can be removed
  (`RemoveMessageEventFilter`), so turning AuroChat off removes them.
- **Addon links:** Forever registers the `addon` link type; a click raises
  EventRegistry's `SetItemRef`. No click handler needs replacing.
- **Class colors:** the `chatClassColorOverride` setting colors names by
  class in every chat type ("0"), none ("1"), or per type. No write to
  `ChatTypeInfo` is needed.
- **Sticky channels:** party, raid, guild, officer, whisper and numbered
  channels are sticky in Blizzard's own defaults. EverChat's write to
  `ChatTypeInfo[...].sticky` was redundant, and the edit box reads that table
  while sending, which a write taints.
- **Timestamps** are Blizzard's `showTimestamps` setting.
- **Font size:** `FCF_SetChatWindowFontSize` keeps the frame's font file and
  saves the size; the chat menu uses it.
- **Chat art:** Blizzard fades the window art, tabs and button column in and
  out on hover (`UIFrameFadeIn` on each texture), but never changes their
  texture files. Clearing a texture's file hides it for good, and putting the
  same file back restores it: no alpha or Show hooks.
- **The edit box** is anchored once in XML (below the window, out to the
  scroll bar); Blizzard's Lua never re-anchors it.
- **ChatFrame1 is an Edit Mode system** with its own position and size.

## Comparable addons

| Addon | Relevant to AuroChat |
| --- | --- |
| [Prat 3.0](https://www.curseforge.com/wow/addons/prat-3-0) | Modules: short channels, timestamps, URL copy, history, sticky, spam throttle. Replaces AddMessage. A conflict. |
| [Glass](https://www.curseforge.com/wow/addons/glass) | Minimal flat chat that fades; replaces the chat frames. A conflict. |
| [Chattynator](https://www.curseforge.com/wow/addons/chattynator) | Its own chat windows in place of Blizzard's. A conflict. |
| ElvUI Chat | Panels, URL copy, keywords, spam interval, history, class colors. A conflict. |

## AuroUI today

- **The Cleaner** parks and fades whole Blizzard frames; textures are not
  its business. AuroMaps fades and restores its own art with recorded values.
- **Hooks:** AuroMaps installs `hooksecurefunc` and `HookScript` hooks once
  per frame, which do nothing while it is off.
- **Media** draws module text in the AuroUI font; its tracked SetFont writes a
  fallback marker on the object when a font fails to load, so Blizzard's
  chat frames get their font set directly instead.
- **The engine icon set** (Material Symbols) has no chat icons yet.

## Decisions

### Keep

- The flat look (panel, tabs, edit box, scroll bar, filter bar, button
  icons), links and the copy window, keywords and sound, the repeat filter,
  fading, Shift+wheel, history, the copy command, the button modes, the
  message size, and Blizzard's timestamps, class colors and whisper mode on
  the page.
- Every fix above.

### Fix

- **Text changes go through message filters only,** registered when
  AuroChat turns on and removed when it turns off. No AddMessage hook or
  replacement, no click-handler replacement.
- **History is read, not recorded:** at logout (and before a reload) the main
  window's last lines are read from its own buffer (`GetMessageInfo`) and
  saved per character; at login they are added back. Restricted lines and
  Battle.net name tokens (`|K`) are never saved. This needs no hook on
  AddMessage.
- **Blizzard's art is cleared, not faded:** texture files are recorded,
  cleared, and put back when AuroChat turns off. AuroChat's own frames
  (panel, tab plates, edit box frame, icons) are children it creates.
- **Nothing is written on Blizzard's frames or tables:** state lives in
  AuroChat's weak tables; no `ChatTypeInfo` writes.
- **Class colors, timestamps and whisper mode are Blizzard's settings**
  shown on the page, like AuroMaps' Rotate the map: AuroChat does not change
  them by itself.

### Decided here (would have been questions)

Confirmed by the user on 2026-12-19: keep these decisions as built.

1. **Position and size stay with Edit Mode.** ChatFrame1 is an Edit Mode
   system on Forever; EverChat's dock needed hooks on SetPoint, SetSize, the
   clamp and three FCF functions to hold its spot against Blizzard. The panel,
   reserved edit box area and buttons follow wherever Edit Mode puts the
   window. (CHT-01 partial.) **Reversed (2026-12, approved by the user):**
   AuroChat now places the window itself, as EverChat does; see "Reversed
   decisions" below.
2. **Short channel names are not built.** Forever offers no safe way: they
   need AddMessage replaced, the exact cause of EverSuit's chat errors.
   (CHT-03 partial.)
3. **Sticky channels are Blizzard's defaults;** no setting.

### Drop or defer

- **The dock** (decision 1, since reversed), **short channel names**
  (decision 2).
- **Styling Blizzard's chat shortcut menu:** deferred; it keeps Blizzard's
  look. **Reversed (2026-12, approved by the user):** ported; see below.
- **The Whispers tab button:** Blizzard's chat menu (New Window) does the
  same without addon code creating chat windows.
- **Tab text font and size:** tabs keep Blizzard's font, since a different
  width needs Blizzard's tab resize and dock update run from addon code.
- **The channel and voice buttons** kept Blizzard's art at first; the
  channel button now has a flat glyph, except while voice chat is active
  (below).

## Build order

One step: text (filters, links, keywords, repeats), the look, buttons,
history and copy, settings, tests and docs. Rows CHT-01 to CHT-09.

## As built

- **Files:** `Blizzard.lua` (access to Blizzard's chat frames: art cleared
  or faded and given back, saved anchors, hooks installed once and inert
  while off, the window list and selection), `Text.lua` (message filters:
  web links, keywords and their sound, the repeat filter; link clicks
  through EventRegistry), `Skin.lua` (panel, tabs, edit box, scroll bar,
  font, fading, Shift+wheel), `Buttons.lua` (glyphs and button modes),
  `History.lua` (history and the copy box), `Core.lua` (defaults, repair,
  settings, `/auro chat enable|disable|copy [text]|keywords [list]|clear`).
- **Engine:** the Cleaner's `chatButtons` group (menu, channel, deafen and
  mute buttons; park). Icons `menu`, `expand_less`, `expand_more` and
  `keyboard_double_arrow_down` from EverChat 0.4.1's set.
- **Hooks:** post-hooks and script hooks only, on frames Blizzard owns:
  `SetFont` on chat windows (keeps the AuroUI font at the size Blizzard's
  menu sets), tab clicks and hovers, edit box focus, the scroll thumb's
  hover, the combat log filter bar's show and hide, mouse wheel. None on
  AddMessage, a click handler or any FCF function. New windows (whisper
  tabs) are found by a half-second watch, not a hook.
- **Button mouseover:** Blizzard already fades an undocked window's button
  column, so AuroChat drives only docked windows' columns (and the buttons
  in the tab row), recording their alpha and giving it back.
- **Tests:** `dev/tests/chat.lua` (the look on and off, every filter
  including restricted text and failures, link clicks, copy and search,
  history at logout and login, button modes, edit box placement,
  Shift+wheel, new windows, Blizzard's settings, repair, release, inert
  hooks; Blizzard frames guarded against field writes) and
  `runtime.lua chat`. Mutations checked: art restore, the Battle.net token
  skip, the history filter, filter removal, and your own messages passing
  the repeat filter.
- **Second review (Copilot CLI):** Blizzard marks docked windows with
  `isDocked = 1`, not `true` (the tests now mock it so); history is added
  back only at login or a reload, never after turning AuroChat on
  mid-session; art whose file cannot be read is left alone.
- **Not built:** short channel names (decision 2), and the deferred items
  above. The dock and the menu came later (below).

## Reversed decisions (2026-12)

The user approved both of these after the first build; they replace
decision 1 and the deferred menu styling.

- **The chat window's place (CHT-01):** `Dock.lua` places ChatFrame1 (the
  dock) itself, as EverChat 0.4.1 does. Aurochs default: bottom left, 8 in,
  380 x 80, as EverSuit measured in game at 1080p (8, 104 on screen). The
  saved y is 60: the engine adds AuroPanel's 44-high bottom inset, as for
  the action bars, so the spot on screen matches. The window is on the
  layout editor ("Chat window": movers, reset, Layout defaults); the width
  and height are under Size and layout, and Blizzard's resize handle saves
  a new size (`FCF_SavePositionAndDimensions`, post-hooked). **Place the
  chat window** (General, on by default) off hands position and size back to
  Blizzard and Edit Mode. `/auro chat reset` restores both.
  - **How it copes with Edit Mode:** the engine anchors the window
    (`PlaceNative`), so Blizzard's re-anchors are put back on the next frame
    and Edit Mode gets Blizzard's own position while it is open. AuroChat
    does the same for what EverChat also held: the size (SetSize, SetWidth,
    SetHeight), the clamp (unclamped with zero insets; SetClampedToScreen,
    SetClampRectInsets) and the button column (hung, empty, off the panel's right
    side, since Blizzard's spot left of the window is off screen at the
    edge). What Blizzard sets while AuroChat holds the window becomes the
    value given back when Edit Mode opens, the setting turns off or AuroChat
    turns off. Only methods are called; nothing is written on the frames, and
    no FCF function is called.
  - **The chat buttons in the tab row (2026-12, approved):** while AuroChat
    places the window, the social, channel, voice (deafen, mute) and menu
    buttons sit in the tab row, each right of the one before, the first right
    of the last docked tab, as in EverChat (`PlaceButtonRow`). Tabs opened,
    closed or re-docked move the row (the half-second watch); Blizzard's
    re-anchors of a button are put back on the next frame and kept as the
    anchors to give back. Edit Mode, the setting off and AuroChat off return
    every button to Blizzard's anchors. The empty column still hangs off the
    panel's right side. The social and channel buttons get flat `group` and
    `forum` glyphs (`AuroChat/Media`, from EverChat), and the channel button
    shows its own icon while voice chat is active. Mouseover also fades the
    buttons themselves, and hovering any of them (or the open chat menu)
    shows the row; hidden also fades the social button, which the Cleaner's
    `chatButtons` group does not list.
  - **Layout defaults:** a new entry changes no existing default, so
    `Layout.DEFAULTS_VERSION` stays 3.
- **The chat shortcut menu:** `Menu.lua` ports EverChat's `Menu.lua` on
  AuroEngine's Skin (role colors), Pixel (1-pixel edges), Media (the AuroUI
  font at each row's own size, the `expand_more` icon for submenu arrows)
  and Appearance. Only menus opened from the chat menu button are styled
  (`Menu.ModifyMenu("MENU_CHAT_SHORTCUTS")`); the pooled menu frame gets a
  flat surface from its own attached textures, Blizzard's background goes to
  alpha 0 and comes back on release, and open menus repaint with new colors
  or fonts. Rows are styled only while AuroChat is on.
- **Tests:** `dev/tests/chat.lua` covers the default spot and size, the
  panel's inset, the mover and reset, Blizzard's re-anchor, resize, clamp
  and column moves put back, the resize handle saved (and Blizzard's own
  resize not), Edit Mode, the setting off and on, release when AuroChat
  turns off, repair of the position and size, and the menu (other menus
  left alone, the surface, rows, repaint and release).
