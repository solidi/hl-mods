# Cold Ice Remastered Manual — writer's brief (read all of it)

> **Maintaining the manual in this repository (v1.3 and later).** This brief was written for the first edition, built
> from v1.2 in a separate workspace; its `/home/claude/...` paths are that workspace. Here the same sources are:
> SDK `workspace/src`, Grave Bot `workspace/grave-bot-src`, game files `workspace/redist` (+ `redist_hd`, `redist_sp`,
> `redist_de`, `redist_es`, `redist_ru`), maps `workspace/maps`. Parts are `workspace/manual/source/parts/*.json`; the
> build writes `workspace/redist/manual/cir_manual.html`, the only manual file that ships. The build is now
> `tools/build.ps1` (PowerShell 7), not `build.py`; it accepts only quoted attributes and escaped `<`/`&`. Grave Bot's
> source is the `workspace/grave-bot-src` submodule. The procedure for updating
> the manual with a code or content change, and which part covers which system, is `workspace/ai/manual.md`. The
> schema, HTML and link rules below still apply unchanged. Where the brief says "v1.2", read "the current release".

You are one of several writers producing one part of a complete, extensive **manual** for **Cold Ice Remastered
v1.3** (by solidi and the community; a rebuild of the 1999 Half-Life mod Cold Ice 1.75; Steam's Half-Life folders
`ice_v1_2`, `ice_v1_2_hd`, `ice_v1_2_sp`, `ice_v1_2_german`, `ice_v1_2_russian`, `ice_v1_2_spanish`). The parts are
merged into one offline HTML manual with pages, a sidebar, keyword search and a "Random page" button. The owner
will extend the game later, so the manual must cover **everything in the SDK and the game folders**: players,
server hosts, mappers and modders all use it.

## What Cold Ice Remastered is, technically (everyone must get this right)

- A winter-themed, deliberately silly, very fast Half-Life deathmatch mod with its **open source** SDK (the
  `solidi/coldice-remastered` GitHub repository, checked out at tag **`ciremastered-v1.2.0`**, the exact v1.2
  release). Server library `dlls/` → **`ice.dll` / `ice.so`**; client `cl_dll/` → `client.dll` / `client.so`.
- **Grave Bot**: the main folder's `liblist.gam` and `gameinfo.txt` load `gamedll "dlls/grave_bot.dll"`
  (`gravebot.so` on Linux), a bot DLL that sits between the engine and the game and loads `dlls/ice.dll` itself
  (`gravebot/dlls/h_export.cpp:144-177`). Its source is **not** in the SDK; the editor cloned the public
  `solidi/grave_bot` repository (latest commit 3 Dec 2026, no v1.2 tag) to `/home/claude/ciman/gravebot` as a
  reference — say "Grave Bot's source (a separate repository)" when you rely on it. `game_shared/bot/` (Valve's
  Counter-Strike bot code) is in the tree but **not built** (not in either project file or Makefile).
- Game rules (`dlls/gamerules.cpp` `InstallGameRules`, which first runs `exec game.cfg` — the folder ships no
  `game.cfg`): single player (`deathmatch 0`) → `CHalfLifeRules`; `mp_teamplay` > 0 → `CHalfLifeTeamplay`;
  otherwise `g_GameMode` (from `mp_gamemode`) picks one of **19 game modes** (`common/const.h` `GAME_*`: ffa, arena,
  lms, busters, chilldemic, coldskull, coldspot, ctc, ctf, gungame, horde, instagib, jvs (code: `GAME_ICEMAN`,
  `CHalfLifeJesusVsSanta`), kts, loot, prophunt, shidden, snowball, teamplay), each in `dlls/<mode>_gamerules.cpp`
  (snowball has no class of its own — check how it is done). Every mode has a description in `modes/<mode>.txt`
  and objective lines in `objectives.txt`.
