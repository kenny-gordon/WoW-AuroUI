# AuroUI's CurseForge page

What the project's form on CurseForge holds. Change it here first, then there.

- **Project name:** AuroUI
- **Summary:** A modular interface suite for unit frames, action bars, nameplates, bags, chat and more, where you turn on only the parts you want.
- **Class:** Addons
- **Main category:** Unit Frames
- **Additional categories:** Action Bars, Bags & Inventory, Chat & Communication, Map & Minimap
- **License:** MIT License
- **Logo:** `logo.png` in this folder (400 x 400), made from `dev/art/aurochs/square-badges.png`
- **Comments:** allowed
- **Project distribution:** allowed (the code is MIT, and GitHub has the same zips)

The description is everything under the line.

---

AuroUI is a set of 15 addons for **WoW: Forever** that share one engine, one look and one settings window. Everything starts **off**, and you turn on only the modules you want.

**AuroUI is an early version.** All modules are built, and they pass the project's offline tests, but many in-game checks are still open. Expect some bugs. If something looks wrong, type `/auro bug` and what you saw, then `/auro report` for a report you can copy into a comment.

## Modules

- **Unit frames:** player, target, focus, pet, party, raid and boss frames, with cast bars, auras and raid tools
- **Action bars:** Blizzard's action buttons on AuroUI's bars, the micro menu, bags, and experience and reputation bars
- **Nameplates:** threat colors, cast bars, auras, and your own colors and sizes for chosen mobs
- **Tooltips:** a flat look with unit, item and ID details
- **Click casting:** on AuroUI's, Blizzard's and other addons' unit frames
- **Minimap:** square, with coordinates and a drawer for addon buttons
- **Information bar:** zone, friends, guild, gold, durability, time and more
- **Chat:** links, highlights, short channel names, history and a copy box
- **Bags:** one window with search, tabs, groups, upgrade arrows, sorting and junk selling
- **Navigation:** waypoints with an arrow, map pins and `/way`; works with addons that use TomTom

Extras: a basic damage, healing and threat meter, an overview of your other characters, a fishing helper and a guild bank ledger.

## Getting started

A welcome window opens a few seconds after your first login. Pick your modules and a layout there: AuroUI's own, Blizzard Classic or Blizzard Modern. You can change all of it later.

- `/auro` opens the settings
- `/auro unlock` lets you move frames, and Escape locks them again
- `/auro enable all` turns every module on
- `/auro help` lists every command

## Good to know

- Made for WoW: Forever only. It is not built or tested for other versions of the game.
- AuroEngine is required. You can delete the folder of any other module you do not want.
- If another addon already does the same job, the AuroUI module pauses instead of fighting over it.
- Profiles can follow your talent group, and can be shared as a code.
- Settings are in English.
- AuroUI asks your guild and group which AuroUI version they run, so it can tell you when a newer one is out. `/auro version notice` turns that message off. Guild bank sharing is off until you turn it on, and waypoints are only sent when you choose to send them.

## Credits and license

AuroUI is free software under the MIT License. It includes these works under their own licenses, which come with the addon: LibStub, CallbackHandler-1.0, AceDB-3.0 and LibDBIcon-1.0 (Ace3), LibSharedMedia-3.0 (LGPL 2.1), LibDataBroker-1.1, LibDeflate (zlib), eight fonts (SIL Open Font License), and icons from Google Material Symbols and Pictogrammers (Apache License 2.0).

The bull art, the logo included, was made by AuroUI's author with a local generative AI tool.

Source code: [github.com/kenny-gordon/WoW-AuroUI](https://github.com/kenny-gordon/WoW-AuroUI)
