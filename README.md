# AuroUI

[![Latest release](https://img.shields.io/github/v/release/kenny-gordon/WoW-AuroUI)](https://github.com/kenny-gordon/WoW-AuroUI/releases/latest)
[![Tests](https://github.com/kenny-gordon/WoW-AuroUI/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/kenny-gordon/WoW-AuroUI/actions/workflows/ci.yml)

A modular interface for **WoW: Forever**. AuroUI is a set of addons that
share one engine (AuroEngine). You turn on only the modules you want, and
turn them off again from the same place.

> **Status: early baseline (latest release 0.2.2). Not ready for everyday use.**
> Every module is built and passes AuroUI's offline tests, which run against a
> mocked game client. Only AuroClick and AuroMaps have been checked through
> their full in-game lists so far. AuroUI targets WoW: Forever only.
> Details: [Docs/Status.md](Docs/Status.md).

<img width="1000" height="591" alt="download" src="https://github.com/user-attachments/assets/bfec6cc8-5fe9-4ae7-a752-981cd1de999b" />

## Install

1. Download the zip from the
   [latest release](https://github.com/kenny-gordon/WoW-AuroUI/releases/latest).
2. Unzip it into the game's `Interface\AddOns` folder. `AuroEngine` is
   required; you can delete any other module you don't want.
3. Log in. A welcome window explains where to start. `/auro` opens the
   settings window at any time.

Modules start **off**. Turn them on in the welcome, in the `/auro` window's
Overview, or with `/auro enable <module>` (`/auro enable all` for everything).

## Modules

| Module | What it does | Command |
| --- | --- | --- |
| AuroEngine | Profiles with dual spec, the `/auro` window, the layout editor, look and fonts | `/auro` |
| AuroFrames | Player, target, focus, pet, party, raid, boss and flag carrier frames, cast bars, auras, raid tools | `/auro frames` |
| AuroBars | Blizzard's action buttons on AuroUI's bars, the micro menu, bags, XP and reputation bars | `/auro bars` |
| AuroTips | Flat tooltips with unit, item and ID details | `/auro tips` |
| AuroClick | Click casting on AuroUI's, Blizzard's and other addons' unit frames | `/auro click` |
| AuroMaps | A square, flat minimap with coordinates and a drawer for addon buttons | `/auro maps` |
| AuroPanel | An information bar: zone, friends, guild, gold, durability, time and more | `/auro panel` |
| AuroChat | A flat chat look, links, highlights, short channel names, Alt-click invite, history and a copy box | `/auro chat` |
| AuroBags | All bags in one window with search, tabs, groups, bag roles, upgrade arrows, finished quest marks, sorting, junk selling and your other characters' bags | `/auro bags` |
| AuroPlates | Flat nameplates with threat colors, cast bars, auras and your own colors and sizes for chosen mobs | `/auro plates` |
| AuroMeter | Damage, healing and threat meter over the client's own meter data | `/auro meter` |
| AuroAlts | Gold, items, professions, cooldowns and lockouts across your characters | `/auro alts` |
| AuroFishing | Click the water to cast, with lures, gear swaps, louder splashes and a catch log | `/auro fishing` |
| AuroGuild | A guild-bank ledger with bank contents, rankings, a budget, export, withdrawal warnings and optional sharing | `/auro guild` |
| AuroNavigation | Waypoints with an arrow, map pins and `/way`; works with addons that use TomTom | `/auro nav` |

Most module commands also work on their own as `/a<command>`, for example
`/abags`, unless another addon already uses that name.

## Useful commands

| Command | Does |
| --- | --- |
| `/auro` | Open the settings window |
| `/auro unlock` | Move frames (Escape locks again) |
| `/auro profile` | Switch, copy or create profiles |
| `/auro report` | Build a bug report to copy |
| `/auro bug <what is wrong>` | Note a problem as it happens, with a screenshot |
| `/auro report code` | Build a code of self-checks and errors to paste to a developer |
| `/auro help` | List every command |

## Documentation

- [Player guide](Docs/UserGuide.md): settings, profiles, layouts, appearance,
  bug reports, privacy and compatibility notes.
- [Status](Docs/Status.md): what is confirmed in game and what is not.
- [In-game checks](Docs/InGameChecks.md): the essential checks that count
  toward 1.0, module by module. [More checks](Docs/MoreChecks.md) has every
  detailed one.
- [Test session](Docs/TestSession.md): the most important checks, in one
  sitting.
- [Release test](Docs/ReleaseTest.md): what is new since the last release, to
  check before the next one.
- [Changelog](CHANGELOG.md): what changed in each release.
- [Contributing](CONTRIBUTING.md): set up, run the tests, the rules for changes.
- [Module API](Docs/ModuleAPI.md): how a module plugs into AuroEngine.
- [AuroUI's look](Docs/Brand.md): the default layout, theme and style, and
  where the art goes.
- [Licenses](Docs/Licenses.md): bundled libraries, fonts and icons.

## License

AuroUI is released under the MIT License ([LICENSE.txt](LICENSE.txt)).
Bundled libraries, fonts and icons keep their own licenses; see
[Docs/Licenses.md](Docs/Licenses.md).
