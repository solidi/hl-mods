# Copilot Instructions for hl-mods Reviews

These instructions guide Copilot when reviewing code and repository artifacts in this project.

## Read first: submodule changes are invisible to you
- The game code lives in git submodules (`workspace/src`, `workspace/grave-bot-src`, and others). When a PR changes one, the PR does include it as a one-line submodule pointer change, but that change is **not** in the file list or diff you are given. Your own "files changed" table will not show it, even when it is there.
- So you cannot tell whether a PR bumps a submodule. **Never** write a finding, question or suggestion saying a PR lacks, omits or should add a `workspace/src` or `workspace/grave-bot-src` pointer update, a "source change", or "the server/client/bot changes". Do not ask whether documented code "already exists in an earlier revision" or whether docs are "retrospective".
- When docs (`workspace/ai/*.md`, `workspace/plan/*.md`, `redist/readme.txt`, `changelog.txt`, mode briefings) describe new or changed C++ behavior, assume the code ships in the same PR. Review the docs for accuracy, clarity and the doc rules below only.
- This rule overrides every other rule in this file. Past reviews flagged this on PRs that did contain the bump.

## Repository map
`hl-mods` is the parent repo for Cold Ice Remastered (GoldSrc). It owns assets, packaging, build scripts and the context docs. Game code lives in submodules, each with its own review instructions:
- `workspace/src` (`coldice-remastered`): client and server DLLs. See `workspace/src/.github/copilot-instructions.md`.
- `workspace/grave-bot-src` (`grave_bot`): the bot DLL. See `workspace/grave-bot-src/.github/copilot-instructions.md`.
- Tool submodules (`zhlt`, `vhlt`, `qpakman`, `resgen`, `bsp-tools`) plus `detailed-textures` and `add-ons`.
Client, server and bot ship together in one release.

## Review Goal
- Focus on correctness, regressions, and maintainability for Half-Life mod code and packaging assets.
- Prioritize actionable findings over broad summaries.

## Review Priorities
1. Gameplay and engine safety
- Flag logic that can break gameplay flow, entity lifecycle, spawning, damage, scoring, inventory, or round state.
- Watch for unsafe pointer use, null handling gaps, out-of-bounds access, and risky assumptions in C/C++ code.

2. Network and compatibility behavior
- Check client/server consistency (`cl_dll` vs `dlls`) and protocol-sensitive changes.
- Call out changes that may break demo playback, map scripts, bot behavior, or existing configs.
- Exception: renumbering `MUTATOR_*` IDs to keep them alphabetical is intended (see Module Checklists → Mutators).

3. Build and release integrity
- Verify script and manifest changes in `workspace/` produce expected outputs.
- Confirm artifacts (maps, models, sprites, sound, WADs, redist files) are placed and referenced correctly.

4. Asset and content consistency
- Validate naming, paths, casing, and references across map/model/sound/sprite assets.
- Flag missing or stale files in release/redist packaging.

5. Test and validation expectations
- Recommend practical validation steps for each risky change:
  - compile/build steps,
  - smoke test scenarios in-game,
  - packaging verification.

## Review Output Format
- Start with findings, ordered by severity: Critical, High, Medium, Low.
- For each finding, include:
  - what is wrong,
  - why it matters,
  - affected file(s),
  - a concrete fix suggestion.
- If no major issues are found, explicitly state that and list residual risks or untested paths.

## Scope Guidance
- Review both source and non-source artifacts when present in a change:
  - code under `workspace/src/` (Cold Ice Remastered submodule) and other top-level mod roots (e.g. `cir/`, `hla/`) when present,
  - scripts/manifests under `workspace/`,
  - distributable assets under `redist/`, `maps/`, `models/`, `sound/`, `sprites/`, and related folders.
- Do not request large refactors unless they are required to fix correctness or stability risks.

## Tone and Behavior
- Be concise, specific, and technical.
- Prefer concrete examples over generic advice.
- Separate confirmed issues from assumptions or open questions.

## Module Checklists

