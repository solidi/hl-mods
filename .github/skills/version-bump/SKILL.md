---
name: version-bump
description: >-
  Bump Cold Ice Remastered to its next release version (e.g. v1.2 to v1.3) in
  one pass: move the finished readme features to changelog.txt, roll over the
  roadmap, rename the game folder (ice_vX_Y) everywhere (liblist/gameinfo,
  scripts, workflows, manifests, language resource files, MOTD and welcome
  text, docs), bump the game manual (version, folder names, changelog citations, rebuild),
  validate, build and commit on a branch, then delete the old
  version's ice_vX_Y* folders from the Half-Life install. Parent repo only:
  the submodules need no change.
---

# Version bump skill

One run takes the mod from the current version to the next one and leaves
the parent `hl-mods` repo committed on a `bump-to-version-<NN>` branch, not
pushed. The submodules (`workspace/src`, `workspace/grave-bot-src`) carry no
version string, so a bump is one PR:

- The server welcome text lives in `redist/titles.txt` (step 3), not in C++.
- Grave Bot reads the running MOD folder from the engine (`GET_GAME_DIR`, the
  `gamedir` in `liblist.gam`) into `g_szModDir` and recognises Cold Ice by its
  `dlls/ice.dll` / `ice.so`, so it follows the folder rename by itself. The old
  compile-time `ICE_MOD_NAME` define is gone; step 8 checks it stays gone.

