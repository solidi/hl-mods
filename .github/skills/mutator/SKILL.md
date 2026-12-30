---
name: mutator
description: >-
  Add, change or remove a Cold Ice Remastered mutator, either a full (timed,
  MUTATOR_*) mutator or an instant (one-shot, instant_mutator_e) mutator,
  including ID renumbering, game mode filter review, localization, operator
  docs, context docs and build validation.
---

# Mutator skill

The step-by-step procedure for mutator work. The reasons behind each step live
in [workspace/ai/mutator_system.md](../../../workspace/ai/mutator_system.md)
(called "the reference" below, sections given as §n). Read the reference
section a step points to only when that step needs a decision.

## When to use

- "Add a mutator / instant mutator called X that does Y."
- Change what an existing mutator does, rename it, move it between full and
  instant, or remove it.
- Not for: game modes (see the `workspace/ai/<mode>_gamerules.md` docs),
  voting UI, or new weapons (see `workspace/ai/weapons.md`), unless a mutator
  needs them.

## Step 0: decide the kind

| Kind | Pick when | Identity |
| --- | --- | --- |
| **Instant** | The effect happens once, at the moment it fires (spawn, give, freeze, explode). | `instant_mutator_e` index in `dlls/gamerules.cpp`. No HUD icon, no vote slot, no `MutatorAllowed`. |
| **Full** | The effect lasts while the mutator is active and ends when it expires. | `MUTATOR_*` ID in `common/const.h`, name in `g_szMutators[]`, HUD icon, vote slot, `MutatorAllowed` filters. |

If the request is ambiguous about duration, ask.

Paths below are relative to `workspace/`. `src/` (Cold Ice Remastered) is a
git submodule: code goes there, docs and `redist*/` stay in the parent repo.

## Procedure A: instant mutator

1. **Name and index.** Pick the operator-facing name (lowercase, usually the
   chat word). Sort it ASCII (ordinal) among the trailing `// name` comments
   of `instant_mutator_e` (`+` and digits before letters, a space before any
   letter). Its index is its position; every later index shifts by one. Never
   append at the end. Write down the old -> new map (example: 0..11 same,
   12..14 +1, 15..42 +2). Reference §3.3.
2. **Code** (`src/dlls/gamerules.cpp`):
   - Add a `static void Instant<Name>(void)` above `instant_mutator_e`, next
     to the other `Instant*` helpers.
   - Targets: loop `1..gpGlobals->maxClients` with `IsInstantTarget(pl)`
     (alive, not spectator/observer, connected; bots included).
   - Insert `INSTANT_<NAME> = n, // name` in the enum and renumber every later
     line (a script that rewrites the enum block from the sorted comments is
     safest). Add the `case` at the same position in the `AddInstantMutator`
     switch.
   - Chat: `UTIL_ClientPrintAll(HUD_PRINTTALK, "#CI_Mut_<Name>")`; refusal:
     `UTIL_ClientPrintAll(HUD_PRINTTALK, "#CI_Mut_NothingAllowedHere", "<Name>")`.
     Never a raw English literal.
   - Anything handed out or spawned must be precached on every map
     (`W_Precache` in `src/dlls/weapons.cpp`). Spawned entities that outlive
     the instant need a tag and a sweep in
     `CHalfLifeMultiplay::RemoveAndFillItems` (`multiplay_gamerules.cpp`).
     Runes go through `CWorldRunes::GiveRune`. Reference §10 "Giving things at
     runtime" and "Spawning monsters at runtime".
3. **Mode gates inside the instant** (instants have no `MutatorAllowed`):
   reuse a proxy (`InstantWeaponsAllowed()` = `MutatorAllowed("randomweapon")`
   for anything that grants or drops weapons; `MutatorAllowed("chumxplode")`
   style for related full mutators), per-player rules (`CanHaveNamedItem`,
   `CanHavePlayerAmmo`, `IsAllowedToDropWeapon`, `AllowRuneSpawn`,
   `CanIceFreeze`, `FPlayerCanTakeDamage`), explicit `IsPropHunt()` /
   `IsShidden()` / ... checks when the effect would reveal hidden players, and
   `FAllowMonsters()` for monsters. Decide before applying anything, so a
   refusal changes nothing. Then do the mode review in Procedure C step 1.
