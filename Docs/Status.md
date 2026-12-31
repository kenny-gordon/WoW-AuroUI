# Status

The latest release is **0.2.1**, an early baseline. The `main` branch is
**0.3.0-dev**. [CHANGELOG.md](../CHANGELOG.md) lists what each release
changed. AuroUI is built for **WoW: Forever** (client 1.60, interface
16001) and is not ready for everyday use.

## What this means

- **Built and tested offline.** Every module is built and passes AuroUI's
  offline tests. Those tests run the real addon code against a mocked game
  client that copies Forever's combat lockdown and restricted values. They
  catch a lot, but a mock is not the game.
- **Mostly unconfirmed in game.** Only AuroClick and AuroMaps are close
  to confirmed. 0.2.0 builds were played for a week, dungeons included, and
  AuroUI's log shows no errors of its own after 22 December. A log can't see
  how things look, so most checks are still open. Expect bugs.
- **Forever only.** AuroUI assumes Forever's restricted values, secure
  templates and two talent groups. It is not built or tested for Retail,
  Classic Era or other clients.
- **No new modules before 1.0.** Work until then goes into making the
  existing modules solid, and a module gets no new features until its
  in-game checks are ticked. See [CONTRIBUTING.md](../CONTRIBUTING.md).

## What 1.0 means

AuroUI 1.0 is out when every **core** module is confirmed in game. Core
modules are the ones you see all the time. The **extras** ship as they
are, labelled as extras, and get their turn after 1.0. AuroMeter stays a
basic extra: Forever gives addons no combat log, so it can't do everything
a damage meter usually does.

## In-game validation

The essential checks live in [InGameChecks.md](InGameChecks.md); only
those count here. [MoreChecks.md](MoreChecks.md) keeps every detailed check
for a deeper pass. A box is ticked only after it has been seen working on a
live Forever client, with the client build from `/auro probe` beside it.
Lines marked "accepted" are the exception: the maintainer accepted them from
everyday play, without a test session (26 of them, on 31 December 2026).

| Module | Checks confirmed in game | State |
| --- | --- | --- |
| AuroEngine and suite-wide | 23 of 30 | Core, unconfirmed |
| AuroFrames | 12 of 25 | Core, unconfirmed |
| AuroBars | 9 of 13 | Core, unconfirmed |
| AuroTips | 3 of 8 | Core, unconfirmed |
| AuroClick | 16 of 18 | Core, two new checks pending |
| AuroMaps | 15 of 19 | Core, header strip checks pending |
| AuroPanel | 1 of 12 | Core, unconfirmed |
| AuroChat | 1 of 11 | Core, unconfirmed |
| AuroBags | 1 of 12 | Core, unconfirmed |
| AuroPlates | 1 of 11 | Core, unconfirmed |
| AuroNavigation | 0 of 5 | Extra |
| AuroAlts | 1 of 5 | Extra |
| AuroGuild | 0 of 4 | Extra |
| AuroFishing | 0 of 4 | Extra |
| AuroMeter | 0 of 3 | Extra, basic |

`dev/tests/docs.lua` recounts these from InGameChecks.md, so the table can't
drift.

## Not planned before 1.0

- New modules or engine features.
- New features in the extras, or in a core module whose checks aren't
  ticked yet.
- Polish for the Blizzard Classic and Modern layouts beyond keeping them
  working.
- Support for clients other than WoW: Forever.
- A shared profile format with other UI suites. AuroUI reads only its own
  `!AURO1!` profile strings.
