# Embedded libraries

AuroEngine embeds these libraries unmodified. Each keeps its own license file
and copyright notices. Libraries register through LibStub, so when another
addon loads a newer copy, every addon uses the newest one.

| Library | Version | Source | License |
| --- | --- | --- | --- |
| LibStub | as in `LibAuro/LibStub` | LibAuro embed | Public domain |
| CallbackHandler-1.0 | MINOR 8 (`$Id: CallbackHandler-1.0.lua 26 2022-12-12`) | [Ace3](https://github.com/WoWUIDev/Ace3) commit `ac3d1225037e0dc74e025a72342c0f7824aae147` | `CallbackHandler-1.0/LICENSE.txt` |
| AceDB-3.0 | MINOR 40 | [Ace3](https://github.com/WoWUIDev/Ace3) commit `ac3d1225037e0dc74e025a72342c0f7824aae147` | `AceDB-3.0/LICENSE.txt` (Ace3 license) |
| LibSharedMedia-3.0 | MINOR 12000005 | Embedded copy, unchanged (runs on Forever); upstream commit not recorded | `LibSharedMedia-3.0/LICENSE.txt` (LGPL 2.1) |
| LibDataBroker-1.1 | MINOR 4 | Embedded copy, unchanged; upstream commit not recorded | Public domain (`LibDataBroker-1.1/README.textile`) |
| LibDBIcon-1.0 | MINOR 57 | Embedded copy, unchanged; upstream commit not recorded | `LibDBIcon-1.0/LICENSE.txt` |
| LibDeflate | 1.0.2-release | [LibDeflate](https://github.com/SafeteeWoW/LibDeflate) tag `1.0.2-release` (commit `650e91c8`), unchanged | `LibDeflate/LICENSE.txt` (zlib) |
| LibAuro (AuroThrottle, AuroComm, AuroCodec, AuroEvents, AuroClient) | see `LibAuro` | [WoW-LibAuro](https://github.com/kenny-gordon/WoW-LibAuro), the commit named in `dev/libs.pin` | `LibAuro/LICENSE.txt` |

These exact CallbackHandler and AceDB files run on WoW: Forever.
LibSharedMedia lists fonts and bar textures across addons; LibDataBroker and
LibDBIcon give the minimap launcher; LibDeflate compresses profile strings.
Only AceDB is taken from Ace3: AuroUI uses its own settings window and layout
editor. Dual spec uses AuroEngine's talent-group service rather
than LibDualSpec, because Forever's two talent groups can report the same
specialization.

Every folder here is pinned by its git tree in `dev/libs.pin`, so an
accidental edit fails the tests. To update a library: take the files from the
upstream commit unchanged, update this table, commit, run
`lua dev/tools/libs.lua pin`, commit the pin, and run every suite in
`dev/tests`. LibAuro is updated with `lua dev/tools/libs.lua update` instead
(see CONTRIBUTING.md).
