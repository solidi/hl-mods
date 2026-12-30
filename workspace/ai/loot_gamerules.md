# Loot Game Mode — AI Context

## Overview
- **Game Mode**: `GAME_LOOT = 14` (defined in `common/const.h`)
- **String ID**: `"loot"` (mp_gamemode cvar)
- **Description**: `"Cold Ice Remastered Loot"` — 4-team, round-based crate-smashing objective
- **Source**: `src/dlls/loot_gamerules.cpp`, `src/dlls/loot_gamerules.h`
- **Class**: `CHalfLifeLoot : public CHalfLifeMultiplay`
- **Bot Source**: `grave-bot-src/dlls/bot_combat.cpp` (BotLootThink, BotLootPreUpdate, BotLootFindEntities, BotLootGetHolder, BotLootPickNearestCrate, BotLootFindBestVisibleCrate, BotLootIsOnTopOfCrate, BotLootCrateOccupiedByOtherBot, BotLootHandleOnTopOfCrate, GAME_LOOT carrier-pacify in BotFindEnemy, `loot_crate` un-excluded from BotAssessGrenades), `bot.cpp` (state init, dispatch, pre-update, GAME_LOOT skip in BotFindItem, on-top dismount call, synthetic-enemy injection + LoS swap + walk-by visible crate engagement), `bot_navigate.cpp` (GAME_LOOT waypoint goal selection + waypoint reset on role flip), `bot.h` (LOOT_ROLE_* enum + Loot state fields), `bot_func.h` (declarations)