- **Mutators**: 134 timed mutators (`common/const.h` `MUTATOR_*`, names in `g_szMutators[]`,
  `dlls/gamerules.cpp:68`; client copy `sMutators[]` in `cl_dll/vgui_TeamFortressViewport.cpp`) and 45 **instant
  mutators** (`enum instant_mutator_e`, `dlls/gamerules.cpp:2641`, applied with `sv_addinstantmutator <index>`).
  Both lists are alphabetical and renumbered on purpose each release (`.github/copilot-instructions.md`), so in
  the manual **use mutator names**, give numbers only as "v1.2 index". Modes filter mutators in
  `MutatorAllowed` overrides. The numbered lists are in `workspace/ai/mutator_system.md` (§8 timed, §3.3 instant).
- Weapons: 55 ids (`dlls/weapons.h:89-144`), **53 weapon classes**, HUD slots 0–6 (= HUD 1–7). Aliases (two
  classnames, one class): `weapon_glock` = `weapon_9mmhandgun`, `weapon_python` = `weapon_357`, `weapon_mp5` =
  `weapon_9mmAR`, `weapon_ashpod` = `weapon_portalgun`. Many weapons have a dual version (`impulse 205` swaps).
  The aliases rename themselves at spawn (glock → `weapon_9mmhandgun`, mp5 → `weapon_9mmAR`, python → `weapon_357`, portalgun → `weapon_ashpod`), so the HUD list is always the renamed one.
- Player mechanics that are central to the mod: off-hand grappling hook (`+hook`), iron sights (`+ironsight`),
  kick/punch/slide/flips/rolls/hurricane kick/wall climb (`sv_acrobatics`, `impulse 206-214`), force grab
  (`impulse 215`), throwing weapons (`impulse 216`), holstering (`impulse 219`), taunts, feigning death, runes
  (`mp_allowrunes`), votes (map, mode, mutators, game/server/bot options, rtv), awards and a GoldenEye-style
  scoreboard, lots of client visual options and mutator screen effects (`cl_dll/mutator_*.cpp`, imgui).
- `ice_v1_2_sp` is a separate **single-player** game (`liblist.gam`: `type "singleplayer_only"`,
  `fallback_dir "ice_v1_2"`, its own `dlls/ice.dll` — the same SDK built for single player) for playing Half-Life's
  campaign (`resource/chapter.cfg`) with Cold Ice's weapons and mutators. `ice_v1_2_hd` holds HD view/world
  models; the language folders are Steam language overlays (multiplayer only, per readme).

## Source material (read-only — NEVER modify anything there)

