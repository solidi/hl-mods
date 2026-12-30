---
name: improve-gamemode
description: >-
  Fix or rebalance a Cold Ice Remastered game mode from a terse report: the
  mode name plus one problem or a list of playtest problems. Locates the
  mode's context doc and server gamerules, finds root causes and patches them,
  then reviews Grave Bot against the change (the increment first, then a quick
  scan of the mode's bot AI against the current rules) and patches what is
  broken, builds, updates the mode doc, the game manual and the readme's Gameplay
  Improvements notes, then commits the round on one same-named branch per
  repo (submodules first, then the parent) and asks the user to test; repeats
  until the user is done. Never pushes.
---

# Improve game mode skill

The user gives a **mode** and **problems** (one sentence each is normal, for
example "loot: crates spawn behind fences; rounds end by elimination; 3 min
feels long"). The user is deliberately terse: do the research yourself and
don't ask for detail you can find in the code. Ask only for a real design
choice that the code and the problem statement don't settle, and offer a
recommended option. For everything else pick a sensible default and say so in
the report.

Work the problems in order. If one changes the picture for a later one (for
example, respawns change whether a timer still feels long), say so and adapt,
or ask whether to go ahead with the later one.

The work runs as a **cycle**: branch once (step 0), then each round of
problems is patch → bot review → build → docs → commit → ask the user to
test (steps 1-8). The user's test feedback, or new problems, start the next
round on the same branch. The cycle ends when the user says it's done. The
user pushes and opens the PR; never push or open a PR yourself.

## 0. Branch (once, at the start)

Choose one branch name for the whole effort, made of the mode plus the main
improvement, lower-case and hyphenated, for example
`loot-reachable-crates-and-respawns` or `ctf-flag-return-pacing`. Use the
**same name in every repo you touch**:

- the parent `hl-mods` repo (docs, readme, `titles.txt`, briefings, skills)
  always gets the branch;
- `workspace/src` (`coldice-remastered`) when server or client code changes;
- `workspace/grave-bot-src` (`grave_bot`) when bot code changes.

Before branching, run `git status` and `git branch --show-current` in each
repo. A submodule is often on a detached HEAD at the pointer the parent
records: branch from there (`git switch -c <name>`). If a repo already has
uncommitted changes you didn't make, or is already on a feature branch,
stop and ask how to proceed rather than carrying the changes along or
switching away from that branch. If a later round first touches a repo that
has no branch yet, create the same-named branch there at that point. On
later rounds, confirm each repo is still on the branch before editing.

## 1. Locate

Map the mode to its files. The doc is the starting point. The code is the
truth: **verify every doc claim you rely on against the code**, because old
comment-outs and later edits leave docs stale.

| Mode (`GAME_*` in `workspace/src/common/const.h`) | Doc (`workspace/ai/`) | Server (`workspace/src/dlls/`) | Bot entry points (`workspace/grave-bot-src/dlls/`) |
|---|---|---|---|
| Arena | `arena_gamerules.md` | `arena_gamerules.cpp` | `BotArenaThink` |
| Busters | `busters_gamerules.md` | `busters_gamerules.cpp` | `BotBustersThink` |
| Chilldemic | `chilldemic_gamerules.md` | `chilldemic_gamerules.cpp` | (generic, team via model) |
| Cold Skull | `coldskull_gamerules.md` | `coldskull_gamerules.cpp` | `BotColdskullThink` |
| Cold Spot | `coldspot_gamerules.md` | `coldspot_gamerules.cpp` | `BotColdSpotThink` |
| CtC | `ctc_gamerules.md` | `ctc_gamerules.cpp` | `BotCtcThink` |
| CtF | `ctf_gamerules.md` | `ctf_gamerules.cpp` | `BotCtfThink` |
| Gun Game | `gungame_gamerules.md` | `gungame_gamerules.cpp` | (generic) |
| Horde | `horde_gamerules.md` | `horde_gamerules.cpp` | `BotHordeThink` |
| Instagib | (none: create) | `instagib_gamerules.cpp` | (generic) |
| Jesus vs Santa (`GAME_ICEMAN`) | (none: create) | `jvs_gamerules.cpp` | (generic) |
| KtS | `kts_gamerules.md` | `kts_gamerules.cpp` | `BotKtsThink` |
| LMS | `lms_gamerules.md` | `lms_gamerules.cpp` | `BotLmsThink` |
| Loot | `loot_gamerules.md` | `loot_gamerules.cpp` | `BotLootThink`, `BotLootPreUpdate` |
| Prop Hunt | `prophunt_gamerules.md` | `prophunt_gamerules.cpp` | `bot_prophunt.cpp` |
| Shidden | `shidden_gamerules.md` | `shidden_gamerules.cpp` | `bot_shidden.cpp` |
| Snowball | `snowballfight_gamerules.md` | (base `multiplay_gamerules.cpp`; grep `GAME_SNOWBALL`) | (generic) |
| FFA / Teamplay | `gamerules.md` | `multiplay_gamerules.cpp` / `teamplay_gamerules.cpp` | (generic) |

If a row looks wrong, grep for the `GAME_<MODE>` constant and `Is<Mode>()` in
both repos. Then:

- Read the mode doc. For a large doc, grep its `## ` headings and read only
  the sections you need. Read [gamerules.md](../../../workspace/ai/gamerules.md)
  only for the hierarchy, cross-DLL `fuser4`/`RADAR_*` conventions or the bot
  integration checklist.
- In the server file, find the methods the problems touch (`Think`,
  `StartRound`/`EndRound`, `PlayerKilled`, `PlayerSpawn`, `FPlayerCanRespawn`,
  spawn/placement helpers, `CanHave*`). Read the header for state members.
- Grep the bot sources for `GAME_<MODE>` to list every hook (think, pre-update,
  `BotFindItem` bypass, waypoint goal, combat overrides, `UTIL_GetTeam`).

## 2. Diagnose and patch the server

For each problem write down the root cause, naming the function, before you
change anything. Prefer the smallest fix that removes the cause. A
rebalancing request (pacing, scoring, elimination) can be a design change:
keep it inside the mode and explain the trade-off.

Rules that have bitten before:

- **Mode-local tuning.** Use named `static const` values in the mode's `.cpp`.
  Do not change a shared cvar's default (`mp_roundtimelimit`, `mp_fraglimit`,
  ...): other modes read it. Add a new cvar only when the user asks, and then
  follow the cvar checklist (`server_commands.txt` + overlays, `settings.scr`,
  `#Ice_*` resource tokens). Values the user tested may come from a local
  untracked `redist/server.cfg`, so check before you assume a default.
- **Damage callbacks.** `PlayerKilled`/`TakeDamage` run inside the attacker's
  `Fire()`. Never respawn, strip or give weapons there. Set a flag or timestamp
  and act from the gamerules `Think` (or let `FPlayerCanRespawn` +
  `PlayerDeathThink` do the respawn).
- **Per-player state.** Prefer an `ENTINDEX`-indexed array on the gamerules
  (reset in `StartRound`, `ClientDisconnected`, `EndRound`) over a new
  `CBasePlayer` member. If you add a member, reset it in `ClientPutInServer`
  or `Spawn`.
- **Traces.** A `UTIL_TraceLine` (hull 0) ignores CLIP brushes. Placement or
  reachability tests must use `human_hull` sweeps from known-reachable anchors
  (spawns, players, map items). See Loot's `FindSafeFloorPosition`.
- **Round flow.** Anything that changes who is "alive" must be mirrored in the
  round-end check, the scoring loops and the bot's view (see step 3).
- **Player-facing text.** Server prints use `#CI_*` tokens in
  `workspace/redist/titles.txt` and the `redist_ru`, `redist_de`, `redist_es`
  copies (same `%s` count, numbers through `UTIL_dtos1..4`). Objective lines
  use `#O_*` keys in `objectives.txt`. Follow the `localization` skill for
  encodings and character rules. If the rules a player sees change, update
  `redist*/modes/<mode>.txt` in all four languages too.
- **CRLF files.** Git Bash `sed -i` strips every CR from the file. Insert into
  `titles.txt`/`modes/*.txt` with PowerShell (`[IO.File]` with UTF-8 without a
  BOM, `\r\n`) or the Edit tool, then check that `git diff --stat` shows only
  your lines. Python is not installed.

## 3. Bot pass A: the increment

For every server change, ask what the bot reads and whether it still holds:

- **Signals.** `fuser4`/`fuser3`/`iuser*` values, `classname`s, `movetype`,
  `aiment`, `effects`, `solid`, `health` and the player `model` infokey. A
  server change to how an entity is hidden, held or removed must change the
  bot's filter in the same pass.
- **Liveness and teams.** If dead players can now come back (respawns), or
  teams or rosters change, check the bot's alive and teammate counts and
  `UTIL_GetTeam` for the mode.
- **Counts and caps.** Bot caches sized for the server's maxima (`MAX_*`), and
  mirrored rules such as the weapon cap in `CanHavePlayerItem` against the bot
  helper that mirrors it.
- **Timing.** Phase changes (expose, sudden death, round end) that the bot's
  role selection should follow.

Patch what no longer holds. Bot changes need no server rebuild, but build both.

## 4. Bot pass B: quick scan against the current rules

Read the mode's bot think and pre-update functions end to end (skip the
generic combat core) and check them against the server as it is now. Look
for:

- a doc or comment claim that the server code contradicts (for example "held
  loot is `EF_NODRAW`" when `CaptureCharm` no longer sets it);
- roles forced from a stale or overly broad signal, which makes every bot do
  the same thing;
- team derivation that depends on cvars the mode doesn't control
  (`mp_teamlist`);
- cached edicts used without `FNullEnt`/`->free` re-validation;
- new steering, jump or stop code without the traversal-flag guard
  ([gravebot.md §2a](../../../workspace/ai/gravebot.md#2a-ladders-lifts-and-other-special-traversal-waypoints));
- route matrix indices bounded by `num_waypoints` instead of
  `route_num_waypoints`;
- objective-hostile defaults, such as backing away from a melee target or
  every teammate picking the same target.

Fix small issues (a filter, a guard, a missing case, a penalty). For a large
redesign, describe it and offer it instead of doing it. A change to shared
bot code (combat core, `util.cpp`) affects every mode: keep it narrow and
record it in the bot docs.

## 5. Build and validate

- From `workspace/`: `pwsh -File .\Build-Windows.ps1 -ConfigFile steam`. It can
  print nothing on success. Confirm fresh timestamps on
  `src/projects/vs2019/Release/hldll/ice.dll` and
  `grave-bot-src/dlls/Release/grave_bot.dll`. The copy into `redist/dlls/` does
  not always update; mention it if it didn't.
- If text changed, run `Test-Localization` per overlay:
  `Import-Module .\powershell\Test-Localization.psm1; Test-Localization "$PWD\redist" "$PWD\redist_<xx>" 'ice_v<A>_<B>' "$PWD\src" <language>`.
- New `.cpp` files go in every project file and makefile (see each repo's
  instructions). Note any Linux build you didn't run as a risk.
- If a file changed on disk outside your edits, run `git status` /
  `git diff` in that repo before going on: the user may have edited or
  committed in between.

## 6. Document

- **Mode doc** (`workspace/ai/<mode>_gamerules.md`, or create one from the
  shape of `loot_gamerules.md`: overview, win condition, round lifecycle,
  entities, cross-DLL signals, bot AI, pitfalls). For each change add a
  section with defect or playtest feedback, root cause, fix (functions and
  constants), trade-offs and tuning. Correct every statement the change made
  wrong (lifecycle, win condition, signals table, constants), and add a
  pitfall for any lesson a future agent would trip on. Bot-side findings go in
  the doc's bot section as a dated "Bot Review Pass".
- **Bot docs**: `workspace/ai/gravebot.md` / `gravebot_combat.md` when shared
  bot code changed. `localization.md` only if a localization rule was
  learned. Cite files and functions, not line numbers.
- **Readme**: in `workspace/redist/readme.txt`, under `vA.B Features:` →
  `- Gameplay Improvements` → `    - <Mode>`, add one plain-language bullet per
  player-visible change (8-space indent, `- `). Create the `<Mode>` sub-list,
  or the `Gameplay Improvements` heading, if missing. Don't duplicate a bullet
  that is already there.
- **Manual**: in lockstep with the readme (`workspace/ai/manual.md`). Update
  the mode's page `mode-<mode>` (`workspace/manual/source/parts/modes-a.json`
  or `modes-b.json`: rules, numbers, messages, tips), any other page that
  states the changed rule (grep the parts for the mode name, cvars and
  constants: `mapci-*` map requirements, `bot-game-modes`, `sdk-gamerules`,
  `cvar-list`), and add the readme bullet's details to the current
  `start-whats-new-vXY` page (`start.json`). Rebuild with `Build-Manual`
  (0 warnings).

## 7. Commit the round

Once the round builds and the docs are updated, commit it. Commit
**submodules first, parent last**, so the parent commit records the new
submodule pointers:

1. In `workspace/src` and/or `workspace/grave-bot-src` (only those with
   changes this round): stage just the files you changed (`git add <paths>`,
   never `-A`) and commit on the branch. One commit per repo per round, or a
   short chain if the round mixes unrelated fixes (for example a gameplay fix
   and a bot defect fix).
2. In the parent repo: stage your parent-side files plus the submodule
   pointer(s) (`git add workspace/src workspace/grave-bot-src`) and commit.
   The parent's pointer bump must name the same improvement.

Messages: a short imperative subject that names the mode and the change
(`Loot: respawn until the loot is found, team reinforcements after`), then a
body with one line per problem fixed and per bot finding. End each message
with the commit attribution lines the session provides, if any.

Never stage unrelated or pre-existing changes. The parent repo often has
untracked maps, WADs or a local `redist/server.cfg`: leave them alone, and
don't commit `server.cfg` even if it holds the settings you tested with.
Don't amend earlier rounds' commits; add new ones. Don't push.

## 8. Report and ask for a test

Per problem: the cause in one or two sentences, what changed, and the tuning
knob. Then the bot findings (defects, hardening, improvements, "still holds
up"), build status (say plainly what wasn't playtested), the branch name and
the commits per repo, and a short in-game test list. **End by asking the
user to test this round** and to report anything still off. Their answer
starts the next round, from step 1 (locating again only what's new). When
the user says the work is done, give a final summary of the branch across
all repos and stop: the user pushes and files the PR.

## Done when (each round)

- Every problem in the round has a root cause and a patch, or an explicit
  reason it was left alone or deferred.
- Server and bot both build. `Test-Localization` passes if any text changed.
- Bot passes A and B are done, and their findings are fixed or reported.
- The manual pages for the mode (and its `start-whats-new-vXY` bullets) match
  the new behavior, `Build-Manual` gives 0 warnings, and the edited parts are
  in the commit (the HTML is gitignored; the package build makes it).
- The mode doc, any bot doc touched, the readme bullets, and the briefing /
  `titles.txt` copies in all four languages match the new behavior.
- Every touched repo is on the same-named branch, the round is committed
  (submodules first, then the parent with the pointer bumps), nothing
  unrelated is staged, and nothing is pushed.
- The report ends by asking the user to test.
