# Embedded libraries

AuroEngine embeds these libraries unmodified. Each keeps its own license file
and copyright notices. Libraries register through LibStub, so when another
addon loads a newer copy, every addon uses the newest one.

| Library | Version | Source | License |
| --- | --- | --- | --- |
| LibStub | as in `LibAuro/LibStub` | LibAuro embed | Public domain |
| CallbackHandler-1.0 | MINOR 8 (`$Id: CallbackHandler-1.0.lua 26 2022-12-12`) | [Ace3](https://github.com/WoWUIDev/Ace3) commit `ac3d1225037e0dc74e025a72342c0f7824aae147`, taken from EverSuit 0.4.1-beta's embed | `CallbackHandler-1.0/LICENSE.txt` |
| AceDB-3.0 | MINOR 40 | [Ace3](https://github.com/WoWUIDev/Ace3) commit `ac3d1225037e0dc74e025a72342c0f7824aae147`, taken from EverSuit 0.4.1-beta's embed | `AceDB-3.0/LICENSE.txt` (Ace3 license) |
| LibAuro (AuroThrottle, AuroComm, AuroCodec, AuroEvents, AuroClient) | see `LibAuro` | `WoW-LibAuro` (parked, BuildPlan D8) | `LibAuro/LICENSE.txt` |

EverSuit ran these exact CallbackHandler and AceDB files on WoW: Forever.
Only AceDB is taken from Ace3: AuroUI uses its own settings window and layout
editor (BuildPlan D12). Dual spec uses AuroEngine's talent-group service rather
than LibDualSpec, because Forever's two talent groups can report the same
specialization.

To update a library: take the files from the upstream commit unchanged, update
this table, and run every suite in `dev/tests`.
