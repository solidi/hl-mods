# Game Manual (cir_manual.html) — AI Context

The player-facing manual: one offline HTML file with ~480 pages and ~5,700 search entries covering players, hosts,
mappers and modders. It ships in every release as `ice_vX_Y/manual/cir_manual.html`. First edition written for v1.2
by a community contributor; maintained in this repo from v1.3.

**Rule: the manual moves in lockstep with the code, like `readme.txt`.** A change that alters anything a player, host,
mapper or modder can see or configure (a cvar, default, command, mode rule, mutator, weapon number, map, message, vote,
bot behaviour, file in the game folder, build step) updates the matching manual page in the same change. The HTML
is generated, not committed: every package build makes it fresh from the parts, so the shipped manual always matches
them.

## Layout

| Path | What | Ships? |
|---|---|---|
| `workspace/redist/manual/cir_manual.html` | The built manual (generated and gitignored; never edit by hand) | yes, the only manual file |
| `workspace/manual/source/parts/*.json` | The content, one file per area (edit these) | no |
| `workspace/manual/source/BRIEF.md` | Writing rules: page schema, allowed HTML, link rules, voice | no |
| `workspace/manual/source/tools/build.ps1` | Merges parts into the HTML, sanitises, resolves links, builds search (PowerShell 7) | no |
| `workspace/manual/source/tools/template.html` | Page design, search, random page, A-Z | no |
| `workspace/manual/source/assets/icons/`, `iconmap.json` | Weapon pictures cut from the HUD sprites (`make_icons.py`, `spr2png.py`) | no (embedded in the HTML) |
| `workspace/manual/source/tools/bsp_ents.py`, `make_icons.py`, `spr2png.py` | Optional authoring tools in Python: map entity dump, HUD icon cutter (Pillow). Not part of any build | no |
| `workspace/manual/README.md` | What the manual covers, how to rebuild | no |
| `workspace/manual/DOCS_VS_CODE.md` | Every place the docs/game files disagree with the code; "Status in vX.Y" on top | no |

Only `redist/manual/cir_manual.html` is in `workspace/manifest` (plus the `manual` folder line). `Test-Manual` fails if
anything else appears in `redist/manual`.

`redist/manual/` is gitignored, like `redist/maps/` and `redist/models/`, so a fresh clone has no such folder and no
`.gitkeep` (it would ship, and both `Test-Manifest` and `Test-Manual` would reject it). `Build-Manual` creates the
folder. If you copy `redist/` into a Half-Life install to play-test, run `Build-Manual` first or the copy has no manual.

## Build and verify