### Submodule pointer bumps
- See "Read first" at the top: never comment on whether a submodule pointer was bumped, because submodule entries are not in the file list you are given.
- Most parent PRs carry the code change as a submodule pointer bump (a one-line `Subproject commit <old>..<new>` change to `workspace/src` or `workspace/grave-bot-src`). Treat docs that describe new server, client or bot behavior as describing code that ships in the same PR.
- Shared IDs (`MUTATOR_*` in `common/const.h`, weapon or entity lists) must agree between the two submodules: the bot's `common/const.h` must match `workspace/src/common/const.h` 1:1. You cannot check this from a parent PR; when the PR's docs describe an ID insert, list "bot `const.h` mirrors the server's" as a validation step, not as a finding.
- A new server entity (`LINK_ENTITY_TO_CLASS`) needs a matching `LINK_ENTITY_TO_FUNC` in `workspace/grave-bot-src/dlls/linkfunc.cpp`, or bot-side `CreateNamedEntity` fails silently.

### Packaging, assets and manifests
- `workspace/manifest` (and each `manifest_<xx>`) must list the redist 1:1. `Test-Manifest` fails on a mismatch in either direction. Flag new or removed redist files without a manifest change.
- New sound: the `.wav` must exist under `workspace/sound/` and appear in `workspace/manifest`, with a `Compile-Sound` line in `Build-Sound.ps1`. A `Compile-Sound` line whose source is missing throws and skips every later sound, so flag one added without its asset.
- `sprites/hud.txt`: line 1 is the declaration count in both `workspace/sprites/hud.txt` and `workspace/redist/sprites/hud.txt`. If it's too low, the last sprites are dropped silently. Recount it whenever aliases are added or removed.
- `workspace/redist/delta.lst` (loaded by the engine) must stay byte-identical with `workspace/src/network/delta.lst`.
- New cvar: an alphabetical entry in `redist/server_commands.txt` or `client_commands.txt` (plus overlays), a `settings.scr` entry (server, under the matching `_ice_hdr_*` section) or `user.scr` entry (client), and its `#Ice_*` label token in `redist/resource/ice_v1_3_english.txt` and every overlay's resource file, plus a row on the manual's `cvar-list` (`workspace/manual/source/parts/cmds.json`, server) or `client-cvars` (`hud.json`, client) and on its system's manual page.
- `Compile-Model` timestamp checks are per model folder. A change to a shared texture (`workspace/models/GLOVED_*`, `hd/iceSleeve_*`) does not rebuild dependent models unless their `.qc` changes or a clean model build runs. Ask for that.
- Sleeve and texturegroup QCs: the row-0 token names must match the SMD's texture names, or that slot ignores the per-row color swaps.
- The entity definition file is `workspace/redist/coldiceremastered.fgd`.

### Build scripts
- The Windows build is `workspace/Build-Windows.ps1 -ConfigFile steam`. Without `-ConfigFile steam`, MSBuild is not found.
- `hldll.vcxproj` gets `$(GrapplingHook);$(Weapons);$(BuildValues)` from `/p:` properties passed only by `powershell/Compile-DLL.psm1`. Flag script or workflow changes that call MSBuild on `hldll` without them.
- Do not weaken or bypass `Test-Localization` or `Test-Manifest` to get a build or workflow through.
- `*.sh` files run on Linux and must keep LF line endings.

### Game manual (`workspace/manual/`, `redist/manual/cir_manual.html`)
- The manual moves in lockstep with the game, like `readme.txt`. A change a player, host, mapper or modder can see (cvar or default, command, mode rule, mutator, weapon number, map, message, vote, bot behaviour, file in the game folder, build step) should update the matching page in `workspace/manual/source/parts/*.json` in the same PR. `workspace/ai/manual.md` maps each system to its part file. Flag a PR whose docs or readme describe such a change while the manual still states the old behaviour.
- `redist/manual/cir_manual.html` is generated by `workspace/manual/source/tools/build.ps1` (PowerShell 7; the manual needs no Python) and is gitignored (`*/redist/manual/`): `Build-Release.ps1` and the `verify_manual` job build it fresh with `Build-Manual` (`workspace/powershell/Test-Manual.psm1`), which fails on any build warning, then `Test-Manual` checks it. A parts change needs no HTML in the PR. Flag a committed `cir_manual.html` (force-added past the ignore rule) and a `.gitkeep` or other file added under `redist/manual`.
- Only `cir_manual.html` ships: `redist/manual` must hold nothing else (sources, tools and `DOCS_VS_CODE.md` stay in `workspace/manual/`), and `workspace/manifest` lists `manual` and `manual\cir_manual.html`.
- In parts, mutator and instant numbers are written "vX.Y index" and must be renumbered with every insert; historical text ("Added in v1.2", the `start-whats-new*` pages) keeps its version. Parts are JSON: check that edited files still parse and that new cvars, commands and messages got an `entries` item with a matching anchor.

