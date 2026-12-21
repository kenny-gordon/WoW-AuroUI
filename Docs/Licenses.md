# Licenses and dependencies

AuroUI's own code is under the MIT License ([LICENSE.txt](../LICENSE.txt)).
Everything bundled with it keeps its own license, and the license file ships
next to it.

## Libraries embedded in AuroEngine

| Library | Used for | License |
| --- | --- | --- |
| LibStub | library versioning | Public domain |
| CallbackHandler-1.0 | engine events | BSD-style (Ace3) |
| AceDB-3.0 | saved settings and profiles | BSD-style (Ace3) |
| LibSharedMedia-3.0 | sharing fonts and bar textures with other addons | LGPL 2.1 |
| LibDataBroker-1.1 | the launcher | Public domain |
| LibDBIcon-1.0 | the minimap button | BSD-style (Ace3) |
| LibDeflate | compressing profile strings | zlib |
| LibAuro (AuroThrottle, AuroComm, AuroCodec, AuroEvents, AuroClient) | addon messages and client helpers | MIT |

Versions and sources are in `AuroEngine/Libs/UPSTREAM.md`. Each library's
folder holds its license.

**LibAuro** is AuroUI's own set of libraries, by the same author and under
the same MIT License. Its home is
[WoW-LibAuro](https://github.com/kenny-gordon/WoW-LibAuro); AuroUI bundles an
unchanged copy of the commit named in `dev/libs.pin`. The communication test harness (`dev/tests/comm-harness.lua`) is
MIT-licensed as well.

## Optional addons AuroUI works with

None of these are bundled.

- **FarstriderLib** and FarstriderLibData: routes for AuroNavigation.
- **BugGrabber/BugSack**: AuroUI's log watches BugGrabber when it is there.
- Addons that use **TomTom**, **ClickCastFrames**, Grid2, oUF, ElvUI or Cell
  frames. See the compatibility notes in the [player guide](UserGuide.md).

## Fonts

Bundled in `AuroEngine/Media/Fonts`, each under the SIL Open Font License
1.1, with its license file beside it: Inter, Lato, Fira Sans, PT Sans Narrow,
Barlow Condensed, Titillium Web, Bebas Neue and Silkscreen. Sources:
<https://github.com/rsms/inter> and <https://github.com/google/fonts>.

## Icons and textures

- `AuroEngine/Media/Icons` and `AuroChat/Media`: Google Material Symbols and
  Pictogrammers Material Design Icons, both Apache License 2.0. See the
  `SOURCES.txt` and `LICENSE.txt` in each folder.
- `AuroEngine/Media/Aurochs` (the bull icon and the Aurochs theme art): made
  from art supplied by AuroUI's author; see the `SOURCES.txt` there. Its
  license is still to be confirmed (experimental branch only).
- `AuroEngine/Media/Textures` (bar textures) and `AuroNavigation/Media` (made
  by `dev/tools/make-nav-media.js`) are AuroUI's own, under its MIT License.

## Target client

AuroUI is written for WoW: Forever. Its handling of restricted ("secret")
values, secure templates and talent groups follows how Forever behaves, and
may not hold on other clients.