- **SDK: `/home/claude/ciman/src`** (git checkout of the repository the owner named): `README.md` (mostly Valve's
  licence text), `.github/copilot-instructions.md` (developer rules: lists that must move together, mode filters),
  `.github/workflows/{windows,linux}.yml`, `projects/readme.txt`, `projects/vs2019/` (`hldll` = ice.dll, `hl_cdll`
  = client.dll), `linux/Makefile*`, `dlls/` (+`wpn_shared/`), `cl_dll/` (+`hl/`), `pm_shared/`, `common/`,
  `engine/`, `network/`, `public/`, `game_shared/`, `utils/`, `lib/`, `dmc/` and `ricochet/` (Valve's Deathmatch
  Classic and Ricochet sources, kept from Valve's SDK; not part of Cold Ice), `game/` (dmc/ricochet data).
  `external/imgui` and `external/stb` are **git submodules that were not fetched** here (empty folders): never
  claim the SDK lacks them; `external/SDL2` is present. The SDK has **no design docs** of its own; its "docs" are
  code comments plus the text files of the game folder. Valve's Half-Life SDK 2.3 is at `/home/claude/sdk23` — use
  it only to tell what Cold Ice changed. Describe Cold Ice's code, not Valve's.
- **Game files: `/home/claude/ciman/game`** (copied from the installed `ice_v1_2`): `liblist.gam`, `gameinfo.txt`,
  `readme.txt` (v1.2 feature list — long, check it), `changelog.txt` (every release since 1.0), `credits.txt`,
  `client_commands.txt`, `server_commands.txt`, `objectives.txt`, `modes/*.txt` (20 files incl. `random.txt`),
  `gameoptions.txt`, `serveroptions.txt`, `botoptions.txt` (vote option definitions), `commandmenu.txt`,
  `titles.txt`, `skill.cfg`, `listenserver.cfg`, `mapcycle.txt` (map `\size\` tags), `motd.txt`, `delta.lst`,
  `settings.scr` (Create Server options; use it only for which options exist), `coldiceremastered.fgd` (the
  mapping FGD), `grave_bot.cfg`, `grave_bot_commands.txt`, `grave_bot_names.txt`, `grave_bot_readme.txt`,
  `gfx/shell/kb_act.lst`, `kb_def.lst`, `media/StartUpVids.txt`, `resource/*.res`, `resource/*Layout.txt`,
  `resource/ice_v1_2_english.txt` (menu strings); `maps/<map>.txt` (map descriptions) and `maps/<map>_detail.txt`
  (detail-texture lists) for all 41 maps; `maps/*.bsp` (41 maps) with their entity lumps extracted to
  `game/maps_ents/<map>.ent` and `maps_summary.json`; `overviews/<map>.txt`; `models/player/*/` listing.
  Not copied: `config.cfg`, `user.scr` (player configuration), the wads, `gfx/detail`, `gfx/env` skies,
  `resource/background` pictures, `media/*.mp3/.webm`, `aurora/*.aur` (particle definitions — names in the listing),
  `events/*.sc`, the DLLs, the maps' `.res`/`.gbw` (Grave Bot waypoints). `/home/claude/ciman/_listings/` has the
  full folder listing (`folder.txt`), the HD/SP/language folder listing (`hd_and_sp.txt`) and the contents of
  `pak0.pak` (`pak0.txt`, 637 files: models, sounds, sprites incl. `hud.txt` and 45 `weapon_*.txt`).
  The extracted pak is at **`/home/claude/ciman/pak/`** (read models, sounds, `sprites/*.txt` there).
- **Other folders:** `/home/claude/ciman/lang/{german,russian,spanish}/` (each: `client_commands.txt`,
  `commandmenu.txt`, `motd.txt`, `objectives.txt`, `server_commands.txt`, `titles.txt`,
  `resource/ice_v1_2_<language>.txt`; their `modes/*.txt` exist but were not copied) and `/home/claude/ciman/lang/sp/`
  (`liblist.gam`, `readme.txt`, `resource/chapter.cfg`, `resource/GameMenu.res`).
- **Personal data rule**: the player's own configuration and saves were not copied. Never quote values from
  `config.cfg`, `user.scr` or a player's settings; use `settings.scr` only for which options exist. Never mention
  the owner's personal files or folders named after the owner.
- When docs and code disagree, the code wins. Check every name, default, range and number against the code (cvar
  defaults: their registration in `dlls/game.cpp` — 423 cvars — or `cl_dll/hud.cpp` / other client files). Never
  invent a feature, value or command; if something cannot be confirmed, leave it out.

## Audience and voice

Plain, friendly, precise English. Explain what a thing does in the game, how to use it, what the options are, and
give concrete examples (console lines, binds, a typical situation, a keyvalue block from a real map).
- Player / host categories: no developer internals unless a host or curious player really needs one. Numbers are
  welcome (damage, rates, ammo, durations, speeds), taken from the code (`skill.cfg` and the `sk_*` cvars where the
  code reads them).
- Mapping and Modding & SDK categories: technical detail is welcome (classnames, keyvalues, file paths, functions).
Be complete. Don't pad. The mod is humorous; you may keep its tone light, but stay precise.

## Output: one JSON file

Write your part to `workspace/manual/source/parts/<your-part-id>.json` in this repository; the build reads every
`*.json` there and nothing else. To change an existing part, edit that file in place with small exact replacements
(keep its one-space indent and UTF-8 text unescaped, so the diff stays small). Keep scratch files outside the
repository, e.g. in a folder under your system temp directory (`$env:TEMP` on Windows, `/tmp` elsewhere), never
under `workspace/`. Finish with `Build-Manual` from `workspace/` (`Import-Module .\powershell\Test-Manual.psm1;
Build-Manual $PWD`, PowerShell 7): a part that does not parse, a broken link or a bad anchor is a warning, and the
build fails on any warning. (The first edition was written in a separate workspace under `/home/claude/ciman/`
with Python; neither is used here.)

```json
{
  "part": "<your-part-id>",
  "pages": [
    {
      "id": "weapon-deagle",
      "title": "Desert Eagle",
      "category": "Weapons",
      "section": "Slot 2: pistols & SMGs",
      "order": 230,
      "summary": "One sentence, shown in search results and lists.",
      "keywords": ["deagle", "desert eagle", "weapon_deagle", "pistol", "laser"],
      "icon": "weapon_deagle",
      "html": "<p>...</p><h3 id=\"primary\">Primary fire</h3>...",
      "entries": [
        {"anchor": "primary", "name": "Desert Eagle: primary fire", "summary": "Damage and rate.", "keywords": ["fire"]}
      ]
    }
  ]
}
```

Field rules:
- `id`: lowercase, `a-z0-9-` only, globally unique, starting with your part's prefix (given in your task), or one of
  the fixed ids your task gives you.
- `category`: exactly the category named in your task. `section`: a group inside the category (the sidebar groups
  pages by it; use the sections your task names, or a handful of your own, not one per page). `order`: a number to
  sort pages (sections are ordered by their lowest page order, pages inside a section by order).
- `keywords`: every word a reader might type to find this page: names, aliases, classnames, cvar/command names,
  common misspellings, related concepts. 5–40 words.
- `icon` (optional, weapon pages only): `weapon_<name>` exactly as the HUD list file is named, one of:
  `weapon_12gauge weapon_357 weapon_9mmar weapon_9mmhandgun weapon_ashpod weapon_cannon weapon_chaingun
  weapon_chainsaw weapon_chumtoad weapon_crossbow weapon_crowbar weapon_deagle weapon_dual_chaingun
  weapon_dual_deagle weapon_dual_flamethrower weapon_dual_glock weapon_dual_hornetgun weapon_dual_mag60
  weapon_dual_railgun weapon_dual_rpg weapon_dual_sawedoff weapon_dual_smg weapon_dual_usas weapon_dual_wrench
  weapon_egon weapon_fingergun weapon_fists weapon_flamethrower weapon_freezegun weapon_gauss weapon_glauncher
  weapon_gravitygun weapon_handgrenade weapon_hornetgun weapon_knife weapon_mag60 weapon_nuke weapon_railgun
  weapon_rocketcrowbar weapon_rpg weapon_satchel weapon_sawedoff weapon_shotgun weapon_smg weapon_snark
  weapon_sniperrifle weapon_snowball weapon_tripmine weapon_usas weapon_vest weapon_vice weapon_wrench
  weapon_zapgun`. Eight weapons have no list in the mod and use Half-Life's from `valve`
  (`weapon_357 weapon_9mmar weapon_shotgun weapon_crossbow weapon_gauss weapon_egon weapon_hornetgun
  weapon_tripmine`), Nine HUD pictures come from sheets the mod does not ship (`640hud2.spr`: crossbow, gauss, egon, hornetgun, rpg; `640hud3.spr`: handgrenade, satchel, tripmine, snark), so the game shows Half-Life's own art for them; all other lists point into Cold Ice's own sheets in `pak0.pak`. The glock's page
  uses `weapon_9mmhandgun`, the python's `weapon_357`, the MP5's `weapon_9mmar`.
- `overview` (optional, map pages only): the map name, e.g. `"overview": "brr_dm"`. The build embeds the game's
  spectator overview `redist/overviews/<map>.bmp`, or an add-on's `add-ons/<map>/redist/overviews/<map>.bmp` (as a lossless indexed PNG, the green key colour made
  transparent) and the page shows it above its facts table. A missing or non-8-bit BMP is a build warning.
- `entries` (important for search): one entry for every sub-thing inside the page a reader could search for —
  every command, cvar, keyvalue group, fire mode, mutator, menu item, message. `anchor` must match an `id="..."`
  you put on an element in `html` (a heading, a table row `<tr id=...>`, or a `<div id=...>`). Anchors are unique
  within the page, `a-z0-9-` only. `summary` one short sentence.
- `html`: only these tags: `h2 h3 h4 p ul ol li table thead tbody tr th td code pre strong em a br div span kbd
  blockquote`. Allowed attributes: `id` (anchors), `class` on `div`/`span`/`table`, `href` and `data-search` on `a`.
  Don't put the page title in `html` (the manual shows it). Start with a short introduction paragraph.
  - Callout boxes: `<div class="tip">…</div>`, `<div class="note">…</div>`, `<div class="warn">…</div>`.
  - Console / config examples: `<pre>` blocks, one command per line.
  - Key/value facts: `<table class="facts"><tr><th>Damage</th><td>34</td></tr>…</table>`.
  - Command/cvar/keyvalue tables: `<table class="cmds"><thead><tr><th>Name</th><th>Default</th><th>Values</th>
    <th>What it does</th></tr></thead><tbody><tr id="mp-gamemode"><td><code>...</code></td>…`.
- Links: to a page **of your own part**: `<a href="#/p/PAGE-ID">text</a>` (optionally `#/p/PAGE-ID/ANCHOR`). Fixed
  ids you may link to from any part:
  - weapons `#/p/weapon-NAME`, NAME = the weapon's primary classname without `weapon_`, lowercase, `_` → `-`:
    `fists crowbar knife wrench chainsaw rocketcrowbar gravitygun fingergun glock python deagle mag60 smg dual-smg
    sawedoff zapgun mp5 shotgun 12gauge usas crossbow sniperrifle chaingun freezegun rpg gauss egon hornetgun
    railgun glauncher cannon nuke handgrenade satchel tripmine snark chumtoad vest snowball flamethrower ashpod
    dual-deagle dual-glock dual-mag60 dual-sawedoff dual-usas dual-wrench dual-chaingun dual-flamethrower
    dual-hornetgun dual-railgun dual-rpg vice`, and `#/p/weapon-list-all` (every weapon in one table);
  - game modes `#/p/mode-NAME`: `ffa teamplay arena lms gungame instagib snowball horde coldspot coldskull ctf ctc
    kts loot busters chilldemic jvs prophunt shidden`, and `#/p/game-modes` (overview, choosing a mode);
  - `#/p/mutators` (how mutators work), `#/p/mutator-list` (every timed mutator, one table), `#/p/instant-mutators`;
  - `#/p/grappling-hook`, `#/p/iron-sights`, `#/p/acrobatics` (kicks, slides, flips, wall climb);
  - `#/p/runes`, `#/p/bots-overview`, `#/p/voting`, `#/p/cvar-list` (every server cvar, alphabetical),
    `#/p/client-cvars` (every client cvar), `#/p/maps-list` (all 41 maps), `#/p/single-player`.
  To anything else (another part's command, entity, mutator, item, feature): `<a data-search="term">text</a>` — the
  manual turns it into a search for that term (use a term that will really be found: a classname, command, cvar,
  mutator or entity name). Never guess another part's page ids.

## Quality bar

- Complete: cover every item in your scope. First make a list of what your scope contains (from docs AND code AND
  game files), then write a page or entry for each, and at the end check the list off. In your final message report
  the counts (pages, entries) and anything you had to leave out and why. Also list any place where the docs
  (readme.txt, changelog.txt, client_commands.txt, server_commands.txt, objectives.txt, modes/*.txt, the option
  files, the FGD, titles.txt, code comments) and the code disagree, or the game files and the code disagree
  (file:line for each; it helps the owner).
- Accurate: names, defaults, ranges and numbers checked against the code.
- Useful: what it does, how to use it, examples, tips, related things (links).
- Page size: one coherent topic per page; long reference lists may be split into several pages in the same section.