### Context docs (`workspace/ai/`, `workspace/plan/`)
- A behavior change in a system with a doc in `workspace/ai/` (see the spoke index in `workspace/ai/cir.md`) should update that doc in the same release. Flag a change that leaves the doc wrong.
- Docs should cite files and function names, not line numbers, and link to repo files only. Flag links to personal paths such as `/memories/...`.

### Mutators (full and instant)
- The authoring procedure is the `mutator` skill (`.github/skills/mutator/SKILL.md`); use its "Done when" list as the completeness check for a mutator change.
- Mutator IDs are renumbered on purpose. `MUTATOR_*` IDs follow alphabetical order, so a new mutator is inserted at its alphabetical place and every later ID shifts by one. Do not flag the shift or ask to restore old values and append the new mutator at the end. Numeric IDs (`sv_addmutator <number>`, `gmsgAddMutator`, vote numbers, the `startspot` mirror, grave_bot) only have to agree within one release: client, server and bot ship together, and configs should use mutator names.
- Instead, check that every ID list moved in lockstep (in a parent PR you can only see the parent-repo files in this list; do not comment on the submodule ones): `workspace/src/common/const.h`, `workspace/grave-bot-src/common/const.h`, `g_szMutators[]` (`dlls/gamerules.cpp`), `sMutators[]` (`cl_dll/vgui_TeamFortressViewport.cpp`), the renumbered values in `workspace/redist/settings.scr`, `MAX_MUTATORS` / `MAX_MUTATORS_CL`, plus `redist/server_commands.txt` and its `redist_ru`/`redist_de`/`redist_es` copies, `redist/readme.txt`, the `sprites/hud.txt` alias and declaration count, and the catalogue in `workspace/ai/mutator_system.md` §8.
- Every new mutator needs an explicit review of every game mode's filter, recorded in the mutator's section of `workspace/ai/mutator_system.md` as a "Mode filters" line (procedure: §9 step 6; current matrix: §3.4). Flag a new mutator that ships without it, even if the answer is "allowed everywhere".
- Full mutators: review `CHalfLifeMultiplay::MutatorAllowed` (base, including the Snowball block), `CHalfLifeRules::MutatorAllowed` (single player) and every mode override in `workspace/src/dlls/*_gamerules.cpp` (Busters, Chilldemic, CtC, CtF, Gun Game, Instagib, KtS, Loot, Prop Hunt, Shidden). Modes without an override (FFA, Teamplay, Arena, LMS, Cold Skull, Cold Spot, Horde, Jesus vs Santa, Snowball) inherit the base and still need a look.
- Blocks use `if (strstr(mutator, g_szMutators[MUTATOR_X - 1]) || atoi(mutator) == MUTATOR_X) return FALSE;` before chaining to the base. `strstr` also blocks any longer name containing the blocked one, so check name overlaps.
- Instant mutators have no `MutatorAllowed` path: mode restrictions must be gates inside the instant (proxy filters such as `MutatorAllowed("randomweapon")`, `CanHaveNamedItem`, `CanHavePlayerAmmo`, `AllowRuneSpawn`, `IsMultiplayer()` re-roll).
- Instant mutator indices (`instant_mutator_e` in `dlls/gamerules.cpp`) are renumbered on purpose too. They follow the alphabetical (ASCII) order of each instant's operator-facing name (the trailing comment on its enum line and the name under `sv_addinstantmutator` in `redist/server_commands.txt`), so a new instant is inserted at its alphabetical place and every later index shifts by one. Do not flag the shift or ask to append the new instant at the end. Instead, flag an instant (or its `case` in the `AddInstantMutator` switch, which follows the enum order) that is out of alphabetical order, and check that every index list moved in lockstep: the enum, the `sv_addinstantmutator` list and the `"allguns" (n)` note in `redist/server_commands.txt` and its overlay copies, the `sv_addinstantmutator` LIST in `redist/settings.scr`, the `[index]` tags in the `redist/readme.txt` New Instant Mutators list, and the numbers in `workspace/ai/mutator_system.md` §3.3 and `workspace/ai/vgui_system.md`.
- Older mutators predate this rule; a regression pass of their filters is pending, so do not assume existing filters are complete.

