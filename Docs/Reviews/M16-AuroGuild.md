# M16: AuroGuild (EverGuild review)

This review covers, before porting:

- EverGuild in EverSuit 0.4.1 (`Core.lua`, `Data.lua`, `Sync.lua`, `Window.lua`, about 1,600 lines).
- AuroUI as it stands.

Parity rows: GLD-01 to GLD-05.

The build was asked for directly ("yes build AuroGuild and AuroFishing", 2026-12-19). This reverses the 2026-12-14 postponement. The open points below are decided here rather than asked. Each decision says why, and can be changed.

## EverGuild 0.4.1

| File | What it does |
|---|---|
| `Data.lua` | Reads the bank logs, dates entries from Blizzard's elapsed time, removes overlap with the last read, merges peer records, sums, time buckets, budget |
| `Core.lua` | Scans in the background on bank open, steps through the logs one query at a time, stops if another query interrupts, registers the module |
| `Sync.lua` | Opt-in sharing per guild: a guild announce with a checksum, then the ledger over whispers, members of the guild only |
| `Window.lua` | The dashboard: Overview, Members, Ledger and Items, with filters and a launcher under Blizzard's bank |

### What it records

- **Logs:** the money log and every bank tab you may view, read when the bank opens (after 0.75 s) or by hand.
  - `QueryGuildBankLog` is called one tab at a time, waiting for `GUILDBANKLOG_UPDATE`. There is a 6 s time-out.
  - A query from anyone else (a hook on `QueryGuildBankLog`) stops the scan rather than read someone else's reply.
- **Entries:**
  - Each has kind, player, amount, item, tab and a date range (`earliest`, `stamp`, `latest`), built from Blizzard's years/months/days/hours.
  - Overlap with the previous read of the same tab is found from the tail and skipped. A read with no overlap marks a gap.
- **Limits:** 10,000 entries per guild, oldest trimmed. The balance is the last balance seen.

### What it shows

- **Overview:** balance, gold in, gold out (repairs included), net, the budget, a cash-flow chart (up to 14 buckets) and the top contributors.
- **Members:** everyone in the records. Pick one to scope the view.
- **Ledger:** date, member, action, asset, in, out and source, with filters and search.
- **Items:** per item, deposited, withdrawn and net.
- **Filters:** 7 days, 30 days or everything. Local and shared, or local only. Gold or items.
- **Budget:** a local seven-day advisory limit on gold out. It is advice only and never blocks anything.

### Sharing

- Off by default, per guild. **Auto sync**, or **Sync now** for one hour.
- **Discovery:** an announce on the guild channel (protocol, version, nonce, checksum).
- **Transfer:** request, then the ledger snapshot by whisper, to current guild members only.
- **Merging:** peer records are matched by kind, player, amount, item and tab within overlapping date ranges. Unmatched ones are added as shared. Up to eight reporters are kept per entry.
- **Size:** up to 2 MiB snapshots on EverGuild's own prefix.

## AuroUI

The module is **AuroGuild**, command `guild` (`/auro guild`, shortcut `/aguild`), in the Tools group, off by default.

**Decision 1: everything in the rows.**

- GLD-01: scanning, automatic and by hand.
- GLD-02: the dashboard and its four views.
- GLD-03: the advisory budget.
- GLD-04: opt-in sharing.
- GLD-05: per-guild history up to 10,000 entries, in the module's account-wide store (`store.global`), as AuroAlts keeps its characters.

**Decision 2: sharing through the engine's router (ENG-106).** There is no prefix of its own. Four message types go on the shared `AUROUI` endpoint:

| Type | Route | Carries |
|---|---|---|
| `guildAnnounce` | guild | protocol, nonce, checksum |
| `guildRequest` | whisper | nonce, request ID |
| `guildLedger` | whisper | one page |
| `guildBusy` | whisper | the busy reply |

- **Pages:** the router allows at most 256 KiB a message, so the snapshot goes in pages of at most 200,000 bytes, split at line ends. There are 12 pages at most, about 2.3 MiB, as EverGuild allows. The receiver checks the whole snapshot's checksum before merging anything.
- **Who can talk:** each type's `authorize` accepts only current guild members, and only while sharing is on (the announce is heard from any member).
- **Version notices:** the engine's own (ENG-105) replaces EverGuild's.

**Decision 3: Blizzard's frames.**

- The dashboard is AuroGuild's own window.
- The **Guild ledger** button is AuroGuild's own button, anchored under `GuildBankFrame` once `Blizzard_GuildBankUI` has loaded. Nothing is written on Blizzard's frames.
- The `QueryGuildBankLog` hook is `hooksecurefunc`.

**Decision 4: restricted values.** Every log value goes through `engine.IsSecret`. An unreadable entry stops that read and keeps the previous records, as in EverGuild.

**Decision 5: settings.**

| Section | Setting |
|---|---|
| General | Scan when the bank opens (on); Show the ledger button on the bank (on) |
| Sharing | Notes on what is shared; Auto sync for this guild (per guild, off) |

**Decision 6: commands.**

- `/auro guild`: opens the dashboard.
- `scan`: refreshes from the bank's logs.
- `sync`: a one-hour sharing window.
- `budget <gold>`: sets the budget; `0` turns it off.
- `enable` and `disable`.

**Decision 7: the dashboard.** One window with:

- a toolbar: period, source, gold or items, search, member scope;
- summary cards;
- the four views;
- a footer: scan status, Refresh bank, Sync now and Auto sync.

The chart is drawn with AuroGuild's own textures. Lists use the engine's list, which moves to the engine from AuroAlts so both modules share it.

## Tests

`dev/tests/guild.lua` covers:

- reading logs, including restricted, unreadable and unsupported entries;
- removing overlap and marking gaps;
- scanning on bank open, with the time-out and the interrupting query;
- sums, buckets and the budget;
- merging peer records and the snapshot round trip with pages;
- sharing authorization;
- the window's views and filters;
- commands, repair and turning the module off.
