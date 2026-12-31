# Cold Ice Remastered v1.3 — Manual

`cir_manual.html` is the complete manual for Cold Ice Remastered v1.3 and its open-source SDK. It is one
self-contained file that needs no internet; open it in any browser. It ships in the game folder as
`ice_v1_3/manual/cir_manual.html`.

Cold Ice Remastered is the winter-themed, deliberately silly, very fast Half-Life deathmatch mod by solidi and the
community, a rebuild of Cold Ice 1.75 from 1999. It is installed as six folders next to `hl.exe`:
- `ice_v1_3`: the game;
- `ice_v1_3_hd`: HD models;
- `ice_v1_3_sp`: the single-player edition;
- `ice_v1_3_german`, `ice_v1_3_russian` and `ice_v1_3_spanish`: Steam language overlays.

## Where the files are

This folder (`workspace/manual/` in the `solidi/hl-mods` repository) holds the manual's sources. They are not shipped.

| Path | What |
|---|---|
| `../redist/manual/cir_manual.html` | The built manual. It is generated from `source/` by every package build, is not committed (gitignored), and is the only manual file in the release package. |
| `source/parts/*.json` | The content, one file per area. Edit these. |
| `source/BRIEF.md` | The writing rules: page schema, allowed HTML, link rules and voice. |
| `source/tools/`, `source/assets/` | The build script, page template, icon tools and weapon pictures. |
| `DOCS_VS_CODE.md` | Where the docs and game files disagree with the code, with a status list for the current release. |

The update procedure (which part covers which system, how a release is bumped) is in `workspace/ai/manual.md`.

## How the first edition was written

The first edition (v1.2) was written by a community contributor from these sources, all read only:
- **The SDK:** the `solidi/coldice-remastered` repository at tag `ciremastered-v1.2.0`, the exact v1.2 release.
  For v1.3 every code change since then (the `workspace/src` and `workspace/grave-bot-src` history) was checked and
  the pages it affects were updated; see the "Status in v1.3" list at the top of `DOCS_VS_CODE.md`.
  It contains the server (`ice.dll`), the client (`client.dll`), shared code, tools and build files.
- **The installed game folders:**
  - all the text files of `ice_v1_2`;
  - its 42 maps and their entity data;
  - everything inside `pak0.pak`;
  - the text files of the single-player and language folders;
  - a listing of the HD folder.

  The manual takes no values from the player's own configuration files.
- **Grave Bot's public source:** the `solidi/grave_bot` repository, used as a reference for the bots. The game loads
  Grave Bot first, and Grave Bot then loads `ice.dll`. Its source is not part of the SDK, and the repository has no
  v1.2 tag; the pages say so where they rely on it.

Every number and behaviour in the manual was checked against the code. Some documents say something different from
the code: `readme.txt`, `changelog.txt`, the command lists, the mode texts, the vote option files, `titles.txt`, the
FGD, the code comments. Where that happens, the manual follows the code and `DOCS_VS_CODE.md` lists the disagreement.

## What it covers

480 pages and 5,729 indexed topics, in fifteen categories:

- **Getting started:**
  - what Cold Ice Remastered is, its history and credits;
  - what's new in v1.3, and the readme's v1.2 feature list checked point by point;
  - the six folders and how they stack, installing and launching;
  - the language overlays;
  - `liblist.gam` and `gameinfo.txt` line by line;
  - every file in the folder and in `pak0.pak`;
  - a first game, the default keys, the command menu, a glossary and a FAQ.
- **Weapons:**
  - all 53 weapon classes in seven HUD slots, from fists and the rocket crowbar to the nuke, the dual weapons and the
    Vice;
  - for each one: real numbers from the code, fire modes, iron sights, dual and throw behaviour, game modes, mutators,
    skins, voice lines, HUD, bots and bugs;
  - guides to getting, dropping, dual-wielding and throwing weapons, iron sights, skins, the view model, damage,
    auto-switch and announcements;
  - every ammo type and ammo entity, and a gallery of the HUD pictures.