4. **Operator lists, renumbered in the same change** (all in index order):
   - `redist/server_commands.txt`: the `sv_addinstantmutator` list (add a
     `"n" - name: description` line) and the `"allguns" (n)` note under
     `sv_instantmutators`.
   - `redist/settings.scr`: the `sv_addinstantmutator` LIST.
   - `redist/readme.txt`: every `[index]` in the current version's
     "New Instant Mutators" list, plus the new entry.
   - The `server_commands.txt` copies in `redist_ru/`, `redist_de/` and
     `redist_es/`: the same renumbering and the new line, description
     translated, name before the colon in English.
5. Continue with Procedure C.

## Procedure B: full mutator

1. **ID.** Insert the name alphabetically; its ID is its position. Renumber
   every later `MUTATOR_*` in lockstep in all of these (reference §9 steps 1-5,
   §10 "Symmetric IDs"):
   - `src/common/const.h` and `grave-bot-src/common/const.h` (the bot copy is a
     separate project; drift is silent),
   - `g_szMutators[]` (`src/dlls/gamerules.cpp`) and `sMutators[]`
     (`src/cl_dll/vgui_TeamFortressViewport.cpp`, `{ "name", "description" }`;
     the description is the English fallback for the `CI_MD_<name>` titles
     entry that every titles.txt needs, see the Localization step),
   - `MAX_MUTATORS` (`src/dlls/gamerules.h`) and `MAX_MUTATORS_CL`
     (`src/common/const.h`) if the last mutator changed,
   - `redist/settings.scr` `sv_addmutator` LIST values.
2. **Name check.** `MutatorAllowed` filters use `strstr`: the new name must
   not contain a blocked name and must not be contained in another name.
3. **HUD icon.** Add the sprite alias to `sprites/hud.txt` (reusing an
   existing icon rect is normal) and update the declaration count on its
   first line.
4. **Effect.** Wire it per reference §9 step 7: client-only effects via
   `MutatorEnabled` in the client file and the three stop paths
   (`CHudStatusIcons::Draw` expiry, the `254` clear-all branch of
   `MsgFunc_AddMut`, `MsgFunc_InitHUD`); server effects via `MutatorEnabled`
   in hot paths; world cvars in `EnvMutators` with the "current value ==
   mutator value" fence; weapon grants in `GiveMutators`. A new source file
   goes in `.vcxproj`, `.vcxproj.filters` and the Linux makefile.
5. **Filters.** Add `MutatorAllowed` blocks where Procedure C step 1 says so,
   using
   `if (strstr(mutator, g_szMutators[MUTATOR_X - 1]) || atoi(mutator) == MUTATOR_X) return FALSE;`
   before the chain to the base, with a one-line reason.