### Localization (Russian, German, Spanish overlays)
- The authoring procedure is the `localization` skill (`.github/skills/localization/SKILL.md`); its "Done when" list is the completeness check.
- `workspace/redist_ru/`, `redist_de/` and `redist_es/` ship as `ice_v1_3_russian`, `ice_v1_3_german` and `ice_v1_3_spanish`, full-file language overlays listed in `workspace/powershell/Languages.psm1` (see `workspace/ai/localization.md`). Flag any change to player-facing text in `redist/` (`titles.txt` entries, `Ice_*` tokens in `resource/ice_v1_3_english.txt`, `modes/*.txt`, `commandmenu.txt` buttons or commands, `motd.txt`, lines of `client_commands.txt` / `server_commands.txt`) that does not update the twin in every overlay in the same change. Do the same for a new file that is missing from a `workspace/manifest_<xx>`.
- Check encodings: `resource/ice_v1_3_<language>.txt` is UTF-16 LE with BOM; `titles.txt`, `modes/*.txt`, `commandmenu.txt`, `motd.txt` and the two `*_commands.txt` help files are UTF-8 without BOM (CP1251 renders blank in chat and HUD) and may contain only ASCII plus the overlay's letters: Russian А-я (no ё), German Ä Ö Ü ä ö ü ß, Spanish Á É Í Ó Ú Ü Ñ á é í ó ú ü ñ ¿ ¡ (no «», „“, —). Each overlay's titles.txt keeps `CI_VguiCharset` (`cyrillic` for English/Russian, `latin` for German/Spanish), which picks the VGUI1 font charset. VGUI1 code must read titles text through `CHudTextMessage::VguiLine`/`VguiText`/`BufferedLocaliseVgui`/`LocaliseVgui` and pass file text or player names through `Utf8ToVgui`; flag VGUI1 code that uses `LookupLine`/`LookupText`/`BufferedLocaliseTextString` directly. Translated command-menu labels must be 31 UTF-8 bytes or fewer (`cText[32]`).
- `Test-Localization` (`workspace/powershell/Test-Localization.psm1`) enforces these rules in `Build-Release.ps1` and in the `verify_localization` job of `package.yml`. Do not weaken or bypass it to get a build through.
- Server messages that players see (`UTIL_ClientPrintAll` / `ClientPrint` center, talk and notify prints) are moving to `#CI_*` titles.txt tokens with string parameters (see `workspace/ai/localization.md` §2.1). Flag a converted message that went back to a raw English literal. For a new `#CI_*` token, check that both titles files have the entry with the same `%s` count and order, that numbers are sent with `UTIL_dtos1..4`, and that there is at most one `UTIL_VarArgs` per call.
- Objective HUD lines (`gmsgObjective`) send `"#O_*"` keys or `UTIL_ObjStr("#O_*", ...)` resolved from `objectives.txt` (`workspace/ai/localization.md` §2.4). Flag a `gmsgObjective` `WRITE_STRING` with an English literal or `UTIL_VarArgs`, a team colour or winner word passed as a parameter instead of picking a whole-sentence key, a new `#O_*` key missing from `redist/objectives.txt` or from any overlay copy, and a `UTIL_ObjStr` result kept across a loop that calls it again.
- Client HUD/VGUI text uses `CHudTextMessage::LookupLine`/`LookupText("CI_*", "English fallback")` (`workspace/ai/localization.md` §2.3). Flag new hard-coded English labels, a titles template that is used as a format and contains anything but `%s`, a stored pointer to a `Lookup*` result (those buffers rotate), `charWidths[c]` indexed with a signed `char`, and text drawn with `DrawHudString` that is centered by summing `charWidths` instead of `gHUD.HudStringWidth`.

## Future Customization
As review patterns emerge, tighten this file by adding:
- module-specific checklists,
- known fragile systems,
- required test maps/scenarios,
- branch or release-specific gates.
