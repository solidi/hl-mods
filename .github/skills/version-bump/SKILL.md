---
name: version-bump
description: >-
  Bump Cold Ice Remastered to its next release version (e.g. v1.2 to v1.3) in
  one pass: move the finished readme features to changelog.txt, roll over the
  roadmap, rename the game folder (ice_vX_Y) everywhere (liblist/gameinfo,
  scripts, workflows, manifests, language resource files, MOTD and welcome
  text, docs), update the Grave Bot ICE_MOD_NAME folder lookup, validate,
  build and commit on branches.
---

# Version bump skill

One run takes the mod from the current version to the next one and leaves
both repos (parent `hl-mods` and the `workspace/grave-bot-src` submodule)
committed on a `bump-to-version-<NN>` branch, not pushed.

Reference commits: parent `e59b442` ("Bump to version 1.2", PR #631) plus
`25e0c903` ("Forgot sp version"), `a8cde444` ("Move v1.1 to changelog, start
v1.2"), and grave-bot `c791b9f` ("Bump to v1.2", PR #137). Run
`git show --stat <hash>` on them when in doubt.

## Names used below

Read the current version from `workspace/redist/liblist.gam` (`version "vA.B"`).
The target is given by the user, or by default the next minor (`A.B+1`); a
major bump (`v1.9` -> `v2.0`) works the same way.

| Placeholder | Example (old -> new) |
|---|---|
| `<OLD>` / `<NEW>` | `1.2` -> `1.3` |
| `<OLD_>` / `<NEW_>` | `1_2` -> `1_3` (folder form) |
| `<NN>` | `13` (branch suffix, digits of `<NEW>`) |

So the game folder goes `ice_v<OLD_>` -> `ice_v<NEW_>`, the display text goes
`v<OLD>` -> `v<NEW>`. Derived folders follow: `_hd`, `_sp`, `_russian`,
`_german`, `_spanish` (from `workspace/powershell/Languages.psm1`).

## Rules for every edit

- Files in `redist*/` are **CRLF**. Keep CRLF and the encoding: `titles.txt`,
  `motd.txt`, `readme.txt`, `changelog.txt` are UTF-8 without BOM (Russian
  copies contain Cyrillic, which must survive); `resource/*.txt` are UTF-16 LE
  with BOM and are only renamed, never rewritten.
- Change only version strings. Do not "fix" historical mentions (see the
  allowed list in step 8).
- Commit only files this skill touched. The user often has unrelated
  untracked or modified files (maps, scripts); leave them alone.

## Steps

### 0. Pre-flight

1. `git status` in `C:\hl-mods` and in `workspace/grave-bot-src`. If either
   has **staged** changes, stop and ask. Unstaged/untracked unrelated files
   are fine; note them so they are not committed.
2. Create the branch `bump-to-version-<NN>` in both repos
   (`git switch -c bump-to-version-<NN>`; in the submodule start from its
   `main` if it is on a detached HEAD at the recorded commit).

### 1. Readme -> changelog (`workspace/redist/`)

1. In `readme.txt`, the release block runs from the line
   `v<OLD> Features:` up to (not including) the line
   `Highly-Valued Upcoming Features:`. Cut it, including its trailing blank
   line.
2. In `changelog.txt`, insert that block right after the 3-line header
   (`This file is a changelog of previous releases.` /
   `See readme.txt for the latest changes.` / blank), so it sits above the
   previous release block (`v<older> Features:`). Keep exactly one blank line
   between blocks.
3. In `readme.txt`, put in its place an empty header:
   `v<NEW> Features:` followed by one blank line, then the existing
   `Highly-Valued Upcoming Features:` paragraph.
4. In `readme.txt` Installation section, rename every `ice_v<OLD_>` folder
   (`ice_v<OLD_>`, `_hd`, `_sp`, the three language folders and the
   `ice_v<OLD_>_<language>` pattern) to `ice_v<NEW_>`.

### 2. Roadmap rollover (`workspace/plan/roadmap.md`)

Layout: `### v<OLD>` (active, near the top) -> `### Unscheduled` ->
`### v<older>` -> ... history.

1. Take the `### v<OLD>` section. Split it:
   - **History copy**: the `[x]` items with their numbered group lines
     (`1. Mutators`, `1. Game Mechanics`, ...). Drop groups left empty.
   - **Carry-over**: every `[ ]` item with its group line, and with its
     parent item line when nested (copy the parent even if it is `[x]`, so
     the child keeps its context).
2. Replace the active section with `### v<NEW>` holding the carry-over,
   same group order and indentation.
3. Insert the history copy as `### v<OLD>` directly after the
   `### Unscheduled` section, above `### v<older>`.
4. Do not touch Unscheduled or older history sections.

### 3. Game folder and display names

Replace `ice_v<OLD_>` -> `ice_v<NEW_>` and `v<OLD>` -> `v<NEW>` in:

| File (under `workspace/` unless noted) | Strings |
|---|---|
| `redist/gameinfo.txt` | `gamedir`, `title`, `version` |
| `redist/liblist.gam` | `game`, `gamedir`, `version` |
| `redist_sp/liblist.gam` | `game` ("... Single Player"), `gamedir` (`_sp`), `version`, `fallback_dir` (easy to miss: see `25e0c903`) |
| `redist/listenserver.cfg` | `hostname` |
| `redist/motd.txt`, `redist_ru/motd.txt`, `redist_de/motd.txt`, `redist_es/motd.txt` | welcome line |
| `redist/titles.txt` and the `redist_ru`/`_de`/`_es` copies | the two `[System] ... Cold Ice Remastered v<OLD>` welcome entries (with and without `(%s)`) |
| `Build-Release.ps1`, `Copy-Distribution.ps1`, `Start-Windows.ps1` | `$Config['gameFolder'] ?? "ice_v<OLD_>"` |
| `start-ubuntu.sh` | `icefolder=ice_v<OLD_>` |
| `powershell/Test-Localization.psm1` | `$gameFolder = "ice_v<OLD_>"` default |
| `README.md` | Config example `'gameFolder'` and the overlay folder names |
| `.github/workflows/package.yml`, `maps.yml`, `add_ons_pack.yml` (repo root) | `GAME_FOLDER:` (all three must match; `add_ons_pack.yml` was missed in the v1.2 bump) |

The server welcome message is no longer in C++ (it moved from
`dlls/multiplay_gamerules.cpp` to `titles.txt`), so `workspace/src` needs no
change. Confirm with `git -C workspace/src grep -n "Remastered v"`; if a hit
appears, update it and commit in `src` too.

### 4. Language resource files

```powershell
cd C:\hl-mods\workspace
git mv redist/resource/ice_v<OLD_>_english.txt    redist/resource/ice_v<NEW_>_english.txt
git mv redist_ru/resource/ice_v<OLD_>_russian.txt redist_ru/resource/ice_v<NEW_>_russian.txt
git mv redist_de/resource/ice_v<OLD_>_german.txt  redist_de/resource/ice_v<NEW_>_german.txt
git mv redist_es/resource/ice_v<OLD_>_spanish.txt redist_es/resource/ice_v<NEW_>_spanish.txt
```

GameUI loads `resource/<gamedir>_<language>.txt`, so the name must match the
folder. Content is unchanged (the rename is a 100% similarity move). Then
update the matching line in `manifest`, `manifest_ru`, `manifest_de`,
`manifest_es`. Any new language added since this skill was written: rename
its file too (`Get-LanguageOverlays` lists them).

### 5. Grave Bot folder lookup (`workspace/grave-bot-src`)

`dlls/dll.h`: `#define ICE_MOD_NAME "ice_v<OLD_>"` -> `"ice_v<NEW_>"`.
All bot paths (`h_export.cpp` DLL load, `util.cpp` file paths) are built from
this define; nothing else in the bot carries the version. (`ReadMe.txt`
mentions "SI v1.1" / "v1.4b"; those are third-party, leave them.)

### 6. Docs that state the current version

Update `ice_v<OLD_>` -> `ice_v<NEW_>` (and `v<OLD>` where it means the
current release) in:

- `.github/copilot-instructions.md` (Localization checklist)
- `.github/skills/localization/SKILL.md`, `.github/skills/mutator/SKILL.md`
- `workspace/ai/localization.md`, `workspace/ai/ctc_gamerules.md`
- any other hit from the search in step 8 that describes the live layout

### 7. Validate and build (from `C:\hl-mods\workspace`)

```powershell
$root = $PWD.Path
Import-Module .\powershell\Test-Manifest.psm1 -Force -DisableNameChecking
Import-Module .\powershell\Test-Localization.psm1 -Force -DisableNameChecking
Import-Module .\powershell\Languages.psm1 -Force -DisableNameChecking
Test-Manifest "$root\manifest" "$root\redist"
Test-Manifest "$root\manifest_hd" "$root\redist_hd"
Test-Manifest "$root\manifest_sp" "$root\redist_sp"
foreach ($lang in Get-LanguageOverlays) {
    Test-Manifest "$root\manifest_$($lang.Code)" "$root\redist_$($lang.Code)"
    Test-Localization "$root\redist" "$root\redist_$($lang.Code)" ice_v<NEW_> "$root\src" $lang.Name
}
Set-Location $root
pwsh -File .\Build-Windows.ps1 -ConfigFile steam
```

The build is required: the bot DLL bakes in `ICE_MOD_NAME`. Report failures
with their output; do not weaken `Test-Localization` to pass.

Encoding check on every edited `redist*` text file: still CRLF, no BOM added,
Russian files still show Cyrillic (`file <path>` in Git Bash reports
"UTF-8 text, with CRLF line terminators").

### 8. Residual search

```bash
# Example for <OLD> = 1.2; escape the dot in the middle alternative.
cd /c/hl-mods && P='ice_v1_2|v1\.2|v1_2'
git grep -n -I -E "$P" -- .github workspace CLAUDE.md \
  ':!workspace/maps' ':!workspace/wads' ':!.github/skills/version-bump'
git -C workspace/grave-bot-src grep -n -I -E "$P"
git -C workspace/src grep -n -I -E "$P"
```

Every remaining hit must be on this allowed list (history or third-party):

- `workspace/redist/changelog.txt` (all release blocks)
- `workspace/plan/roadmap.md` history section `### v<OLD>`
- `workspace/plan/learnings.md`, older `workspace/ai/*` history notes that
  describe what happened in a past release
- `workspace/bin/*_readme.txt` (tool versions, e.g. mdldec v1.2)
- `src/utils/*` (smdlexp, vis), grave-bot `metamod/`, `dlls/meta_api.h`,
  `ReadMe.txt` (third-party version numbers)

Anything else is a missed spot: fix it, and if it is a new permanent
location, add it to the step 3 table in this file.

### 9. Commit

1. In `workspace/grave-bot-src`: commit `dlls/dll.h` as
   `Bump to v<NEW>`.
2. In the parent: stage exactly the files from steps 1-6 (including the four
   `git mv` renames and the new `workspace/grave-bot-src` pointer) and commit
   `Move v<OLD> to changelog, start v<NEW>; bump to v<NEW>`.
3. Do not push. Tell the user: push and merge the grave-bot branch first, then
   the parent (its submodule pointer must reference a pushed commit). Also
   remind them to update `gameFolder` in their local, gitignored config files
   (`workspace/steam.ps1`, `workspace/Config.ps1`, any other `-ConfigFile`
   script) if they set one, since it overrides the script defaults, and that the old
   `ice_v<OLD_>*` folders in the Half-Life install are not removed.

## Done when

- [ ] `changelog.txt` starts (after its header) with the `v<OLD> Features:` block; `readme.txt` has an empty `v<NEW> Features:` header and `ice_v<NEW_>` install folders.
- [ ] Roadmap: `### v<NEW>` on top with the carried-over `[ ]` items; `### v<OLD>` history below Unscheduled with the `[x]` items.
- [ ] Every file in the step 3 table updated, including `redist_sp/liblist.gam` `fallback_dir` and all three workflows.
- [ ] Four resource files renamed with `git mv`; four manifests updated.
- [ ] `ICE_MOD_NAME` is `ice_v<NEW_>`.
- [ ] Docs in step 6 updated; residual search shows only allowed hits.
- [ ] `Test-Manifest`, `Test-Localization` and `Build-Windows.ps1 -ConfigFile steam` pass (or failures reported with output).
- [ ] Both repos committed on `bump-to-version-<NN>`, nothing pushed, unrelated working-tree files untouched.