Reference commits: parent `e59b442` ("Bump to version 1.2", PR #631) plus
`25e0c903` ("Forgot sp version") and `a8cde444` ("Move v1.1 to changelog,
start v1.2"). Run `git show --stat <hash>` on them when in doubt. (The v1.2
bump also needed grave-bot `c791b9f`, PR #137; that step no longer exists.)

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

1. `git status` in `C:\hl-mods`. If it has **staged** changes, stop and ask.
   Unstaged/untracked unrelated files are fine; note them so they are not
   committed. Do not stage submodule pointer changes (`workspace/src`,
   `workspace/grave-bot-src`) that are not part of the bump.
2. Create the branch: `git switch -c bump-to-version-<NN>`.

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

### 5. Grave Bot: nothing to change

The bot takes the folder from the engine at load time (`GiveFnptrsToDll` in
`grave-bot-src/dlls/h_export.cpp` stores it in `g_szModDir`, used by the DLL
load and `UTIL_BuildFileName` in `util.cpp`). Do not add a version string or
folder name to the bot. If step 8 finds one, it is a regression: report it
instead of bumping it.

### 6. Docs that state the current version

Update `ice_v<OLD_>` -> `ice_v<NEW_>` (and `v<OLD>` where it means the
current release) in:

- `.github/copilot-instructions.md` (Localization checklist)
- `.github/skills/localization/SKILL.md`, `.github/skills/mutator/SKILL.md`
- `workspace/ai/localization.md`, `workspace/ai/ctc_gamerules.md`
- any other hit from the search in step 8 that describes the live layout

### 6a. Game manual (`workspace/manual/`, see `workspace/ai/manual.md`)

The manual ships as `redist/manual/cir_manual.html` and must describe the new
release (`Test-Manual` checks the version line). In
`workspace/manual/source/parts/*.json`:

1. Rename `ice_v<OLD_>` -> `ice_v<NEW_>` everywhere, and `v<OLD>` -> `v<NEW>`
   where it states the current release: "This manual covers version
   <strong>v<NEW></strong>" (`start-welcome`), "v<OLD> index", liblist /
   gameinfo snippets, version strings, "the v<OLD> code/server/maps". Keep
   historical text: "Added in v<OLD>", "New in v<OLD>", "since v<OLD>", map
   History bullets, section names such as "v1.1 and v1.2 additions", and the
   `start-whats-new*` pages of older releases. Review every remaining hit by
   eye; a blind replace damages history (see `manual.md` Pitfalls).
2. Shift `changelog.txt:N` citations by the number of lines step 1 inserted
   at the top of `changelog.txt` (every line below the insertion point moves by that count; v1.3 was +144),
   and turn `readme.txt:N` citations of the old feature list into their new
   `changelog.txt` lines.
3. The finished release's `start-whats-new-v<OLD digits>` page (e.g.
   `start-whats-new-v13`) was written feature by feature, like the readme
   block. Check it against the final `v<OLD> Features:` block, then make
   sure the `start-history` table has a `v<OLD>` row and entry. Point the
   history intro at the new layout ("`readme.txt` holds the v<NEW> notes; the
   v<OLD> notes moved to `changelog.txt`"). Don't create the `v<NEW>` page
   yet: the first v<NEW> feature creates it (see `manual.md`).
4. Update `workspace/manual/README.md` (title, version, folder names, page
   and entry counts from the build output) and the "Status" list at the top
   of `workspace/manual/DOCS_VS_CODE.md`.
5. Build: `Import-Module .\powershell\Test-Manual.psm1; Build-Manual $PWD`
   (from `workspace`, needs Python 3; 0 warnings). The HTML is gitignored:
   commit the parts only, and never edit the HTML by hand.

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
Import-Module .\powershell\Test-Manual.psm1 -Force -DisableNameChecking
Build-Manual $root
Test-Manual $root ice_v<NEW_>
Set-Location $root
pwsh -File .\Build-Windows.ps1 -ConfigFile steam
```

The build is a sanity check (no C++ changes in a bump): it also copies the
DLLs next to the renamed redist files. Report failures with their output; do
not weaken `Test-Localization` to pass. Smoke test after `Start-Windows.ps1`:
the new `ice_v<NEW_>` folder launches, the welcome line shows `v<NEW>`, and
bots join (proves Grave Bot found `ice.dll` in the renamed folder).

Encoding check on every edited `redist*` text file: still CRLF, no BOM added,
Russian files still show Cyrillic (`file <path>` in Git Bash reports
"UTF-8 text, with CRLF line terminators").

### 8. Residual search

```bash
# Example for <OLD> = 1.2; escape the dot in the middle alternative.
cd /c/hl-mods && P='ice_v1_2|v1\.2|v1_2'
git grep -n -I -E "$P" -- .github workspace CLAUDE.md \
  ':!workspace/maps' ':!workspace/wads' ':!.github/skills/version-bump'
git -C workspace/grave-bot-src grep -n -I -E "$P|ice_v|ICE_MOD_NAME" -- ':!*.ncb'
git -C workspace/src grep -n -I -E "$P"
```

The grave-bot search must return no Cold Ice folder name or `ICE_MOD_NAME`
(only the third-party hits below).

Every remaining hit must be on this allowed list (history or third-party):

- `workspace/redist/changelog.txt` (all release blocks)
- `workspace/plan/roadmap.md` history section `### v<OLD>`
- `workspace/plan/learnings.md`, older `workspace/ai/*` history notes that
  describe what happened in a past release
- `workspace/bin/*_readme.txt` (tool versions, e.g. mdldec v1.2)
- `workspace/manual/source/parts/*.json` historical text only (step 6a.1),
  `workspace/manual/DOCS_VS_CODE.md` audit items (they cite the release they
  were found in), `workspace/manual/source/BRIEF.md` first-edition notes, and
  `workspace/redist/manual/cir_manual.html` (generated from the parts, gitignored)
- `src/utils/*` (smdlexp, vis), grave-bot `metamod/`, `dlls/meta_api.h`,
  `ReadMe.txt` (third-party version numbers)

Anything else is a missed spot: fix it, and if it is a new permanent
location, add it to the step 3 table in this file.

### 9. Commit

1. In the parent: stage exactly the files from steps 1-4, 6 and 6a (including the
   four `git mv` renames) and commit
   `Move v<OLD> to changelog, start v<NEW>; bump to v<NEW>`.
2. Do not push. Tell the user the branch is ready for one PR. Also
   remind them to update `gameFolder` in their local, gitignored config files
   (`workspace/steam.ps1`, `workspace/Config.ps1`, any other `-ConfigFile`
   script) if they set one, since it overrides the script defaults.

### 10. Remove the old version from the Half-Life install

The owner always removes the previous version's game folders when bumping
(active development, no reason to keep them), so this step is part of the
bump, not optional. It deletes only `ice_v<OLD_>` and its derived folders
(`_hd`, `_sp`, every language overlay, anything else matching
`ice_v<OLD_>_*`) and never touches `ice_v<NEW_>*`, other versions or other mods.

1. Find every install: the `hlDir` of each local config script in
   `workspace/` (`steam.ps1`, `steam_dedicated.ps1`, `Config.ps1`, ...;
   default `C:\Program Files (x86)\Steam\steamapps\common\half-life`).
   Different `hlDir` values (for example a dedicated server) are cleaned
   separately.
2. If `hl.exe` or `hlds.exe` is running, ask the user to close it first,
   because Windows keeps the loaded DLLs locked.
3. List what would go and show it to the user (first call), then delete
   (second call). Both calls use the same `$find` block:

```powershell
cd C:\hl-mods\workspace
$find = {
    # Read hlDir as text. Never dot-source the .ps1 files: Copy-Distribution.ps1
    # and Start-Windows.ps1 also mention $Config['hlDir'] and would deploy and
    # launch the game.
    $dirs = @(Get-ChildItem *.ps1 | ForEach-Object {
        [regex]::Matches((Get-Content $_ -Raw), "'hlDir'\s*=\s*'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
    } | Sort-Object -Unique)
    if (-not $dirs) { $dirs = @('C:\Program Files (x86)\Steam\steamapps\common\half-life') }
    foreach ($d in $dirs) {
        Get-ChildItem -LiteralPath $d -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq 'ice_v<OLD_>' -or $_.Name -like 'ice_v<OLD_>_*' }
    }
}
(& $find).FullName                         # call 1: show this list
(& $find) | Remove-Item -Recurse -Force    # call 2: delete
```

The `-eq` / `-like 'ice_v<OLD_>_*'` pair keeps `ice_v1_2` from matching
`ice_v1_20` folders. Run the script as written: the folder list is built from
directory names only, never from a path pattern passed to `Remove-Item`. If
access is denied (Program Files), ask the user to rerun it from an elevated
shell. Do not work around that by taking ownership. Afterwards list the
install's `ice_v*` folders again to confirm only the new ones (or none, before
the first `Copy-Distribution.ps1`) remain.

## Done when

- [ ] `changelog.txt` starts (after its header) with the `v<OLD> Features:` block; `readme.txt` has an empty `v<NEW> Features:` header and `ice_v<NEW_>` install folders.
- [ ] Roadmap: `### v<NEW>` on top with the carried-over `[ ]` items; `### v<OLD>` history below Unscheduled with the `[x]` items.
- [ ] Every file in the step 3 table updated, including `redist_sp/liblist.gam` `fallback_dir` and all three workflows.
- [ ] Four resource files renamed with `git mv`; four manifests updated.
- [ ] No submodule changes; grave-bot search finds no folder name or `ICE_MOD_NAME`.
- [ ] Docs in step 6 updated; residual search shows only allowed hits.
- [ ] Manual (step 6a): parts say `v<NEW>` / `ice_v<NEW_>` for the current release with history kept, changelog citations shifted, README and DOCS_VS_CODE status updated, `Build-Manual` gives 0 warnings, `Test-Manual` passes.
- [ ] `Test-Manifest`, `Test-Localization` and `Build-Windows.ps1 -ConfigFile steam` pass (or failures reported with output).
- [ ] Parent committed on `bump-to-version-<NN>`, nothing pushed, unrelated working-tree files untouched.
- [ ] Every `hlDir` install has no `ice_v<OLD_>` or `ice_v<OLD_>_*` folder left; `ice_v<NEW_>*` and other folders untouched.
