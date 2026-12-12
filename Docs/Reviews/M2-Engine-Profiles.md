# Review: engine profiles, character profiles and dual spec (M2a)

The first review under [BuildPlan.md](../BuildPlan.md#reviews-before-building).
It compares EverSuit's EverCore with the addons people already use for the same
job, then decides what AuroEngine keeps, fixes, drops and adds.

## Requirement

AuroUI must work on WoW: Forever and handle:

- **character profiles:** each character can have its own settings or share
  one;
- **dual spec:** each talent group can use its own profile, switching
  automatically.

## Forever facts that matter

- Forever has **dual spec**: two talent groups, bought from a class trainer
  at level 40. Talent and spec changes happen at a class trainer.
- EverCore found that Forever exposes the modern specialization API **alongside**
  two independent talent groups. Both groups can report the same modern
  specialization, so the talent-group index (`GetActiveTalentGroup`,
  `GetNumTalentGroups`) is the reliable key. The modern spec ID is only a
  fallback.
- Talent data can arrive after login. A missing value must never be read as
  "dual spec turned off".
- Forever may use **regionally unique character names**
  (`RegionalUniqueNamesEnabled`). EverCore then keys characters by the AceDB
  character key and otherwise by "Name-Realm". AuroEngine has to do the same.
  The earlier plan note that the realm was "missing" from AuroEngine's key is
  only a bug when names are not regionally unique.
- There is a reported Forever bug where buying dual spec clears some action
  bars. It doesn't affect profiles, but AuroBars (M7) must not make it worse.

## How others do it

| Addon or library | Character profiles | Dual spec | Applying a change |
| --- | --- | --- | --- |
| **EverSuit (EverCore)** | AceDB. All characters start on the shared "Default". Per-character assignment, plus character-only and account-wide stores. | Optional per-character map from talent group (or spec) to profile. Unmapped groups use the profile chosen before the map was turned on. | **Always needs /reload.** A spec change prints "Type /reload to apply". Changes are refused in combat or while a reload is pending. |
| **AceDB-3.0** (used by ElvUI, Bartender4 and most large addons) | Built-in profiles, either one shared default or one per character. Also char, realm, class and global stores. | None by itself. | Live. It fires `OnProfileChanged`, `OnProfileCopied` and `OnProfileReset`, and each addon re-reads its settings. |
| **LibDualSpec-1.0** (an add-on to AceDB) | — | Off by default. You make the profiles, turn it on, and pick a profile per spec. | Switches the AceDB profile **live** when the spec changes. Addons must handle "online" profile switching. |
| **ElvUI, Bartender4** | AceDB profiles, plus profile export and import strings (ElvUI). | LibDualSpec. | Live for most settings. A few need a reload (ElvUI says when). |

[LibDualSpec-1.0](https://www.curseforge.com/wow/addons/libdualspec-1-0) ·
[API reference](https://github-wiki-see.page/m/AdiAddons/LibDualSpec-1.0/wiki/API-Reference) ·
[Forever dual spec](https://allthings.how/wow-forever-dual-spec/) ·
[Forever dual spec action-bar bug](https://kami-labs.fr/en/wow-forever/double-spe-wow-forever-bug-barres-action/)

## The main lesson

EverSuit's data model was right. Its weak spot was that **every profile change
needed a reload**. That includes switching spec, so a healer swapping to their
damage spec at a dungeon entrance had to /reload. Players used to Bartender4 or
ElvUI expect the switch to just happen. That's the polish AuroUI should add.

## Storage library

The engine moves to **AceDB-3.0** for saved data (BuildPlan D10). AceDB saves
only what the user changed, so improved defaults reach existing users. It also
provides profile copy, reset and delete and live change notifications.
LibDualSpec is **not** used: it keys on specialization, and Forever's two talent
groups can report the same one. EverCore's talent-group service drives AceDB's
live profile switch instead.

## Decisions

### Keep from EverSuit

- **Key characters the same way.** Use "Name-Realm", or the regional key when
  names are regionally unique.
- **Use the talent group as the dual-spec key.** It is stored per character
  as `talent:1` or `talent:2`. A `spec:<id>` key is used only on clients without
  talent groups.
- **Remember the profile from before dual spec was turned on.** Unmapped groups
  use it, and turning dual spec off restores it.
- **Treat missing talent data as "not yet".** Keep the current profile, retry
  on talent events and world entry, and never clear a saved preference.
- **Keep the safety rules from EverSuit.**
  - Profile changes are refused in combat.
  - When a deleted profile is still assigned to a character or spec, the user
    must choose a replacement.
  - Profile names are validated.
- **Add character and account stores.** Alongside the profile, keep a
  character-only store (dual-spec map, per-character data) and an account-wide
  store (ENG-29).

### Fix

- **Switch profiles live.**
  - The engine switches profiles while you play and fires `ProfileChanged`.
  - Each module gets an `onProfile(db)` hook. In it, the module re-reads its
    settings and re-applies them; protected parts go through `WhenSafe`.
  - A module without the hook is marked "applies after reload". The footer
    (M3) then offers **Reload UI**, but only for that module.
  - A spec change during combat waits until combat ends, then switches.
- **Copy and reset apply live too,** through the same hook.

### Drop

- EverSuit's "pending reload" lock on all profile editing. With live
  switching it is only needed for modules without the hook, and only for
  them.

### Add

- **New characters use the shared "Default" profile** (your decision,
  2026-12-12; BuildPlan D11). The Profiles page offers "Use a profile just
  for this character" in one click.
- **Clear feedback:** one chat line when the spec switches the profile ("Holy:
  using profile Healer"), and nothing when the profile doesn't change.
- **Profile export and import strings** (EverSuit's `ProfileShare`, a common
  ElvUI feature). These come in M3 with the Profiles page, not M2a.

## Effect on the M2a scope

These are added to M2a in BuildPlan.md:

- character, account and profile stores (ENG-29);
- the specialization service and event (ENG-28);
- dual-spec assignment (ENG-27);
- the live profile switch contract (`onProfile`) and the AuroFrames and
  AuroBars adoption of it.

The character-key fix follows the regional rule above.

## Outcome (M2a built)

Built as decided above, with these notes from the polish review:

- **Right out of the box:** new characters start on Default. A module's
  defaults are not saved, so later default improvements reach existing
  profiles.
- **Never the cause of an error:** saved data AuroUI cannot read is left
  untouched. AuroUI then does not start, and says why in one line. A bad saved
  value stops only its module, with a reset command.
- **Few reloads:** profile switch, copy, reset, module reset and dual spec all
  apply live. A module without `onProfile` makes a switch wait for a reload,
  and says so.
- **Explains itself:** one chat line per dual-spec switch, one warning for a
  missing mapped profile, and `/auro db` for persistence status.
- **Still open:** the full Profiles page with export and import strings, and
  the text input type for profile names, come in M3. The Overview keeps its
  name box until then.
