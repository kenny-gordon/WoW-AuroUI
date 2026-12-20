# Contributing to AuroUI

Thanks for helping. This page covers setting up, running the tests, and the
rules that keep AuroUI tidy. For how a module talks to the engine, see
[Docs/ModuleAPI.md](Docs/ModuleAPI.md).

## The rules in short

- **No new modules or engine features before 1.0.** Work goes into making the
  existing modules solid: bug fixes, in-game checks, tests and clearer code.
- **The engine only grows.** Engine API 1 is frozen. Add to it, but never
  change or remove what is there.
- **Every change keeps the tests green.** CI runs them on every pull request.
- **A TODO, FIXME or XXX needs an issue number**, like `-- TODO #42: ...`.
  Lint refuses one without.
- **AuroUI stands on its own.** Its code and docs don't name other UI suites
  as predecessors. Lint checks this as well.
- **Keep the docs short and true.** If you change what a command or setting
  does, update the doc that describes it in the same change.

## What you need

| Tool | Needed for |
| --- | --- |
| git | everything (the tests list files with it) |
| Lua 5.4 | the tests (`LUA=lua`), or the Lua inside the VS Code Lua extension (LuaLS) |
| bash | `dev/tools/run-tests.sh` (Git Bash on Windows) |
| Node.js | only `dev/tools/make-nav-media.js` (it draws AuroNavigation's arrow and pins) |

The test runner looks for Lua in `$LUA`, then the newest LuaLS install in
`~/.vscode/extensions`, then `lua` on PATH. On Ubuntu or Debian,
`sudo apt-get install lua5.4` is enough.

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
| `docs.lua` | The commands, file names and `AuroEngine` names quoted in the docs exist in the code, and the [Status](Docs/Status.md) table matches the in-game checklist |
| `eol.lua` | No file mixes line endings, and every file uses your checkout's ending |
| `release.lua` | Every TOC carries the same version, and the embedded LibAuro matches its pin |
| `platform.lua` | Among others: `AuroEngine/ProbeAPIs.lua` lists the client APIs the code calls (regenerate with `lua dev/tools/api-usage.lua write`) |

**Editing docs can fail the tests.** `docs.lua` reads `README.md`,
`CONTRIBUTING.md` and the guides in `Docs/`. Every `/auro` command, file
name and `AuroEngine` name you quote in backticks must exist in the code.

## Making a change

1. For anything bigger than a small fix, open an issue first and say what you
   want to change and why.
2. Keep a pull request to one subject. Match the style of the file you edit.
3. Add or update a test for the behaviour you changed.
4. If players can see the change, add a line to that module's list in
   [Docs/InGameChecks.md](Docs/InGameChecks.md), so it gets checked in game.
5. Run the tests before you push.

Ticking an in-game check means you saw it work on a live Forever client.
Note the client build (from `/auro probe`) next to the tick.

## Versions and releases

- Every addon's TOC carries the same `## Version`. Development builds end in
  `-dev` (for example `0.2.0-dev`). Releases are plain `X.Y.Z`.
- A module's `version` field is the shape of its saved settings. Bump it, and
  add a `migrate`, only when a released shape changes.
- To release: set every TOC to `X.Y.Z`, commit, then tag `vX.Y.Z` and push the
  tag. The Release workflow runs every suite, checks the versions and the
  LibAuro pin, and publishes an archive that holds only the addon folders.
  `lua dev/tools/release.lua check vX.Y.Z` runs the same checks locally.

## LibAuro

`AuroEngine/Libs/LibAuro` holds AuroUI's own libraries for addon messages and
client helpers (AuroThrottle, AuroComm, AuroCodec, AuroEvents, AuroClient).
They are maintained here, in this repository. `dev/libauro.pin` records their
git tree, so an accidental edit fails the tests. To change them on purpose:

1. Edit the files and keep `MINOR` in each library you change counting up, so
   LibStub loads the newest copy when several addons carry one.
2. Commit, then put the new tree in `dev/libauro.pin`
   (`git rev-parse HEAD:AuroEngine/Libs/LibAuro`) and commit that too. Until
   then, `release.lua` fails on purpose.
3. Run the tests. `comm.lua` covers AuroComm and AuroThrottle end to end;
   `runtime.lua` loads every library with the real TOCs.

The other embedded libraries come from upstream projects, unchanged; they are
listed in `AuroEngine/Libs/UPSTREAM.md`.
