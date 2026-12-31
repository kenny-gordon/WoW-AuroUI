# Contributing to AuroUI

Thanks for helping. This page covers setting up, running the tests, and the
rules that keep AuroUI tidy. For how a module talks to the engine, see
[Docs/ModuleAPI.md](Docs/ModuleAPI.md).

## The rules in short

- **No new modules or engine features before 1.0.** Work goes into making the
  existing modules solid: bug fixes, in-game checks, tests and clearer code.
- **Checks before features.** A module gets new features only once its
  lines in [Docs/InGameChecks.md](Docs/InGameChecks.md) are ticked. Until
  then it gets fixes. The extras (Navigation, Alts, Guild, Fishing, Meter)
  get new features only after 1.0. See [Docs/Status.md](Docs/Status.md).
- **The engine only grows.** Engine API 1 is frozen. Add to it, but never
  change or remove what is there.
- **Every change keeps the tests green.** CI runs them on every pull request.
- **A TODO, FIXME or XXX needs an issue number**, like `-- TODO #42: ...`.
  Lint refuses one without.
- **AuroUI stands on its own.** Its code and docs don't name other UI suites
  as predecessors. Lint checks this as well.
- **A module with its own window opens it from its settings page.** Its first
  quick action is "Open window" (or "Open bags" and the like); see `controls`
  in [Docs/ModuleAPI.md](Docs/ModuleAPI.md). Something always on screen gets a
  Show/Hide button or none.
- **Keep to AuroUI's look.** [Docs/Brand.md](Docs/Brand.md) sets the default
  layout, theme and style and where the art goes. Colours come from the
  skin's roles, and tool windows use `UI.TitleBar`. A test pins the defaults.
- **Keep the docs short and true.** If you change what a command or setting
  does, update the doc that describes it in the same change.

## What you need

