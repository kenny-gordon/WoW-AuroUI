# Embedded libraries

AuroEngine embeds these libraries unmodified. Each keeps its own license file
and copyright notices. Libraries register through LibStub, so when another
addon loads a newer copy, every addon uses the newest one.

| Library | Version | Source | License |
| --- | --- | --- | --- |
| LibStub | as in `LibAuro/LibStub` | LibAuro embed | Public domain |
| CallbackHandler-1.0 | MINOR 8 (`$Id: CallbackHandler-1.0.lua 26 2022-12-12`) | [Ace3](https://github.com/WoWUIDev/Ace3) commit `ac3d1225037e0dc74e025a72342c0f7824aae147`, taken from EverSuit 0.4.1-beta's embed | `CallbackHandler-1.0/LICENSE.txt` |
| AceDB-3.0 | MINOR 40 | [Ace3](https://github.com/WoWUIDev/Ace3) commit `ac3d1225037e0dc74e025a72342c0f7824aae147`, taken from EverSuit 0.4.1-beta's embed | `AceDB-3.0/LICENSE.txt` (Ace3 license) |
| LibSharedMedia-3.0 | MINOR 12000005 | Taken from EverSuit 0.4.1-beta's embed (ran on Forever) | `LibSharedMedia-3.0/LICENSE.txt` (LGPL 2.1) |
| LibDataBroker-1.1 | MINOR 4 | Taken from EverSuit 0.4.1-beta's embed | Public domain (`LibDataBroker-1.1/README.textile`) |
| LibDBIcon-1.0 | MINOR 57 | Taken from EverSuit 0.4.1-beta's embed (the newest copy installed) | `LibDBIcon-1.0/LICENSE.txt` |
| LibDeflate | 1.0.2-release | [LibDeflate](https://github.com/SafeteeWoW/LibDeflate) tag `1.0.2-release` (commit `650e91c8`), unchanged | `LibDeflate/LICENSE.txt` (zlib) |
| LibAuro (AuroThrottle, AuroComm, AuroCodec, AuroEvents, AuroClient) | see `LibAuro` | `WoW-LibAuro` (parked, BuildPlan D8) | `LibAuro/LICENSE.txt` |

EverSuit ran these exact CallbackHandler and AceDB files on WoW: Forever.
LibSharedMedia lists fonts and bar textures across addons; LibDataBroker and
LibDBIcon give the minimap launcher; LibDeflate compresses profile strings.
Only AceDB is taken from Ace3: AuroUI uses its own settings window and layout
editor (BuildPlan D12). Dual spec uses AuroEngine's talent-group service rather
than LibDualSpec, because Forever's two talent groups can report the same
specialization.

To update a library: take the files from the upstream commit unchanged, update
this table, and run every suite in `dev/tests`.
