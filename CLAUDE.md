# Cold Ice Remastered (hl-mods)

GoldSrc (Half-Life 1) mod. This repo holds assets, packaging and build scripts; the game code lives in submodules.

## Layout
- `workspace/src/`: Cold Ice Remastered C++ source (submodule `coldice-remastered`): `cl_dll/` client, `dlls/` server, `common/` shared, `pm_shared/` movement.
- `workspace/grave-bot-src/`: Grave Bot (submodule).
- `workspace/redist/`: English release files; `redist_ru/`, `redist_de/`, `redist_es/` are full-file language overlays (also `redist_hd/`, `redist_sp/`), each with a matching `workspace/manifest_<xx>`.
- `workspace/maps/`, `workspace/wads/`: map sources and WADs; `workspace/powershell/` + `workspace/*.ps1`: build and release scripts.
- `workspace/manual/`: sources of the game manual (`source/parts/*.json`, build tools); the package build writes `workspace/redist/manual/cir_manual.html` (gitignored, not committed), the only manual file that ships.
- `cir/`, `hla/`, `hlpro/`, `ci/`, `pong/`: archived older mods.

## Project context docs
- `workspace/ai/` is a hub-and-spoke doc set. Entry point: `workspace/ai/cir.md` (build facts, spoke index, cross-cutting lessons), which links to `server.md` and `client.md`, which link to every spoke (`gamerules.md`, per-mode `*_gamerules.md`, `weapons.md`, `mutator_system.md`, `gravebot*.md`, `voting_system.md`, `vgui_system.md`, ...). Start from the hub and follow only the links the task needs.
- `workspace/detailed-textures/ai/detail_textures.md`: detail-texture reference (detailed-textures submodule).
- `workspace/plan/`: `buglist.md`, `roadmap.md`, `learnings.md` (historical lessons; `cir.md` summarizes them), `weapon-checklist.md`, `dual-wield-process.md`.
- Game manual: a player-, host-, mapper- or modder-visible change updates its manual page in the same change, like `readme.txt`. Procedure and the system-to-part map: `workspace/ai/manual.md`. Check with `Build-Manual` (`workspace/powershell/Test-Manual.psm1`, PowerShell 7, no Python; fails on build warnings); commit the parts only, since every package build makes the HTML.
- Read the relevant doc before changing a system, and update it in the same change.
- Several docs are very large (`mutator_system.md` ~280 KB, `weapons.md`, `map_retexture.md`, `learnings.md` ~90 KB): grep for the `## ` headings and read only the sections the task needs, never a whole file.

## Build
From `C:\hl-mods\workspace`: `pwsh -File .\Build-Windows.ps1 -ConfigFile steam` (always pass `-ConfigFile steam`). Builds bot + server (`ice.dll`) + client into `workspace/libs/`; it does not write `redist*/`. `Start-Windows.ps1` copies `libs/` into `redist/` and the Half-Life game folder at launch (`-SkipDistro` skips that). 32-bit only. Details: `workspace/ai/cir.md` "Building". Caveat: its bare-MSBuild recipe for `hldll` is incomplete; `hldll.vcxproj` takes `$(GrapplingHook);$(Weapons);$(BuildValues)` from `/p:` properties that only `powershell/Compile-DLL.psm1` passes, so a bare build drops the weapon defines. Prefer the wrapper.

## Shared rules with GitHub Copilot
These files are the source of truth and are also read by Copilot PR review. Edit them there, not here. Each repo has its own file. The submodules' `CLAUDE.md` files import theirs, so those rules load only when working in that submodule:
- Parent (assets, packaging, scripts, docs, mutator and localization checklists): imported below.
- Game DLLs: `workspace/src/.github/copilot-instructions.md`, loaded by `workspace/src/CLAUDE.md`.
- Grave Bot: `workspace/grave-bot-src/.github/copilot-instructions.md`, loaded by `workspace/grave-bot-src/CLAUDE.md`.

@.github/copilot-instructions.md

## Skills
Procedures live in `.github/skills/<name>/SKILL.md`; `.claude/skills/` has thin wrappers that point to them: `mutator`, `localization`, `map-retexture`, `detail-textures`, `version-bump` (next release: changelog, roadmap, `ice_vX_Y` folder rename; parent repo only, Grave Bot reads the folder from the engine), `improve-gamemode` (mode + terse problem list: one same-named branch per repo; each round: server patch, Grave Bot review, build, mode doc + manual + readme, commit, ask to test; never pushes), `bug-bash` ("perform a bug bash": 22-area finder/verifier workflow `.claude/workflows/bug-bash.js`, defects only, atomic commits on `bug-bash-<date>` per repo, 30-commit cap, PRs, top-10 doubtful list).