| Tool | Needed for |
| --- | --- |
| git | everything (the tests list files with it) |
| Lua 5.1 or 5.4 | the tests (`LUA=lua`), or the Lua inside the VS Code Lua extension (LuaLS). The game runs Lua 5.1; CI runs the tests on both |
| bash | `dev/tools/run-tests.sh` (Git Bash on Windows) |
| Node.js | only `dev/tools/make-nav-media.js` (it draws AuroNavigation's arrow and pins) |

The test runner looks for Lua in `$LUA`, then the newest LuaLS install in
`~/.vscode/extensions`, then `lua` on PATH. On Ubuntu or Debian,
`sudo apt-get install lua5.1 lua5.4` is enough.

## Trying it in game

Link (or copy) each `Auro*` folder into the game's `Interface\AddOns`
folder. On Windows, a junction keeps the game in step with your checkout:

```
mklink /J "C:\path\to\WoW\Interface\AddOns\AuroEngine" "C:\path\to\WoW-AuroUI\AuroEngine"
```

Then `/reload` in game after each change. Turn on BugSack (or
`/console scriptErrors 1`) to see errors.

## Running the tests

From the repository root:

```
LUA=lua bash dev/tools/run-tests.sh        # every suite; -v prints their output
lua dev/tests/bags.lua                     # one suite
lua dev/tests/runtime.lua bags             # the module contract for one module
```

The runner picks up every file in `dev/tests`, so a new suite needs no list
update. The tests run the real addon code against a mocked Forever client
(`dev/tests/support`), including combat lockdown and restricted values.

Some suites guard the repository itself:

| Suite | Checks |
| --- | --- |
| `runtime.lua` | Every module starts alone and together, turns on and off in and out of combat, follows profile switches and leaks no globals |
| `lint.lua` | Every file compiles; no stray globals; restricted values only through `AuroEngine.IsSecret`; no Blizzard templates in the engine; TODOs carry an issue; no predecessor names |
| `docs.lua` | The commands, file names and `AuroEngine` names quoted in the docs exist in the code, the [Status](Docs/Status.md) table matches the in-game checklist, and the changelog's versions match the TOCs, README and Status |
| `client-api.lua` | Every game event, `C_` function and frame method in the code exists on the real Forever client (`dev/client-api.txt`, from Blizzard's own code). The mocked client accepts any method name, so this catches misspelled and retail-only ones. `dev/tools/client-api.lua` says how to refresh the list after a client patch |
| `eol.lua` | No file mixes line endings, and every file uses your checkout's ending |
| `release.lua` | Every TOC carries the same version, every bundled library matches its pin in `dev/libs.pin`, and release notes come from the changelog |
| `platform.lua` | Among others: `AuroEngine/ProbeAPIs.lua` lists the client APIs the code calls (regenerate with `lua dev/tools/api-usage.lua write`) |

**Editing docs can fail the tests.** `docs.lua` reads `README.md`,
`CONTRIBUTING.md`, `CHANGELOG.md` and the guides in `Docs/`. Every `/auro` command, file
name and `AuroEngine` name you quote in backticks must exist in the code.

## Reading a player's report

`lua dev/tools/report.lua code.txt` reads a report code. On your own computer
nothing needs copying: log out or `/reload`, then point it at the saved file.

```
lua dev/tools/report.lua --saved "WTF/Account/NAME/SavedVariables/AuroEngine.lua"
```

It lists the player's `/auro bug` notes first, then what is failing now, what
failed before, and the errors. When a bug got past the tests and the
self-checks, add the check that would have caught it along with the fix.

## Making a change

1. For anything bigger than a small fix, open an issue first and say what you
   want to change and why.
2. Keep a pull request to one subject. Match the style of the file you edit.
3. Add or update a test for the behaviour you changed.
4. If players can see the change, add a check to that module's section in
   [Docs/MoreChecks.md](Docs/MoreChecks.md), so it gets checked in game,
   and a plain line to the top section of [CHANGELOG.md](CHANGELOG.md). A
   check goes into [Docs/InGameChecks.md](Docs/InGameChecks.md), the
   essential list, only when a player would notice at once if it broke.
   Keep that list near 150 core checks: when one goes in, see if another
   can come out.
5. Run the tests before you push.

Ticking an in-game check means you saw it work on a live Forever client.
Note the client build (from `/auro probe`) next to the tick.

## Versions and releases

- Every addon's TOC carries the same `## Version`. Development builds end in
  `-dev` (for example `0.2.0-dev`). Releases are plain `X.Y.Z`.
- A module's `version` field is the shape of its saved settings. Bump it, and
  add a `migrate`, only when a released shape changes.
- Before a release, play through [Docs/ReleaseTest.md](Docs/ReleaseTest.md),
  which covers what is new since the last one.
- To release: set every TOC to `X.Y.Z`, replace `(unreleased)` in
  CHANGELOG.md with the date, and point the README and Status page at the
  new release. Commit, then tag `vX.Y.Z` and push the tag. The Release
  workflow runs every suite, checks the versions and the LibAuro pin, and
  publishes an archive that holds only the addon folders, with that
  changelog section as its notes. `lua dev/tools/release.lua check vX.Y.Z`
  runs the same checks locally.
- The workflow then sends the same zip and notes to CurseForge, and adds the
  line `CurseForge file: <number>` to the GitHub release notes. A release
  with that line is never sent again. This needs the repository secret
  `CF_API_TOKEN` and the variable `CF_PROJECT_ID`; without them it only
  warns. The texts for the CurseForge page are in `dev/curseforge/page.md`.
- After a release, start the next `-dev` version with a new
  `## X.Y.Z (unreleased)` section, and rewrite ReleaseTest.md as the new
  features land.

## LibAuro

`AuroEngine/Libs/LibAuro` holds AuroUI's own libraries for addon messages and
client helpers (AuroThrottle, AuroComm, AuroCodec, AuroEvents, AuroClient).
Their home is [WoW-LibAuro](https://github.com/kenny-gordon/WoW-LibAuro),
where other addons get them too. AuroUI embeds an unchanged copy of one
WoW-LibAuro commit, named in `dev/libs.pin`. CI checks that the copy is
exactly that commit's code and runs LibAuro's own tests.

To change LibAuro:

1. Make the change in WoW-LibAuro, with its tests, and merge it there.
2. In AuroUI, copy it in from your WoW-LibAuro clone:
   `lua dev/tools/libs.lua update ../WoW-LibAuro`
3. Commit, then run `lua dev/tools/libs.lua pin` and commit the pin.
4. Run the tests, and `lua dev/tools/libs.lua libauro ../WoW-LibAuro` for
   the same check CI runs.

## Other bundled libraries

They come from upstream projects, unchanged, and are listed in
`AuroEngine/Libs/UPSTREAM.md`. `dev/libs.pin` pins every folder in
`AuroEngine/Libs`, so an accidental edit fails the tests. To update one, take
the upstream files unchanged, update UPSTREAM.md, commit, then run
`lua dev/tools/libs.lua pin` and commit the pin.