> **Foundation reading**: load [gamerules.md](gamerules.md) first — it covers the class hierarchy, the cross-DLL `fuser4` / `RADAR_*` conventions, the [`v_goal` Preservation Contract](gamerules.md#critical--v_goal-preservation-contract), and the bot integration checklist that every mode (including Loot) must satisfy.

## Win Condition
- Round-based: `IsRoundBased()` returns `TRUE`.
- A round ends when the loot **holder** touches `loot_goal` (`OnGoalReached`), the timer expires (tiebreaker by accumulated `m_flTeamHoldTime`), or only one team remains in the round. Players waiting on a granted respawn count as "in the round" (see [In-Round Respawns](#in-round-respawns-loot-first-not-elimination)), so elimination only happens once a team has used up its reinforcements.
- Holder's team scores the round; aggregated `m_iRoundWins` per team determines map win once `scorelimit` is reached. Delivery: scorer +2, every teammate still in the round +1 (alive **or** waiting to respawn). Elimination / hold-time win: alive survivors +1.

## Round Lifecycle
1. **StartRound**: assigns 4 teams (`iceman`/`santa`/`gina`/`frost`), positions players at team spawn anchors, gives team weapons, writes `pPlayer->pev->fuser4 = teamIdx (0..3)`.
2. **Crate spawn (deferred 3 s)**: `SpawnLootEntities` creates `LOOT_CRATES_PER_PLAYER × players` (2 per player, clamped 3..`LOOT_MAX_CRATES` = 16) `loot_crate` entities at player-reachable positions from `FindSafeFloorPosition` (see [Reachable Crate / Goal Placement](#reachable-crate--goal-placement)). After placement, one of the crates **actually created** is randomly tagged with `m_bHasLoot = TRUE`. (It used to be a planned loop index picked up front; if that iteration found no position and was skipped, every crate was empty.) If no crate could be placed, `ExposeLoot` runs at once. Spawns `loot_goal` at one reachable position too (≥ 512 u from the loot crate when possible).
3. **Crate broken**: when the loot-bearing crate dies (`OnCrateBroken` → `SpawnLootAtPosition`), a `loot_entity` (touchable charm) appears at its origin.
4. **Pickup**: `CLootEntity::Touch` calls `CHalfLifeLoot::CaptureCharm(pPlayer)` which sets `m_bHoldingLoot = TRUE`, `pPlayer->pev->fuser4 = RADAR_LOOT`, attaches the loot model, and removes the `loot_entity` from world view.
5. **Goal touch**: `CLootGoal::Touch` → `CHalfLifeLoot::OnGoalReached` → schedules `EndRound` after a 4-second celebration window.
6. **Loot exposure**: if the loot is still in its crate once `LOOT_EXPOSE_FRACTION` (50%) of the round has passed, `ExposeLoot` shatters all crates and drops `loot_entity` at a deathmatch spawn point (see [Round Pacing](#round-pacing-expose-at-50-and-auto-assign-at-30-s)).

## Teams (4-way)
- `TEAM_ICEMAN = 0`, `TEAM_SANTA = 1`, `TEAM_GINA = 2`, `TEAM_FROST = 3`.
- Names: `s_TeamNames[4] = { "iceman", "santa", "gina", "frost" }`.
- `pPlayer->pev->fuser4 = teamIdx (0..3)` while not carrying — overwritten to `RADAR_LOOT (16)` when carrying, restored to team idx on drop/death/score.
- `IsTeamplay()` returns `TRUE`. `PlayerRelationship` returns `GR_TEAMMATE` when both players share `m_iLootTeam` (>= 0).
- No `ShouldAutoAim` override (base returns `TRUE` for every player). Tracking hornets exclude teammates via `PlayerRelationship`; aim-assist does not.

## Entities

### `loot_crate` (`CLootCrate`)
- `pev->classname = "loot_crate"`, `pev->fuser4 = RADAR_BASE_BLUE` (12).
- Solid breakable; `pev->health > 0` while alive, `pev->solid = SOLID_NOT` mid-break.
- One crate per round has `m_bHasLoot = TRUE` (server-only flag, NOT visible to bot DLL).

### `loot_entity` (`CLootEntity`)
- `pev->classname = "loot_entity"`, `pev->fuser4 = RADAR_LOOT` (16).
- Spawned only when the loot-bearing crate is destroyed.
- `MOVETYPE_TOSS` + `SOLID_TRIGGER`. `Touch` filters to `IsAlive() && m_bHoldingLoot == FALSE` and dispatches to `CaptureCharm`.
- While held it stays **visible**: `CaptureCharm` clears its touch and attaches it to the carrier (`MOVETYPE_FOLLOW`, `aiment = carrier`, `sequence = 1`). The old `EF_NODRAW` + `SOLID_NOT` hide is commented out. `CLootEntity::Drop` restores `MOVETYPE_TOSS` and clears `aiment`. Bots must skip a `loot_entity` with `MOVETYPE_FOLLOW` or a non-null `aiment`.

### `loot_goal` (`CLootGoal`)
- `pev->classname = "loot_goal"`, `pev->fuser4 = RADAR_BASE_RED` (13).
- `MOVETYPE_NONE`, `SOLID_TRIGGER`. Touch-filters to `m_bHoldingLoot == TRUE`.

## Cross-DLL Signals

| Signal | Set by | Read by | Meaning |
|---|---|---|---|
| `pPlayer->pev->fuser4 == RADAR_LOOT (16)` | `CaptureCharm` | bot DLL | This player IS the carrier. **Authoritative**. |
| `pPlayer->pev->fuser4 ∈ {0,1,2,3}` | `StartRound`, `DropCharm`, `OnGoalReached` | bot DLL | Player's team index when not carrying. |
| `pLootEntity->pev->movetype == MOVETYPE_FOLLOW` / `pev->aiment != NULL` | `CaptureCharm` | bot DLL | Loot is held; ignore the entity (it is still drawn, attached to the carrier). |
| Player `model` infokey ∈ {`iceman`,`santa`,`gina`,`frost`} | `PlayerSpawn`, `ClientUserInfoChanged` | bot DLL `UTIL_GetTeam` | Team index 0..3, independent of `mp_teamlist`. |
| `pCrate->pev->solid == SOLID_NOT` | `CLootCrate::Killed` mid-break | bot DLL | Crate already broken; skip. |
| `m_bHoldingLoot` | server | server only | NOT exposed to bot DLL — must use fuser4. |
| `m_hLootHolder` | server | server only | NOT exposed to bot DLL — must scan players for fuser4 == 16. |

> **Important**: Loot players carry team-index 0..3 in `fuser4`. CTC's "fuser4 > 0" pattern is wrong here — bot code MUST compare against `RADAR_LOOT (16)` exactly.

## Bot AI Implementation (grave-bot-src)

### Files Modified
| File | What was added |
|------|---------------|
| `bot.h` | `LOOT_ROLE_*` enum (NONE/CARRIER/RECOVERER/ESCORT/GRABBER/BREAKER); `b_loot_has_loot`, `i_loot_role`, `f_loot_role_eval_time`, `f_loot_crate_target_time`, `i_loot_crate_target_index` fields |
| `bot_combat.cpp` | `RADAR_LOOT_VAL = 16`; tuning constants; per-frame entity cache (`s_pLootEntity`, `s_pLootGoal`, `s_loot_crates[]`); `BotLootFindEntities()`; `BotLootGetHolder()`; `BotLootPickNearestCrate()`; `BotLootPreUpdate()`; `BotLootThink()`; carrier-pacify branch in `BotFindEnemy`; removed `loot_crate` from the `BotAssessGrenades` exclusion list |
| `bot.cpp` | State init in `BotSpawnInit`; GAME_LOOT early-return in `BotFindItem`; `BotLootPreUpdate` calls in both `BotThink` PreUpdate clusters; GAME_LOOT branch in post-engage waypoint reset and pickup-clear; `BotLootThink` dispatch after Horde |
| `bot_func.h` | Declarations for `BotLootThink`, `BotLootPreUpdate` |

### Architecture
1. **Entity caching** (`BotLootFindEntities`): per-frame coalesced scan caches the `loot_entity`, `loot_goal`, and a vector of live crates (≤ `MAX_LOOT_CRATES = 32`; the server spawns at most 16). Held loot (`MOVETYPE_FOLLOW` / `aiment` set, or `EF_NODRAW`) and dead crates (`SOLID_NOT` or `health <= 0`) are filtered out.
2. **Carrier detection** (`BotLootGetHolder`): scans clients for `pPlayer->pev->fuser4 == RADAR_LOOT_VAL`. Returns the holder edict or NULL.
3. **Crate pick caching** (`BotLootPickNearestCrate`): picks nearest live crate; caches the choice for `LOOT_CRATE_PICK_CADENCE = 0.75 s` to prevent thrashing.
4. **Pre-update** (`BotLootPreUpdate`): runs every frame before `BotFindEnemy`. Sets `b_loot_has_loot`, then pre-seeds `v_goal` based on the *current* role so movement still works on frames where enemy combat runs instead of `BotLootThink`.
5. **Role-based AI** (`BotLootThink`): re-evaluates role every `LOOT_ROLE_EVAL_CADENCE = 0.75 s`. Priority: CARRIER > RECOVERER > ESCORT > GRABBER > BREAKER. Each role sets `v_goal`, `f_move_speed`, `f_goal_proximity`. Returns `true` to suppress fallthrough.
6. **Carrier pacifism** (`BotFindEnemy`): if `health > 25` AND `pev->fuser4 == RADAR_LOOT_VAL`, the bot voids its enemy so it keeps running to the goal instead of dueling on the way. Mirrors CTC.
7. **Crates as targets** (`BotAssessGrenades`): `loot_crate` is intentionally NOT excluded from grenade-target scanning — bots opportunistically shoot crates that cross their line of sight. The `BREAKER` role also force-targets the picked crate when no enemy is set.

### Loot Bot Roles (Priority Order)
1. **CARRIER** — `b_loot_has_loot == TRUE` → run to `loot_goal`, suppress enemies above 25 HP, pickup-clear, `BotGoalElevatedJump` for raised goals.
2. **RECOVERER** — enemy holder exists → force-target the carrier when in LoS, run them down.
3. **ESCORT** — teammate holds loot → trail at a flank offset perpendicular to the carrier→goal vector (entindex-parity left/right split), proximity `LOOT_ESCORT_PROXIMITY = 128 u`.  Suppressed when sole-survivor on team.
4. **GRABBER** — `loot_entity` is loose in the world → run to grab it, bypass waypoint detours when visible.
5. **BREAKER** — default — pick nearest live `loot_crate`, walk to it, fire at it within `LOOT_BREAKER_FIRE_DIST = 1024 u` when visible and no enemy is engaged.

### Tuning Knobs (defined in `bot_combat.cpp`)
| Constant | Default | Purpose |
|---|---|---|
| `LOOT_ROLE_EVAL_CADENCE` | `0.75 s` | Throttle for role re-evaluation |
| `LOOT_CRATE_PICK_CADENCE` | `0.75 s` | Hysteresis for nearest-crate selection |
| `LOOT_CARRIER_PACIFY_HP` | `25.0` | Health floor below which carrier still defends |
| `LOOT_ESCORT_PROXIMITY` | `128.0 u` | Hard-trail radius for escorts |
| `LOOT_BREAKER_FIRE_DIST` | `1024.0 u` | Range at which BREAKER will shoot a crate |
| `MAX_LOOT_CRATES` | `32` | Cache size for live crates |

### State Cleared on Spawn (`BotSpawnInit`)
- `b_loot_has_loot = FALSE`
- `i_loot_role = LOOT_ROLE_NONE`
- `f_loot_role_eval_time = 0.0`
- `f_loot_crate_target_time = 0.0`
- `i_loot_crate_target_index = -1`

### `BotFindItem` GAME_LOOT Bypass
GAME_LOOT bots return early from `BotFindItem` (mirroring CTC) so the generic item-pickup heuristic does not detour them away from objective-driven `v_goal` targets. The `loot_entity` is reached via the `GRABBER` role's direct `v_goal` placement, not via item routing.

## Pitfalls & Lessons Learned
1. **`fuser4` is NOT a "is carrier?" boolean here**. All Loot players carry their team index `0..3` in `fuser4` outside of carry. Use `== RADAR_LOOT_VAL` exactly. CTC's "> 0" pattern would mistake every player for a carrier.
2. **`m_bHoldingLoot` and `m_hLootHolder` are server-side only** (CBasePlayer / CHalfLifeLoot members). The bot DLL must derive carrier status from `pev->fuser4 == RADAR_LOOT_VAL`.
3. **Held loot is NOT invisible**: `loot_entity` follows the carrier (`MOVETYPE_FOLLOW` + `aiment`) and stays drawn. Filtering on `EF_NODRAW` alone treats carried loot as loose (see [Bot Review Pass](#22-bot-review-pass-2026-12-29)).
4. **Mid-break crates are `SOLID_NOT`**: filter crates on `pev->solid != SOLID_NOT && pev->health > 0`.
5. **Round resets clear `fuser4` back to team index** (`StartRound` writes `plr->pev->fuser4 = t`). Holder detection is automatically reset between rounds — no per-round bookkeeping needed in the bot DLL.
6. **`v_goal` preservation**: `BotLootPreUpdate` always runs before the enemy branch and pre-seeds `v_goal` from the current role. Without this, frames where `BotLootThink` doesn't run (because `BotFindEnemy` consumed the slot) would leave `v_goal == g_vecZero` and the bot would idle.
7. **Role hysteresis**: re-evaluating roles every frame caused thrash when a teammate briefly lost LoS to the holder. Cadence of 0.75 s is short enough to feel responsive without chattering.
8. **BREAKER aggression**: pre-version, BREAKERs would walk past visible crates because `pBotEnemy` was always NULL (no players nearby). Solution: when no enemy is engaged AND the picked crate is visible within `LOOT_BREAKER_FIRE_DIST`, set `pBotEnemy = pCrate`. The grenade-target scan picks it up too via the un-exclusion in `BotAssessGrenades`.
9. **Carrier pacify threshold**: 25 HP is the same line CTC uses. Below that, the carrier engages defensively rather than running blindly into the goal trigger.
10. **`loot_entity` direct-steer**: when the loose loot is visible, `f_ignore_wpt_time` is bumped 0.5 s ahead so the bot's waypoint detour doesn't pull it past the entity on the final approach.
11. **Placement must use hull traces**: a `UTIL_TraceLine` (hull 0) passes through CLIP brushes, so any "random point + trace down" placement can land behind invisible player clips. Derive spots from reachable anchors and move them with `human_hull` sweeps (see [Reachable Crate / Goal Placement](#reachable-crate--goal-placement)).
12. **Dead ≠ eliminated**: with in-round respawns, any "team alive" or "teammate credit" check must also count `LootRespawnPending(plr)`, or a team waiting on reinforcements is treated as wiped out. `IsAlive()` alone is no longer the elimination test.

## Stuck-Game Resolutions (Iterative Defect Fixes)

The base 5-role design above is correct but exposed several deadlocks during live testing.  Each fix is implemented as a small, surgical addition rather than a redesign.

### 1. BREAKER — Synthetic-Enemy Injection
Bots reached a crate (`v_goal`-driven) but never fired because `BotLootThink` only sets `pBotEnemy = pCrate` in the no-enemy else-branch *after* the shoot block has already run.  Fix: in `bot.cpp` `BotThink`, immediately after `BotFindEnemy`, when role is BREAKER and no real enemy was found, set `pBotEnemy = BotLootFindBestVisibleCrate(pBot, 1024)`.  Also performs an LoS-priority swap: if the player enemy is currently occluded but a crate is visible, prefer the crate so the bot makes objective progress.

### 2. BREAKER — Walk-By Visible-Crate Engagement
The cached "nearest crate" pick can miss elevated/secondary crates.  `BotLootFindBestVisibleCrate(pBot, maxDist)` scans every live crate for the closest *visible* one within range (no `FInViewCone` gate — bots can fire at side/elevated crates as they pass).  Used by both the synthetic-enemy injection and the LoS-priority swap.

### 3. BREAKER — Elevated-Crate Goal Jump
Visible crates above the bot needed a multi-jump to reach.  Re-added `BotGoalElevatedJump` for crates only when `heightDiff > 32 && horzDist < 200` so it doesn't fire on ground crates (which previously caused weapon thrash on top of crates).

### 4. BREAKER — On-Top-of-Crate Dismount
**Root cause**: when the bot ends up standing on a crate, an eye-trace down to the crate origin clips the crate brush itself → `FVisible` returns false → both `BotShootAtEnemy`'s `IN_ATTACK` gate and the synthetic-enemy injection skip the crate.  Forcing the button without aim resolution produced wild swings at empty air.

**Fix**: `BotLootHandleOnTopOfCrate(pBot)` — called every frame from `BotThink` *before* the shoot block (NOT in the else-if chain).  When standing on the cached crate it dismounts:
- Compute a horizontal away-from-crate vector (or parity-based fallback if dead-center).
- Override `v_goal` to a point ~256 u along that vector with `f_goal_proximity = 0`.
- Force `ideal_yaw` toward away-direction so forward-motion translates correctly.
- `f_ignore_wpt_time = +1.5 s` so waypoint nav can't pull the bot back onto the crate.
- Press `IN_JUMP` only on the FIRST on-top frame (subsequent frames RUN — no bunny-hop).
- Add the crate to a per-bot ignore list (`i_loot_crate_ignore_index` + `f_loot_crate_ignore_until = +2.0 s`) and invalidate the cached pick.
- Both `BotLootPickNearestCrate` and `BotLootFindBestVisibleCrate` skip a crate matching the bot's active ignore entry.  After 2 s expires it can be re-targeted from ground level.

**Detection** (`BotLootIsOnTopOfCrate`): `groundentity == crate` OR (`FL_ONGROUND` + bot origin inside crate's `absmin/absmax` ± 16 u XY slop + feet-Z ≥ crate top − 12).  Bbox-based — handles non-cubic crates.

### 5. Crate Claim De-Confliction
Two bots routinely converged on the same crate, ended up stuck looking down at each other.  `BotLootCrateOccupiedByOtherBot(pCrate, pSelf)` scans `extern bot_t bots[32]` and returns true if any peer is currently `BotLootIsOnTopOfCrate` that crate.  Both crate pickers (`BotLootPickNearestCrate` and `BotLootFindBestVisibleCrate`) skip occupied crates (with a self-fallback if every crate is camped).

### 6. CARRIER — "Deposit Radius" Goal Priority
A low-HP carrier could engage combat instead of running for the score.  When `loot_goal` is visible within 1500 u, *unconditionally* clear `pBotEnemy` regardless of HP (the "deposit radius").  Outside that radius the original pacify-above-25-HP rule still applies, so a low-HP carrier still defends itself when the goal is far / occluded.

### 7. CARRIER — Anti-Blocker Stall Detection
Teammate parks in front of carrier → carrier just bumps into them.  Three new fields (`f_loot_carrier_stuck_since`, `f_loot_carrier_check_time`, `f_loot_carrier_last_dist`) sample distance-to-goal every 0.4 s.  If it hasn't decreased by ≥ 8 u, mark stalled.
- **0.6 s stall**: `IN_JUMP` + alternate strafe direction by entindex parity (so two adjacent stuck carriers peel apart instead of mirroring).
- **1.2 s stall + blocker in 80 u forward arc**: hand off to `BotGoalElevatedJump(..., true /*force*/)` for the multi-jump combo, then reset stall timers to give the combo a fair window.

### 8. ESCORT — Flank Offset (Carrier Pile-Up Fix)
Witnessed in 2-team endgame: carrier jumping in place against an escort that wasn't moving.  Root cause: `ESCORT` ran straight to `pHolder->v.origin`, stacking on top of the carrier.

**Fix** (both `BotLootPreUpdate` and `BotLootThink`): compute a flank offset perpendicular to the carrier→`loot_goal` vector (fallback: carrier's `v_angle`/`angles` via `MAKE_VECTORS`), split escorts left/right by entindex parity, with a slight backward bias.  Goal target = `holder.origin + side*96 - forward*32`.

> **`MAKE_VECTORS` requirement**: the fallback path MUST call `MAKE_VECTORS(pHolder->v.v_angle)` (with `pHolder->v.angles` as a secondary fallback when `v_angle` is all-zero, which happens for human players) before reading `gpGlobals->v_forward`.  Without this, `v_forward` is whatever was last set by another entity's call — usually stale and unrelated.  This was a real latent bug fixed by code review (commit `c38f2bd`).

### 9. ESCORT — Sole-Survivor Role Override
When an entire team is dead except one player whose role is `ESCORT` (or any defensive role), the bot would pace back-and-forth with nothing to defend.  In `BotLootThink`'s role-eval block, count living teammates (excluding self).  If `aliveMates == 0`, suppress `LOOT_ROLE_ESCORT` and fall through to `RECOVERER` / `GRABBER` / `BREAKER` (forward roles).  A lone survivor now picks up loose loot, chases enemy carriers, or hunts crates instead of pacing.

### 10. `BotFindWaypointGoal` — GAME_LOOT Case (Critical)
**Root cause of the "two bots pacing between two waypoints" stuck-game**: `BotLootPreUpdate` correctly set `v_goal`, but `BotFindWaypointGoal` had no GAME_LOOT case → `waypoint_goal` fell through to the generic tour/health waypoint picker.  The bot's *route* had nothing to do with the objective.

**Fix** (`bot_navigate.cpp`, mirroring the HORDE block): when `is_gameplay == GAME_LOOT` and `v_goal != g_vecZero`, find the waypoint nearest to `v_goal` (pure distance, team-filtered, skipping `W_FL_DELETED` / `W_FL_AIMING`) and return it as `wpt_goal_type = WPT_GOAL_LOCATION`.  Now CARRIER routes to `loot_goal`, BREAKER routes to its crate, GRABBER routes to loose loot, RECOVERER routes to enemy holder — all via real waypoint paths.

### 11. Misc Gating
- Combat-stuck-jump in `BotShootAtEnemy` is gated to `(FL_CLIENT | FL_MONSTER)` so it doesn't fire when the "enemy" is a crate (which has no `FL_CLIENT`).
- GAME_LOOT in `bot_navigate.cpp` waypoint-reset block: when `index != waypoint_goal`, snap `curr_waypoint_index` to nearest reachable so the bot doesn't walk to a stale waypoint before re-routing on a role flip.
- After combat (`b_engaging_enemy` falling false) GAME_LOOT clears `waypoint_goal`/`old_waypoint_goal`/`f_waypoint_goal_time` so the bot resumes loot objective rather than returning to a stale frag-chase waypoint.

### 12. New Bot State Fields (added incrementally)
| Field | Purpose |
|---|---|
| `f_loot_ontop_until` | (reserved) duck-attack window — currently unused after switch to dismount-only |
| `i_loot_crate_ignore_index` | crate entindex temporarily off-limits after dismount |
| `f_loot_crate_ignore_until` | expiry for the ignore (2 s post-dismount) |
| `f_loot_carrier_stuck_since` | carrier stall start time (0 = not stuck) |
| `f_loot_carrier_check_time` | next progress sample time |
| `f_loot_carrier_last_dist` | last sampled distance to `loot_goal` |

All fields zeroed in `BotSpawnInit`.

### 13. Frame Ordering (Critical)
The Loot AI is sensitive to call order in `BotThink`:
1. `pev->button = 0` reset
2. `BotLootPreUpdate` (seeds `v_goal`)
3. `BotFindEnemy`
4. **Synthetic-enemy injection** (player-priority + LoS swap + walk-by visible crate)
5. **`BotLootHandleOnTopOfCrate(pBot)`** — called BEFORE shoot block, NOT in else-if chain.  Returns true when it took control; ignored return value because the dismount overrides movement intent for the rest of the frame anyway.
6. Shoot block: `if (pBotEnemy != NULL) BotShootAtEnemy(...)`
7. else-branch: `BotLootThink`, `BotCtfThink`, etc.

Reordering any of these breaks at least one defect fix.

### 14. Bot Weapon Drop/Swap (One-Weapon Cap)

**Rule (server-side, `CHalfLifeLoot::CanHavePlayerItem`)**: a player may carry at most **1 non-fists weapon** (or **3** while their team has the "loot advantage" — i.e. someone on the team holds the loot or is the carrier).  Pickup of an additional weapon is refused.  Humans swap by either typing `drop` in the console or pressing `+use` near a pickupable weapon while at the cap (handled in `player.cpp` `+use` block, which calls `DropPlayerItem(activeName)`).

**Bot equivalent** (mirrors the rune-drop pattern `BotMaybeDropRuneForSwap`):

- New per-bot state (`bot.h`, init in `BotSpawnInit`):
  - `i_loot_weapon_target_index` — entindex of the queued upgrade weapon, 0 = none
  - `f_loot_weapon_eval_time` — cadence gate for the radius rescan
  - `f_loot_weapon_drop_cooldown` — anti-spam after issuing `drop`

- Helpers in `bot_combat.cpp`:
  - `BotLootWeaponClassToId(classname)` → bot weapon iId via `WeaponGetSelectPointer()` linear scan on `weapon_name`.
  - `BotLootWeaponPriority(iId)` → `pSelect[idx].priority` (lower value = stronger weapon in this bot framework).
  - `BotLootWorstHeldPriority(pBot)` → highest-priority-value (= weakest) non-fists weapon currently held — this is what we'd drop.
  - `BotLootCountNonFistsHeld(pBot)` → cap check input.
  - `BotLootHasTeamAdvantage(pBot)` → mirrors server check: own `b_loot_has_loot` OR any living teammate has `fuser4 == RADAR_LOOT_VAL`.
  - `BotLootIsPickupableWeapon(pE, &iId, &prio)` → entity passes if `classname` starts with `weapon_`, isn't fists, has no owner edict, isn't `EF_NODRAW`, and is recognized by the bot weapon table.
  - `BotLootFindUpgradeWeapon(pBot)` → 768 u sphere scan, returns the lowest-priority-value candidate. **Worthwhile gate**:
    - 0 weapons held → take anything (don't fight with fists).
    - Under cap → take any non-duplicate.
    - At cap → **strict** improvement only (`candidate.priority < worst_held.priority`) to prevent thrashing on ties.
  - `BotLootMaybeDropForSwap(pBot, pTarget)` → when held count ≥ cap AND within `LOOT_WEAPON_SWAP_RANGE = 80 u`, identify the weakest eligible held weapon and issue `drop <classname>` for that specific weapon (rather than dropping the active weapon), avoiding fists / `ITEM_FLAG_NODROP`.  Sets `f_loot_weapon_drop_cooldown = +1.5 s`.

- Dispatcher `BotLootHandleWeaponSwap(pBot, &outGoal)`:
  - Suppressed entirely when `b_loot_has_loot` (getting the loot home outweighs any gun on the floor).
  - Validates cached target each frame (free, still pickupable, not already owned); rescans on `LOOT_WEAPON_EVAL_CADENCE = 1.0 s`.
  - When a target exists: calls the drop-helper and returns the target origin as a goal override.

- Wiring (same hooks as the rune pattern):
  - `BotLootPreUpdate` — after the carrier early-return, before the role switch.  Overrides `v_goal` and clears `pBotPickupItem`/`item_waypoint` so combat-frame movement still tracks the upgrade.
  - `BotLootThink` — after the holder lookup, before role evaluation.  Sets `v_goal` + `f_move_speed = f_max_speed` and returns `true` to short-circuit the role dispatch for this tick.

- **Pickup mechanism after drop**: the bot does not need to press `+use`.  After `drop` succeeds, the held count drops below the cap; the bot's continued walk onto the target weapon triggers standard `CBasePlayerWeapon::Touch` → `CanHavePlayerItem` → pickup.  The 1.5 s cooldown covers the drop animation + touch frame.

- **Why "priority" is the weight**: the bot framework already ranks every weapon via `bot_weapon_select_t::priority` (lower = better; used by `WeaponGetBest`, `WeaponGetNextBest`).  Reusing this avoids inventing a parallel scoring table.  The Loot cap turns it into a continuous swap decision: bot always converges on the best-priority gun reachable within 768 u.

- **Tuning constants**:
  | Constant | Default | Purpose |
  |---|---|---|
  | `LOOT_WEAPON_SCAN_RADIUS` | `768 u` | Sphere scan radius for pickupable weapons |
  | `LOOT_WEAPON_EVAL_CADENCE` | `1.0 s` | Throttle for the radius rescan |
  | `LOOT_WEAPON_SWAP_RANGE` | `80 u` | Touch distance — drop fires inside this radius |
  | `LOOT_WEAPON_DROP_COOLDOWN` | `1.5 s` | Anti-spam after a `drop` command |

### 15. Crate Engagement Generalized to All Loot Roles

Original `BotLootHandleOnTopOfCrate` and the walk-by visible-crate engagement
were both `BREAKER`-only.  Two real-game defects ensued:

- A `RECOVERER`/`ESCORT`/`GRABBER` traveling between waypoints would bump onto
  a crate parked in a chokepoint and idle on top of it forever (the dismount
  helper only ran for BREAKER).
- Bots ran past visible crates without firing because the synthetic-enemy
  injection was gated on `i_loot_role == LOOT_ROLE_BREAKER`.

**Fix (bot.cpp `BotThink`)**:
- The synthetic-enemy injection block (`pBotEnemy = pVisCrate` when no real
  enemy) now runs for **every** loot role except `CARRIER` (gated only by
  `is_gameplay == GAME_LOOT && !pBot->b_loot_has_loot`).  The LoS-priority
  swap (player enemy occluded → prefer visible crate) remains BREAKER-only
  because other roles have stronger reasons to track an occluded human
  enemy.
- `BotLootHandleOnTopOfCrate(pBot)` is called every frame for all loot
  roles.  When the cached BREAKER crate is null, it falls back to scanning
  `s_loot_crates[]` to find any crate the bot might be standing on.

### 16. Crate-Engagement Detour (Stop-and-Shoot)

After §15 made every loot role *see* the crate, bots still sprinted past
because they only set `pBotEnemy` for a frame or two before LoS broke.  The
shoot block fired but the bot kept moving along the waypoint.

**Fix (bot.cpp, immediately after the synthetic-enemy block)**: when we
just bound `pVisCrate` as the enemy, commit to breaking it:

```cpp
if (pVisCrate && pBot->pBotEnemy == pVisCrate)
{
    float crateDist = (pVisCrate->v.origin - pEdict->v.origin).Length();
    pBot->pBotPickupItem    = NULL;
    pBot->item_waypoint     = -1;
    pBot->v_goal            = pVisCrate->v.origin;
    pBot->f_goal_proximity  = 80.0f;
    pBot->f_ignore_wpt_time = gpGlobals->time + 0.5f;
    // Plant and shoot inside fire range; sprint to close outside it.
    pBot->f_move_speed = (crateDist < 600.0f) ? 0.0f : pBot->f_max_speed;
}
```

The override is re-asserted every frame the crate stays visible.  When the
crate dies or LoS breaks, `BotLootFindBestVisibleCrate` returns NULL, the
override stops, `f_ignore_wpt_time` lapses, and waypointing resumes
automatically.  No new state field required.

### 17. Loose-Loot Force-GRABBER (Bypass Eval Cadence)

Bots witnessed walking past an exposed `loot_entity` because they were
cached as `BREAKER`/`ESCORT`/etc. and the 0.75 s `LOOT_ROLE_EVAL_CADENCE`
hadn't elapsed yet.

**Fix (bot_combat.cpp `BotLootThink` and `BotLootPreUpdate`)**: when
`s_pLootEntity != NULL` and the bot is not carrying, force
`i_loot_role = LOOT_ROLE_GRABBER` and set `v_goal = s_pLootEntity->v.origin`
*before* the cadence-gated eval block.  Mirrors the carrier early-return
pattern.

### 18. Weapon-Fists Avoidance + Active-Weapon Switching

Bots were observed running around punching with `weapon_fists` while
holding a real weapon, and walking past stronger weapons on the floor
without picking them up.  Two root causes:

1. The active weapon stayed on `weapon_fists` after spawn even when the
   bot picked up a real gun — the bot framework never auto-switched.
2. The drop-for-swap helper (§14) called `FakeClientCommand("drop", NULL, NULL)`
   which drops the **active** weapon.  When active was fists,
   `DropPlayerItem` refused (fists carry `ITEM_FLAG_NODROP`) and the swap
   silently failed.

**Fix**:
- `BotLootMaybeWieldNonFists(pBot)` — scans inventory; if any non-fists
  weapon is held but the active weapon is fists, issues
  `FakeClientCommand(pEdict, "use", classname, NULL)` to switch.  Called
  every frame from `BotLootPreUpdate`.
- `BotLootGetWorstHeldName(pBot)` / `BotLootGetBestHeldName(pBot)` — return
  classnames so the drop helper can issue `FakeClientCommand("drop", classname, NULL)`
  to drop a *specific* weapon regardless of which is currently active.
- `BotLootMaybeDropForSwap` updated to use the by-name drop path.

### 19. Dropped Weapons (`weaponbox`) Pickup

When a player or bot drops a weapon it becomes a `weaponbox` entity
(`weapons.cpp:2154`, `CWeaponBox`) containing one or more weapons.  The
contents are not introspectable from the bot DLL.

**Fix**:
- `BotLootIsPickupableWeapon` accepts a `weaponbox` classname with
  sentinel values `iId = 0`, `priority = LOOT_WEAPONBOX_PRIORITY = 50`.
- `BotLootFindUpgradeWeapon` treats `iId == 0` as worthwhile only when
  the held count is under cap (no upgrade comparison possible — the
  weaponbox could contain anything).  Duplicate-check is skipped for
  `iId == 0`.
- The bot pathfinds to the weaponbox; on touch, the engine awards
  whichever weapon is inside (server's `CWeaponBox::Touch` handles the
  transfer).

### 20. Out-of-Ammo Weapon Abandonment

A bot that exhausted its primary weapon would fall back to fists and
keep carrying the empty gun, blocking new pickups against the 1-weapon
cap (§14).

**Fix (bot_combat.cpp)**:

- `BotLootIsHeldOutOfAmmo(pBot, iId)` — true when `iId` is a real
  weapon (`iAmmo1 >= 0` in `weapon_defs[]`), reserve is zero
  (`m_rgAmmo[iAmmo1] == 0`), and either the weapon isn't active or the
  clip is empty (`current_weapon.iClip <= 0`).  Melee/exhaustible
  weapons with no ammo type are never reported empty.
- `BotLootDropEmptyWeapons(pBot)` — cooldowned per-frame helper called
  from `BotLootPreUpdate` immediately after `BotLootMaybeWieldNonFists`.
  Scans all weapons; if any non-fists weapon is out of ammo, issues
  `FakeClientCommand(pEdict, "drop", classname, NULL)` and pushes
  `f_loot_weapon_drop_cooldown += LOOT_WEAPON_DROP_COOLDOWN`.  Bot falls
  back to fists rather than carrying dead weight.
- `BotLootWorstHeldPriority` modified — out-of-ammo weapons rank as
  priority `999` (worst possible).  This makes the at-cap swap gate
  (`candidate.priority < held_worst`) pass for *any* loaded candidate
  when an empty weapon is in inventory, so the bot will detour to grab
  a new weapon when its current is dry.
- `BotLootGetWorstHeldName` — two-pass: returns the first out-of-ammo
  non-fists classname found; falls back to highest-table-priority name
  only if everything held still has ammo.  Ensures the empty weapon
  (not the loaded one) is what the swap drop fires.

Net behavior: a bot that exhausts its MAC-10 will (a) drop the empty
gun on the next pre-update tick, returning to fists; or (b) if a fresh
weapon is in range, the swap detour triggers (at-cap gate passes via
the priority-999 ranking) and the empty weapon is what gets dropped.

### 21. Loot Drop-Helper Constants

| Constant | Default | Purpose |
|---|---|---|
| `LOOT_WEAPONBOX_PRIORITY` | `50` | Sentinel priority for unknown weaponbox contents (§19) |

### 22. Bot Review Pass (2026-12-29)

A review of the bot against the current server rules (in-round respawns,
50% expose, 2 crates per player).

**Defect — carried loot read as loose (High)**.  `BotLootFindEntities`
only skipped a `loot_entity` with `EF_NODRAW`, but `CaptureCharm` stopped
hiding it and attaches it to the carrier instead.  While anyone carried,
`s_pLootEntity` stayed set, so the §17 force-GRABBER override in both
`BotLootPreUpdate` and `BotLootThink` sent every non-carrier bot to the
carrier's origin:
- teammates ran into the carrier (the §8 pile-up the ESCORT flank fix was
  built to avoid);
- enemies walked to the carrier without the RECOVERER force-target;
- ESCORT and RECOVERER never ran.

Fix: the cache also skips `movetype == MOVETYPE_FOLLOW` or a non-null
`aiment`.

**Hardening — Loot teams from the team model**.  `UTIL_GetTeam` (bot
`util.cpp`) had no Loot branch and matched the model against
`mp_teamlist`.  The default list (`iceman;santa;gina;frost`) matches, but
an operator who changes `mp_teamlist` (e.g. for Teamplay) would make every
Loot player team 0, so bots would treat enemies as teammates.  A
`GAME_LOOT` branch now matches the four fixed names (same indices as the
default list).  `fuser4` can't be used because the carrier reads 16.

**Improvement — fists don't back off**.  In `BotShootAtEnemy`'s
no-waypoint movement, a target within 64 u made the bot reverse
(`f_move_speed *= -1`) unless it held the crowbar.  Loot spawns and
respawns everyone with fists only, so a fists bot backed away from the
crate or player it could only punch.  `VALVE_WEAPON_FISTS` is now exempt
like the crowbar.  This applies to every mode, since fists are melee
everywhere.

**Improvement — teammates fan out over crates**.  Teams spawn together,
so `BotLootPickNearestCrate` gave every teammate the same crate.
`BotLootCrateClaimedByTeammate` adds `LOOT_CRATE_SHARE_PENALTY` (512 u)
to a crate that another living same-team bot already has as its
`i_loot_crate_target_index`, so the team searches several crates at once.
Only a live claim counts: the slot is `is_used`, the bot's role is BREAKER
(or NONE, which runs the BREAKER default), and its `f_loot_crate_target_time`
cache hasn't expired.  Other roles and weapon-swap detours leave the old
index behind without renewing it, so those don't count.
The walk-by visible-crate engagement (§2, §16) is unchanged: bots that can
both see one crate still both shoot it.

**Checked and still valid**: holder detection (`fuser4 == 16`); the weapon
cap mirror (`BotLootHasTeamAdvantage` = server `CanHavePlayerItem`); crate
cache size (≥ 16); `BotFindWaypointGoal` Loot case (loops over
`num_waypoints`, no route matrix access); post-combat waypoint reset;
`BotFindItem` bypass; carrier pacify.  In-round respawns need no bot
change: a respawned bot runs `BotSpawnInit` and picks a role again.  Note
that crates exist only during the search phase (breaking the loot crate
or exposing shatters the rest), so every role behaves like BREAKER until
the loot appears.

## Server-Side Game Rule Updates (loot_gamerules.cpp)

### In-Round Respawns (Loot First, Not Elimination)

**Defect (playtest)**: many rounds ended with one team eliminating the
others before anyone found the loot. `FPlayerCanRespawn` always returned
FALSE, so every death was final and `Think` ended the round when one team
was left.  Fighting paid off more than searching.

**Design**: two phases per round, decided by `IsLootSearchPhase()`
(`!m_bLootExposed && m_hLootEntity == NULL && m_hLootHolder == NULL`):

| Phase | Death outcome |
|---|---|
| **Search** (loot still hidden in a crate) | Free respawn after `LOOT_RESPAWN_DELAY` (5 s).  Nobody can be eliminated before the loot exists. |
| **Loot in play** (crate broken, exposed, held or dropped) | Respawn costs 1 of the team's `m_iTeamTickets[t]` (`LOOT_TICKETS_PER_PLAYER` = 2 × team size, set in `StartRound`).  At 0 tickets the death is final, as before. |

A one-shot talk print `#CI_Loot_ReinforcementsActive` (guarded by
`m_bTicketsAnnounced`) tells everyone when the second phase starts.  The
victim gets a center print: `#CI_Loot_RespawnSearch` (delay),
`#CI_Loot_RespawnTickets` (delay, tickets left) or
`#CI_Loot_NoReinforcements`.  All four tokens live in every `titles.txt`.
The `modes/loot.txt` briefing and the readme v1.3 notes state the rule.

**Flow** (state: `m_flRespawnAt[33]`, ENTINDEX-indexed, 0 = none):
1. `PlayerKilled` runs `DropCharm` first, so a carrier's death already
   counts as "loot in play".  It then grants the respawn
   (`m_flRespawnAt = now + 5`, `m_flForceToObserverTime = 0`, return) or
   falls through to the old force-to-observer path.  Not granted during
   the post-goal celebration or when the round is not in progress.
2. `FPlayerCanRespawn` returns TRUE for a pending player once the delay has
   passed (FALSE during celebration).  `PlayerDeathThink` then marks them
   `DEAD_RESPAWNABLE` and respawns them on any button press.
3. `Think` forces the respawn on its next tick once the player is
   `DEAD_RESPAWNABLE` (bots, idle humans):
   `respawn(pev, !(m_afPhysicsFlags & PFLAG_OBSERVER))`, then
   `pev->nextthink = -1`.  This matches `PlayerDeathThink`: `Spawn()` does
   not clear the death think `Killed()` scheduled.  It runs from `Think`
   (never from a damage callback).
4. `Think`'s alive count treats pending players as alive.  Before the
   spectator-timeout check it zeroes `m_flForceToObserverTime` for pending
   players, so nothing can move them to spectator (which clears
   `IsInArena` and loses the respawn).  Order matters: `CBasePlayer::Killed`
   calls `PlayerKilled` before its `FPlayerCanRespawn` health-message call,
   so the grant is already in place when that runs.
4a. **Winner points include pending players.**  A team can win by
   elimination, or on hold time at the timer, while one of its members is
   mid-respawn (pending players count in `teamAlive`).  Both award loops
   (the elimination round-over in `Think`, the tiebreak in `EndRound`)
   accept `IsAlive() || LootRespawnPending()`, the same as goal delivery.
   `Celebrate()` runs only for living players.
5. `PlayerSpawn` clears the slot, restores `pev->fuser4 = m_iLootTeam`
   (`DropCharm` zeroes it), re-sends the `cam_loot` icon when a teammate
   carries, and skips the round banner.  Respawned players get fists only
   and are placed with `PlaceAtTeamSpawn` (the team's anchor).  Standard
   spawn protection applies.
6. `StartRound` and `ClientDisconnected` reset the slot; `EndRound`'s
   `SuckAllToSpectator` ends any pending respawn.

**Bots**: no bot-DLL change is needed.  Respawned bots run `BotSpawnInit`
(loot state cleared) and pick up a role again from `BotLootThink`.

**Tuning**: `LOOT_RESPAWN_DELAY` and `LOOT_TICKETS_PER_PLAYER` are file
constants in `loot_gamerules.cpp`, not cvars (a cvar would need the full
cvar checklist).  If rounds now drag, lower the tickets; if elimination
still decides most rounds, raise them.

### Reachable Crate / Goal Placement

**Defect (playtest on `thechill`)**: crates spawned behind the invisible
CLIP fence at the map edge, where no player could reach them.  The round
only resolved when `ExposeLoot` / the 30 s auto-assign fired, minutes later.

**Root cause**: the old `FindSafeFloorPosition` picked a random XY inside
the world bounds and dropped a `UTIL_TraceLine` from the ceiling.  A line
trace uses hull 0, and **CLIP brushes exist only in hulls 1-3**, so the
trace went straight through player clips and found floor behind them.  The
`human_hull` clearance check was a zero-length trace at the end point, so
it confirmed that a player fits there but not that a player can get there.

**Fix**: `FindSafeFloorPosition` now builds every candidate from a spot a
player can already stand on, and moves it only with `human_hull` traces,
which collide with CLIP, `func_wall` and every other player-blocking solid:

1. **Anchors** (`LootGatherAnchors`, cached per frame, invalidated by
   `s_bLootAnchorsDirty` at the top of `SpawnLootEntities`):
   `info_player_deathmatch`, living on-ground players, and unowned visible
   `weapon_*` / `ammo_*` / `item_*` entities.  `LootAnchorFromOrigin` tries
   lifts of 0/18/37/48 u so both hull-centre (spawns) and floor-level
   (items) origins become a standing hull position.  Max 128 anchors.
2. **Walk** 1-3 hops from a random anchor.  Each hop: lift 18 u (one stair
   step), hull-sweep horizontally 128-768 u in a random yaw, back off 24 u
   from any wall hit, then `LootDropHullToFloor`, which rejects drops over
   `LOOT_WALK_MAX_DROP` (200 u, about the safe-fall height), no floor
   (chasm), and slopes with normal z < 0.7.
3. **Accept** only if: min distance from `avoid` holds; `UTIL_PointContents`
   is `CONTENTS_EMPTY` (no water/slime/lava/sky); not inside a
   `trigger_hurt` / `trigger_teleport` box (`LootInHazardVolume`); and a
   `large_hull` (64 wide) fits 37 u above the floor, so the 64³ crate does
   not start inside a wall.
4. Returns `floor + 48`, the same contract as before (the crate tosses down,
   the goal trigger hovers).  Callers (`SpawnLootEntities` crate passes and
   the goal search) are unchanged; the weapon-entity and spawn-point
   fallbacks still apply when the search fails.

**Trade-offs**: areas reachable only through a teleporter, a ladder or a
multi-step climb are reached less often, because hops don't follow those
paths.  That is acceptable: fewer spots, but every spot can be reached.
Any map with player CLIP walls (fences, borders) was affected, not only
`thechill`.

### Round Pacing: Expose at 50% and Auto-Assign at 30 s

**Playtest feedback**: a 3-minute round (`mp_roundtimelimit 3`) felt long.
The old timings left the loot hidden for two thirds of a short round: the
5-minute expose never fired, the 60-seconds-left expose fired at 2:00, and
8 players meant breaking up to 24 crates to find one.

`mp_roundtimelimit` itself was left alone: it is shared by every
round-based mode (default 5).  Loot's own pacing changed instead:

- **Fewer crates**: `LOOT_CRATES_PER_PLAYER = 2`, `LOOT_MAX_CRATES = 16`
  (was 3 per player, up to 32).
- **Expose scales with the round**: `LOOT_EXPOSE_FRACTION = 0.5`.

| `mp_roundtimelimit` | Expose (crates shatter) | Auto-assign |
|---|---|---|
| 3 | 1:30 | 2:30 |
| 5 | 2:30 | 4:30 |
| 0 (no limit) | 5:00 (`LOOT_EXPOSE_NO_LIMIT_TIME`) | never |

**Stage 1 — Expose at 50%**.  In `Think`: when the loot is still in its
crate (`!m_bLootExposed && m_hLootHolder == NULL && m_hLootEntity == NULL`)
and `elapsed >= (m_flRoundTimeLimit - m_flRoundStartTime) * LOOT_EXPOSE_FRACTION`
(or `elapsed >= LOOT_EXPOSE_NO_LIMIT_TIME` without a limit), `ExposeLoot()`
shatters all `loot_crate` entities and places `loot_entity` at a
deathmatch spawn point.  Exposing also ends the free-respawn search phase,
so team reinforcements count from then on.

**Stage 2 — Auto-assign at 30 s remaining**.  Immediately after
the expose check, a second guard handles the case where the loot is
exposed but still loose on the floor with the round almost over:

```cpp
if ( m_bLootExposed
     && (CBaseEntity *)m_hLootHolder == NULL
     && (CBaseEntity *)m_hLootEntity != NULL
     && m_flRoundTimeLimit > 0
     && (m_flRoundTimeLimit - gpGlobals->time) <= 30.0f )
{
    CBasePlayer *candidates[32];
    int nCand = 0;
    for ( int i = 1; i <= gpGlobals->maxClients && nCand < 32; i++ )
    {
        CBasePlayer *plr = (CBasePlayer *)UTIL_PlayerByIndex( i );
        if ( !plr || !plr->IsPlayer() || plr->HasDisconnected ) continue;
        if ( !plr->IsAlive() || plr->IsSpectator() ) continue;
        if ( plr->m_iLootTeam < 0 || plr->m_iLootTeam > 3 ) continue;
        candidates[nCand++] = plr;
    }
    if ( nCand > 0 )
    {
        CBasePlayer *pLucky = candidates[ RANDOM_LONG(0, nCand - 1) ];
        UTIL_ClientPrintAll( HUD_PRINTCENTER,
            "Time's almost out -- the loot has chosen a bearer!\n" );
        CaptureCharm( pLucky );
    }
}
```

**Design notes**:

- Routes through the canonical `CaptureCharm()` (NOT a custom
  assignment) so all the side effects fire: status icon, beam trail,
  team weapon grants, `RADAR_LOOT` fuser4, hold-time accounting.
- Bots see the new carrier via the normal `pev->fuser4 == RADAR_LOOT_VAL`
  scan in `BotLootGetHolder`.  No bot-side change required — they
  immediately flip into `CARRIER`/`ESCORT`/`RECOVERER` roles per §5.
- Self-disarming: once `CaptureCharm` runs, `m_hLootHolder` is non-null
  and the guard skips on subsequent ticks.
- Candidate cap of 32 covers `MAX_PLAYERS` plus a safety margin and
  avoids dynamic allocation.

## Mutators Allowed
Inherits `MutatorAllowed` from `CHalfLifeLoot::MutatorAllowed` — see `loot_gamerules.cpp` for the explicit allow/block matrix.