The build is `build.ps1`, run by `Build-Manual`; it needs only PowerShell 7 (`pwsh`), which the other build scripts
already use. No Python is needed to build, verify or package the manual. (The first edition's `build.py` was ported
in v1.3; the port reproduced its output byte for byte. Its headless-browser checks `check.py`/`check2.py` were
dropped: the build's link and anchor checks plus a look in a browser cover them.)

```powershell
cd C:\hl-mods\workspace
Import-Module .\powershell\Test-Manual.psm1 -Force
Build-Manual $PWD                # build redist\manual\cir_manual.html (creates the folder); throws on any build warning
Test-Manual $PWD ice_v1_3        # check the built file
```

`Build-Manual` (`workspace/powershell/Test-Manual.psm1`) throws unless the build printed `0 warnings` (broken page
links, bad anchors, duplicate ids, unknown tags). `Test-Manual` then checks the built file:
1. the welcome page says `This manual covers version <strong>vX.Y</strong>` for the game folder `ice_vX_Y`, and the
   HTML names that folder;
2. `redist/manual` holds only `cir_manual.html`.

`Build-Release.ps1` deletes `redist/manual`, runs `Build-Manual` before the manifest checks (with `$verifyfiles` a failed
build stops the release; without it, a warning and a package with no manual), then `Test-Manual` with the other
`$verifyfiles` checks. The `verify_manual` job of `.github/workflows/package.yml`, which `package_coldice` needs, runs
both on a clean checkout and uploads the result as the `cir_manual` artifact (a zip on the run's Summary page),
for sharing the manual before a release. The build is deterministic: the same parts give the same bytes.

## Where each system lives in the parts

| Change in... | Part file(s) | Notable pages (ids) |
|---|---|---|
| Release notes, folders, install, liblist/gameinfo, files in the game folder, FAQ | `start.json` | `start-welcome`, `start-history`, `start-whats-new-vXY`, `start-folders`, `start-files-root`, `start-files-folders`, `start-faq` |
| Weapons (one page each), ammo, weapon guides, skins, view model | `weapons-a.json` .. `weapons-g.json` (by HUD slot; `-g` = ammo + guides) | `weapon-<name>`, `weapon-list-all` |
| Game modes | `modes-a.json` (deathmatch + some objective modes), `modes-b.json` (others, choosing a mode, filters, rounds) | `mode-<name>`, `game-modes`, `mode-guide-*` |
| Timed mutators | `mutators-a.json` (A-N), `mutators-b.json` (N-Z) | `mut-a-*`, `mut-b-*` |
| Mutator system, filters, instant mutators, mutator vote | `mutators-c.json` | `mutators`, `mutator-list`, `mut-filters`, `instant-mutators`, `mut-instant-*` |
| Moves: hook, iron sights, kick/punch/slide/flips, grab, throw, holster, taunts, camera | `moves.json` | `grappling-hook`, `iron-sights`, `acrobatics`, `move-*` |
| Runes, pickups, health/armour, drops, spawn protection, crates, barrels, sentries | `items.json` | `runes`, `item-*` |
| Grave Bot use, commands, mode play, waypoints | `bots.json` | `bots-overview`, `bot-*` |
| Votes, RTV, option files | `voting.json` | `voting`, `vote-*` |
| Match flow, spawning, scoring, limits, teams, intermission, awards, hosting, configs, MOTD | `rules.json` | `rules-*` |
| HUD, client cvars, menus, scoreboard, screen effects, `hud.txt`, `titles.txt`, user messages | `hud.json` | `client-cvars`, `hud-*` |
| Server cvars (alphabetical, with defaults), client/server commands, impulses, skill cvars, config files | `cmds.json` | `cvar-list`, `cmd-*` |
| Maps (one page each, with `"overview": "<map>"` so the build embeds `redist/overviews/<map>.bmp`, add-ons from `add-ons/<map>/redist/overviews/`, above the facts table), rotation, hosting | `maps.json` | `maps-list`, `map-<name>` |
| Cold Ice entities, per-mode map requirements, FGD | `mapping-a.json` | `mapci-*` |
| Half-Life entities as Cold Ice changes them | `mapping-b.json` | `maphl-*` |
| Building, CI, server code tour, voting/mutator/awards code, recipes, known issues | `modding-a.json` | `sdk-*` |
| Client code tour, rendering, prediction, events, movement, Grave Bot source | `modding-b.json` | `sdk-*` |
| Single-player edition | `sp.json` | `single-player`, `sp-*` |

Find every mention before editing: grep the parts for the cvar, classname, mutator name or number, not only the
obvious page. A cvar typically appears on `cvar-list` (`cmds.json`), its system's page, `sdk-cvars-code`
(`modding-a.json`) and sometimes `start-faq` or `rules-server-setups`.

## Editing rules (short; BRIEF.md is the full set)

- Parts are UTF-8 JSON with LF endings, `indent=1`; each page's `html` is one JSON string (`\"`, `\n` escaped).
  Make small exact replacements; validate with `$null = [Text.Json.JsonDocument]::Parse((Get-Content F -Raw))` or just `Build-Manual` (a part that
  does not parse is a warning).
- Page fields: `id` (unique, `a-z0-9-`), `title`, `category` (one of the 15), `section`, `order`, `summary`,
  `keywords` (every word a reader might search), `html`, `entries` (one per searchable sub-item; `anchor` matches an
  `id=` in `html`). New cvars, commands, messages and rules get an entry and keywords.
- Links: `#/p/<page-id>[/<anchor>]`; to a page in another part only via the fixed ids in BRIEF.md, otherwise
  `<a data-search="term">`. The build turns a link to a missing page into a search and warns about it.
- The code wins. Write what the code does; when a doc or game file disagrees, say so on the page and add the item to
  `DOCS_VS_CODE.md`. When a release fixes an item there, move it to that file's "Fixed" list and rewrite the warning
  on the page as a short "Changed in vX.Y" note.
- Counts quoted in the manual (19 modes, 134 timed / 45 instant mutators, 53 weapon classes, 42 maps, 424 server
  cvars, titles.txt entries, page/entry totals in `README.md`) must be updated when they change.
- Mutator and instant numbers are written as "vX.Y index" because they are renumbered alphabetically; renumbering
  touches `mutator-list`, `instant-mutators`, the per-mutator pages and `sp.json`'s index table.
- Keep historical statements historical: "Added in v1.2", "New in v1.2", the `start-whats-new*` pages and map history
  bullets keep their version.

## "What's new" page: kept in step with the readme

Every change that adds a bullet to the current `vX.Y Features:` block of `redist/readme.txt` also adds it to the
manual's `start-whats-new-vXY` page (`start.json`; e.g. `start-whats-new-v13`), with its details and links, plus the
real changes on the system pages. The first feature of a release creates that page: id `start-whats-new-vXY`, title
and section "What's new in vX.Y", `order` one below the previous release's page (v1.3 is 105, v1.2's pages are
106-107), an `entries` item per topic. Fixes the readme leaves out (bug fixes, Grave Bot) go in its "Other changes".

## Per-release work (done by the `version-bump` skill, step 6a)

1. Check the finished release's `start-whats-new-vXY` page against the final readme block; add its row and entry to
   the `start-history` table if missing, and point the history intro at the new readme/changelog split.
2. Rename `ice_v<OLD_>` → `ice_v<NEW_>` and present-tense `v<OLD>` → `v<NEW>` across the parts (not historical
   mentions), including the `This manual covers version` line, liblist/gameinfo snippets and version strings.
3. Shift `changelog.txt:N` citations by the number of lines the bump inserted at the top of `changelog.txt`, and move
   `readme.txt:N` citations of the old feature list to their new `changelog.txt` lines.
4. Update `DOCS_VS_CODE.md` "Status" and `README.md` (version, counts, folder names), then `Build-Manual` and
   `Test-Manual`.

## Pitfalls

- `build.ps1` is stricter than the old `build.py`: page HTML may use only the allowed tags with quoted attributes and
  `&name;`/`&#n;` references. A bare `<` or `&`, an HTML comment or an unquoted attribute is an "unsupported markup"
  warning, which fails the build. Write `&lt;` and `&amp;`.
- `build.ps1` takes about 15 seconds (PowerShell is slower per token than Python); that is expected.
- Never edit `cir_manual.html` by hand or force-add it to git: it is gitignored and every package build overwrites it.
  Commit only the parts (and tools/assets).
- A blind `v1.2` → `v1.3` replace also rewrites historical text, section names ("v1.1 and v1.2 additions") and keyword
  lists; review what is left and protect historical phrases.
- The manual cites `file:line`. Lines drift when a file changes; update the citations you touch, and prefer function
  names in new text.