- **Game modes:**
  - all 19 modes: free-for-all, teamplay, arena, last man standing, gun game, instagib, snowball fight, horde, cold
    spot, cold skulls, CTF, capture the chumtoad, kick the snowball, loot, busters, chilldemic, Jesus vs Santa,
    prop hunt and shidden;
  - how modes are chosen, voted, randomised and configured.
- **Mutators:**
  - how mutators start, stack and end, chaos mode, the vote and the HUD;
  - which game modes block which mutators;
  - all 134 timed mutators and all 45 instant mutators.
- **Moves & abilities:**
  - the grappling hook and iron sights;
  - kicks, punches, slides, flips, rolls, the hurricane kick and wall climbing;
  - the off-hand grenade, force grab, throwing, holstering, taunts, feigning death, third person and spectating.
- **Items & runes:**
  - every rune and pickup, health and armour;
  - what fragged players drop, spawn protection;
  - interactive objects, barrels, loot crates and sentries.
- **Bots:**
  - Grave Bot: adding bots, every command and setting, skill, aim and reaction;
  - weapons, how bots play each mode and mutator, bot votes;
  - waypoints, and the known problems.
- **Voting:**
  - the end-of-game vote sequence and the rock-the-vote keywords;
  - the mode, map, mutator, game-option, server-option and bot-option votes;
  - the option files, the networking behind them, and the quirks.
- **Game rules & servers:**
  - how a match runs, spawning, scoring, limits, teams and intermission;
  - awards, voice-overs, weather and fog;
  - listen and dedicated servers, config files and logging.
- **HUD & interface:**
  - every HUD element and every client cvar;
  - the scoreboard and awards, the menus, the tips, the screen effects and the sounds;
  - `hud.txt`, `titles.txt`, localisation, and every user message.
- **Commands & settings:** every server cvar (423, with defaults), every client and server command, impulses, cheats,
  the skill settings and the config files.
- **Maps:** all 42 maps, each with its modes, spawns, weapons, items, special entities, environment, files and oddities.
- **Mapping:**
  - Cold Ice's own entities and what each game mode needs from a map;
  - every Half-Life entity it keeps, with Cold Ice's changes;
  - the FGD checked against the code.
- **Modding & SDK:**
  - building on Windows and Linux (including the missing build properties below) and the CI;
  - code tours of the server and client;
  - the mutator, voting and awards code;
  - user messages, events and movement;
  - recipes, Grave Bot's source, and every TODO.
- **Single player:**
  - the `ice_v1_3_sp` edition: installing and the chapter menu;
  - the rules and weapons in single player;
  - mutators and the GoldenEye cheats;
  - saving, monsters, skill levels, and modding notes.

## How to use it

- **Search** (press `/`): type any weapon, mode, mutator, map, classname, command, cvar or idea. Suggestions appear as
  you type, Enter shows all results, and misspellings get a "did you mean".
- **Random page** (press `R`) opens a random topic.
- **A–Z** lists every page and topic alphabetically.
- Every page has a contents rail, related pages, previous/next links and copy buttons on console examples. The weapon
  pictures are cut from the game's own HUD sprites.

## Rebuilding after changes

From `workspace/` in PowerShell 7 (`pwsh`, which the other build scripts use too; nothing else to install):

```powershell
Import-Module .\powershell\Test-Manual.psm1 -Force
Build-Manual $PWD               # writes redist\manual\cir_manual.html (creates the folder), fails on any build warning
Test-Manual $PWD ice_v1_3       # the release check: right version, nothing else in redist\manual
```

`Build-Release.ps1` and the `verify_manual` job of `.github/workflows/package.yml` run both, so every package carries a
manual built from the current sources. The HTML is gitignored: commit the parts, not the HTML.

Everything needed to rebuild is in `source/`:

- **`source/BRIEF.md`:** the writing rules every part follows: schema, allowed HTML, link rules, what the game is and
  where the files come from.
