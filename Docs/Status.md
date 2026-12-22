# Status

The latest release is **0.1.2**, an early baseline. The `main` branch is
**0.2.0-dev**. [CHANGELOG.md](../CHANGELOG.md) lists what each release
changed. AuroUI is built for **WoW: Forever** (client 1.60, interface
16001) and is not ready for everyday use.

## What this means

- **Built and tested offline.** Every module is built and passes AuroUI's
  offline tests. Those tests run the real addon code against a mocked game
  client that copies Forever's combat lockdown and restricted values. They
  catch a lot, but a mock is not the game.
- **Mostly unconfirmed in game.** Only AuroClick and AuroMaps have been
  checked through their full in-game list (AuroMaps' new header strip still
  waits for its check). Everything else has had at most a spot check.
  Expect bugs.
- **Forever only.** AuroUI assumes Forever's restricted values, secure
  templates and two talent groups. It is not built or tested for Retail,
  Classic Era or other clients.
- **No new modules before 1.0.** Work until then goes into making the
  existing modules solid. See [CONTRIBUTING.md](../CONTRIBUTING.md).

## In-game validation

Each module's checklist lives in [InGameChecks.md](InGameChecks.md). A box
is ticked only after it has been seen working on a live Forever client. The
client build was not recorded for the existing ticks. From now on, note the
build from `/auro probe` beside a tick.

| Module | Checks confirmed in game | State |
| --- | --- | --- |
| AuroEngine and suite-wide | 12 of 188 | Unconfirmed |
| AuroFrames | 4 of 117 | Unconfirmed |
| AuroBars | 2 of 49 | Unconfirmed |
| AuroTips | 3 of 14 | Unconfirmed |
| AuroClick | 16 of 16 | Confirmed |
| AuroMaps | 20 of 23 | New header strip checks pending |
| AuroPanel | 1 of 20 | Unconfirmed |
| AuroChat | 1 of 21 | Unconfirmed |
| AuroBags | 1 of 27 | Unconfirmed |
| AuroPlates | 1 of 25 | Unconfirmed |
| AuroMeter | 0 of 13 | Unconfirmed |
| AuroAlts | 1 of 16 | Unconfirmed |
| AuroGuild | 0 of 14 | Unconfirmed |
| AuroFishing | 0 of 12 | Unconfirmed |
| AuroNavigation | 0 of 19 | Unconfirmed |

`dev/tests/docs.lua` recounts these from InGameChecks.md, so the table can't
drift.

## Not planned before 1.0

- New modules or engine features.
- Support for clients other than WoW: Forever.
- A shared profile format with other UI suites. AuroUI reads only its own
  `!AURO1!` profile strings.