6. **Operator lists.** `redist/server_commands.txt` (`sv_addmutator`
   bullets, alphabetical) and the same line, description translated, in the
   `redist_ru/`, `redist_de/` and `redist_es/` copies; `redist/readme.txt`
   (current version's "New Mutators").
7. **Bot.** If grave_bot checks a renumbered ID, note "rebuild the bot DLL".
8. Continue with Procedure C.

## Procedure C: common to every add or change

1. **Mode filter review (mandatory).** Go through every row of the reference
   §3.4 matrix: base `CHalfLifeMultiplay::MutatorAllowed` (including the
   Snowball block), single-player `CHalfLifeRules`, every override in
   `src/dlls/*_gamerules.cpp` (Busters, Chilldemic, CtC, CtF, Gun Game,
   Instagib, KtS, Loot, Prop Hunt, Shidden), and the modes without one (FFA,
   Teamplay, Arena, LMS, Cold Skull, Cold Spot, Horde, JvS, Snowball). For each,
   ask: does it break loadout/progression (Gun Game, Instagib, Loot, Busters,
   Snowball), hidden players (Prop Hunt props, Shidden dealters), round or
   elimination flow, objectives (CtC, CtF, KtS, Cold Spot, Cold Skull), or
   shared `pev` fields the mode owns? Record the outcome as a
   **Mode filters** line in the mutator's own reference section, dated, even
   when the answer is "allowed everywhere".
2. **Localization** (the `localization` skill has the full procedure).
   A new full mutator also needs `CI_MD_<name>` (its vote-panel subtitle, one
   line of 55 letters or fewer, about as long as English) in all four
   titles.txt files; a renamed one renames the entry.
   Every new `#CI_*` token goes in `redist/titles.txt` and in every overlay
   (`redist_ru/`, `redist_de/`, `redist_es/titles.txt`) with the same `%s`
   count and order (UTF-8 without BOM; only ASCII plus the overlay's letters,
   no «», —; at most 180 bytes). Numbers are sent with `UTIL_dtos1..4`. Client
   text follows `workspace/ai/localization.md` §2.3.
3. **Context docs** (`workspace/ai/mutator_system.md`):
   - a new "## 0. Recent delta (<date>)" entry at the top (rename the previous
     one to an "Earlier delta") with the old -> new map,
   - instants: the §3.3 index list, the §2 cvar table range (`0..<last>`),
     every other index quoted in §3.3.x, §5.3 and `workspace/ai/vgui_system.md`;
     full: the §8 catalogue row,
   - its own section (`### 3.3.x` for instants, `### 3.n` for full) with
     behaviour, gates and the Mode filters line,
   - §3.4 matrix and the mode spoke doc when a block was added; §9 step 6
     "regression pass" list; §10 when a new invariant was learned,
   - any other `workspace/ai/*.md` that describes code you touched.
4. **Validate** (from `workspace/`):
   - Server: `& "<MSBuild.exe>" src\projects\vs2019\hldll.sln /p:Configuration=Release /m /v:minimal`
     (find MSBuild with `vswhere -latest -find MSBuild\**\Bin\MSBuild.exe`; do
     not pass `/p:Platform=Win32`). Client: `hl_cdll.sln` the same way when
     client code or `const.h` changed; bot: `grave-bot-src\dlls\grave_bot.sln`
     when its `const.h` changed. `Build-Windows.ps1` builds all three.
   - Localization (from `workspace/`; see the `localization` skill):
     `$root = $PWD.Path; Import-Module .\powershell\Test-Localization.psm1 -Force -DisableNameChecking; foreach ($l in 'ru:russian','de:german','es:spanish') { $c, $n = $l -split ':'; Test-Localization "$root\redist" "$root\redist_$c" ice_v1_3 "$root\src" $n }`
     must print "<Language> localization matches English sources." for each.
   - Recheck that every renumbered list agrees: the enum or `const.h`,
     `server_commands.txt`, `settings.scr`, `readme.txt`, the reference,
     the manual's index tables.
   - Manual (from `workspace/`): `Import-Module .\powershell\Test-Manual.psm1 -Force; Build-Manual $PWD; Test-Manual $PWD ice_v1_3`.
5. **Hand-off.** Report what changed, the old -> new numbers, the mode
   filter outcome, and in-game smoke tests to run (fire it with
   `sv_addinstantmutator <n>` or `sv_addmutator "<name>"` in FFA, a team
   mode, every mode it is gated in, and single player).

## Done when

- [ ] Code builds; IDs or indices are contiguous and in ASCII order everywhere.
- [ ] Mode filters reviewed and recorded with a date.
- [ ] `#CI_*` tokens in both titles files; Test-Localization passes.
- [ ] `server_commands.txt` (English and every overlay copy), `settings.scr`, `readme.txt` updated and renumbered.
- [ ] Game manual updated in the same change (`workspace/ai/manual.md`): the mutator's page (`mutators-a.json` / `mutators-b.json`) or instant page (`mut-instant-*`), its row on `mutator-list` / `instant-mutators`, the `mut-filters` matrix, every shifted "vX.Y index" (incl. `sp.json`), a bullet on the current `start-whats-new-vXY` page; `Build-Manual` rebuilt the HTML with 0 warnings.
- [ ] `mutator_system.md` delta, own section, lists and ranges updated.