- **`source/parts/*.json`:** the manual's content, one file per area. Edit these.
- **`source/assets/icons/*.png`:** the weapon pictures, cut from the sprites in `pak0.pak` at the places each
  `sprites/weapon_*.txt` gives. `source/assets/iconmap.json` says where each came from.

  Eight weapons have no list in the mod and use Half-Life's from `valve/sprites`. Nine pictures come from Half-Life's
  own `640hud2.spr`/`640hud3.spr`, because the mod doesn't ship those sheets, so they show Half-Life's art.

  To remake the pictures, you need Python 3 with Pillow and `spr2png.py` (next to the script). This is the only
  step that needs Python, and only when a weapon's HUD picture is added or changes; the PNGs are committed:
  1. Extract `pak0.pak` and put its `sprites` folder in one folder.
  2. In another folder, put Half-Life's `valve/sprites/640hud*.spr` and Half-Life's `weapon_357.txt`,
     `weapon_9mmar.txt`, `weapon_shotgun.txt`, `weapon_crossbow.txt`, `weapon_gauss.txt`, `weapon_egon.txt`,
     `weapon_hornetgun.txt` and `weapon_tripmine.txt`.
  3. Run:

  ```
  python3 source/tools/make_icons.py "<pak0 sprites>" "<valve 640hud*.spr + the eight lists>" source/assets all
  ```

- **`source/tools/build.ps1`:** merges the parts into one HTML file. It sanitises the HTML, resolves links (a link to
  a missing page becomes a search link), builds the search index and embeds the icons and the map overviews (each map page's `overview` key:
  `redist/overviews/<map>.bmp` re-encoded as an indexed PNG, about 280 KB each; `-OverviewsDir` overrides the folder). An add-on map's
  BMP is gitignored there until `Copy-Addons` runs, so the build falls back to `add-ons/<map>/redist/overviews/<map>.bmp`
  (`-AddOnsDir`); without the private add-ons submodule those five pages warn, so the CI `verify_manual` job fetches it. Warnings are printed at the
  end; `Build-Manual` fails on any. It needs PowerShell 7 only, and takes about 15 seconds. It was ported in v1.3
  from the first edition's `build.py` and gives the same output byte for byte, but it is stricter: a bare `<` or
  `&`, an HTML comment or an unquoted attribute in a page is a warning.

  ```
  pwsh source/tools/build.ps1 source/parts source/assets/icons source/tools/template.html ../redist/manual/cir_manual.html
  ```

- **`source/tools/template.html`:** the page design (with its favicon) and the search, random and index code.
- **`source/tools/bsp_ents.py`** (optional, Python 3): dumps the entity lump of every map in a folder to text, plus a summary JSON. The map
  and mapping pages were written from this data.

  ```
  python3 source/tools/bsp_ents.py "<Half-Life>/ice_v1_3/maps" maps_ents
  ```

## DOCS_VS_CODE.md

`DOCS_VS_CODE.md` lists every place where something disagrees with the code; the manual follows the code. Its first
section lists the ones a player, host or mapper will notice. Its "Status in v1.3" list at the top says which were
fixed in v1.3 (a winning Teamplay vote used to load Free for All; Grave Bot used to need the exact folder name). Among
those still open:
- **Votes and modes:**
  - `mp_randomgamemodes` overrides every mode vote;
  - the message of the day is never sent.
- **Mutators:**
  - chaos adds one mutator at a time, not three;
  - while any mutator runs, a player can spawn at the world origin in single player or on maps without deathmatch
    spawns;
  - several mutator descriptions don't match what the code does.
- **Weapons:**
  - the weapon respawn shuffle never re-rolls the .357 and has a missing comma;
  - walking over a weapon you can't take deletes it;
  - `cl_awt`, `fog_on`/`fog_off` and several documented options do nothing in the released game.
- **Bots:**
  - Grave Bot refuses `addbot` while `sv_defaultbots` is 0;
  - the turrets mutator makes bots hold fire.
- **Building:** a Windows build straight from the SDK leaves out the grappling hook and the guarded weapons. The
  Visual Studio project expects `$(GrapplingHook)` and `$(Weapons)` properties that the repository never defines; the
  Linux Makefile defines them.

Its last section lists the claims corrected while checking the writers' work.

When you extend Cold Ice Remastered, add or edit pages in the matching part file (or add a new
`source/parts/<name>.json` with the same schema), run `Build-Manual` to check it builds with no warnings, and commit the
parts (the HTML is generated by the package build). The manual moves
in lockstep with the game, like `readme.txt`: `workspace/ai/manual.md` says which part covers which system.
