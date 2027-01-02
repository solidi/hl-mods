# Mutator System

Cold Ice Remastered's *mutators* are gameplay modifiers that layer on top of the
active game mode. They can be enabled manually (`sv_addmutator`), rotated on a
timer (Chaos Mode), sprayed randomly as one-shot effects (Instant Mutators,
which operators can also fire by index with `sv_addinstantmutator`), or
selected democratically at intermission (Mutator Vote). Effects range from
purely visual (client-only HUD/render tweaks) to gameplay-critical (per-player
weapons, movement physics, respawn behaviour), so the system straddles the
server DLL (`ice.dll`) and the client DLL (`client.dll`).

This document is the single source of truth for the mutator subsystem. It
supersedes `mutator_pause_system.md` (round-based pause/restore is folded in
below).

## 0. Recent delta (2026-12-12)

- Added two **instant** mutators at their alphabetical places: `INSTANT_FREEZER = 12` (`freezer`, after `extra ammo`) and `INSTANT_INSURRECTION = 16` (`insurrection`, after `human assassin`); roll and `sv_addinstantmutator` range are now `0..44`. Old -> new: 0..11 unchanged, 12..14 -> +1 (`hot potato` 13, `hotfingers` 14, `human assassin` 15), 15..42 -> +2 (`kaboom` 17, `longjump` 19, `remove func_*` 35, `unarm` 43, `wrenchvolley` 44). Cookie wall (4), `allguns` (5) and `bsod` (6) did not move. Server-only; no client or asset change. New titles `CI_Mut_Freezer` and `CI_Mut_Insurrection` (English and Russian).
- `freezer` freezes a random half of the players for the full 6 s and gives the other half a freeze gun, whose first hit shatters a fresh victim (§3.3.8). `insurrection` spawns 3..6 human grunts on deathmatch spots, telefragging bystanders, and sends each after the nearest player (§3.3.9). `monster_human_grunt` is now precached on every map in `W_Precache`, which retires `giPrecacheGrunt` (impulse 76 spawns a grunt at once), and `RemoveAndFillItems` removes insurrection grunts between rounds.
- The add-a-mutator procedure now lives in the skill [`.github/skills/mutator/SKILL.md`](../../.github/skills/mutator/SKILL.md); §3.3 and §9 below stay as the reference it points to.

## 0.0.2 Earlier delta (2026-12-02)

- Added four GoldenEye 007 monster cheats at their alphabetical places: `cantaim` (`MUTATOR_CANTAIM = 15`), `fastanimation` (31), `rocketenemies` (100) and `weakenemies` (133). Old -> new: 1..14 unchanged, 15..29 -> +1 (`chumxplode` 16, `fadetoblack` 30), 30..97 -> +2 (`fastweapons` 32, `noclip` 70, `predator` 89, `rocketcrowbar` 99), 98..129 -> +3 (`rocketjump` 101, `three` 119, `topsyturvy` 122, `virtualboy` 129, `vvvvvv` 131, `waterhurt` 132), `xray` 130 -> 134. Canonical shared mutator range is now `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..134`, with `MAX_MUTATORS_CL = 135` including trailing `RANDOM`. `hud.txt` declaration count is 383 (`cantaim` reuses the `autoaim` icon rect, `fastanimation` `fastweapons`, `rocketenemies` `rockets`, `weakenemies` `skeleton`). The grave_bot `const.h` was renumbered in the same change; the bot checks `dontshoot` (23 -> 24), `lightsout` (54 -> 56) and `topsyturvy` (119 -> 122), so rebuild the bot DLL with the mod.
- Enemy monsters cannot aim (`cantaim`), animate, move and attack at double speed (`fastanimation`), fire rockets instead of bullets and on sight even when unarmed (`rocketenemies`), or die from any single hit (`weakenemies`). Server only; single player and Horde only (the base `MutatorAllowed` refuses them in every other multiplayer mode). New `CBaseMonster` members `m_flNextEnemyRocket`, `m_fFastAnimation` and `m_flFastAnimFramerate` are saved. See §3.37.

## 0.0.1 Earlier delta (2026-11-15)

- Moved `longjump` from the timed mutators to the instants. `MUTATOR_LONGJUMP` (56) is gone from `const.h` (both copies), `g_szMutators[]`, `sMutators[]`, `GiveMutators` and the `settings.scr` `sv_addmutator` LIST; every ID from `loopback` on shifts down by one (`loopback` 56, `predator` 87, `three` 116, `topsyturvy` 119, `virtualboy` 126, `vvvvvv` 128, `xray` 130). Canonical shared mutator range is now `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..130`, with `MAX_MUTATORS_CL = 131` including trailing `RANDOM`. The grave_bot `const.h` was renumbered in the same change; the bot checks `topsyturvy` (120 -> 119), so rebuild the bot DLL with the mod.
- New instant `INSTANT_LONG_JUMP = 17` (`longjump`, alphabetically between `knifevolley` and `maxammo`); roll and `sv_addinstantmutator` range are now `0..42`. Old -> new: 17->18 .. 41->42; 0..16 are unchanged. Every suited target gets `item_longjump` until death (see §3.3.4).
- The `longjump` sprite stays in `hud.txt` (declaration count unchanged) and in `s_szCenterIcons[]`: the `item_longjump` pickup still shows it in the bottom-center icon stack. `ToggleMutatorIcon` lost its `MUTATOR_LONGJUMP` / `slj` special case (§5.2).

## 0.0 Earlier delta (2026-11-08)

- Added `predator` (`MUTATOR_PREDATOR = 88`) in alphabetical ID order after `portal`; every ID from `pumpkin` on shifts by one (`pumpkin` 89, `three` 117, `topsyturvy` 120, `virtualboy` 127, `vvvvvv` 129, `xray` 131). Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..131`, with `MAX_MUTATORS_CL = 132` including trailing `RANDOM`. `hud.txt` declaration count is 379 (`predator` reuses the `invisible` icon rect). The grave_bot `const.h` was renumbered in the same change; the bot checks `topsyturvy` (119 -> 120), so rebuild the bot DLL with the mod.
- While active, every client sees through the hunter's thermal vision from Predator (1987): a banded false colour image from dark blue (cold) through cyan, green, yellow and orange to red and white (hot). Every studio model body part is drawn a second time into a private heat mask framebuffer (depth in RGB, heat in alpha); living players and monsters run hot, corpses cool over 25 s, missiles burn white, frozen targets go cold and items and props stay lukewarm but always warmer than the world. The world is cold, warmed by bright (light textures) and warm-coloured (fire) pixels and cooled by distance and sky. Bodies are solid red blobs that fade through orange and yellow at the rim and flare green and cyan into the blues around them. Client-only; OpenGL 2.0 + framebuffer objects; blocked in Prop Hunt and Shidden (see §3.36).
- `predator` tuning after the first in-game look (same day): bodies showed as scattered hot slivers because the mask needed an exact depth match and the in-game scene depth sits a fraction of a pixel off it; the mask now counts unless the scene is nearer by more than 1% of the distance + 2 units, and the mask pass keeps the engine's depth func. The heat field went to three rings (contiguous core-to-rim gradient and a wider glow), texture detail was cut, and the environment was pressed into deep blues (snow no longer reaches azure) with a darker, more saturated palette (§3.36).
- `predator` review fix: body queue corpses (`kRenderFxDeadPlayer`) were not players or `SOLID_SLIDEBOX`, so a freshly killed player's body read as a cold object once copied to the queue. They now continue their owner's cooling, with per-slot state that restarts when the queue slot is reused (§3.36). Death times are stored as non-negative observation times with the half-cooled head start kept apart: storing `now - 12.5 s` as the start went negative early in a level, read as "unset", and pinned such bodies at half cooled (and hid the death from the body queue and the respawn check) until client time passed 12.5 s.
- `predator`: a fragged player's body no longer jumps from red to green when it is copied to the body queue at respawn. `PlayerDeathThink` turns a settled body from `MOVETYPE_TOSS` to `MOVETYPE_NONE`, which read as alive, so the copy looked like a corpse of a later, unseen death. Players are now dead at `health <= 0` (networked for the radar) or TOSS, NONE keeps the last state, and a stored death is only treated as stale when the owner went untracked after coming back to life (§3.36).

## 0.1 Earlier delta (2026-10-24)

- Added six more movement mutators at their alphabetical places: `backwards` (`MUTATOR_BACKWARDS = 8`), `heavy` (43), `hitstun` (44), `pinball` (82), `planted` (84) and `pogo` (86). Old -> new: 8..41 -> +1, 42..78 -> +3, 79 (`piratehat`) -> 83, 80 (`plumber`) -> 85, 81..124 -> +6 (`noclip` 69, `three` 116, `topsyturvy` 119, `vvvvvv` 128, `xray` 130). Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..130`, with `MAX_MUTATORS_CL = 131` including trailing `RANDOM`. `hud.txt` declaration count was then 378 (`backwards` reuses the `mirror` icon rect, `heavy` `astronaut`, `hitstun` `goldeneye`, `pinball` `ricochet`, `planted` `turrets`, `pogo` `superjump`). The grave_bot `const.h` was renumbered in the same change; the bot checks `dontshoot` (22 -> 23), `lightsout` (51 -> 54) and `topsyturvy` (113 -> 119), so rebuild the bot DLL with the mod.
- `backwards`, `heavy`, `planted`, `pinball` and `pogo` are new `MV_*` bits in physinfo `mv` (§3.34). `hitstun` is GoldenEye 007 style: a living player or monster that takes damage cannot move or attack for 0.3 s, then cannot be stunned again for 0.4 s. Players are held through predicted `pev->maxspeed` and `m_flNextAttack`; monsters through `CBaseMonster::CallMonsterThink` and turrets through `CBaseTurret::ActiveThink` (§3.35). Bots get every new one except `backwards`. `pogo` is blocked in Prop Hunt.

## 0.2 Earlier delta (2026-10-22)

- Added five movement mutators at their alphabetical places: `autorun` (`MUTATOR_AUTORUN = 7`), `ducked` (24), `fly` (33), `noduck` (67) and `nojump` (69). Old -> new: 7..22 -> +1, 23..30 -> +2, 31..63 -> +3, 64 (`nohud`) -> 68, 65..119 -> +5 (`noclip` 66, `three` 110, `topsyturvy` 113, `vvvvvv` 122, `xray` 124). Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..124`, with `MAX_MUTATORS_CL = 125` including trailing `RANDOM`. `hud.txt` declaration count was then 372 (`autorun` reuses the `megarun` icon rect, `ducked` `minime`, `fly` `noclip`, `noduck` and `nojump` `stahp`). The grave_bot `const.h` was renumbered in the same change; the bot checks `dontshoot` (21 -> 22), `lightsout` (48 -> 51) and `topsyturvy` (108 -> 113), so rebuild the bot DLL with the mod.
- All five run in shared movement: the server writes physinfo `mv` (`MV_*` bits in `pm_shared.h`) and filters `pev->button` the same way `pm_shared.c` filters its usercmd, so prediction agrees. `nojump` also turns off flips, wall climb and the hurricane kick. `fly` is noclip-style flight that still collides: look to steer, jump rises, duck sinks, stairs still step up, no gravity and no fall damage. Bots get `nojump`, `noduck` and `ducked` but not `fly` or `autorun`. `autorun` is blocked in Prop Hunt (see §3.34).

## 0.3 Earlier delta (2026-10-21)

- Added `nobackgrounds` (`MUTATOR_NOBACKGROUNDS = 62`) in alphabetical ID order after `nelliaschoice`; every ID from `noclip` on shifts by one (`noclip` 63, `three` 105, `topsyturvy` 108, `virtualboy` 115, `xray` 119). Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..119`, with `MAX_MUTATORS_CL = 120` including trailing `RANDOM`. `hud.txt` declaration count was then 367 (`nobackgrounds` reuses the `lightsout` icon rect). The grave_bot `const.h` was renumbered in the same change; the bot checks `topsyturvy`, which moved from 107 to 108, so rebuild the bot DLL with the mod.
- While active, every client recreates the GoldenEye 007 GameShark "no background" code: walls, floors, ceilings, the sky, world water and world decals stop drawing, while players, monsters, items, props, doors, trains, breakables, glass, sprites, beams and particles still draw, over a flat GoldenEye-blue backdrop (the fog colour while fog is on). The world still blocks and collides; only drawing changes. A user clip plane that rejects every vertex is on from the end of `V_CalcRefdef` until `HUD_DrawNormalTriangles`, studio models are exempt, and opaque brush entities and sprites (packet, temp and static entities, including the `sanic` sprite) are moved to the transparent pass for the frame. Client-only; blocked in Prop Hunt and Shidden; `xray` stays off while both are on (see §3.33).

## 0.4 Earlier delta (2026-10-20)

- Added `virtualboy` (`MUTATOR_VIRTUALBOY = 114`) in alphabetical ID order after `victor`; `volatile` became 115, `vvvvvv` 116, `waterhurt` 117 and `xray` 118. Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..118`, with `MAX_MUTATORS_CL = 119` including trailing `RANDOM`. `hud.txt` declaration count was then 366 (`virtualboy` reuses the `oldtime` icon rect). The grave_bot `const.h` was renumbered in the same change; the bot only checks `dontshoot`, `lightsout` and `topsyturvy`, whose IDs did not move, so its DLL behaves the same.
- While active, every client sees the game the way a Nintendo Virtual Boy shows it: the 3D view is redrawn as square red LED cells about 224 rows high in four shades (off plus three brightness levels, ordered dither between them), geometric edges light up as bright red wires that dim with distance, and LED row/column gaps plus a visor vignette finish the look. After the HUD is drawn, a second pass turns the whole window red monochrome, so the HUD matches. Client-only; blocked in Shidden (see §3.32).
- Mode filter regression pass, first step (critical findings only; the rest of the audit is applied incrementally): `sanic` is blocked in Prop Hunt and Shidden, because the client draws an opaque sanic sprite at every player's origin before it looks at props or render mode, which marks every prop and every invisible dealter. `999` is blocked in Chilldemic: skeletons (50 HP) would get 999, and the 100 clamp when it ends skips the virus team, so they keep it.
- Fixed `linemode` hiding the HUD: additive HUD elements vanished on its white image. The image is now drawn inverted while `gHUD.Redraw` runs and inverted back by the new `LineMode_DrawHud` right after it, which leaves the scene as before and turns the HUD into black ink. `DrawFadeToBlackOverlay` draws white while `LineMode_HudInverted()` is true so `fadetoblack` still darkens. Skipped while `discomode` or `virtualboy` is on (see §3.27).

## 0.5 Earlier delta (2026-10-19)

- Added the `noarmor` **instant** mutator as `INSTANT_NO_ARMOR = 19` (alphabetically between `nice` and `nothing`); roll and `sv_addinstantmutator` range are now `0..41`. Old -> new: 19->20 .. 40->41; 0..18 are unchanged. Sets every target's armor to 0, skipping god-mode players and JvS Jesus (see §3.3.4). Server-only; no client, registry or asset change.

- Added the `kaboom` **instant** mutator as `INSTANT_KABOOM = 15` (alphabetically after `human assassin`); roll and `sv_addinstantmutator` range are now `0..40`. Old -> new: 15->16 .. 39->40 (every value from `knifevolley` on shifts by one); 0..14 are unchanged. Every breakable `func_breakable` on the map breaks the way a trigger breaks it and explodes at once (see §3.3.7). Server-only; no client, registry or asset change.
- Added three mine **instant** mutators at their alphabetical places: `INSTANT_DRUG_PARTY = 8` (`drugparty`), `INSTANT_NUKE_PARTY = 19` (`nukeparty`) and `INSTANT_PROX_PARTY = 24` (`proxparty`); roll and `sv_addinstantmutator` range are now `0..39`. Old -> new: 8->9, 9->10, 10->11, 11->12, 12->13, 13->14, 14->15, 15->16, 16->17, 17->18, 18->20, 19->21, 20->22, 21->23, 22->25, 23->26, 24->27, 25->28, 26->29, 27->30, 28->31, 29->32, 30->33, 31->34, 32->35, 33->36, 34->37, 35->38, 36->39; 0..7 are unchanged (cookies 4, allguns 5, bsod 6). Each eligible player gets a `monster_proxmine` (drug / nuclear / normal) dropped on the floor under them, owned by them. New `SF_PROXMINE_PARTY` makes the mine trigger on and hit its placer too, keep the placer's frag credit whoever sets it off, and disappear 10 s after arming if nobody did (see §3.3.6). Server-only; no client, registry or asset change.

## 0.6 Earlier delta (2026-10-18)

- Added three volley **instant** mutators at their alphabetical places: `INSTANT_KNIFE_VOLLEY = 14` (`knifevolley`), `INSTANT_PIPE_VOLLEY = 21` (`pipevolley`) and `INSTANT_WRENCH_VOLLEY = 36` (`wrenchvolley`); roll and `sv_addinstantmutator` range are now `0..36`. Old -> new: 14->15, 15->16, 16->17, 17->18, 18->19, 19->20, 20->22, 21->23, 22->24, 23->25, 24->26, 25->27, 26->28, 27->29, 28->30, 29->31, 30->32, 31->33, 32->34, 33->35; 0..13 are unchanged. Every target that may hold the weapon throws a fan of five `flying_knife` / `flying_crowbar` / `flying_wrench` projectiles once; volley projectiles carry `SF_FLYING_VOLLEY` and vanish on impact instead of dropping a weapon (see §3.3.5). Server-only; no client, registry or asset change.
- Added `xray` (`MUTATOR_XRAY = 117`) in alphabetical ID order after `waterhurt`; no existing ID shifts. Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_XRAY` = `1..117`, with `MAX_MUTATORS_CL = 118` including trailing `RANDOM`. `hud.txt` declaration count was then 365 (`xray` reuses the `invisible` icon rect). The grave_bot `const.h` gained the define; no bot rebuild is needed because nothing was renumbered.
- While active, every client recreates the GoldenEye 007 GameShark see-through geometry code: walls, floors, ceilings and brush entities near the player turn semi-transparent, with their edges kept almost solid, and show the rooms, players and items behind them over black void. The engine draws the view twice a frame (ref_params `nextView`): the second view clips the near world away with a user clip plane and forces `r_novis`, and the first view is blended back over it before the viewmodel. Client-only; blocked in Prop Hunt (see §3.31).
- New server cvar `sv_addinstantmutator <index>` fires one instant mutator by its `instant_mutator_e` value (`0..33`) on the next 1 Hz `MutatorsThink` tick, then clears itself. `AddInstantMutator` now takes `int index = -1` (`-1` or out of range = random roll, unchanged for the cadence and the vote). A forced instant skips the `gmsgChaos` bar refresh, refuses `allguns` (5) in multiplayer instead of re-rolling, and ignores `sv_instantmutators`. `-1` is the silent "none" value of the new `settings.scr` LIST; anything else outside the range logs `Instant mutator "<value>" is unknown, use an index from 0 to 33.` Instant indices are now operator-facing: `server_commands.txt` lists all of them under `sv_addinstantmutator`, the v1.2 release notes (now in `changelog.txt`) tag the v1.2 instants with theirs, and `settings.scr` has the LIST (localized `#Ice_AddInstantMutator`). See §3.3.
- Doc fix: the §2 cvar table listed `sv_instantmutators` with default `"1"`; the code default is `"0"` (`server.cfg` / `listenserver.cfg` set `1`).
- Instant mutators are renumbered into alphabetical order of their operator-facing names (`+1 health` = 0 .. `unarm` = 33), and that is now the rule: a new instant is inserted at its alphabetical place and every later value shifts, the same as `MUTATOR_*` IDs (§3.3 has the sort rule and the add-an-instant steps). Old -> new: 0->16, 1->0, 2->31, 3->2, 4->1, 5->3, 6->15, 7->30, 8->11, 9->20, 10->32, 11->19, 12->18, 13->13, 14->10, 15->4, 16->6, 17->25, 18->33, 19->24, 20->5, 21->22, 22->23, 23->7, 24->9, 25->27, 26->28, 27->26, 28->21, 29->12, 30->14, 31->8, 32->17, 33->29. Instant numbers in §0.8-§0.10 and in server logs from before this change use the old values. The `AddInstantMutator` switch cases were reordered to match the enum.

## 0.7 Earlier delta (2026-10-17)

- Added `discomode` (`MUTATOR_DISCOMODE = 20`) in alphabetical ID order after `dealter` (all downstream mutator IDs shifted by +1; `dontshoot` is now 21, `linemode` 49, `three` 104, `vvvvvv` 115). Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_WATERHURT` = `1..116`, with `MAX_MUTATORS_CL = 117` including trailing `RANDOM`. `hud.txt` declaration count was then 364 (`discomode` reuses the `inverse` icon rect).
- While active, every client recreates the GoldenEye 007 GameShark code that made the game "flash rapidly with shifting, psychedelic colors": after the 3D view, a GLSL pass rebuilds each pixel's world-space plane from the depth buffer and paints every polygon (world, brush entities, models, viewmodel) one fully saturated solid colour, re-rolled 10 times a second, cycling in between, and on some beats swept with a world-space rainbow. The HUD draws normally on top. Client-only; no server logic or mode filters (see §3.30).
- The grave_bot copy of `const.h` was renumbered in the same change; rebuild the bot DLL, its `UTIL_MutatorEnabled` matches numeric IDs.
- New rule: every new mutator, full or instant, gets a recorded review against every game mode's filter (§9 step 6). §3.4 now holds the filter matrix as it is in code; it had wrongly listed Arena, Prop Hunt and Shidden as blocking `thirdperson`, and Arena as having an override. A regression pass over the existing mutators and instants is pending.

## 0.8 Earlier delta (2026-10-16)

- Added `vvvvvv` (`MUTATOR_VVVVVV = 114`) in alphabetical ID order after `volatile`; only `waterhurt` shifts (then 115). Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_WATERHURT` = `1..115`, with `MAX_MUTATORS_CL = 116` including trailing `RANDOM`. `hud.txt` declaration count was then 363 (`vvvvvv` reuses the `upsidedown` icon rect).
- While active, jump no longer jumps: on a surface it flips the player's gravity, so they fall to the ceiling and walk on it upside down, and the next jump flips them back (VVVVVV). Shared movement in `pm_shared.c` (physinfo `vvv`, predicted flag `pmove->fuser1`), server state/hitboxes/fall damage in `player.cpp` + `client.cpp`, rolled camera/input/player model on the client. Bots never flip; blocked in Prop Hunt (see §3.29).
- Added ten weapon / item / rune **instant** mutators as `INSTANT_UNARM = 18` .. `INSTANT_ROBIN_HOOD = 27` (roll is now `0..27`): `unarm`, `randomweapon`, `allguns`, `randomitem`, `randomrune`, `butterfingers`, `dualwield`, `roulette`, `runeburst`, `robinhood` (see §3.3.4). Server-only; no client, registry or asset change. `allguns` is single player only: in multiplayer the roll re-picks instead.
- New rune helpers `CWorldRunes::ClearRune` (split out of `DropRune`) and `CWorldRunes::GiveRune`. `GiveNamedItem("rune_*")` never worked because `RuneTouch` requires `FL_ONGROUND`.
- JvS Jesus now actually gets his cloak rune (`GiveRune`), keeps it through the spawn shield, and never drops or discards it. `ClearRune` also turns off the Instagib/Snowball ammo-rune icon (`rune_hornet` / `rune_slauncher`) that `DropRune` used to leave on screen.
- `item_healthkit` is now precached in `W_Precache`, so it can be given on maps that do not place one.
- Added three more: `INSTANT_RANDOM_AMMO = 28` (`randomammo`), `INSTANT_HOTFINGERS = 29` (`hotfingers`), `INSTANT_MAX_AMMO = 30` (`maxammo`); roll is now `0..30` (see §3.3.4).
- Added `INSTANT_DRY_FIRE = 31` (`dryfire`), `INSTANT_PASS_IT_LEFT = 32` (`passitleft`), `INSTANT_RUNE_SHUFFLE = 33` (`runeshuffle`); roll is now `0..33` (see §3.3.4).
- Fixed an edict leak in `CBasePlayer::DropPlayerItem`: the no-weaponbox path (used only by `ThrowWeapon`, i.e. impulse 216, empty-weapon auto-throw and `hotfingers`) unlinked the weapon without `Kill()`, leaving a hidden `MOVETYPE_FOLLOW` edict until map change on every throw. `RemovePlayerItem` now also clears `m_pLastRef` (3027a05 first did this only in the throw path), so holster-mode `SelectLastItem` cannot promote a weapon that `RemoveNamedItem`, `DestroyItem`, `DropPlayerItem`, `PackWeapon` or the Busters egon cap has removed.
- 3027a05: `unarm` now uses the weapon gate (`InstantWeaponsAllowed()`), so it reports nothing allowed in GunGame, Busters, Instagib, Loot and Snowball. `UnarmPlayer()` leaves the Capture the Chumtoad carrier (`m_iHoldingChumtoad`) armed, which covers both `unarm` and the robbed player in `robinhood`.

## 0.9 Earlier delta (2026-10-15)

- Added the `Remove func_*` **instant** mutator as `INSTANT_REMOVE_FUNC = 17` (roll is now `0..17`). It removes every entity of one random `func_*` class present on the map, announces `[Mutators] Remove func_*: <classname> was removed!`, and nothing comes back until the next map change (see §3.3.3). Server-only; no client, registry or asset change.
- Hardened runtime removal of brush entities for it (also fixes `killtarget`): `CFuncTank`, `CFuncTankLaser`, `CFuncTrackTrain` and `CFuncTrackChange` gained `UpdateOnRemove` teardown, and `CFuncTankControls` / `CPlatTrigger` hold `EHANDLE`s instead of raw pointers.
- Added the `bsod` **instant** mutator as `INSTANT_BSOD = 16` (roll was then `RANDOM_LONG(0, INSTANT_MUTATOR_COUNT - 1)` = `0..16`). Instant mutators have no `MUTATOR_*` ID, so no registry, `settings.scr`, `hud.txt` or vote-panel change was needed.
- New user message `gmsgBSOD` (`"BSOD"`, 0 bytes) opens a full-screen deep-blue fake crash screen (`CBSODPanel`, `MENU_BSOD`) on every alive, active, non-bot player, plays `sound/bsod.wav` and is dismissed with the bottom-right `Failed Successfully` button. All strings come from `titles.txt` (see §3.3.2).

## 0.10 Earlier delta (2026-10-14)

- Added the `Accept All Cookies` **instant** mutator as `AddInstantMutator()` case 15 (roll is now `RANDOM_LONG(0, 15)`). Instant mutators have no `MUTATOR_*` ID, so no registry, `settings.scr`, `hud.txt` or vote-panel change was needed; it is only ever picked at random on the instant cadence.
- New user message `gmsgCookies` (`"Cookies"`, 1 byte) opens a client-side VGUI cookie consent wall (`CCookiesPanel`, `MENU_COOKIES`) on every alive, active, non-bot player: scrollable fake agreement, `Accept All Cookies` (dismiss) on the left, `Reject All Cookies` (client runs `disconnect`) on the right. All strings come from `titles.txt` (see §3.3.1).

## 0.11 Earlier delta (2026-10-13)

- Added `blur` (`MUTATOR_BLUR = 11`) in alphabetical ID order after `bighead` (all downstream mutator IDs shifted by +1; `busters` is now 12, `linemode` is now 48, `three` is now 103).
- Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_WATERHURT` = `1..114`, with `MAX_MUTATORS_CL = 115` including trailing `RANDOM`. `hud.txt` declaration count was then 362 (`blur` reuses the `drunk` icon rect).
- While active, every client renders frame-feedback motion blur (ported from GSChaos `CFeatureBlur`): the previous blurred frame is blended over the finished 3D view at a frame-time based opacity and copied back as history, so anything moving on screen leaves a decaying trail. The HUD stays sharp. Client-only; no server logic or mode filters (see §3.28).

## 0.12 Earlier delta (2026-10-12)

- Added `linemode` (`MUTATOR_LINEMODE = 47`) in alphabetical ID order after `lightsout` (all downstream mutator IDs shifted by +1; `longjump` became 48, `three` was then 102).
- Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_WATERHURT` = `1..113`, with `MAX_MUTATORS_CL = 114` including trailing `RANDOM`. `hud.txt` declaration count was then 361 (`linemode` reuses the `oldtime` icon rect).
- While active, every client renders GoldenEye 007's hidden Line Mode: the 3D view washes out to white and only silhouettes and geometric creases of the world, brush entities and models are traced in black, in real time via a depth-buffer GLSL pass. The HUD draws normally on top. Client-only; no server logic or mode filters (see §3.27).

## 0.13 Earlier delta (2026-10-11)

- Added `goldeneye` (`MUTATOR_GOLDENEYE = 32`) in alphabetical ID order after `godmode` (all downstream mutator IDs shifted by +1; `goldenguns` became 33, `three` was then 101).
- Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_WATERHURT` = `1..112`, with `MAX_MUTATORS_CL = 113` including trailing `RANDOM`. `hud.txt` declaration count was then 360 (`goldeneye` reuses the `goldenguns` icon rect).
- While active, the local HUD drops the health/armor numbers, cross and suit icons and the separator bar; GoldenEye 007 styled curved, segmented health (left, yellow -> red) and armor (right, light blue -> blue) bars flash up for a few seconds whenever the local player is hurt. Client-only; no server logic or mode filters (see §3.26).

## 0.14 Earlier delta (2026-10-10)

- Added `myfavtexture` (`MUTATOR_MYFAVTEXTURE = 54`) in alphabetical ID order after `mirror` (all downstream mutator IDs shifted by +1; `three` was then 100).
- Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_WATERHURT` = `1..111`, with `MAX_MUTATORS_CL = 112` including trailing `RANDOM`.
- While active, every world and brush-entity surface on every client renders one replacement texture (default `AAATRIGGER` from `halflife.wad`, procedural black/magenta checker fallback). Client-only; no server logic or mode filters (see §3.25).

## 0.15 Earlier delta (2026-10-09)

- `MutatorsThink` now logs `Mutator "<name>" is unknown and cannot be applied.` to the server console when `sv_addmutator` does not resolve to a known token (for example, typoing `snackbar`).
- `sv_addmutator` resolves its first token to a `g_szMutators[]` index (case-insensitive name or numeric id) *before* calling `MutatorAllowed`, and passes the canonical lowercase name to the filter. Every mode filter uses case-sensitive `strstr` against canonical names, so validating raw input let `SLOWMO` bypass the multiplayer `slowmo` block. The enable loop and the `three` special pass key off the same resolved index, so `sv_addmutator 99` now expands `three` like the name does.
- Added `snarkbar` (`MUTATOR_SNARKBAR`) in the shared mutator ID space.
- While active, `GiveMutators` ensures alive players own a crowbar (`weapon_crowbar`) if they do not already have one.
- `flying_crowbar` impact handling now spawns five `monster_snark` entities that are attributed to the original thrower.
- Snark spawn points are resolved through repeated hull probes and surface-offset retries so impacts against walls/entities still emit usable, unstuck snarks near the contact location.
- No mode-specific `MutatorAllowed` filters were added, so `snarkbar` remains eligible anywhere mutators are enabled.
- Added `fadetoblack` (`MUTATOR_FADETOBLACK`) in alphabetical ID order after `explosiveai` (all downstream mutator IDs shifted by +1).
- While active, `fadetoblack` applies a local HP-based blackout overlay for alive active players and boosts outgoing damage for alive active non-observer attackers as HP drops.
- No mode-specific `MutatorAllowed` filters were added, so `fadetoblack` remains eligible anywhere mutators are enabled.
- Added `nelliaschoice` (`MUTATOR_NELLIASCHOICE`) in alphabetical ID order after `negativepi` (all downstream mutator IDs shifted by +1).
- While active, one non-movement, non-primary button is randomly selected as the danger key (`use`, `secondary attack`, `reload`, `alt1`, `ironsight`, or `score`) and center-printed as `<KEY> is the danger key!`.
- Pressing the selected danger key by an alive, active, non-observer player detonates and kills that player.
- Deactivating `nelliaschoice` clears the selected key; reactivation rolls a fresh key.
- `Nellia's Choice` was proposed by the alias `Nellia`.
- Added `nohud` (`MUTATOR_NOHUD`) in alphabetical ID order after `noclip` (all downstream mutator IDs shifted by +1).
- Canonical shared mutator range was then `MUTATOR_CHAOS`..`MUTATOR_WATERHURT` = `1..110`, with `MAX_MUTATORS_CL = 111` including trailing `RANDOM`.
- While active, `nohud` suppresses all client HUD elements and crosshairs; only the left-side `nohud` status icon is rendered.

---

## 1. Where the code lives

### Shared / IDs
- [workspace/src/common/const.h](workspace/src/common/const.h#L805-L938) —
  `MUTATOR_CHAOS`..`MUTATOR_XRAY` IDs (1..134) and
  `MAX_MUTATORS_CL` (client cap = `MUTATOR_XRAY + 1`).
- [workspace/src/pm_shared/pm_shared.c](workspace/src/pm_shared/pm_shared.c#L308) —
  reads movement/audio/control physinfo keys the server writes: `topsy`,
  `haste`, `prop`, `slj`, `jumpheight`, `negpi`, `vvv` (gravity flip,
  §3.29) and `mv` (movement mutator bits, §3.34).
- [workspace/src/pm_shared/pm_math.c](workspace/src/pm_shared/pm_math.c) —
  mutator-aware PI in shared math: when `physinfo["negpi"] == "1"`, `M_PI`
  resolves to `-1.0` for prediction/server PM math.

### Server (dlls/)
- [workspace/src/dlls/gamerules.h](workspace/src/dlls/gamerules.h#L65-L272) —
  `struct mutators_t` (linked list node), `CGameRules` interface, protected /
  private state (`m_Mutators`, `m_SavedMutators`, timers, pool, flags),
  `MAX_MUTATORS = MUTATOR_XRAY`, `extern const char *g_szMutators[]`.
- [workspace/src/dlls/gamerules.cpp](workspace/src/dlls/gamerules.cpp#L66-L153) —
  `g_szMutators[]` name table (index = `MUTATOR_* - 1`).
- [workspace/src/dlls/gamerules.cpp](workspace/src/dlls/gamerules.cpp#L164-L172) —
  destructor + `FreeMutatorChain` (fixes former map-to-map leak).
- [workspace/src/dlls/gamerules.cpp](workspace/src/dlls/gamerules.cpp#L597-L2372) —
  All the `CGameRules::*Mutators*` methods described in §3.
- [workspace/src/dlls/combat.cpp](workspace/src/dlls/combat.cpp#L1038-L1245) —
  shared damage pipeline (`CBaseMonster::TakeDamage`) including
  `fadetoblack` low-health outgoing damage scaling.
- [workspace/src/dlls/util.h](workspace/src/dlls/util.h) — centralized
  mutator-aware `M_PI` (`negativepi` forces PI to `-1.0`).
- [workspace/src/dlls/player.cpp](workspace/src/dlls/player.cpp#L4258) —
  per-player mutator/rune checks that depend on runtime player state (e.g.
  `skyhook`, `floorislava`, `waterhurt`, and shared regen/ammoregen/vampire/rune pulses).
- [workspace/src/dlls/weapons.cpp](workspace/src/dlls/weapons.cpp) —
  `CWeaponBox` victor magnet logic (`MOVETYPE_NOCLIP` glide, 10 s timeout,
  victor-only touch lock while active).
- [workspace/src/dlls/func_tank.cpp](workspace/src/dlls/func_tank.cpp),
  [plats.cpp](workspace/src/dlls/plats.cpp),
  [trains.h](workspace/src/dlls/trains.h) — `UpdateOnRemove` teardown and
  `EHANDLE` links that let the `Remove func_*` instant mutator delete tanks,
  plats, track trains and track changers without dangling pointers (§3.3.3).
- [workspace/src/dlls/items.cpp](workspace/src/dlls/items.cpp) —
  `CWorldRunes::ClearRune` / `GiveRune` used by the `randomrune` instant
  mutator and the JvS Jesus cloak (§3.3.4).
- [workspace/src/dlls/crowbar.cpp](workspace/src/dlls/crowbar.cpp),
  [knife.cpp](workspace/src/dlls/knife.cpp),
  [flying_wrench.cpp](workspace/src/dlls/flying_wrench.cpp) — thrown-weapon
  `SpinTouch` skips the weapon drop (and the crowbar's `snarkbar` wave) for
  projectiles flagged `SF_FLYING_VOLLEY` (`weapons.h`) by the volley
  instants (§3.3.5).
- [workspace/src/dlls/tripmine.cpp](workspace/src/dlls/tripmine.cpp) —
  `CProxMine` and `DeployProxMineAt`; `SF_PROXMINE_PARTY` mines from the
  mine party instants trigger on their placer, keep the placer's frag
  credit and expire (§3.3.6).
- [workspace/src/dlls/weapons.cpp](workspace/src/dlls/weapons.cpp) and
  [multiplay_gamerules.cpp](workspace/src/dlls/multiplay_gamerules.cpp) —
  `W_Precache` precaches `monster_human_grunt` for the `insurrection`
  instant, and `RemoveAndFillItems` removes grunts tagged
  `INSURRECTION_TAG` (`gamerules.h`) between rounds (§3.3.9).
- [workspace/src/dlls/monsters.cpp](workspace/src/dlls/monsters.cpp) —
  `CBaseMonster::CallMonsterThink` (hitstun, freeze) and the GoldenEye 007
  monster cheat helpers (`IsMutatorEnemy`, `CantAimDirection`,
  `WeakEnemyDamage`, `FireEnemyRocket`, `RocketEnemiesThink`,
  `UpdateFastAnimation`, `MonsterCheatsThink`); call sites in `combat.cpp` and the monster files
  are listed in §3.37.
- [workspace/src/dlls/game.cpp](workspace/src/dlls/game.cpp#L89-L101) — cvar
  definitions (`sv_chaosfilter`, `sv_addmutator`, `sv_addinstantmutator`,
  `sv_instantmutators`, `sv_mutatorlist`, `sv_mutatorcount`, `sv_mutatortime`)
  and registration.
- [workspace/redist/server_commands.txt](workspace/redist/server_commands.txt)
  — admin-facing mutator list and descriptions under `sv_addmutator`; keep
  entries alphabetically ordered. Every instant mutator is listed in index
  order with its index under `sv_addinstantmutator`. Translated copies live
  in `redist_ru/`, `redist_de/` and `redist_es/` and change with it.
- [workspace/src/dlls/multiplay_gamerules.cpp](workspace/src/dlls/multiplay_gamerules.cpp#L307-L1483) —
  `RandomizeMutator`, `VoteForMutator`, `CheckMutatorRTV`, mutator-vote arm of
  intermission voting state machine, `GoToIntermission()` pause call,
  `CHalfLifeMultiplay::MutatorAllowed` (base filter).
- Per-mode `MutatorAllowed` overrides: `busters_gamerules.cpp`,
  `chilldemic_gamerules.cpp`, `ctc_gamerules.cpp`, `ctf_gamerules.cpp`,
  `gungame_gamerules.cpp`, `instagib_gamerules.cpp`, `kts_gamerules.cpp`,
  `loot_gamerules.cpp`, `prophunt_gamerules.cpp`, `shidden_gamerules.cpp`,
  plus the single-player `singleplay_gamerules.cpp::CHalfLifeRules` (full
  matrix in §3.4). Round-based modes also invoke `PauseMutators()` /
  `RestoreMutators()` at lifecycle transitions (see §7).

### Client (cl_dll/)
- [workspace/src/cl_dll/hud.h](workspace/src/cl_dll/hud.h#L534-L898) — client
  `mutators_t`, `MutatorEnabled(int)`, `GetMutator(int)`, `CHudStatusIcons`
  timer/icon fields, `m_Mutators` list on `CHud`, and centralized
  mutator-aware `M_PI` (`negativepi` forces PI to `-1.0`).
- [workspace/src/cl_dll/hud.cpp](workspace/src/cl_dll/hud.cpp#L571-L1234) —
  message shim registration (`HOOK_MESSAGE( AddMut )`,
  `HOOK_MESSAGE( Chaos )`), `MutatorEnabled` / `GetMutator` implementations.
- [workspace/src/cl_dll/hud_msg.cpp](workspace/src/cl_dll/hud_msg.cpp#L92-L484) —
  `MsgFunc_InitHUD` (frees the list on server reconnect), `MsgFunc_AddMut`
  (adds/updates/clears mutators, wires client-side kickoffs), `MsgFunc_Chaos`
  (starts/stops the chaos-timer HUD bar).
- [workspace/src/cl_dll/status_icons.cpp](workspace/src/cl_dll/status_icons.cpp#L52-L302) —
  chaos-bar rendering, mutator icon list, per-frame expiration cleanup,
  `DrawMutators` / `ToggleMutatorIcon`.
- [workspace/src/cl_dll/vgui_TeamFortressViewport.h](workspace/src/cl_dll/vgui_TeamFortressViewport.h#L77-L88) /
  [.cpp](workspace/src/cl_dll/vgui_TeamFortressViewport.cpp#L233-L322) — display
  strings via `MutatorInfo sMutators[]` (name + description, keyed to
  `MUTATOR_* - 1`). The vote panel shows the `CI_MD_<name>` titles entry and
  falls back to the description.
- [workspace/src/cl_dll/vgui_VoteMutatorWindow.cpp](workspace/src/cl_dll/vgui_VoteMutatorWindow.cpp) —
  intermission/RTV vote panel and synthetic `INSTANT MUTATORS` and `CLEAR`
  buttons (`s_MutatorSpecialSlots[]`; vote IDs `MUTATOR_VOTE_INSTANT` /
  `MUTATOR_VOTE_CLEAR` in `common/const.h`).
- [workspace/src/cl_dll/vgui_CookiesWindow.cpp](workspace/src/cl_dll/vgui_CookiesWindow.cpp) —
  `CCookiesPanel` cookie consent wall for the `Accept All Cookies` instant
  mutator, opened by `TeamFortressViewport::MsgFunc_Cookies` (§3.3.1).
- [workspace/src/cl_dll/vgui_BSODWindow.cpp](workspace/src/cl_dll/vgui_BSODWindow.cpp) —
  `CBSODPanel` fake crash screen for the `bsod` instant mutator, opened by
  `TeamFortressViewport::MsgFunc_BSOD` (§3.3.2).
- [workspace/src/cl_dll/mutator_tinnitus.cpp](workspace/src/cl_dll/mutator_tinnitus.cpp) —
  `Tinnitus_Hook` intercepts `pEventAPI->EV_PlaySound` when the tinnitus buzz
  is active and ducks all other sounds to 5%. Enabled/disabled via server
  `CLIENT_COMMAND("tinnitus_start"|"tinnitus_stop")`.
- [workspace/src/cl_dll/mutator_myfavtexture.cpp](workspace/src/cl_dll/mutator_myfavtexture.cpp) —
  `MyFavTexture_Frame` (called from `tri.cpp::HUD_DrawNormalTriangles`)
  swaps/restores world `texture_t` GL ids for `myfavtexture` (§3.25).
- [workspace/src/cl_dll/mutator_goldeneye.cpp](workspace/src/cl_dll/mutator_goldeneye.cpp) —
  `GoldenEye_Active` / `GoldenEye_OnDamage` / `GoldenEye_Reset` /
  `GoldenEye_Draw` (declared in `hud.h`), driven from `health.cpp` and
  gated in `battery.cpp` for `goldeneye` (§3.26).
- [workspace/src/cl_dll/mutator_linemode.cpp](workspace/src/cl_dll/mutator_linemode.cpp) —
  `LineMode_CaptureScene` (called from `tri.cpp::HUD_DrawNormalTriangles`)
  and `LineMode_Draw` (called at the top of `cdll_int.cpp::HUD_Redraw`,
  before `gHUD.Redraw`) and `LineMode_DrawHud` (right after `gHUD.Redraw`),
  all declared in `hud.h` with `LineMode_HudInverted`; depth-edge GLSL
  post-process for `linemode` (§3.27).
- [workspace/src/cl_dll/mutator_discomode.cpp](workspace/src/cl_dll/mutator_discomode.cpp) —
  file-local class `CDiscoMode` behind `DiscoMode_CaptureScene` (called
  from `tri.cpp::HUD_DrawNormalTriangles` right after
  `LineMode_CaptureScene`) and `DiscoMode_Draw` (called at the top of
  `cdll_int.cpp::HUD_Redraw` between `LineMode_Draw` and `Predator_Draw`), both
  declared in `hud.h`; depth-plane GLSL recolour for `discomode` (§3.30).
- [workspace/src/cl_dll/mutator_blur.cpp](workspace/src/cl_dll/mutator_blur.cpp) —
  `Blur_Draw` (called at the top of `cdll_int.cpp::HUD_Redraw` right after
  `LineMode_Draw`, `DiscoMode_Draw` and `Predator_Draw`, before `gHUD.Redraw`), declared in
  `hud.h`; frame-feedback motion blur for `blur` (§3.28).
- [workspace/src/cl_dll/mutator_xray.cpp](workspace/src/cl_dll/mutator_xray.cpp) —
  file-local class `CXRay` behind eight `XRay_*` hooks declared in `hud.h`:
  `XRay_BeginSecondView` / `XRay_RequestSecondView` (first and last in
  `view.cpp::V_CalcRefdef`), `XRay_NormalTriangles` (first in
  `tri.cpp::HUD_DrawNormalTriangles`), `XRay_TransparentTriangles` (last in
  `HUD_DrawTransparentTriangles`), `XRay_EndFrame` (top of
  `cdll_int.cpp::HUD_Redraw`), and `XRay_SecondView` /
  `XRay_BeginStudio` / `XRay_EndStudio` used by the
  `GameStudioModelRenderer.cpp` draw wrappers; two-view see-through pass for
  `xray` (§3.31).
- [workspace/src/cl_dll/mutator_virtualboy.cpp](workspace/src/cl_dll/mutator_virtualboy.cpp) —
  file-local class `CVirtualBoy` behind `VirtualBoy_CaptureScene` (called
  from `tri.cpp::HUD_DrawNormalTriangles` right after
  `Predator_CaptureScene`), `VirtualBoy_Draw` (top of
  `cdll_int.cpp::HUD_Redraw`, right after `Blur_Draw`) and
  `VirtualBoy_DrawHud` (right after `gHUD.Redraw`, before the colour
  corrector), all declared in `hud.h`; red LED display pass and red HUD pass
  for `virtualboy` (§3.32).
- [workspace/src/cl_dll/mutator_nobackgrounds.cpp](workspace/src/cl_dll/mutator_nobackgrounds.cpp) —
  six `NoBackgrounds_*` hooks declared in `hud.h`: `NoBackgrounds_BeginView`
  (last in `view.cpp::V_CalcRefdef`), `NoBackgrounds_NormalTriangles` (first
  in `tri.cpp::HUD_DrawNormalTriangles`), `NoBackgrounds_EndFrame` (top of
  `cdll_int.cpp::HUD_Redraw`), `NoBackgrounds_BeginStudio` /
  `NoBackgrounds_EndStudio` (`GameStudioModelRenderer.cpp` draw wrappers)
  and `NoBackgrounds_AddEntity` (`entity.cpp::HUD_AddEntity`); clip-plane
  world hiding and fog-coloured backdrop for `nobackgrounds` (§3.33).
- [workspace/src/cl_dll/mutator_predator.cpp](workspace/src/cl_dll/mutator_predator.cpp) —
  file-local class `CPredator` behind six `Predator_*` hooks declared in
  `hud.h`: `Predator_BeginView` (last in `view.cpp::V_CalcRefdef`),
  `Predator_StudioHeat` / `Predator_DrawHeat`
  (`StudioModelRenderer.cpp::StudioRenderFinal_Hardware`, once per draw and
  right after each `StudioDrawPoints`), `Predator_CaptureScene`
  (`tri.cpp::HUD_DrawNormalTriangles`, after `DiscoMode_CaptureScene`),
  `Predator_EndFrame` (top of `cdll_int.cpp::HUD_Redraw`) and
  `Predator_Draw` (`HUD_Redraw`, between `DiscoMode_Draw` and `Blur_Draw`);
  heat mask pass and thermal display pass for `predator` (§3.36).
- Client render/input consumers (mutator effects, non-exhaustive):
  `StudioModelRenderer.cpp` (BIGHEAD/MINIME/PAPER/SANIC/CRATE bones and
  proxies), `view.cpp` (MCCLANE/UPSIDEDOWN/AMIDEAD/TOPSYTURVY roll),
  `input.cpp` + `inputw32.cpp` (MIRROR/UPSIDEDOWN input inversion,
  NOMOUSE suppression),
  `colorcor.cpp` (OLDTIME/ASTRONAUT/INVERSE/SILDENAFIL post-process),
  `hud_redraw.cpp`, `radar.cpp`, `lifebar.cpp`, `ammo.cpp`, `entity.cpp`,
  `hl_weapons.cpp`, `com_weapons.cpp`.

---

## 2. Data model

### Server list (`CGameRules::m_Mutators`)
```c
struct mutators_t {
    int         mutatorId;   // MUTATOR_* (1-based)
    float       timeToLive;  // absolute gpGlobals->time when it expires, or -1 = permanent
    mutators_t *next;
};
```
Singly-linked list, head owned by `CGameRules`. Nodes are heap-allocated with
`new` and freed with `delete`; the destructor and `PauseMutators`/`clear` paths
call `FreeMutatorChain` to prevent leaks (see memory pitfalls in §10).

### Client list (`CHud::m_Mutators`)
Same shape, but `timeToLive` is client-time based (measured against
`gHUD.m_flTime`) and there is an added `startTime` used by the per-icon HUD
timer bar. `mutatorId == -1` sentinel is used only during message parsing to
break the read loop; `254` is a "clear all" signal (see §4).

### ID space and lookup tables
- Server: `g_szMutators[MAX_MUTATORS]` where
  `MAX_MUTATORS = MUTATOR_XRAY` (134 entries). Indexing is always
  `g_szMutators[id - 1]`.
- Client display: `sMutators[MAX_MUTATORS_CL]` (name + description, 135 entries
  including a trailing `RANDOM`). Also `g_szMutators` is *not* defined
  client-side — the client uses `sMutators[i].name` for labelling only, and
  numeric IDs (`MUTATOR_*`) for behavioural checks.
- Real mutators are maintained in **alphabetical order** in all three aligned
  tables (`const.h` IDs, `g_szMutators[]`, `sMutators[]`), so new mutators
  must be inserted alphabetically and downstream IDs renumbered in lockstep.
- Special sentinels on the `gmsgAddMutator` wire: `254` = clear all,
  `255` = end-of-batch, `-1` (as read byte) = short-read guard.
- Vote-only synthetic slots (only ever appear in vote payloads, never in the
  active list). Vote IDs live in `common/const.h`:
  - `MAX_MUTATORS` (vote id `MUTATOR_VOTE_RANDOM` = `MAX_MUTATORS + 1`) — RANDOM.
  - `MAX_MUTATORS + 1` (vote id `MUTATOR_VOTE_INSTANT` = `MAX_MUTATORS + 2`) — INSTANT MUTATORS toggle.
  - `MAX_MUTATORS + 2` (vote id `MUTATOR_VOTE_CLEAR` = `MAX_MUTATORS + 3`) — CLEAR ("No mutators, please."): wins when it ties or beats the most-voted other option, and then no mutators apply at all.

### Cvars (all `sv_*`, registered in `game.cpp`)
| Cvar | Default | Purpose |
|---|---|---|
| `sv_addmutator` | `""` | Set by admins / vote / round-transition to enqueue a mutator addition. Consumed by `MutatorsThink`. Supports names, numeric IDs, `chaos`, `unchaos`, `clear`, `three`, and an optional trailing duration (`"name 0"` = permanent). |
| `sv_addinstantmutator` | `""` | Set by admins to fire one instant mutator by index (`instant_mutator_e`, `0..44`). Consumed and cleared by `MutatorsThink` on the next 1 Hz tick; works with `sv_instantmutators 0`. `-1` = none (silent, the `settings.scr` default); other out-of-range or non-numeric values log a warning (§3.3). |
| `sv_instantmutators` | `"0"` | Enables one-shot Instant Mutators on the chaos cadence. `server.cfg` / `listenserver.cfg` set it to `1`. |
| `sv_mutatorlist` | `""` | Semi-colon delimited "next up" list. Consumed by `MutatorsThink`: pops the first entry into `sv_addmutator` each tick until empty. Set by the vote tally and by admin. |
| `sv_mutatorcount` | `"3"` | Number of *simultaneously active* mutators Chaos Mode targets. Clamped `[0, 7]`. |
| `sv_mutatortime` | `"30"` | Base TTL in seconds for chaos-picked mutators and default `sv_addmutator` duration. Clamped `[10, 120]`. |
| `sv_chaosfilter` | `"itemsexplode;"` | Substring blacklist applied when Chaos Mode picks a random mutator (in addition to `MutatorAllowed`). |

### Per-`CGameRules` state (private, see `gamerules.h` bottom)
- `m_Mutators` — active linked list.
- `m_flChaosMutatorTime` — next chaos tick; `0` = chaos off.
- `m_flInstantMutatorTime` — next instant tick; `-1` = disabled.
- `m_flAddMutatorTime` — 1 Hz throttle for the `MutatorsThink` outer loop.
- `m_flDetectedMutatorChange` — deferred "apply effects" timestamp (see §3.5).
- `m_iMutatorPool[128]` + `m_iMutatorPoolSize` — LRU-style shuffle bag used by
  `AddRandomMutator` so chaos does not repeat until every allowed mutator has
  been chosen once.
- `m_JopeCheck` — `TRUE` while the `MUTATOR_JOPE` name-swap is applied.
- `m_iNotTheBees`, `m_iDontShoot`, `m_iVolatile` — mirrored flags used by
  hot-path checks in `WeaponMutators` / weapon code where a full list scan is
  wasteful.
- `m_iNelliaChoiceDangerButton`, `m_szNelliaChoiceDangerKey` — selected
  danger-key state for `nelliaschoice` while active.
- `szSkyColorRed/Green/Blue` — original sky colour saved at map start so
  `MUTATOR_LIGHTSOUT` can restore it.
- `m_bMutatorsPaused`, `m_SavedMutators`, `m_flSavedChaosMutatorTime`,
  `m_flPausedTimeDelta` — round-pause bookkeeping (§7).

---

## 3. Server pipeline

### 3.1 `MutatorsThink()` — the heartbeat
Called once per server frame from `CHalfLifeMultiplay::Think()`. Structure
(top-down):

1. **Pause guard.** Early-return if `m_bMutatorsPaused` (round-intermission).
2. **1 Hz outer gate** (`m_flAddMutatorTime`). Everything inside runs at ~1 Hz.
3. **Drain `sv_mutatorlist`.** Split on `;`, pop first token into
   `sv_addmutator`, write the remainder back into `sv_mutatorlist`.
4. **Process `sv_addmutator`.** After confirming
   `MutatorAllowed(sv_addmutator)`:
   - `chaos` or literal `"1"` → sets `m_flChaosMutatorTime` and sends
     `gmsgChaos` with the current increment.
   - `unchaos` → zeroes `m_flChaosMutatorTime`.
   - `clear` → sends `gmsgAddMutator(254, 0)` to clear the client HUD, zeroes
     chaos, expires every active mutator by setting `timeToLive = gpGlobals->time`.
   - `three` → three back-to-back `AddRandomMutator("sv_mutatorlist", …, TRUE)`.
   - Otherwise scans `g_szMutators[]` for a name-substring or numeric match:
     - Rejects duplicates (list scan).
     - Parses optional " N" suffix as duration; `N == 0` → permanent
       (`timeToLive = -1`); `N > 0` → custom seconds; missing → `sv_mutatortime`.
     - Sends `gmsgAddMutator(id + 1, sendDuration)` (permanent → send `0`).
     - Prepends a new `mutators_t` node to `m_Mutators`.
    - If the added mutator is `nelliaschoice`, rolls and announces the danger key.
     - Bumps `m_flDetectedMutatorChange = gpGlobals->time + 1.0`.
    - If no table entry matches, prints an explicit unknown-mutator warning to the server console and applies nothing.
   - Regardless of outcome, clears `sv_addmutator` at end.
5. **Process `sv_addinstantmutator`.** A whole-string integer in
   `0..INSTANT_MUTATOR_COUNT - 1` calls `AddInstantMutator(index)`; `-1` is
   dropped silently; anything else logs
   `Instant mutator "<value>" is unknown, use an index from 0 to <n>.` The
   cvar is cleared either way. Because of the pause guard, a value set
   between rounds waits for `RestoreMutators()`.
6. **Expire old mutators.** Walks `m_Mutators`; nodes whose `timeToLive` has
   passed (and isn't `-1`) are unlinked, logged, and **`delete`d**. `count`
   tracks live nodes. `szMutators` is rebuilt as a `"id;id;id;"` string.
7. **Mirror to `gpGlobals->startspot`** (used by legacy checks). Only
   `ALLOC_STRING`s when the mirror value actually changed (fixes engine
   string-pool bloat).
8. **Chaos cadence.** If `m_flChaosMutatorTime > 0` and expired *and*
   `count < mutatorcount.value` (clamped), advances the timer and calls
   `AddRandomMutator("sv_addmutator", TRUE)` — the trailing `TRUE` also emits
   a `gmsgChaos` bar refresh.
9. **Instants cadence.** If `sv_instantmutators != 0`, tick
   `m_flInstantMutatorTime` and call `AddInstantMutator()` at each expiry.
10. **Apply detected change.** If `m_flDetectedMutatorChange > 0` and expired
   (see §3.5), reruns `EnvMutators()` and per-player fix-ups.

### 3.2 `AddRandomMutator(const char *cvarName, BOOL withBar, BOOL three)`
Refills `m_iMutatorPool` if empty by scanning `g_szMutators[]` and keeping
entries that pass both `MutatorAllowed` **and** the `sv_chaosfilter` substring
blacklist. Picks a random index, rejects it if the target cvar already contains
that name, otherwise appends `"name 0;"` (`three`/`withBar` path) or
`"name 0;<existing>"` (normal path) into the cvar via `CVAR_SET_STRING`. On
success the entry is removed from the pool by swap-with-last so the bag
empties before it can repeat.

When `withBar` is true it also fires `gmsgChaos(mutatorTime)` so the client bar
resets. That is the *only* place the chaos-bar increment is broadcast during
the periodic cadence.

### 3.3 `AddInstantMutator(int index = -1)`
With the default `-1` (or any value outside `0..INSTANT_MUTATOR_COUNT - 1`)
it rolls `RANDOM_LONG(0, INSTANT_MUTATOR_COUNT - 1)` over the file-local
`instant_mutator_e` enum in `gamerules.cpp`; a valid `index` (from
`sv_addinstantmutator`, §3.1 step 5) skips the roll. Either way it applies a
one-shot effect to every live, non-observer, non-disconnected player. Each
`case` uses the enum name; the numeric value is what the server log prints
(`Instant mutator "<n>" enabled`) and what operators type into
`sv_addinstantmutator`.

**Ordering rule (owner decision, 2026-10-18).** `instant_mutator_e` values
follow the alphabetical order of each instant's operator-facing name: the
name listed under `sv_addinstantmutator` in `server_commands.txt` and in the
trailing comment on its enum line. The sort is ASCII (ordinal): `+` and
digits come before letters and a space comes before any letter, so
`+1 health` < `+100 armor` < `1 health` < `accept all cookies`,
`hot potato` < `hotfingers` and `random damage` < `randomammo`. Like
`MUTATOR_*` IDs, the numbers only have to agree within one release: a new
instant shifts every later value by one, and that is intended. Never append
a new instant at the end to keep the old numbers.

To add one (the step-by-step procedure is the `mutator` skill,
[`.github/skills/mutator/SKILL.md`](../../.github/skills/mutator/SKILL.md)):
1. Pick its operator-facing name (lowercase, usually the chat announcement)
   and find its alphabetical place among the names below.
2. Insert its `INSTANT_*` entry there in `instant_mutator_e` with that value
   and a trailing `// <name>` comment, and add 1 to every later value. The
   roll range follows `INSTANT_MUTATOR_COUNT` automatically.
3. Add its `case` to the `AddInstantMutator` switch at the same position:
   the cases follow `instant_mutator_e` order too (case before it = the
   instant one value lower).
4. Renumber every list in the same change: the `sv_addinstantmutator` list
   in `workspace/redist/server_commands.txt` and the `sv_addinstantmutator`
   LIST in `workspace/redist/settings.scr` (both in index order), the
   `"allguns" (n)` note under `sv_instantmutators` in `server_commands.txt`,
   every `[index]` in the `workspace/redist/readme.txt` New Instant Mutators
   list (and add the new one there with its index), the same lines of the
   `server_commands.txt` copies in `redist_ru/`, `redist_de/` and `redist_es/`
   (description translated, see [localization.md](localization.md) §3), the index list below,
   the numbers in §3.3.1-§3.3.5 and §5.3, the cookie wall / BSOD
   entries in `vgui_system.md`, and the index numbers in the game manual
   (`instant-mutators` and `mut-instant-*` in
   `workspace/manual/source/parts/mutators-c.json`, the index table in
   `sp.json`; [manual.md](manual.md)).
5. Update the `0..<n>` range in the §2 cvar table.
6. Run the mode review in §9 step 6: instants have no `MutatorAllowed` path
   of their own, so every mode restriction has to be a gate inside the
   instant.

Single-player-only instants are re-rolled while `IsMultiplayer()` (today
only `INSTANT_ALL_GUNS`, see §3.3.4); a forced single-player-only index is
refused in multiplayer with
`Instant mutator "<n>" (allguns) is single player only.` and nothing runs
(no announcement, chicken or log line):
- 0 `INSTANT_PLUS_1_HEALTH` (`+1 health`): `+1` HP (clamped to max_health).
- 1 `INSTANT_PLUS_100_ARMOR` (`+100 armor`): `+100` armour.
- 2 `INSTANT_PLUS_100_HEALTH` (`+100 health`): `+100` HP.
- 3 `INSTANT_1_HEALTH` (`1 health`): HP → 1 (skips god-mode).
- 4 `INSTANT_ACCEPT_ALL_COOKIES` (`accept all cookies`): opens the cookie
  consent wall on each eligible human player (see §3.3.1).
- 5 `INSTANT_ALL_GUNS` (`allguns`): single player only (see §3.3.4).
- 6 `INSTANT_BSOD` (`bsod`): opens the blue screen of death on each eligible
  human player (see §3.3.2).
- 7 `INSTANT_BUTTERFINGERS` (`butterfingers`): see §3.3.4.
- 8 `INSTANT_DRUG_PARTY` (`drugparty`): see §3.3.6.
- 9 `INSTANT_DRY_FIRE` (`dryfire`): see §3.3.4.
- 10 `INSTANT_DUAL_WIELD` (`dualwield`): see §3.3.4.
- 11 `INSTANT_EXTRA_AMMO` (`extra ammo`): grants a current-weapon ammo bonus
  to each eligible player when the equipped weapon has a valid primary ammo
  type.
- 12 `INSTANT_FREEZER` (`freezer`): see §3.3.8.
- 13 `INSTANT_HOT_POTATO` (`hot potato`): spawns a live timed `CGrenade` in
  front of each player.
- 14 `INSTANT_HOTFINGERS` (`hotfingers`): see §3.3.4.
- 15 `INSTANT_HUMAN_ASSASSIN` (`human assassin`): spawns a
  `monster_human_assassin` in front of the player.
- 16 `INSTANT_INSURRECTION` (`insurrection`): see §3.3.9.
- 17 `INSTANT_KABOOM` (`kaboom`): every breakable `func_breakable` breaks
  and explodes at once (see §3.3.7).
- 18 `INSTANT_KNIFE_VOLLEY` (`knifevolley`): see §3.3.5.
- 19 `INSTANT_LONG_JUMP` (`longjump`): see §3.3.4.
- 20 `INSTANT_MAX_AMMO` (`maxammo`): see §3.3.4.
- 21 `INSTANT_NICE` (`nice`): HP=armour=69 ("Nice!").
- 22 `INSTANT_NO_ARMOR` (`noarmor`): see §3.3.4.
- 23 `INSTANT_NOTHING` (`nothing`): no-op announcement.
- 24 `INSTANT_NUKE_PARTY` (`nukeparty`): see §3.3.6.
- 25 `INSTANT_PASS_IT_LEFT` (`passitleft`): see §3.3.4.
- 26 `INSTANT_PET_CHUMTOAD` (`pet chumtoad`): spawns a `monster_chumtoad` —
  but only if the current mode allows `MUTATOR_CHUMXPLODE` (this gate is
  checked once at the top of the case; if it fails, the entire case is
  skipped).
- 27 `INSTANT_PET_SNARK` (`pet snark`): spawns a friendly `monster_snark` in
  front of each player.
- 28 `INSTANT_PIPE_VOLLEY` (`pipevolley`): see §3.3.5.
- 29 `INSTANT_PROX_PARTY` (`proxparty`): see §3.3.6.
- 30 `INSTANT_RANDOM_DAMAGE` (`random damage`):
  `TakeDamage(RANDOM_FLOAT(10,20), DMG_SLASH)` (skips god-mode).
- 31 `INSTANT_RANDOM_AMMO` (`randomammo`): see §3.3.4.
- 32 `INSTANT_RANDOM_ITEM` (`randomitem`): see §3.3.4.
- 33 `INSTANT_RANDOM_RUNE` (`randomrune`): see §3.3.4.
- 34 `INSTANT_RANDOM_WEAPON` (`randomweapon`): see §3.3.4.
- 35 `INSTANT_REMOVE_FUNC` (`remove func_*`): removes every entity of one
  random `func_*` class present on the map until the next map change (see
  §3.3.3).
- 36 `INSTANT_ROBIN_HOOD` (`robinhood`): see §3.3.4.
- 37 `INSTANT_ROULETTE` (`roulette`): see §3.3.4.
- 38 `INSTANT_RUNE_BURST` (`runeburst`): see §3.3.4.
- 39 `INSTANT_RUNE_SHUFFLE` (`runeshuffle`): see §3.3.4.
- 40 `INSTANT_SIX_SEVEN` (`six seven`): HP=armour=67 ("Six, seeeeven!").
- 41 `INSTANT_SWAP_HEALTH_ARMOR` (`swap health and armor`): swap HP ↔ armour
  (skips god-mode players).
- 42 `INSTANT_TRIPMINE` (`tripmine`): places a `monster_tripmine` if a valid
  surface is in front of the player.
- 43 `INSTANT_UNARM` (`unarm`): see §3.3.4.
- 44 `INSTANT_WRENCH_VOLLEY` (`wrenchvolley`): see §3.3.5.

Every path finishes by broadcasting `CLIENT_SOUND_CHICKEN` (unless the case
cleared `broadcastChicken`; `INSTANT_ACCEPT_ALL_COOKIES` and `INSTANT_BSOD`
do, see §3.3.1 / §3.3.2). Rolled instants (cadence and vote) also send a
`gmsgChaos(mutatorTime)` refresh (so the chaos-bar animates even in "instant
only" configurations). Forced instants skip it: they do not move
`m_flInstantMutatorTime`, and a bar (with its FVox countdown) would announce
a tick that never comes when chaos and the cadence are off.

### 3.3.1 `Accept All Cookies` cookie wall
A gag instant mutator that interrupts play with a fake cookie consent dialog.
It is not a `MUTATOR_*` entry: it cannot be added with `sv_addmutator`, voted,
or filtered per mode, and is only reached through the random roll above (or
through the `INSTANT MUTATORS` vote winner, which calls `AddInstantMutator()`),
or on demand with `sv_addinstantmutator 4`.

- **Server (`gamerules.cpp`, `INSTANT_ACCEPT_ALL_COOKIES`).** For each player that is alive, not
  `IsSpectator()`, not `IsObserver()`, not `HasDisconnected` and not
  `FL_FAKECLIENT`, sends `MSG_ONE gmsgCookies` with `BYTE allowDisconnect`.
  The byte is `0` for the listen-server host (`!IS_DEDICATED_SERVER() &&
  index == 1`), because a host `disconnect` would shut the match down for
  everyone. Then prints `[Mutators] Accept All Cookies!` to chat.
- **Client message.** `TeamFortressViewport::MsgFunc_Cookies` stores the flag
  on the panel and calls `ShowVGUIMenu(MENU_COOKIES)`. HLTV spectators
  (`IsSpectateOnly`) ignore it. The normal `ShowVGUIMenu` rules apply: no
  menu during intermission or demo playback, and no duplicate if a wall is
  already open. `ShowCookiesMenu` also refuses to open (the wall is skipped,
  not queued) while any other menu is up.
- **Panel (`cl_dll/vgui_CookiesWindow.cpp`, `CCookiesPanel`).** Created once
  in the viewport constructor and reused. A darkened full-screen layer holds
  a centred window with a title, a `CTFScrollPanel` of agreement text and two
  buttons at the bottom: `Accept All Cookies` (left) and the slightly
  fainter `Reject All Cookies` (right). Mouse wheel scrolling uses the shared
  `HandleScrollPanelMouseWheel` path with wheel forwarding on the text. The
  window border picks up `HudColor()` and the scroll position resets to the
  top on every `Open()`. The game keeps running underneath, and while a VGUI
  menu is up the cursor replaces mouselook, which is the point.
- **Sound.** `Open()` plays `acceptall.wav` (`sound/acceptall.wav`, listed in
  `workspace/manifest`, asset supplied separately). As with the BSOD, the
  case clears `broadcastChicken` and sends the chicken `MSG_ONE_UNRELIABLE`
  only to connected human players who did not get the wall, so it cannot
  cut the wall's sound off.
- **Choices.** Clicks within 0.5 s of opening are ignored (stale fire-button
  state, same rule as `CMenuHandler_StringCommandClassSelect`). Accept closes
  the wall with `HideTopMenu()`. Reject closes it and runs `disconnect` on
  the client; with `allowDisconnect == 0` (listen host) Reject only closes it.
- **Votes take priority.** If a vote panel (`MENU_VOTE*`) opens while the
  wall is the top menu, `ShowVGUIMenu` closes the wall first so the vote is
  never stuck behind it. `TeamFortressViewport::Initialize` (level change)
  closes it through `HideVGUIMenu()`.
- **Localization (`redist/titles.txt`).** `Cookies_Title`, `Cookies_Accept`,
  `Cookies_Reject` and `Cookies_Agreement`. The agreement is read with
  `CHudTextMessage::LookupString` (no 1024-byte buffer limit), carriage
  returns are stripped and the text is wrapped by VGUI; each paragraph is one
  line in `titles.txt` (keep lines under the engine's 512-character line
  buffer) separated by blank lines. Mirror any change in every language
  overlay (`redist_ru`, `redist_de`, `redist_es` titles.txt; UTF-8 without a BOM, see [localization.md](localization.md)).

### 3.3.2 `bsod` blue screen of death
A gag instant mutator that throws a fake system crash over the player's view.
Like §3.3.1 it has no `MUTATOR_*` entry and is only reached through the random
instant roll (or the `INSTANT MUTATORS` vote winner), or with
`sv_addinstantmutator 6`.

- **Server (`gamerules.cpp`, `INSTANT_BSOD`).** Same eligibility as the cookie
  wall (alive, not `IsSpectator()`, not `IsObserver()`, not
  `HasDisconnected`, not `FL_FAKECLIENT`). Sends an empty `MSG_ONE gmsgBSOD`
  and prints `[Mutators] Blue Screen of Death!` to chat. Nothing is
  destructive, so the listen-server host gets the same screen.
- **Client message.** `TeamFortressViewport::MsgFunc_BSOD` calls
  `ShowVGUIMenu(MENU_BSOD)`; HLTV spectators ignore it. `ShowBSODMenu` skips
  (does not queue) while any other menu is up, and the usual intermission /
  demo / duplicate rules apply.
- **Panel (`cl_dll/vgui_BSODWindow.cpp`, `CBSODPanel`).** Created once in the
  viewport constructor and reused. `paintBackground` fills the whole screen
  with opaque classic BSOD blue `(0, 0, 170)`, covering the world and HUD. A
  gray title block with blue text (`Title Font`, sized to the localized text
  plus padding) is centred near the top; white `Briefing Text` body text fills
  the screen below it (plain `TextPanel`, wrapped, no scrolling, so keep the
  body short enough for 640x480). The `Failed Successfully` `ColorButton`
  sits bottom-right: white text and border, inverting to blue text on white
  when hovered.
- **Sound.** `Open()` plays `bsod.wav` (`sound/bsod.wav`) through the
  client `PlaySound`, so it fires when the screen actually becomes visible.
  The usual instant-mutator chicken shares that local sound channel and would
  cut it off, so `INSTANT_BSOD` skips the `MSG_BROADCAST` chicken
  (`broadcastChicken = FALSE`) and sends it `MSG_ONE_UNRELIABLE` only to
  connected human players who did not get the screen (dead, spectating).
  The file is listed in `workspace/manifest`; the source asset and its
  `Build-Sound.ps1` `Compile-Sound` line are supplied separately.
- **Dismiss.** Clicks within 0.5 s of opening are ignored (same stale
  fire-button rule as the cookie wall); the button then closes the screen
  with `HideTopMenu()`. Keys do nothing, despite what the text claims.
- **Votes take priority.** `ShowVGUIMenu` closes the screen when a
  `MENU_VOTE*` panel arrives, and `TeamFortressViewport::Initialize` closes
  it on level change.
- **Localization (`redist/titles.txt`).** `BSOD_Title`, `BSOD_Button` and
  `BSOD_Body`. The body is read with `LookupString`, CRs are stripped, and
  each paragraph or register line is one line in `titles.txt`. Mirror any
  change in the `redist_ru`/`redist_de`/`redist_es` titles.txt ([localization.md](localization.md)).

### 3.3.3 `Remove func_*` map brush purge
A server-only instant mutator that deletes one kind of map brush entity for
the rest of the map. Like §3.3.1 it has no `MUTATOR_*` entry and is only
reached through the random instant roll (or the `INSTANT MUTATORS` vote
winner), or with `sv_addinstantmutator 35`.

- **Keyed list.** `g_RemovableFuncClasses[]` in `gamerules.cpp` lists every
  `func_*` classname the server DLL links (34, alphabetical), taken from the
  `LINK_ENTITY_TO_CLASS` lines in `bmodels.cpp`, `buttons.cpp`, `doors.cpp`,
  `func_break.cpp`, `func_tank.cpp`, `h_battery.cpp`, `healthkit.cpp`,
  `mortar.cpp`, `plats.cpp`, `triggers.cpp` and `vehicle.cpp`. Each key has an
  optional `loopSound`. Add new `func_*` classes here when they are linked.
  `func_rain` / `func_snow` are only looked up by `player.cpp` weather code and
  are not linked, so they are not in the list.
- **Roll.** `RemoveRandomFuncClass()` collects the keys that have at least one
  live entity (not `FL_KILLME`) on the current map and picks one at random,
  so every roll removes something. `func_traincontrols` and
  `func_vehiclecontrols` remove themselves once they link to their train, so
  they only come up when that link failed. With no key present it prints
  `[Mutators] Remove func_*: nothing left to remove!`.
- **Removal.** Every live entity of the chosen class goes through
  `UTIL_Remove`, so `UpdateOnRemove` runs and `targetname` is cleared in the
  same frame (triggers firing at it find nothing). Chat gets
  `[Mutators] Remove func_*: <classname> was removed!` and the log gets
  `Instant mutator "Remove func_*" removed <n> "<classname>"`. The usual
  chicken broadcast and chaos-bar refresh follow.
- **No restore.** Nothing is saved or respawned; the next map change spawns
  everything again from the BSP. Round restarts do not bring removed
  entities back. In single player a level restored from a save on a return
  trip keeps the removal, and removing a progression entity (`func_button`,
  `func_door`, `func_tracktrain`, ...) can soft-lock the level.
- **Sounds.** Looping `CHAN_STATIC` sounds keep playing on clients after
  their entity is freed, so each entity gets `STOP_SOUND` on `CHAN_STATIC`
  before removal for: the key's `loopSound` (charger loops
  `items/medcharge4.wav` / `items/suitcharge1.wav`), and, only while it is
  moving (`velocity` or `avelocity` non-zero), every `pev->noise`..`noise3`
  sample ending in `.wav` (door/plat/train move loops, `func_rotating` fans,
  tank rotate sound, track train and vehicle engines). Stops are reliable
  broadcasts, so the moving-only filter keeps their number small.
- **Removal hardening** (also applies to `killtarget` and any other
  `UTIL_Remove`):
  - `CFuncTank::UpdateOnRemove` calls `StopControl()`, so a player manning
    the tank gets the weapon and weapon HUD back and `m_pTank` cleared.
  - `CFuncTankLaser::UpdateOnRemove` turns its `env_laser` off; only the
    tank's `Think` does that, so a beam fired that frame would stay lit.
  - `CFuncTankControls` stores its tank as `EHANDLE m_hTank` (was raw
    `CFuncTank *m_pTank`, `FIELD_CLASSPTR`), so using the controls after the
    tank is gone does nothing. The save field was renamed, so an older SP
    save loses the controls-to-tank link.
  - `CPlatTrigger` (the unnamed trigger a `func_plat` / `func_platrot`
    spawns) stores `EHANDLE m_hPlatform`; once the platform is gone the
    trigger removes itself on its next touch.
  - `CFuncTrackTrain::UpdateOnRemove` clears `m_train` and resets `m_code`
    to `TRAIN_SAFE` on every `func_trackchange` / `func_trackautochange` that
    pointed at it, so they keep working as plain elevators.
    `CFuncTrackAuto::Use` now tolerates `m_train == NULL`.
  - `CFuncTrackChange::UpdateOnRemove` zeroes the velocity of a train it is
    carrying mid-move; the train would otherwise drift on the platform's
    velocity forever. The train is left stopped with no path.
- **Already safe without changes.** Riders/drivers (`PFLAG_ONTRAIN`) leave
  train mode on the next `PreThink` once `groundentity` no longer resolves;
  `CFuncVehicle::m_pDriver` dies with the vehicle;
  `CBaseEntity::UpdateOnRemove` clears node-graph door links (`FL_GRAPHED`);
  the gravity gun holds an `EHANDLE`; bots check `pBotPickupItem->free`
  before using chargers.
- **Mode filters.** None. Instant mutators have no `MutatorAllowed` path, so
  it can roll in every mode, including single player.

### 3.3.4 Weapon, item, rune and ammo instants
Eighteen server-only instants, each a static `Instant*()` function in
`gamerules.cpp` that the `switch` dispatches to. They act on every
`IsInstantTarget()` player: a player that is alive, not `IsSpectator()`, not
`IsObserver()` and not `HasDisconnected`. Bots are included. When nothing
applies they print `[Mutators] <Name>: nothing allowed here!` instead of
re-rolling.

- **Weapon gate.** `InstantWeaponsAllowed()` returns
  `MutatorAllowed("randomweapon")`, so GunGame, Busters, Instagib, Loot and
  Snowball (modes whose progression, loadout or weapon-count rules block the
  `randomweapon` mutator) refuse every weapon-granting instant. The pool is
  built at roll time from `CBasePlayerItem::ItemInfoArray` (every precached
  weapon) minus `IsWithheldWeapon()` (fists, nuke, vice, fingergun), then
  filtered by `CanRandomizeWeapon` and `CanHaveNamedItem` (for any target,
  or for one player). Refused weapons are never rolled, so there is no retry
  loop. `GiveNamedItem` still applies per-player rules (`CanHaveNamedItem`,
  `CanHavePlayerItem`), so props, dealters, skeletons and the CtC carrier
  simply get nothing.
- 5 **`allguns`** — **single player only.** `AddInstantMutator` re-rolls
  while it lands on `INSTANT_ALL_GUNS` and `IsMultiplayer()` is true, so it
  never fires (or announces) in multiplayer, and `sv_addinstantmutator 5`
  is refused there with a console message. Every owned weapon is a
  persistent edict, and handing ~45 weapons to every player in one frame can
  exhaust the edict pool (default 900) on a full server, which is a fatal
  `ED_Alloc: no free edicts`. In single player it gives every candidate
  weapon the player does not own yet, then `SelectItem` back to the weapon
  they were holding (pickups auto-switch by weight).
- 7 **`butterfingers`** — nothing allowed when `mp_weaponstay > 0` or no
  target passes `IsAllowedToDropWeapon`. Otherwise `DropPlayerItem("")`
  (weaponbox) for each target whose active item is not `ITEM_FLAG_NODROP`.
- 9 **`dryfire`** — empties the clip (`m_iClip = 0`) of each target's
  active weapon; reserve ammo is kept, so everyone has to reload. Weapons
  without a clip (`iMaxClip() <= 0`: melee, grenades, egon, ...) and the nuke
  are skipped. It also zeroes `m_iTripleBangShotsPending`, because a queued
  `triplebang` shot restores the pre-burst clip. The client picks the empty
  clip up through the normal weapon data / `CurWeapon` sync. No mode gate.
- 10 **`dualwield`** — weapon gate; an active single weapon in
  `g_DualWieldPairs[]` gets its dual version (if `CanRandomizeWeapon`
  allows), which is selected. The single is kept (`impulse 205` swaps).
- 14 **`hotfingers`** — `butterfingers`, but each active weapon goes
  through `CBasePlayerWeapon::ThrowWeapon(TRUE)` (the impulse 216 weapon
  throw): a `monster_throwweapon` showing the weapon is launched forward and
  detonates after 2 s as `CGrenade::Vest(thrower, origin, plrDmgVest / 2)`,
  and the weapon leaves the inventory. Nothing allowed when
  `mp_weaponstay > 0`, `ricochet` is active or no target passes
  `IsAllowedToDropWeapon`. Per player it also skips `ITEM_FLAG_NODROP`
  weapons and weapons that cannot holster, because `ThrowWeapon` launches the
  explosive before `DropPlayerItem`, which would refuse them and duplicate the
  weapon. `ThrowWeapon`'s own guards still apply (fists/fingergun/vice,
  offhand cooldown, force grab).
- 19 **`longjump`** — was the timed `longjump` mutator (`MUTATOR_LONGJUMP`,
  removed 2026-11-15). `InstantLongJump()` gives `item_longjump` through
  `GiveNamedItem` to every target that wears the suit and passes
  `CanHaveNamedItem`, unless they already own the module. The item's
  `MyTouch` does the rest exactly like a map pickup: `m_fLongJump`, physinfo
  `slj 1`, the `ItemPickup` notice, the HEV line and the `longjump` status
  icon (bottom-center stack, §5.2). The module lasts until death
  (`CBasePlayer::Spawn` clears `m_fLongJump` and `slj`). Chat:
  `[Mutators] Long Jump!`, or `[Mutators] Long Jump: nothing allowed here!`
  when no target may have it.
  **Mode filters** (all filter sites reviewed 2026-11-15): no instant gate;
  `CanHaveNamedItem` is the only filter. Snowball and `dualsonly` refuse
  non-weapon names, and Instagib and Kick the Snowball refuse every name
  outside their weapons, so it reports nothing allowed there. Per player,
  Prop Hunt props, Shidden dealters, Chilldemic skeletons and the CtC carrier
  are refused by their mode's `CanHaveNamedItem` and get nothing, the same as
  under the old timed mutator. Allowed in single player (needs the suit).
- 20 **`maxammo`** — for each target's active weapon (via `GetWeaponPtr`),
  tops primary and secondary reserve ammo up to `iMaxAmmo1/2` with
  `GiveAmmo` (HUD pickup notice). Weapons without ammo are skipped, as are
  the nuke and, in Capture the Chumtoad, the chumtoad (extra chumtoads would
  add charms). Clips are not touched.
- 22 **`noarmor`** — sets `armorvalue = 0` on every target (the HUD
  battery updates through the normal `UpdateClientData` sync). Skips
  `FL_GODMODE` players and JvS Jesus (`IsArmoredMan`), whose 750 armor is
  part of the mode like his cloak rune. Chat: `[Mutators] No Armor!`.
  **Mode filters** (all filter sites reviewed 2026-10-19): no gate. It only
  removes armor, which every mode allows players to lose; Prop Hunt props
  already spawn with 0, the Busters buster loses the 100 the mode gives it
  on becoming buster (like any hit would), and the godmode mutator's
  players are skipped. Allowed in single player.
- 25 **`passitleft`** — weapon gate; needs two targets. Targets form a
  ring in player-index order and each passes their active weapon to the
  next one. Every pass is decided before any inventory changes: the weapon
  must be able to holster, not be withheld, pass `CanRandomizeWeapon`, and
  the receiver must pass `CanHaveNamedItem` (otherwise the giver keeps it).
  Then all givers `RemoveNamedItem` and all receivers `GiveNamedItem` +
  `SelectItem`. Reserve ammo stays with the giver; the receiver gets the
  default clip (or extra ammo if they already own that weapon).
- 31 **`randomammo`** — one of `g_InstantAmmo[]` (one precached pickup per
  ammo type: `ammo_357`, `ammo_9mmAR`, `ammo_ARgrenades`, `ammo_buckshot`,
  `ammo_crossbow`, `ammo_gaussclip`, `ammo_rpgclip`) that `CanHaveNamedItem`
  accepts for at least one target, given to every target with
  `GiveNamedItem`. Same no-spill rule as `randomitem`: `GiveAmmo` returns -1
  when the player is already at max carry, the pickup fails and
  `GiveNamedItem` removes the orphan entity; a partial top-up is clamped to
  max carry. Mode refusals (`CanHavePlayerAmmo`: Busters buster, Chilldemic
  virus, CtC carrier, Prop Hunt props) get nothing. Snowball, `dualsonly`
  and Instagib refuse every ammo name, so it reports nothing allowed there.
  Chat: `[Mutators] Random Ammo: <name>!`.
- 32 **`randomitem`** — one of `g_InstantItems[]` (`item_battery`,
  `item_healthkit`, `item_longjump`) that `CanHaveNamedItem` accepts for at
  least one target, given with `GiveNamedItem`. A player who cannot use it
  (full health or armor, already has long jump, `CanHaveItem` refusal) gets
  nothing. Snowball and `dualsonly` refuse every non-weapon name, so it
  reports nothing allowed there. Requires the `item_healthkit` precache in
  `W_Precache`.
- 33 **`randomrune`** — nothing allowed when `mp_allowrunes <= 0` or no
  rune in `g_InstantRunes[]` passes `AllowRuneSpawn` (single player, Prop
  Hunt). Otherwise each target that does not already hold that rune gets
  `ClearRune` + `GiveRune` (silent replace). JvS Jesus (`IsArmoredMan`) is
  skipped.
- 34 **`randomweapon`** — one weapon for every target (`GiveNamedItem` +
  `SelectItem`). Chat: `[Mutators] Random Weapon: <pszDisplayName>!`.
- 36 **`robinhood`** — weapon gate; needs two targets with different frags.
  Highest and lowest `pev->frags` are picked (ties by reservoir sampling).
  The rich player's non-withheld, `CanRandomizeWeapon` weapons are given to
  the poor player, and the rich player is unarmed through `UnarmPlayer()`.
  Chat names are passed as `UTIL_ClientPrintAll` parameters, never formatted
  into the message. A Capture the Chumtoad carrier (`m_iHoldingChumtoad`) is
  never picked as rich or poor: `UnarmPlayer()` would skip them (duplicating
  their weapons) and `CanHaveNamedItem` refuses them everything.
- 37 **`roulette`** — weapon gate; each target rolls their own candidate,
  preferring weapons they do not own yet. The weapon title HUD on deploy
  shows what they got.
- 38 **`runeburst`** — `DropRune` for every target holding a rune except
  JvS Jesus.
- 39 **`runeshuffle`** — needs two rune holders (JvS Jesus excluded). Every
  holder is `ClearRune`d first (`GiveRune` refuses players still holding a
  rune), then each rune goes to the next holder in player-index order via
  `GiveRune`. No `AllowRuneSpawn` check: the runes already exist this round.
- 43 **`unarm`** — weapon gate (since 3027a05; nothing allowed in GunGame,
  Busters, Instagib, Loot and Snowball, where the loadout is the mode).
  Elsewhere `UnarmPlayer()` runs `RemoveAllItems(FALSE)` (keeps the suit,
  clears ammo) then gives `weapon_fists`. The Capture the Chumtoad carrier
  (`m_iHoldingChumtoad`) is skipped and keeps everything, including the
  chumtoad. Mode weapons outside the gate are not given back until respawn
  (KtS gravity gun, Prop Hunt hunter guns).
- **Runes.** `GiveRune` creates the rune, grounds it, calls `Touch` and
  reports whether the rune was taken. (`GiveNamedItem("rune_*")` also works
  now: `RuneTouch` skips its `FL_ONGROUND` gate for `SF_GIVEITEM` runes.)
  See [runes.md §4.1](runes.md#41-granting-a-rune-directly).
- **JvS Jesus cloak.** Jesus's `rune_cloak` belongs to the mode: granted
  with `GiveRune` in `PlayerSpawn`, cleared (not dropped) on death, ignored
  by `drop_rune`, `randomrune` and `runeburst`, and restored by
  `ExpireSpawnProtection`. See [runes.md §4.2](runes.md#42-jvs-jesus-cloak-2026-10-16).

### 3.3.5 Volley instants (`knifevolley`, `pipevolley`, `wrenchvolley`)
Three server-only instants that share `InstantVolley(projectile, weapon,
throwSound, name)` in `gamerules.cpp`. Every eligible target throws a fan of
`VOLLEY_COUNT` (5) projectiles once, at the moment the instant fires:

| Index | Name | Projectile | Weapon checked | Chat |
|---:|---|---|---|---|
| 18 | `knifevolley` | `flying_knife` | `weapon_knife` | `[Mutators] Knife Volley!` |
| 28 | `pipevolley` | `flying_crowbar` | `weapon_crowbar` | `[Mutators] Pipe Volley!` |
| 44 | `wrenchvolley` | `flying_wrench` | `weapon_wrench` | `[Mutators] Wrench Volley!` |

- **Launch.** Same as the weapon's own throw (`CKnife::Throw`,
  `CCrowbar::Throw`, `CWrench::Throw`): speed 1000 plus the thrower's
  velocity, gravity 0.25, `avelocity.x = -1000`, owner = thrower (so the
  thrower is never hit), the weapon's swing sound and `PLAYER_ATTACK1`. The
  fan is centred on the view direction with `VOLLEY_SPREAD` (8°) of yaw
  between throws (±16°), starting 16 units ahead of the eyes. Sibling
  projectiles collide with each other (same owner does not exempt them) and
  their boxes are 8 units wide (two boxes touch when their centres are under
  8 units apart on every axis), so each throw also starts `VOLLEY_SPACING`
  (12) units further sideways, on the side it flies toward. Positive yaw
  turns *left* in GoldSrc, so the code subtracts `offset * VOLLEY_SPREAD`;
  the first build added it, the outer throws aimed back across the fan and
  neighbours collided about 90 units out, leaving only the centre throw.
  Neighbours now start about 14 units apart and separate at about 140 u/s;
  at extreme pitch the throws fly parallel and stay at least 8.5 units apart
  per axis. A throw whose start point is behind a wall (eye-to-start trace
  blocked) is skipped.
- **Impact.** The projectiles carry `SF_FLYING_VOLLEY` (`weapons.h`).
  `SpinTouch` deals the usual `plrDmgFlyingKnife` / `plrDmgFlyingCrowbar` /
  `plrDmgFlyingWrench` damage, sound and sparks, then removes the
  projectile without the weaponbox pickup a normal throw drops. A volley
  crowbar also skips the `snarkbar` wave (5 crowbars x 32 players x 5 snarks
  would exhaust the edict pool); the `expcrowbar` blast still fires, and the
  Shidden dealter-knife rule still applies.
- **Cost.** At most 5 short-lived edicts per player (160 on a full server),
  each removed on its first touch.
- **Mode filters** (all filter sites reviewed 2026-10-18). Gate 1 is the
  weapon gate `InstantWeaponsAllowed()`: GunGame, Busters, Instagib, Loot
  and Snowball report `[Mutators] <Name>: nothing allowed here!` (free
  ranged kills would bypass weapon progression, the buster rules, the
  one-shot rule and the loot weapon limit). Gate 2 is per player: alive
  `IsInstantTarget()`, not `FL_FROZEN` (freezegun victims, control-frozen
  players) and `CanHaveNamedItem(weapon)`. That leaves out Prop Hunt props,
  the Capture the Chumtoad carrier, Shidden dealters for crowbar and wrench
  (they still throw knives, as their own knife does), every KtS player and
  everyone under `dualsonly` or a `sv_disallowlist` entry for the weapon;
  when nobody passes, it reports nothing allowed. Chilldemic skeletons may
  hold all three weapons, so they throw too. Round-based modes pause
  mutators between rounds and during the Prop Hunt hunter freeze, so no
  volley fires then. FFA, Teamplay, Arena, LMS, Cold Skull, Cold Spot,
  CtF, Horde, Jesus vs Santa and single player have no extra gate; friendly
  fire follows the normal `FPlayerCanTakeDamage` rules.

### 3.3.6 Mine party instants (`drugparty`, `nukeparty`, `proxparty`)
Three server-only instants that share `InstantMineParty(bNuclear, bDrug,
name)` in `gamerules.cpp`. Every eligible target gets one `monster_proxmine`
(`CProxMine`, `tripmine.cpp`) dropped on the floor under them, owned by
them, and has the 2.5 s arming time (`PROXMINE_ARM_TIME`) to get clear:

| Index | Name | Mine | Detect radius | On trigger |
|---:|---|---|---:|---|
| 8 | `drugparty` | `SF_PROXMINE_DRUG` (green) | 160 | small blast + 1.5 s poison / confusion cloud (6 per 0.25 s, 150 u) |
| 24 | `nukeparty` | `SF_PROXMINE_NUCLEAR` (blue) | 220 | nuke effects + kills every player and monster on the map that is not a teammate of the placer |
| 29 | `proxparty` | normal (red) | 200 | tripmine blast (`plrDmgTripmine`, `RadiusDamage`) |

- **Drop.** A trace straight down from the player's origin (up to
  `MINEPARTY_DROP_RANGE`, 256 u, ignoring players and monsters) must hit a
  floor that faces up (`normal.z >= 0.7`) and that a placed proxmine may
  mount on (`MOVETYPE_NONE` / `MOVETYPE_PUSH`, not `FL_CONVEYOR`);
  otherwise that player gets no mine (airborne over a pit, steep slope,
  conveyor). The mine goes through `DeployProxMineAt(..., bParty = TRUE)`,
  8 u above the floor, so it plays the usual deploy and charge sounds at the
  player's feet. Chat: `[Mutators] <Name>! Run!`.
- **`SF_PROXMINE_PARTY`** (`weapons.h`, `0x0400`; `0x0200` is
  `SF_MONSTER_FADECORPSE`) changes four things in `CProxMine`:
  1. `PowerupThink` looks for its surface with an `ignore_monsters` trace.
     A player-placed mine waits while the trace hits its placer, which would
     hold a party mine unarmed for as long as its placer stands on it.
  2. The placer is a valid target: `ProxThink` triggers on them, the drug
     cloud ticks on them, `Explode`'s `RadiusDamage` already hit them, and
     the nuclear kill-all includes them. A placer who has not left the
     detect radius (or line of sight) when the mine arms sets it off and
     dies by suicide. Teammates of the placer are still skipped exactly as
     for player-placed mines.
  3. `Killed` always restores `pev->owner = m_pRealOwner`, so the placer
     keeps the frag credit even when someone else shoots it or a nearby
     blast chains it. Player-placed mines still pass ownership to whoever
     shoots them.
  4. `m_flPartyEnd` (saved) removes the mine with sparks
     `PROXMINE_PARTY_LIFETIME` (10 s) after arming if it has not gone off,
     so repeated parties cannot pile up mine and indicator edicts (2 per
     player) or leave map-wide nuke traps behind.
- **Nuke party outcome.** The nuclear mine is a global kill, so the first
  party nuke that goes off (a placer, or a bot, that did not get clear, or
  an enemy walking into one) kills every non-teammate on the map and credits
  its placer, who dies too if it was their own. On a server with bots
  expect a wipe. Bots see `monster_proxmine` in `BotAssessGrenades` and
  should move away, but they are not guaranteed to clear 220 u in 2.5 s.
  Mines whose placers died stay armed until they expire, so a player who
  respawns within 220 u of one in that window sets it off.
- **Cost.** Two edicts per player (mine + indicator sprite), for at most
  2.5 s + 10 s.
- **Mode filters** (all filter sites reviewed 2026-10-19). Gate 1 is the
  weapon gate `InstantWeaponsAllowed()`: GunGame (free mine kills outside
  the weapon progression), Busters, Instagib, Loot and
  Snowball report `[Mutators] <Name>: nothing allowed here!`. Gate 2 is per
  player: alive `IsInstantTarget()`, not `FL_FROZEN` (a frozen player
  cannot run) and `CanHaveNamedItem("weapon_tripmine")`, which leaves out
  Prop Hunt props (a mine would also mark their position), Chilldemic
  skeletons, Shidden dealters, the Capture the Chumtoad carrier, every KtS
  player and everyone under `dualsonly` or a `sv_disallowlist` entry.
  `nukeparty` also needs `CanHaveNamedItem("weapon_nuke")`, so Chilldemic,
  Horde, Jesus vs Santa and Shidden (which refuse the nuke because a global
  kill breaks their round flow) report nothing allowed. Capture the
  Chumtoad allows it, and the nuclear kill-all bypasses CtC's "only the
  carrier can be hurt" rule, the same as a player-placed nuclear mine. Round-based modes pause
  mutators between rounds and during the Prop Hunt hunter freeze, so no
  party starts then, and `RemoveAndFillItems` clears leftover mines on
  round reset. FFA, Teamplay, Arena, LMS, Cold Skull, Cold Spot and CtF
  have no extra gate. Single player allows all three; a `nukeparty` that
  goes off there kills every monster on the level, scripted NPCs included,
  which can soft-lock progression (same risk as a player-placed nuclear
  mine).

### 3.3.7 `kaboom` every breakable explodes
Server-only instant, `InstantKaboom()` in `gamerules.cpp` (includes
`func_break.h`). GoldenEye-style: every crate, pane of glass, vent and other
`func_breakable` on the map breaks and explodes at the same moment.

- **Targets.** Every `func_breakable` (`CBreakable`, not `func_pushable`)
  that is not `FL_KILLME`, still has `takedamage` on and is solid, and
  `IsBreakable()` (not unbreakable glass). `takedamage` is off for
  trigger-only breakables (`SF_BREAK_TRIGGER_ONLY`, map scripting) and for
  ones already broken and waiting for `sv_breakabletime`, so both are left
  alone. With no target it prints
  `[Mutators] Kaboom: nothing left to blow up!`.
- **Order.** (1) Count, then list the targets (`EHANDLE`, centre, and
  whether the map gave it an `explodemagnitude`) in a `new[]` array, so
  any number of breakables is handled. (2) Turn `takedamage` off on all of
  them; otherwise the first blasts would break later breakables through
  `TakeDamage` before their own blast. (3) `Use()` each one that is still
  solid and not `FL_KILLME` (a target fired by an earlier break may have
  broken or removed it): that is the trigger path, so gibs, break sound,
  `target` firing, `spawnobject` items, the `sv_breakabletime` respawn
  (`Restart` turns `takedamage` back on) and the map's own
  `explodemagnitude` blast all behave as if a trigger had broken it.
  (4) Every listed breakable without its own blast gets `KaboomBlast` at
  its centre. The server log gets
  `Instant mutator "kaboom" blew up <n> "func_breakable"`.
- **`KaboomBlast`.** `KABOOM_MAGNITUDE` (100, about a hand grenade): a
  `TE_EXPLOSION` (ice or normal fireball, scale 30, the explosion's own
  sound) and `RadiusDamage(centre, breakable, breakable, 100, 250,
  DMG_BLAST)`. It deliberately does not go through `ExplosionCreate`: each
  `env_explosion` is an edict for 0.3 s and spawns up to three
  `spark_shower` edicts, which on a map with a few hundred breakables could
  exhaust the edict pool in one frame. The breakable is the inflictor so
  the trace skips it. As with a map `explodemagnitude` blast, the attacker
  is the breakable, so deaths are world kills (no frag credit, no frag
  loss, a death for the victim). Blasts also hurt players, monsters,
  barrels and other damageable entities in range; the effect messages are
  unreliable, so on a very large burst some fireballs may not draw.
- **No restore.** Nothing is saved; with the default `sv_breakabletime 20`
  the breakables come back after 20 s (with `goldeneye_respawn.wav`), with
  `0` they stay gone until the next map.
- **Mode filters** (all filter sites reviewed 2026-10-19). None. It grants
  no weapon and credits no player, so the weapon gate and per-player item
  rules do not apply, and every mode (GunGame, Busters, Instagib, Loot,
  Snowball, CtC, CtF, KtS, Prop Hunt, Shidden, Chilldemic, Horde, Arena,
  LMS, Cold Skull, Cold Spot, JvS, FFA, Teamplay) treats a blast death like
  any other world death, the same as an explosive breakable a player shoots.
  Round-based modes pause mutators between rounds. Prop Hunt props hiding
  next to breakables can die without a hunter, which counts like any
  environmental death. Single player is allowed; breaking everything fires
  every breakable's `target`, which can start scripted sequences early, and
  the blasts can kill scripted NPCs (same class of risk as `Remove func_*`).

### 3.3.8 `freezer` half frozen, half armed
Server-only instant, `InstantFreezer()` in `gamerules.cpp` (index 12,
`sv_addinstantmutator 12`). Every `IsInstantTarget()` player (bots included)
is shuffled (Fisher-Yates over `RANDOM_LONG`) and split in two: the first
half is frozen, the second half gets `weapon_freezegun`. With an odd count
the extra player lands on a random side.

- **Frozen half.** `Freeze(FREEZE_MAX_TIME, FALSE, FREEZE_ICE_COLOR,
  FREEZE_SHELL_MAX)` (6 s, the shared freeze cap in `basemonster.h`), with
  the freeze grenade's `freezing.wav` (only when not already frozen) and blue
  screen fade. `Freeze()` itself never shatters, so nobody explodes; the
  normal thaw (`FreezeThink` / `Thaw`, shell thinning each `FREEZE_TICK`)
  runs from there. Only players that pass `CanIceFreeze(NULL)` are frozen:
  alive, not god mode, not `EF_NODRAW`, not JvS Jesus (`IsArmoredMan`) and
  `FPlayerCanTakeDamage(pl, NULL)` (spawn protection, CtC non-carriers and
  KtS non-dribblers refuse).
- **Armed half.** `GiveNamedItem("weapon_freezegun")` + `SelectItem` for
  each player that passes `CanHaveNamedItem` (an owner gets the duplicate's
  ammo instead).
- **Shatter window.** Every freeze gun splash goes through `IceExplode`,
  which stacks `FREEZE_HIT_TIME` (1.5 s) on the remaining freeze. While more
  than 3 s are left the stack passes `FREEZE_SHATTER_TIME` (4.5 s) and the
  first hit shatters the victim; once the ice has thinned below that, it
  takes more hits, and a victim that thaws is free again.
- **Nothing allowed.** The split is evaluated before anything happens; when
  no one on the frozen side can be frozen or no one on the armed side may
  hold the gun (fewer than two targets included), nothing is applied and
  `#CI_Mut_NothingAllowedHere` (`Freezer`) is printed. Otherwise
  `#CI_Mut_Freezer`.
- **Mode filters** (all filter sites reviewed 2026-12-12). Gate 1 is the
  weapon gate `InstantWeaponsAllowed()`: GunGame, Busters, Instagib, Loot
  and Snowball refuse it (a free freeze gun bypasses progression, loadout
  and weapon-count rules). Gate 2 refuses Prop Hunt (the ice glow shell
  gives a prop away) and Shidden (it outlines the translucent dealters, and
  freezing smelters is the dealters' own fart mechanic). Per player,
  `CanIceFreeze` and `CanHaveNamedItem` apply: in CtC only the carrier can be
  frozen and the carrier gets no gun, KtS refuses the freeze gun to everyone
  (so it reports nothing allowed), Chilldemic and JvS follow their
  `CanHaveNamedItem`. In team modes the split ignores teams: with friendly
  fire off a gunner cannot shatter a frozen teammate (`IceExplode` checks
  `FPlayerCanTakeDamage` with the gunner). FFA, Teamplay, Arena, LMS, Cold
  Skull, Cold Spot, CtF and Horde have no extra gate. Single player has one
  target, so it always reports nothing allowed. Round-based modes pause
  mutators between rounds.

### 3.3.9 `insurrection` grunts storm the spawn points
Server-only instant, `InstantInsurrection()` in `gamerules.cpp` (index 16,
`sv_addinstantmutator 16`). Human grunts (`monster_human_grunt`) appear on
`info_player_deathmatch` spots and fight with the stock HL AI: they hate
players and alien monsters, form squads, take cover, throw grenades and
chase the last known position of their enemy.

- **Count.** One grunt per `IsInstantTarget()` player, clamped to
  `INSURRECTION_MIN_GRUNTS`..`INSURRECTION_MAX_GRUNTS` (3..6), never more
  spots than the map has, and never more than `INSURRECTION_MAX_ALIVE` (12)
  live insurrection grunts on the map (repeated rolls top up to the cap).
- **Spots.** All deathmatch spots (up to 64) are shuffled and the clear
  ones (no live player or monster within 64 units) come first, so occupied
  spots are only used once the clear ones run out, the same preference a
  spawning player has.
- **Spawn.** `CREATE_NAMED_ENTITY` + `DispatchSpawn` so `pev->weapons` is
  set before `CHGrunt::Spawn`: MP5 + hand grenades or shotgun + hand
  grenades (50/50; the bits mirror `HGRUNT_*` in `hgrunt.cpp`). Each grunt
  gets `SF_MONSTER_FADECORPSE` (corpses fade) and
  `pev->message = INSURRECTION_TAG` (`gamerules.h`). A spawn refused by
  `sv_disallowlist` or `IsAllowedToSpawn` is freed with `REMOVE_ENTITY`;
  nothing else would free an edict created outside the map load.
- **Telefrag.** After the grunt exists, every live bystander within 64 units
  of its spot (players that are not observers or spectators, and
  `FL_MONSTER` entities, except grunts from the same roll) is gibbed like a
  player spawning on an occupied spot: players by
  `Killed(grunt, world, GIB_ALWAYS)` (the death notice credits the grunt),
  monsters by `Killed(grunt, GIB_ALWAYS)`. This is the Horde wave-spawn order
  (create, then clear the spot).
- **Hunt.** `MonsterInit` (inside `Spawn`) clears the enemy, so afterwards
  the grunt gets the nearest target as `m_hEnemy` with its origin as
  `m_vecEnemyLKP`, `bits_COND_NEW_ENEMY` and ideal state
  `MONSTERSTATE_COMBAT`; `StartMonster` keeps that (no `target` /
  `targetname`). Grunts without a node graph route by local moves only;
  when the chase fails they fall back to the stock schedules and react to
  sight and combat sounds.
- **Precache.** `W_Precache` (`weapons.cpp`) precaches `monster_human_grunt`
  on every map, next to `monster_human_assassin`, so the instant can fire
  anywhere. This retired `giPrecacheGrunt` (impulse 76 "Grunt-o-matic"
  used to ask for a restart before it could spawn one; it now spawns at
  once).
- **Cleanup.** `CHalfLifeMultiplay::RemoveAndFillItems` removes every
  entity tagged `INSURRECTION_TAG`, so round-based modes (Arena, Chilldemic,
  Horde, JvS, LMS, Loot, Prop Hunt, Shidden) do not carry grunts into the
  next round. Elsewhere grunts stay until killed or the map changes.
- **Cost.** Up to 12 monster edicts plus their dropped weapons
  (`SF_NORESPAWN`), grenades and fading corpses.
- **Chat / log.** `#CI_Mut_Insurrection`, or `#CI_Mut_NothingAllowedHere`
  (`Insurrection`); log `Instant mutator "insurrection" spawned <n>
  "monster_human_grunt"`.
- **Mode filters** (all filter sites reviewed 2026-12-12). Refused when
  `FAllowMonsters()` is false (`mp_allowmonsters 0`: `MonsterInit` would kill
  them anyway), by the weapon gate `InstantWeaponsAllowed()` (GunGame,
  Busters, Instagib, Loot, Snowball: dead grunts drop an MP5 or shotgun and
  AR grenades, which breaks progression, loadout, the one-shot rule and
  weapon-count rules), and in Prop Hunt and Shidden (grunts see props and
  invisible dealters as players and would shoot them, giving them away).
  Also refused with no live target or no `info_player_deathmatch` (most
  single player maps, so it is effectively multiplayer only). Allowed in
  FFA, Teamplay, Arena, LMS, Cold Skull, Cold Spot, CtF, Chilldemic, JvS,
  CtC and KtS: a grunt kill is a world-style death (no player frag), CtC and
  KtS damage rules still protect non-carriers and non-dribblers, and
  `RemoveAndFillItems` clears them between rounds. In Horde they are not
  tagged `horde`, so they do not count toward the wave, but Horde's own
  grunt damage scaling and health doubling apply to them too, and a wave
  spawn telefrags them like any non-horde monster.

### 3.4 `MutatorAllowed(const char *mutator)` filter chain
- `CGameRules::MutatorAllowed` is pure-virtual (`= FALSE`) so every rules
  class must implement it.
- Callers pass the canonical lowercase name (`g_szMutators[i]`). Every block
  is the same two-part test, placed before the chain to the base class:
  ```cpp
  if (strstr(mutator, g_szMutators[MUTATOR_VVVVVV - 1]) || atoi(mutator) == MUTATOR_VVVVVV)
      return FALSE;
  ```
  `strstr` means a block also catches any mutator whose name *contains* the
  blocked name (`ice` is inside `nelliaschoice`, `regen` inside `ammoregen`).
- Filter sites, checked against the code on 2026-12-02:

  | Rules class (file) | Mode(s) | Blocks |
  |---|---|---|
  | `CHalfLifeMultiplay` (`multiplay_gamerules.cpp`) | base of every multiplayer mode | `slowmo`, `speedup`, `topsyturvy`, `explosiveai` everywhere; `cantaim`, `fastanimation`, `rocketenemies`, `weakenemies` everywhere except `g_GameMode == GAME_HORDE` (monster cheats, §3.37); with `g_GameMode == GAME_SNOWBALL` also `maxpack`, `berserker`, `plumber`, `cowboy`, `busters`, `firestarter`, `portal`, `randomweapon`, `rocketcrowbar`, `vested`, `firebullets` |
  | `CHalfLifeRules` (`singleplay_gamerules.cpp`) | single player | `maxpack` only. Does not chain to the base, so the four base blocks and the four monster cheats are allowed (the "sp only" mutators). |
  | `CMultiplayBusters` (`busters_gamerules.cpp`) | Busters | `randomweapon`, `invisible`, `busters`, `thirdperson` |
  | `CHalfLifeChilldemic` (`chilldemic_gamerules.cpp`) | Chilldemic | `999` (skeletons would go from 50 HP to 999 and keep it after expiry, the clamp skips the virus team), `thirdperson` |
  | `CHalfLifeCaptureTheChumtoad` (`ctc_gamerules.cpp`) | Capture the Chumtoad | `999`, `chumxplode`, `noclip`, `dontshoot`, `thirdperson` |
  | `CHalfLifeCaptureTheFlag` (`ctf_gamerules.cpp`) | Capture the Flag | `thirdperson` |
  | `CHalfLifeGunGame` (`gungame_gamerules.cpp`) | Gun Game | `barrels`, `berserker`, `dealter`, `dontshoot`, `instagib`, `plumber`, `cowboy`, `busters`, `firestarter`, `portal`, `railguns`, `ricochet`, `rocketbees`, `rocketcrowbar`, `vested`, `randomweapon` (weapon progression) |
  | `CHalfLifeInstagib` (`instagib_gamerules.cpp`) | Instagib | `999`, `berserker`, `instagib`, `maxpack`, `noreload`, `plumber`, `busters`, `cowboy`, `firestarter`, `portal`, `railguns`, `randomweapon`, `rocketcrowbar`, `slowbullets`, `vested` (one-shot rule) |
  | `CHalfLifeKickTheSnowball` (`kts_gamerules.cpp`) | Kick the Snowball | `thirdperson` |
  | `CHalfLifeLoot` (`loot_gamerules.cpp`) | Loot | `999`, `chumxplode`, `noclip`, `randomweapon`, `dontshoot`, `maxpack`, `thirdperson` (weapon-count rules) |
  | `CHalfLifePropHunt` (`prophunt_gamerules.cpp`) | Prop Hunt | `autorun`, `pogo` (props hide by standing still), `santahat`, `piratehat`, `cowboy`, `marshmellow`, `jack`, `pumpkin`, `toilet` (would give a prop away), `predator` (disguised players keep body heat, real props stay cold), `sanic` (the opaque sprite is drawn on every player, props included), `vvvvvv` (hunter shot tracker lives in `pev->fuser1`, the gravity-flip slot), `nobackgrounds` (without walls every prop in the PVS is in plain sight), `xray` (hunters would see props through walls) |
  | `CHalfLifeShidden` (`shidden_gamerules.cpp`) | Shidden | `invisible`, `dealter`, `sanic` (the sprite ignores render mode and would mark the invisible dealters), `nobackgrounds` (translucent dealters stand out against the flat backdrop, through every wall), `virtualboy` (its wires would outline the translucent dealters, which still write depth), `predator` (a dealter's renderamt passes the heat threshold on every attack, so it flares body hot with a halo) |

- No override, base filter only: FFA (`CHalfLifeMultiplay`), Teamplay
  (`CHalfLifeTeamplay`), Arena, Last Man Standing, Cold Skull, Cold Spot,
  Horde, Jesus vs Santa (`GAME_ICEMAN`) and Snowball (`GAME_SNOWBALL` runs
  `CHalfLifeMultiplay`; its block lives in the base). Horde is the only
  multiplayer mode the base lets the four monster cheats through; every
  mode override chains to the base, so they are refused there too.
- Before 2026-10-17 this section said Arena, Prop Hunt and Shidden block
  `thirdperson`; the code does not. Whether they should is left to the
  filter regression pass (§9 step 6).
- Instant mutators reuse these filters as proxies: `InstantWeaponsAllowed()`
  is `MutatorAllowed("randomweapon")` and the pet chumtoad checks
  `MutatorAllowed("chumxplode")` (§3.3, §3.3.4, §3.3.5). `freezer` and
  `insurrection` add `IsPropHunt()` / `IsShidden()` gates of their own, and
  `insurrection` also needs `FAllowMonsters()` (§3.3.8, §3.3.9).
- The Chaos randomizer additionally applies `sv_chaosfilter` **on top of**
  `MutatorAllowed`, so servers can ban mutators without touching source.
- Every new mutator, full or instant, gets a review against every row above
  (§9 step 6).

### 3.5 `m_flDetectedMutatorChange` — deferred apply
Adding a mutator sets this timestamp to `gpGlobals->time + 1.0`. Removing an
expiring mutator does the same. Once the timestamp expires, `MutatorsThink`:
1. `RefreshSkillData()`.
2. `EnvMutators()` — see §3.6.
3. JOPE reconciliation — swaps or restores every player's `netname` via the
   `j` info key (backup slot for the original name).
4. Per-player fix-ups (looped over `maxClients`):
   - Force `m_iShowMutatorMessage = time + 2.0` so the HUD banner can fire.
   - Reapply physinfo keys (`topsy`, `haste`, `friction`) based on
     `TOPSYTURVY` / `MEGASPEED` / `ICE`.
   - `AUTOAIM` off → `ResetAutoaim`.
   - `SANTAHAT` on → schedule next santa sound; off → clear.
   - `SLIDE` on → force-start Selaco slide on active players;
     off → force-end Selaco slide immediately (`EndSelacoSlide(TRUE)`).
     The off path keys on `m_fSelacoForced`, which `StartSelacoSlide(TRUE)`
     sets; keep those two in sync or the teardown becomes dead code.
   - Call `GiveMutators(pl)` to hand out mutator-granted weapons.
   - `INVISIBLE` on/off → `MakeInvisible` / `MakeVisible`.
   - `STOMPONHEAD` on → force live active players to `pev->gravity = 0.70`;
     off → restore players at exactly that value to `1.0` (except Shidden
     dealters, which own `0.70` natively).
   - `999` on → force HP/armour/max to 999; off → clamp back to 100 unless the
     player is `IsArmoredMan` or virus-flagged.
   - `JEEPATHON` / `TOILET` → force body/bodygroup indices.
   - `NOCLIP` on → `MOVETYPE_NOCLIP`; off → snap back to spawn (kills
     bystanders inside a 64-unit sphere, kills the player if hull traces solid).
   - `GODMODE` on → set `FL_GODMODE`; off → clear (but not on `FL_NOTARGET`
     snowmen — they keep god-mode).
  - `HALFLIFE` toggles `HIDEHUD_ICE` and sends `gmsgHideWeapon`.
    Client-side visual resolvers treat `HIDEHUD_ICE` as a hard override:
    weapon model index is forced to normal and HEV sleeves are forced to orange.
   - Cvar mirrors: `sv_infiniteammo` (2/0), `mp_randomweapon` (2/0),
     `sys_timescale` (1.49/1.0 for `SPEEDUP`; 0.49/1.0 for `SLOWMO` in
     `EnvMutators`), `sv_slowbullets` (2/0), `g_ExplosiveAI`,
     `g_ItemsExplode` (also iterates `entityList[]` to set
     `takedamage`/`health` on weapon/ammo entities so they can be shot to
     detonate), `m_iNotTheBees`, `m_iDontShoot`, `m_iVolatile`.
5. Zero `m_flDetectedMutatorChange`.

### 3.6 `EnvMutators()` — world-level effects
Runs directly from step 2 above (and can be re-invoked). Not per-player.
- Removes any lingering `monster_rat` entities tagged with `iuser1 = MUTATOR_RATS`
  when the mutator is off.
- Slam `sys_timescale` to 0.49 (SLOWMO) / 1.0 restore.
- `LIGHTSOUT` — switches lightstyle 0 to `"b"` (blackout), overrides
  `mp_flashlight` to `"2"`, forces sky RGB to `(1,1,1)`; disables → restores
  lightstyle `"m"`, `mp_flashlight = 0`, and the saved sky RGB.
- `SUPERJUMP` → `sv_jumpheight` 299/45.
- `ASTRONAUT` → `sv_gravity` 199/800.
- `BIGFOOT` → `sv_stepsize` 192/18.
- Per player: `STOMPONHEAD` applies Shidden-style low gravity (`0.70`) to
  live non-spectators while active (with Shidden-dealter-safe restore on
  disable), `TINNITUS` writes physinfo `prop=2` (footstep silencer), and
  `FOG` sends per-client `gmsgFog(50, 200, 125,125,125, 0)` unless an
  `env_fog` entity exists; toggles the flashlight to match `LIGHTSOUT`.

Cvar mutations are guarded ("if not already X, set X"; "if X and mutator gone,
restore Y") so servers running with unusual defaults are respected outside
mutator scope.

### 3.7 `SpawnMutators(CBasePlayer*)`
Invoked from `CBasePlayer::Spawn` (via mode-specific spawn paths). Establishes
the per-life state:
- Physinfo `topsy` and `haste` refreshed.
- `MUTATOR_ICE` → `pev->friction = 0.3`.
- `LIGHTSOUT` → force flashlight on.
- `SANTAHAT` → schedule next santa sound.
- Random weapon (if the mode allows).
- `GiveMutators(pl)` — see §3.8.
- Invisibility toggle.
- `MUTATOR_STOMPONHEAD` → per-life low-gravity baseline (`pev->gravity = 0.70`).
- `999` — force HP/max/armour to 999.
- `JEEPATHON` / `TOILET` bodygroups.
- `NOCLIP` / `GODMODE` flags.

### 3.8 `GiveMutators(CBasePlayer*)`
Called from `SpawnMutators` and the per-player fix-up loop. Idempotent — each
block first calls `HasNamedPlayerItem` before granting. Grants exactly one
weapon per active mutator (or a passive item):

| Mutator | Grants |
|---|---|
| `MUTATOR_ROCKETCROWBAR` | `weapon_rocketcrowbar` |
| `MUTATOR_EXPCROWBAR` | `weapon_crowbar` (no `SelectItem` — see §3.21) |
| `MUTATOR_INSTAGIB` | `weapon_zapgun` |
| `MUTATOR_RAILGUNS` | `weapon_dual_railgun` + full uranium |
| `MUTATOR_PLUMBER` | `weapon_dual_wrench` |
| `MUTATOR_COWBOY` | `weapon_dual_sawedoff` |
| `MUTATOR_BUSTERS` | `weapon_egon` |
| `MUTATOR_BARRELS` | `weapon_gravitygun` |
| `MUTATOR_PORTAL` | `weapon_ashpod` |
| `MUTATOR_BERSERKER` | `weapon_chainsaw` |
| `MUTATOR_VESTED` | `weapon_vest` |
| `MUTATOR_FIRESTARTER` | `weapon_flamethrower` |
| `MUTATOR_ROCKETBEES` | `weapon_hornetgun` |
| `MUTATOR_GODMODE` | `weapon_vice` (special melee) |
| `MUTATOR_DONTSHOOT` | `weapon_fingergun` |

### 3.9 `WeaponMutators(CBasePlayerWeapon*)`
Called from weapon PreFrame / Fire paths. Applies pre-fire mutator effects:
- **DONTSHOOT (`m_iDontShoot`).** For every weapon that consumes ammo,
  `WEAPON_ZAPGUN`, or `WEAPON_ROCKETCROWBAR`, when the wielder is not in
  god-mode: apply `TakeDamage(20-60, DMG_BLAST)`, red screen fade, centre-print
  the "Don't Shoot!!!" message, and throttle both attack timers. This is what
  gives the *dontshoot* mutator its "shoot yourself" behaviour.
- **ROCKETS / GRENADES / SNOWBALLS.** With 1/11 probability per fire, calls the
  weapon's `ThrowRocket` / `ThrowGrenade` / `ThrowSnowball` helpers so shooting
  spawns projectiles in addition to (or instead of) the normal shot.
- **PUSHY.** Applies a backwards velocity impulse (`-forward * rand(50..100) * 3`)
  on every shot, clearing `FL_ONGROUND` first. Turns firing into recoil-boost.

### 3.9.1 `triplebang` central burst dispatch (`weapons.cpp::ItemPostFrame`)
`MUTATOR_TRIPLEBANG` is implemented in the shared attack dispatch path instead
of weapon-by-weapon custom code:
- For bullet-style and projectile-launcher weapons, one eligible
  primary/secondary trigger starts a queued burst: first shot fires
  immediately, then follow-up shots fire every `0.15s` (scaled by weapon speed
  multiplier) until three shots are fired.
- While the queue is active, manual attack input is masked so the next trigger
  cannot start until the burst finishes.
- Ammo accounting stays at **one trigger's cost** by snapshotting clip + reserve
  ammo before the first shot, replaying follow-up shots from the pre-shot state,
  then restoring the post-first-shot ammo state.
- Exemptions are handled centrally for high-risk classes (placeables,
  utility/melee, and complex charge/beam weapons) to avoid breaking arm/disarm,
  charge-up, or toggle-style behavior. Current exemptions include
  chainsaw, gravitygun/ashpod,
  egon, and placeables/throwables
  (handgrenade/satchel/tripmine/snark/chumtoad/snowball/vest/nuke).
- Burst queue state is mirrored in `cl_dll/hl/hl_weapons.cpp` for prediction and
  synchronized through `weapon_data_t` side channels:
  `m_iWeaponState` (signed pending count / attack mode), `m_flPumpTime`
  (pre-shot clip), `m_fNextAimBonus` (pre-shot primary reserve), and
  `m_flNextReload` (pre-shot secondary reserve).
- Non-timed eligible weapons retain the immediate multi-dispatch fallback in
  the same central path so generic mutator behavior remains intact.

### 3.10 `MutatorEnabled(int mutatorId)`
List walk. Returns `TRUE` when a matching node exists and either
`timeToLive == -1` or `timeToLive > gpGlobals->time`. This is what the ~200+
consumer sites in the server / weapons / player / gamerules code call to gate
behaviour.

### 3.11 `UpdateMutatorMessage(CBasePlayer*)`
Currently a stub — the on-HUD "Mutators Active: …" banner is disabled but the
plumbing exists (`m_iShowMutatorMessage`, throttled by
`m_flDetectedMutatorChange` reapply cycles). If a future banner ever needs to
show live mutators, this is the entry point.

### 3.12 `floorislava` floor detection and burn timing
`MUTATOR_FLOORISLAVA` lives in `player.cpp` because floor contact is a
per-player runtime condition, not a global world-cvar toggle.

Detection strategy is intentionally **map-agnostic** (no per-map texture lists):
- Requires `FL_ONGROUND` so the engine's movement system decides whether the
  player is standing on something.
- Rejects ladder and deep-water states (`IsOnLadder`, `waterlevel >= 2`) so
  climbing/swimming does not trigger lava burns.
- Accepts world/brush supports (`worldspawn`, `SOLID_BSP`, or
  `FL_WORLDBRUSH`) from `pev->groundentity`.
- Falls back to a short downward trace when `groundentity` is absent or
  ambiguous; requires an upward-facing plane normal (`normal.z >= 0.35`) and
  the same world/brush test.

When contact is valid, a per-player cooldown (`m_flFloorIsLavaTime`) reapplies
burn at fixed cadence (0.75 s). Each pulse extends `m_fBurnTime` by a small
amount, which feeds the existing `PlayerBurn()` timed-fire pipeline.

### 3.12.1 shared rune + `regen`/`ammoregen`/`vampire` tick in player post-think
`CBasePlayer::PostThink` calls `HandleSharedRuneAndRegenThink`, so periodic
rune behavior and mutator regen/ammoregen/vampire now run in every mode (including
single-player), not only multiplayer gamerules.

- Scope guard: alive, connected, non-spectator players with `deadflag == DEAD_NO`.
- Rune paths moved from multiplayer gamerules: `RUNE_VAMPIRE`, `RUNE_REGEN`,
  and `RUNE_AMMO`.
- `MUTATOR_REGEN`: every eligible player gets rune-style +1 pulses (health
  first, then armor), on a 1-second cadence.
- `MUTATOR_AMMOREGEN`: every eligible player gets rune-ammo-style +1 active
  weapon ammo pulses (primary first, then secondary), excluding `weapon_nuke`,
  on a 1-second cadence.
- `MUTATOR_VAMPIRE`: player damage applies rune-vampire-style lifesteal pulses
  (half the health the victim actually lost, clamped by max health on apply).
  It works against both players and monsters.
- If a player already has `RUNE_REGEN` or `RUNE_AMMO`, the matching mutator
  branch skips that player to avoid double-stacking.
- `MUTATOR_VAMPIRE` and `RUNE_VAMPIRE` share the same pending-heal channel
  (`m_fVampireHealth`), so damage events do not double-award lifesteal.
- Credit is accrued in exactly one place, `combat.cpp::AccrueVampireHealth`,
  called from `CBaseMonster::TakeDamage` right after `pev->health -= flTake`.
  It credits `healthBefore - max(healthAfter, 0)`, so rejected friendly fire
  (`FPlayerCanTakeDamage`), armor absorption, godmode / spawn protection, the
  headshot clamp and overkill never heal. It accumulates (`+=`), so every
  pellet and every victim in a frame counts; `Spawn()` clears it. Do not
  re-add credit in `TraceAttack`: that runs before all of those checks and
  used to overwrite per pellet. Because the hook is on `TakeDamage`, blast,
  burn and other non-trace damage drains too, for the rune as well.

### 3.13 `stomponhead` head-hit instagib + low gravity
`MUTATOR_STOMPONHEAD` reuses the proven Shidden stomp envelope in
`player.cpp::CheckHeadStomp` but removes team-role restrictions:

- Any alive, non-spectator player with sufficient downward landing speed can
  trigger the stomp.
- Any alive, non-spectator target player within the stomp sphere can be
  stomped (no team checks).
- Uses the same spatial checks as Shidden (`48u` search radius and
  `victim_z <= stomper_z + 36`) so head-contact feel remains familiar.
- Kill path is direct `Killed(..., GIB_ALWAYS)` for deterministic gibbing.

Gravity tuning mirrors Shidden's low-gravity feel so stomps are easier to
land: while active, players are held at `pev->gravity = 0.70` (applied on
spawn and re-applied in think/update paths).

### 3.14 `victor` fragger-owned weaponbox pull
`MUTATOR_VICTOR` is implemented in the server weaponbox path
(`player.cpp::PackDeadPlayerItems`, `weapons.cpp::CWeaponBox`) and affects only
death-dropped `weaponbox` entities.

- On player death, if the killer is a live player, the victim's death-drop
  weaponbox is tagged with that killer as the *victor target*.
- While tagged, the box switches to `MOVETYPE_NOCLIP` and glides toward the
  victor (same smooth velocity-lerp style as coldskulls magnetism, but always
  aimed at the killer).
- During this glide window, touch is locked to that victor only; all other
  players are ignored.
- The pull automatically stops and the box drops (`MOVETYPE_TOSS`) when:
  - the victor dies/disconnects,
  - the mutator is disabled,
  - or 10 seconds elapse without a successful pickup.
- World drops that are not `weaponbox` (runes, item entities, etc.) are not
  part of this mutator.

### 3.15 `pacifist` kill-credit inversion
`MUTATOR_PACIFIST` is implemented in `multiplay_gamerules.cpp::PlayerKilled`
and applies to player-vs-player kills (including vehicle-driver kills after
driver resolution).

- The victim gets `+1` frag.
- The victim's death count is not incremented.
- The killer does not gain or lose frag credit from that kill path.
- Suicide and world-kill paths keep their normal behavior.
- LMS and Chilldemic keep their mode flow logic, but skip their victim-frag
  reset/penalty when `pacifist` is active so the victim reward is preserved.

### 3.15.1 `fragswap` frag-score exchange
`MUTATOR_FRAGSWAP` is implemented in the shared scoring path
`multiplay_gamerules.cpp::PlayerKilled` and applies to eligible
player-vs-player kills.

- Eligibility matches frag-credit kills: post vehicle-driver resolution,
  non-suicide, revive not pending, and headshot gate passed when
  `MUTATOR_HEADSHOT` is active.
- The scorer captures pre-kill frag values for attacker and victim.
- Normal killer frag reward is still computed (base reward + assist bonus +
  first-blood bonus), then redirected:
  - victim frag becomes `attackerPreFrags + killerFragDelta`
  - attacker frag becomes `victimPreFrags`
- If both `pacifist` and `fragswap` are enabled, fragswap takes precedence for
  that kill path.
- Mode compatibility guards preserve the swap in modes that normally clear or
  penalize victim frags around death handling (LMS, Chilldemic, Horde,
  PropHunt, Shidden).

### 3.16 `revive` one-life instant rebirth
`MUTATOR_REVIVE` is implemented across `player.cpp::TakeDamage`,
`player.cpp::PlayerDeathThink`, and
`multiplay_gamerules.cpp::PlayerKilled`.

- On a lethal player-vs-player hit, `TakeDamage` marks a pending revive and
  stores the victim's death origin/angles if that player has not used revive
  during the current spawn.
- While pending, `PlayerKilled` suppresses score impact for that kill path:
  killer gains no frag credit and victim death count does not increment.
- On the next `PlayerDeathThink` tick, the victim's inventory is dropped/packed
  using normal death rules, then `Spawn()` is called with in-place respawn
  (`m_bSkipSpawnPointSelect = TRUE`) and position restored to the death point.
- After in-place respawn, linear/base/angular velocity are zeroed so the revived
  player regains footing instead of carrying pre-death momentum.
- Rebirth visuals are emitted via `TE_TELEPORT` at death/reappear locations,
  plus a short blue screen-fade pulse.
- `m_bMutatorReviveUsed` is set after the respawn so subsequent lethal hits in
  that same life behave as normal deaths.
- `Spawn()` resets revive usage state, so each new spawn gets exactly one
  revive again.
- Mode-specific `PlayerKilled` overrides that apply elimination/conversion
  side-effects (LMS, Chilldemic, Horde, Shidden, etc.) short-circuit when
  revive is pending so the first lethal kill does not advance mode end-state.
- `m_bMutatorPendingRevive` is armed in `TakeDamage` *before* the damage is
  actually applied, so both `TakeDamage` (post-apply) and the headshot veto in
  `Killed` disarm it again when the victim survives the "lethal" blow.
  Otherwise an unrelated later death would consume the revive.
- `PlayerDeathThink` re-checks `MutatorEnabled(MUTATOR_REVIVE)` so disabling
  the mutator between the arming hit and the death falls through to the normal
  death sequence, matching every gamerules callsite.

### 3.17 `headshot` kill gate
`MUTATOR_HEADSHOT` is implemented in the shared PvP scoring path in
`multiplay_gamerules.cpp::PlayerKilled`, with hit validation metadata sourced
from `player.cpp::TraceAttack`.

- Shared player damage (`player.cpp::TakeDamage`) clamps non-headshot lethal
  PvP damage to leave the victim at 1 HP, so ordinary PvP kills cannot finish
  unless the validating hitgroup is head.
- PvP kill scoring requires a validated headshot final blow from the killer.
- Non-headshot PvP deaths still follow normal death flow, but frag credit is
  blocked for that kill event.
- Direct-kill paths that bypass regular damage aggregation (for example some
  weapon/entity `Killed()` calls) are guarded in `player.cpp::Killed` with the
  same validator so mutator behavior remains consistent. That guard keeps the
  victim alive, so scripted instant-kill mechanics must re-check `IsAlive()`
  after calling `Killed()` before announcing a kill (see `CheckHeadStomp`).
- The veto path also clears `m_bMutatorPendingRevive` and
  `m_bChilldemicPendingConvert`, because the victim is not dying after all.
- Pacifist/revive integration is preserved: pacifist victim-frag inversion
  applies only when the kill also satisfies the headshot requirement; revive
  still suppresses scoring as before.
- Applies uniformly across game modes because almost all mode-specific
  `PlayerKilled` overrides delegate to `CHalfLifeMultiplay::PlayerKilled`.

### 3.18 `drunk` continuous camera disorientation
`MUTATOR_DRUNK` is implemented client-side in `cl_dll/view.cpp` so core
gameplay logic (movement speed, weapon behavior, scoring, collision) remains
unchanged.

- Active only for alive, first-person, non-spectator players.
- Applies continuous sinusoidal offsets to pitch/yaw/roll each frame so the
  view never settles.
- Adds periodic punch-angle bursts when the current punch magnitude decays below
  a threshold (`< 15`) to keep the motion erratic and disorienting.
- Uses the existing punch-angle decay pipeline (`V_DropPunchAngle`), mirroring
  the legacy "keep spinning while punch is low" style without server-side
  state mutation.

### 3.19 `sleepy` periodic blackout pulse
`MUTATOR_SLEEPY` is implemented server-side in `dlls/player.cpp::CBasePlayer::PostThink`
and applies a periodic HUD fade to simulate nodding off.

- Runs only while the mutator is active.
- Applies only to active human players: non-bot (`!FL_FAKECLIENT`),
  non-spectator, alive, and `deadflag == DEAD_NO`.
- Uses a per-player timer (`m_flSleepyTime`) so each player gets a fade every
  `SLEEPY_TIME` seconds (3.0 s): `UTIL_ScreenFade(this, Vector(0,0,0), 1.75f,
  0.1f, 255, FFADE_IN)`.
- Works across game modes because it sits in the shared player post-think path;
  round-based pause/restore still applies normally via the existing mutator
  list lifecycle.

### 3.20 `rocketjump` low-self-damage rocket mobility
`MUTATOR_ROCKETJUMP` is implemented in the shared damage path
`dlls/combat.cpp::CBaseMonster::TakeDamage`, so it applies uniformly across
all game modes.

- Applies only to **self-inflicted** blast damage (`DMG_BLAST`) where the
  attacker and victim are the same player.
- Applies only when the blast inflictor classname is a rocket projectile
  (`rpg_rocket` or `rocketcrowbar`).
- Caps self-damage health loss to 12.
- Keeps blast impulse and adds extra lift when the rocket detonates below the
  player (vertical offset scaled boost), making intentional downward shots jump
  higher.
- Removes `DMG_BURN` for the qualifying self-rocket blast so rocket-jumping
  does not ignite the shooter or apply post-jump burn ticks.

### 3.21 `expcrowbar` explosive crowbar
`MUTATOR_EXPCROWBAR` lives almost entirely inside `dlls/crowbar.cpp`; only the
weapon grant and the redeploy hook sit in `dlls/gamerules.cpp`. It applies in
every game mode (no `MutatorAllowed` filter) and affects no weapon other than
`weapon_crowbar`.

- **Grant.** `GiveMutators` hands out `weapon_crowbar` to every alive player
  that does not already own one. Unlike the other weapon-granting mutators it
  deliberately does **not** call `SelectItem`, so the player's current weapon
  is untouched.
- **Visual identity.** `CCrowbar::Deploy` / `DeployLowKey` delegate to
  `CCrowbar::DeployExplosive`, which deploys `models/v_rocketcrowbar.mdl` and
  then sets `m_pPlayer->pev->team = WEAPON_ROCKETCROWBAR - 1` — the p_weapons
  bodygroup selector that `DefaultDeploy` normally fills with `m_iId - 1`, so
  the override has to happen after the base call.
  `CCrowbar::Precache` precaches the rocket-crowbar view model
  unconditionally; without it a mid-round toggle leaves the player with no
  viewmodel because `MODEL_INDEX` returns 0 for an unprecached model.
- **Model-slot arbitration with `snarkbar`.** The swap is gated on
  `ExplosiveCrowbarModelActive()` = `expcrowbar && !snarkbar`. `snarkbar`
  needs the throw, and the rocket-crowbar model has no throw sequence, so when
  both mutators run the stock `models/v_crowbar.mdl` is kept and the throw and
  charged smash stay live. The blast still fires in both cases. The toggle
  fix-up loop in `MutatorsThink` evaluates the same condition, otherwise it
  would redeploy every tick chasing a model `Deploy()` will never pick.
- **Toggle handling.** The per-player fix-up loop in the
  `m_flDetectedMutatorChange` apply block re-`Deploy()`s the active item when
  it is `weapon_crowbar` and `pev->viewmodel` does not match the model the
  current mutator state wants. The string comparison keeps it idempotent, so
  unrelated mutator churn does not cause redeploy spam, and mutator expiry
  restores `models/v_crowbar.mdl` plus the crowbar p_weapons index.
- **Blast.** `ExplosiveCrowbarBlast()` (server-only) fires from
  `CCrowbar::Swing()` on any connecting swing and from
  `CFlyingCrowbar::SpinTouch()` on any thrown-crowbar impact: `100` damage in
  a `250u` radius, `DMG_BLAST | DMG_BURN`, standard `TE_EXPLOSION` visuals
  with the usual `icesprites` fireball split and scorch/paintball decal.
  `RadiusDamage` is called with `ignoreAttacker = TRUE`, so the swinger or
  thrower never takes damage or impulse from their own blast. Teammates are
  not exempt.
- **Throw / smash fallback (temporary).** `CCrowbar::SecondaryAttack()` (throw)
  and `CCrowbar::Reload()` (charged smash) redirect into `PrimaryAttack()`
  while the model swap is active, so every button just swings:
  `v_rocketcrowbar.mdl` ships only sequences `0..11` and has no `pull_back` /
  `throw` animation, so the real modes would play a clamped, wrong pose. Each
  redirect mirrors the cooldown `Swing()` set into the field the base
  `ItemPostFrame` branch re-syncs from, keeping the swing cadence normal. The
  gates sit after the GunGame redirect so GunGame behaviour is unchanged.
  Adding the two sequences to the rocket-crowbar QCs is the only thing needed
  to restore the real modes — the `flying_crowbar` blast path is already wired.
- Full mechanics reference:
  [weapons.md → Explosive Crowbar](weapons.md#explosive-crowbar-expcrowbar-mutator).

### 3.22 `exploder` random player detonation
`MUTATOR_EXPLODER` lives entirely in
`dlls/gamerules.cpp::CGameRules::ExploderMutatorThink()`, called once per second
from the `m_flAddMutatorTime` block of `MutatorsThink()`. It is server-only,
allowed in every game mode, and grants nothing.

- **Per-player fuse.** Each eligible player carries `CBasePlayer::m_flExploderTime`,
  a `gpGlobals->time` deadline seeded with `RANDOM_FLOAT(EXPLODER_MIN_FUSE,
  EXPLODER_MAX_FUSE)` (4–45 s), so detonations can be sudden or take a long
  while. `0` means unscheduled.
- **Eligibility.** Only players that are alive, not observers
  (`pev->iuser1 == 0`), `deadflag == DEAD_NO`, and not `FL_GODMODE` are armed.
  Anyone failing the test has their fuse reset to `0`, so respawning re-rolls a
  fresh fuse instead of inheriting a stale deadline. Nothing tracks the field
  across map changes — `m_flExploderTime` is a plain member defaulted to `0`.
- **Percentage roll.** When the fuse expires the player gets a
  `EXPLODER_CHANCE` (35 %) roll. Win or lose, the fuse is immediately
  re-randomised, so a survivor keeps ticking.
- **Blast.** A winning roll calls
  `CGrenade::Vest(pPlayer->pev, pPlayer->pev->origin, EXPLODER_BLAST_DAMAGE)`
  — the same helper the explosive vest and the `volatile` mutator use. The
  grenade's owner is the exploding player, so `RadiusDamage` hits the player
  themself plus everyone inside the derived `damage * 2.5` radius (140 damage /
  350 units). Death notices resolve the inflictor classname to `vest`.
- **Pausing.** `MutatorsThink()` returns early while `m_bMutatorsPaused`, so
  round intermissions stop the fuses without any extra wiring; the next tick
  after the round resumes reschedules them.

### 3.23 `fadetoblack` low-health risk/reward
`MUTATOR_FADETOBLACK` is implemented across shared server damage flow and
client HUD draw code so it behaves consistently in every mode.

- **Server damage scaling (`dlls/combat.cpp::CBaseMonster::TakeDamage`).**
  Damage gets scaled when the attacker is a player who is alive, active, and
  not observing (`IsAlive`, `deadflag == DEAD_NO`, `iuser1 == 0`, not
  `IsObserver()`), and attacker/victim are different entities.
- **Damage curve.** Multiplier is `1.0 + (missingHealth^2 * 2.0)`, so output
  stays 1x at full health and ramps toward 3x at near-zero health.
- **Client blackout (`cl_dll/hud_redraw.cpp`).** The local player receives a
  fullscreen black alpha-blended GL quad overlay whose alpha uses a blended linear+
  quadratic missing-health ramp and caps at `235/255` so near-death is almost black but still
  faintly visible.
- **Mode filters.** No mode-specific `MutatorAllowed` blacklist entries were
  added, so `fadetoblack` remains eligible in all mutator-enabled modes.

### 3.24 `nelliaschoice` danger-key roulette
`MUTATOR_NELLIASCHOICE` is implemented server-side in `dlls/gamerules.cpp` with
per-frame trigger checks in `dlls/player.cpp::CBasePlayer::PreThink`, so the
effect is authoritative and applies in every mode.

- **Activation roll.** On mutator enable (or restore without existing state),
  the server picks one key from a fixed non-movement set:
  `IN_USE`, `IN_ATTACK2`, `IN_RELOAD`, `IN_ALT1`, `IN_IRONSIGHT`, `IN_SCORE`.
  `g_NelliaChoiceButtons[]` uses those macros directly — do not re-declare the
  bit values, because this mod moves `IN_ALT1` to `1 << 16` and defines
  `IN_IRONSIGHT` as `1 << 14`, which is not the stock HLSDK layout.
- **Announcement.** The selected key is center-printed to all clients as
  `<KEY> is the danger key!` and logged server-side.
- **Persistence.** The chosen key remains fixed for the full active lifetime of
  the mutator.
- **Trigger path.** If an alive, active, non-observer player presses the chosen
  key edge (`m_afButtonPressed`), the server detonates them (`CGrenade::Vest`)
  and force-kills any survivor state to guarantee the effect resolves.
- **Reroll policy.** Deactivating `nelliaschoice` clears the stored key; a later
  reactivation rolls a fresh danger key.

`Nellia's Choice` was proposed by the alias `Nellia`.

### 3.25 `myfavtexture` world texture swap
`MUTATOR_MYFAVTEXTURE` is client-only and lives in
`cl_dll/mutator_myfavtexture.cpp`. The server only carries the name-table
entry; no `MutatorAllowed` filter, so it is allowed in every mode and in the
Chaos pool.

- **Mechanism.** The world model (`GetEntityByIndex(0)->model`) owns the
  `textures[]` list that brush submodels share, so one pass covers world and
  `func_*` entities. The SDK `com_model.h::texture_t` is the *software*
  layout; the hardware renderer stores `int gl_texturenum` right after
  `width`/`height` (offset 24). The file mirrors only those leading fields in
  `hw_texture_t` (static-asserted) and overwrites `gl_texturenum`. `sky` is
  skipped; masked `{` and water `!` textures are swapped too.
- **Texture source.** Const holders `kMyFavTextureWad` (`halflife.wad`) and
  `kMyFavTextureName` (`AAATRIGGER`). The WAD is loaded once via
  `COM_LoadFile`, parsed with full bounds checks (WAD3 magic, lump type
  `0x43`, no compression, mip0 + palette inside the lump) and cached as RGBA.
  On any failure, or when the name is `*checker`, a 32x32 black/magenta
  checker (16-texel cells) is generated instead — the engine's own
  "missing texture" is not a WAD lump. The chosen source is logged once.
- **Uniform density.** World UVs are normalized to each original texture's
  size, so the replacement is uploaded as variants holding a whole number of
  source repetitions per original span (`round(orig / src)`, min 1, capped at
  1024 texels). Wrap stays seamless and density is ~1:1 texel; originals
  smaller than the source show a shrunk pattern. Variants are cached by
  repetition count (max 64), mipmapped by box filter, `GL_REPEAT`, and the
  previous `GL_TEXTURE_BINDING_2D` / `GL_UNPACK_ALIGNMENT` are restored.
- **Safety gate.** Before writing, at least 90% of non-sky textures must hold a
  unique id that `glIsTexture` accepts; otherwise the map is logged and
  skipped (no writes). No-op on Xash (`g_fXashEngine`, where the field is an
  index), on non-OpenGL renderers (`IEngineStudio.IsHardware() != 1`), and on
  macOS.
- **Lifecycle.** `MyFavTexture_Frame` reconciles every rendered frame against
  `MutatorEnabled(MUTATOR_MYFAVTEXTURE)`, so add, expiry, `clear` (254),
  round pause/restore and late join need no `MsgFunc_AddMut` / expiry /
  `InitHUD` kickoffs. Restore only writes originals back while the swap is
  still *live* (same world, same `textures` array/count, same entries, each
  still holding our id); otherwise the map was reloaded and the state is
  discarded without writing.
- **Known side effects.** Detail textures likely drop off swapped surfaces (the
  engine appears to key them by GL id), fences/grates render solid, and the
  upload skips the engine's `texgamma`, so brightness can differ slightly
  from stock textures.
- **Extending.** Per-texture randomization would pick a source per
  `texture_t` inside `ApplySwap` and key variants by source as well.

### 3.26 `goldeneye` 007 health / armor bars
`MUTATOR_GOLDENEYE` is client-only and lives in
`cl_dll/mutator_goldeneye.cpp`. The server only carries the name-table entry;
no `MutatorAllowed` filter, so it is allowed in every mode and in the Chaos
pool. The HUD icon alias reuses the `goldenguns` rect.

- **HUD removal.** While `GoldenEye_Active()`, `CHudHealth::Draw` skips the
  cross icon, health number and the thin separator bar, and
  `CHudBattery::Draw` returns before the suit icon and armor number.
  `DrawDamage` (damage-type tiles) and `DrawPain` (direction arrows) still run.
- **Bars.** Two arcs centred on the screen: health bends on the left (`(`),
  armor on the right (`)`). Each arc is 8 segments, five short ticks under
  three long blocks, spanning -50°..51° from the horizontal (angles measured
  off the N64 reference HUD). Radii are `0.42`..`0.52` of
  `min(ScreenHeight, ScreenWidth * 0.75)`, centre dropped `0.03` of that, so
  the arcs stay round on any aspect ratio and scale with resolution. HUD sway
  (`g_xP`/`g_yP`) is applied to the centre.
- **Fill.** Fill follows arc length (gaps excluded), bottom to top, so the top
  segment can be partially lit. Bright part (alpha 235) = current value, dim
  part (alpha 70) = remaining capacity. Max is 100 (999 while `999` is
  active); values above max clamp to full. Per-vertex gradients sampled from
  the reference: health `(255,224,60)` -> `(235,40,20)`, armor
  `(172,226,255)` -> `(21,22,255)`.
- **Real-time animation.** Geometry is tessellated every frame (≤ 2° quad
  strips). The shown fill eases toward the live value
  (`1 - exp(-dt * 6)`), so a hit visibly drains the bar. On pop-in the arcs
  sweep in bottom-to-top over 0.2 s, hold 2.5 s after the last hit, then fade
  out over 0.5 s. While hidden the shown fill snaps to the live value, so
  the next hit drains from the pre-hit amount.
- **Triggers.** `CHudHealth::MsgFunc_Damage` (when `dmg_take` or
  `dmg_save` > 0) and any health decrease in `MsgFunc_Health` (covers direct
  sets such as the instant "1 health"). Pickups, regen and respawn do not
  show the bars. The server sends no `Damage` message for `FL_GODMODE`.
- **Lifecycle.** `CHudHealth::Reset` (ResetHUD on every spawn) hides the
  bars; a show timer that sits in the future after a client-clock restart is
  dropped. Expiry, `clear` (254), pause/restore and late join need no
  kickoffs because `GoldenEye_Active()` reads `MutatorEnabled` every frame.
  `nohud`, `HIDEHUD_HEALTH`, spectate-only and suit-less players follow the
  normal `CHudHealth` gating.
- **Rendering.** Raw GL inside `CHudHealth::Draw`, wrapped in
  `glPushAttrib(ENABLE|COLOR_BUFFER|CURRENT|LIGHTING|TRANSFORM)` plus pushed
  projection/modelview matrices, so no state leaks into later HUD passes.
  `GoldenEye_Active()` is false on macOS and when
  `IEngineStudio.IsHardware() != 1`, so those clients keep the classic
  numbers instead of losing the health display.
- **negativepi.** Degree-to-radian conversion uses the mutator-aware `M_PI`,
  so with `negativepi` the arcs shrink to roughly ±16° and flip top/bottom,
  same as the other HUD consumers that route through `M_PI`.

### 3.27 `linemode` GoldenEye 007 Line Mode
`MUTATOR_LINEMODE` is client-only and lives in
`cl_dll/mutator_linemode.cpp`. The server only carries the name-table entry;
no `MutatorAllowed` filter, so it is allowed in every mode and in the Chaos
pool. The HUD icon alias reuses the `oldtime` rect.

- **Look.** Recreates the N64 hidden Line Mode: the whole 3D view is painted
  white and only geometric edges are inked black — silhouettes of players,
  monsters, items, projectiles and the viewmodel against what is behind them,
  plus creases of the world and brush entities (wall corners, floor/wall
  seams, steps, door frames, crate edges, pipe facets). Textures, lighting,
  decals and anything that does not write depth (sprites, particles, beams,
  most additive/blended surfaces) wash out to white. The HUD is drawn as
  black ink (see **HUD** below).
- **Two hooks.** `LineMode_CaptureScene` runs from
  `tri.cpp::HUD_DrawNormalTriangles`, the only client callback where the
  world projection is current. It records `GL_VIEWPORT`, `GL_DEPTH_RANGE`,
  `far/(far-near) = (1 - P[10]) / 2` and the view-space tangent per pixel
  `2 / (|P[0]| * viewportWidth)` from `GL_PROJECTION_MATRIX`. Non-perspective
  passes (`P[11] > -0.5`, spectator overview) are ignored; when several passes
  render in a frame (spectator inset) the largest viewport wins.
  `LineMode_Draw` runs at the top of `cdll_int.cpp::HUD_Redraw` (after
  `gPortalRenderer.DrawPortal`, before `gHUD.Redraw`), when the finished 3D
  frame, including the viewmodel, is still in the back buffer with its depth.
  The capture flag is consumed every `HUD_Redraw`, so a frame without a
  perspective 3D pass draws nothing.
- **HUD (2026-10-20).** HUD sprites, numbers and text are drawn additively,
  which cannot darken, so on the white image they vanished. Unless
  `discomode`, `predator` or `virtualboy` is also on, `LineMode_Draw` now draws the image
  inverted (`u_paper` 0: white lines on black), `gHUD.Redraw` draws over that,
  and `LineMode_DrawHud`, called right after `gHUD.Redraw` (before the colour
  corrector), copies the linemode viewport (`GL_RGB8`, unit 0) and redraws it
  as `1 - max(r, g, b)`. The scene comes back exactly; every `CHud` element
  comes out as black ink at its own brightness (dim elements are grey), so
  HUD colours turn black like the lines. HUD over a black line merges into
  it. `LineMode_DrawHud` does not check the mutator, because it can expire
  during `gHUD.Redraw` while the image is still inverted. A dark overlay
  drawn during the HUD would turn white, so `DrawFadeToBlackOverlay` asks
  `LineMode_HudInverted()` and draws white instead. With `discomode` and
  `predator` the image is recoloured, and `virtualboy` turns the HUD red
  itself, so none of them inverts.
- **Edge test.** The depth buffer is copied with `glCopyTexSubImage2D` into a
  `GL_DEPTH_COMPONENT24` `GL_TEXTURE_2D` (nearest, clamp, resized with the
  viewport) and a full-screen GLSL 1.10 quad samples it. Window depth is
  affine in `1/z`, so it is exactly linear across any plane in screen space.
  For each pixel the shader takes the absolute second difference of depth
  along the horizontal, vertical and both diagonals at `step` pixels and keeps
  the largest. Dividing by `far/(far-near) - depth` (proportional to `1/z`)
  turns it into a change of screen-space surface slope, so planar surfaces at
  any distance or grazing angle stay white while creases and depth jumps
  light up. `smoothstep(T, 2T)` with
  `T = LINEMODE_CREASE_SLOPE (0.5) * step * tanPerPixel` grades the ink:
  bends of about 27° head-on start to show and 45°+ creases and every
  silhouette are solid black. Samples past the viewport border report no bend,
  so the screen frame does not get an outline.
- **Line weight and noise.** `step = max(1, round(viewportHeight / 720))`, so
  lines are about 2 px at 720p, 4 px at 1080p/1440p and 6 px at 4K. A noise
  floor of `LINEMODE_DEPTH_ULPS (6)` depth-buffer quantization steps (from
  `GL_DEPTH_BITS`, clamped 16..24, scaled by the captured depth range) is
  subtracted first, which also fades weak creases out naturally with
  distance. Depth is normalized by the captured `glDepthRange`, so
  `gl_ztrick`'s alternating reversed half-ranges map back to `0..1`.
- **Viewmodel.** GoldSrc squeezes the viewmodel into the first 30 % of the
  depth range, which is still affine, so its planes stay white; its
  silhouette inks strongly but interior creases read about an order of
  magnitude weaker than world creases, leaving mostly an outline of hands
  and gun.
- **GL plumbing.** GL 2.0 entry points (`glCreateShader`..`glUniform2f`,
  `glActiveTexture`) are resolved once through `SDL_GL_GetProcAddress`
  into a file-local table with explicit `__stdcall` on Windows; constants are
  `#ifndef`-guarded because Windows `GL/gl.h` is 1.1 while Linux headers
  already carry them. The program is built lazily on first active frame and
  re-validated with `glIsProgram`; the texture with `glIsTexture`. Each draw
  saves `GL_CURRENT_PROGRAM` / `GL_ACTIVE_TEXTURE` and wraps everything in
  `glPushAttrib(ENABLE|COLOR_BUFFER|DEPTH_BUFFER|TEXTURE|VIEWPORT|POLYGON|SCISSOR)`
  so the engine's cached texture binding and the later HUD/VGUI passes see
  unchanged state. Fixed-function fog and texture enables are irrelevant
  under the fragment shader.
- **Failure handling.** Missing entry points, compile/link errors (info log is
  printed) or a rejected depth copy (checked with `glGetError` after clearing
  stale errors, once per texture allocation; e.g. a multisampled read buffer)
  print `linemode: <reason>, effect disabled` and switch the effect off for
  the rest of the session, leaving normal rendering. No-op on Xash
  (`g_fXashEngine`), on non-OpenGL renderers
  (`IEngineStudio.IsHardware() != 1`) and on macOS (stubs).
- **Lifecycle.** Both hooks read `MutatorEnabled(MUTATOR_LINEMODE)` every
  frame, so add, expiry, `clear` (254), pause/restore and late join need no
  `MsgFunc_AddMut` / expiry / `InitHUD` kickoffs. GL objects persist across
  maps; nothing is restored when the mutator ends because nothing in the
  engine was modified.
- **Interactions.** Effects drawn later in `HUD_Redraw` apply on top of the
  line image: `discomode` recolours it (white faces take the beat's colours,
  the black ink turns into dark shades of them, §3.30), `blur` smears it
  (§3.28; while the image is inverted its history is too, so turning
  `linemode` on or off leaves a short negative ghost), `mirror` flips it,
  `fadetoblack` darkens it, and with
  `cl_screeneffects 1` the colour corrector inverts it for `inverse` (white
  lines on black) and tints it for `sildenafil`; `oldtime` has no visible
  effect on a black/white image. Screen fades or tints the engine composites
  before `HUD_Redraw` are likely washed out. VGUI panels and engine overlays
  (console, net graph, and the engine crosshair if it draws after
  `HUD_Redraw`) are drawn after the HUD pass and are not inked, so additive
  ones stay hard to see on white.
- **Tuning.** `LINEMODE_CREASE_SLOPE` (lower = more interior lines),
  `LINEMODE_LINE_SCALE` (lower = thicker lines) and `LINEMODE_DEPTH_ULPS`
  (higher = fewer far-distance lines) at the top of the file.

### 3.28 `blur` motion blur
`MUTATOR_BLUR` is client-only and lives in `cl_dll/mutator_blur.cpp`, a port
of GSChaos' `CFeatureBlur` onto the mod's mutator pattern. The server only
carries the name-table entry; no `MutatorAllowed` filter, so it is allowed in
every mode and in the Chaos pool. The HUD icon alias reuses the `drunk` rect.

- **Look.** Classic frame-feedback (accumulation) motion blur: anything that
  moves on screen, including the view itself when turning, leaves a trail
  that fades over roughly a tenth of a second. A still view stays sharp.
  The HUD is untouched.
- **One hook.** `Blur_Draw` runs at the top of `cdll_int.cpp::HUD_Redraw`
  right after `LineMode_Draw`, `DiscoMode_Draw` and `Predator_Draw` and before `gHUD.Redraw`,
  when the finished 3D frame (including the viewmodel and any Line Mode,
  disco or thermal image) is in the back buffer and the HUD is not. GSChaos hooks
  `SwapBuffers` instead, which also smears the HUD.
- **Per frame.** With the `GL_VIEWPORT` current at `HUD_Redraw` (the 2D
  full-window viewport): (1) draw the history texture as a full-viewport quad
  over the new frame with `glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)`
  and `glColor4f(1,1,1,decay)` under `GL_MODULATE`, so the frame becomes
  `decay * history + (1 - decay) * current`; (2) `glCopyTexSubImage2D` the
  result back into the history texture.
- **Decay.** GSChaos curve,
  `decay = 0.9^(frameTime * 100) * 0.66667 + 0.3`: 0.9 at 100 fps, ~0.86 at
  60 fps, ~0.93 at 200 fps (ceiling ~0.97). GSChaos derives frame time from `fps_max`; the
  port measures it with `gEngfuncs.GetAbsoluteTime()` because `fps_max` is
  only a cap (and can be 0). Tunables are `BLUR_*` at the top of the file.
- **History texture.** One `glGenTextures` name on
  `GL_TEXTURE_RECTANGLE_NV` (pixel texcoords, same target as `colorcor.cpp`
  and the portal renderer), `GL_RGB8`, nearest, clamp-to-edge, reallocated
  when the viewport size changes and re-validated with `glIsTexture`. RGB on
  purpose: GoldSrc's frame buffer alpha is not meaningful and an RGBA copy
  (as in GSChaos) would skew the blend. Nearest filtering keeps the feedback
  loop from drifting or softening a static image.
- **Reseeding.** The first active frame, a new allocation, a viewport change,
  a negative frame time or a gap above `BLUR_MAX_FRAME_GAP` (0.25 s: loading,
  alt-tab, hitches) skip the blend and only copy the current frame, like
  GSChaos' `ActivateFeature`. Every inactive frame clears the primed flag, so
  re-enabling never shows a stale image.
- **GL state.** The whole pass is wrapped in
  `glPushAttrib(ENABLE|COLOR_BUFFER|CURRENT|DEPTH_BUFFER|TEXTURE|POLYGON|TRANSFORM)`
  plus pushed projection/modelview matrices (identity, NDC quad), so the
  engine's cached texture binding, colour, blend and matrix mode are
  unchanged for the HUD/VGUI passes. Fixed-function only: no shader or
  extension entry points, assumes texture unit 0 like `colorcor.cpp` and
  `CHud::Mirror`.
- **Failure handling.** The copy is checked with `glGetError` once per texture
  allocation (after draining stale errors); a rejection (multisampled read
  buffer, no rectangle texture support) prints
  `blur: frame buffer could not be copied, effect disabled` and switches the
  effect off for the session. No-op on Xash (`g_fXashEngine`), on non-OpenGL
  renderers (`IEngineStudio.IsHardware() != 1`) and on macOS (stub).
- **Lifecycle.** Reads `MutatorEnabled(MUTATOR_BLUR)` every frame, so add,
  expiry, `clear` (254), pause/restore and late join need no
  `MsgFunc_AddMut` / expiry / `InitHUD` kickoffs. Nothing in the engine is
  modified, so nothing is restored when it ends.
- **Interactions.** `linemode` and `discomode` run first, so the line image
  is blurred and every disco colour cut leaves a fading trail.
  Effects drawn later in `HUD_Redraw` act on the blurred image (`mirror`
  flips it, `fadetoblack` darkens it, `cl_screeneffects` colour correction
  tints/inverts it) and are not themselves smeared. `drunk`/`upsidedown`
  camera motion smears heavily, by design.
- **Known limit.** Blending into an 8-bit back buffer quantizes the feedback:
  a difference of under about `0.5 / (1 - decay)` levels (~5 at 100 fps,
  ~15 at very high frame rates) can stop decaying, leaving a faint ghost
  until that area of the screen changes. Same behaviour as GSChaos.

### 3.29 `vvvvvv` gravity flip
`MUTATOR_VVVVVV` recreates VVVVVV's core mechanic: jump flips your gravity.
On a surface, jump sends the player falling to the ceiling, where they walk
upside down; jump again and they fall back to the floor. Works in single
player and multiplayer, in every mode except Prop Hunt. The HUD icon alias
reuses the `upsidedown` rect.

- **Why it works in GoldSrc.** Player hulls are axis-aligned boxes centred
  on the origin (standing ±36, ducked ±18), so the same hull fits upside
  down and collision/stuck code needs no change. All player gravity and
  ground logic lives in `pm_shared.c`, which the mod owns and which runs on
  the server and in client prediction alike. A plain negative
  `pev->gravity` is not enough: `PM_CatagorizePosition` only looks for
  ground below the player, so they would stay "airborne" on the ceiling
  (air acceleration, no friction, no steps, no jump).
- **State.** The server writes physinfo `vvv` = `1` (mutator on, not a bot)
  in `CBasePlayer::SyncGravityFlipMutator`, run every `PreThink` (after the
  game-over check), in `Spawn` and in `Restore`. The flipped state is
  `pev->fuser1 > 0`; the engine copies `fuser1` into `pmove` and back on the
  server, and `UpdateClientData` now sends `cd->fuser1` so client prediction
  starts from the same value. `pm_shared` only touches `fuser1` while `vvv`
  is on, which is why Prop Hunt (hunter shot tracker in `fuser1`) blocks the
  mutator. Turning it off (or spawning) runs `ClearGravityFlip`: `fuser1 = 0`,
  view offset back to positive, any 180 roll cleared.
- **pm_shared.** `PM_PlayerMove` sets file-local `g_flPmUp` (`-1` while
  flipped) before `PM_CheckParamters`; observers, spectators and dead
  players are reset to `fuser1 = 0`, noclip and `waterlevel >= 2` un-flip
  (swimming always uses normal gravity). Every "+Z is up" spot is scaled by
  `g_flPmUp`: gravity (`PM_AddCorrectGravity`, `PM_FixupGravityVelocity`),
  ground probe and "moving away fast" check in `PM_CatagorizePosition`,
  stair step up/down and floor normal in `PM_WalkMove`, edge-friction probe
  in `PM_Friction`, floor normals in `PM_FlyMove`, duck/unduck origin
  shift, view offset and `PM_FixPlayerCrouchStuck` direction, fall velocity,
  step-sound knee/feet points and the texture trace. Ladders are ignored
  while flipped. `PM_AddGravity` (dead/toss bodies) is unchanged.
- **Jump.** `PM_Jump`, after the swim branch: with `vvv` on, a fresh jump
  press while on ground in `MOVETYPE_WALK` toggles the flip, clears
  `onground`, sets `velocity.z` to 200 toward the new floor and plays the
  step sound. Nothing else: no normal jump, double jump or long jump.
  `CBasePlayer::Jump` only plays `PLAYER_JUMP` and returns, so the
  triple-jump flips cannot fire, and `ClimbingPhysics` (wall climb) is off.
- **Upside down = roll 180.** While flipped `PM_CheckParamters` adds 180 to
  `pmove->angles[ROLL]`. That mirrors `pmove->right`, so strafe keys follow
  the rolled screen without any client sidemove swap, and the engine copies
  it into `pev->angles`/`v_angle`. `PostThink` also forces
  `pev->angles.z = 180` (and clears a leftover roll when not flipped) so the
  engine's server-side hitboxes are upside down with the model, and
  `AddToFullPack` sends `state->angles[2] = 180` plus `EF_INVLIGHT` (lit
  from the ceiling, like ceiling turrets) for flipped players.
- **Fall damage.** `m_flFallVelocity` follows the flip. No fall damage while
  the mutator is on for that player; `m_fGravityFlipFallGrace` also skips
  the first landing after a forced un-flip (mutator expiry), so chaos ending
  does not splat players off the ceiling.
- **Client camera (`view.cpp`).** `HUD_PostRunCmd` stores the predicted
  `to->client.fuser1` in `g_iVVVVVVFlipped`; `VVVVVV_LocalFlipped()` (declared
  in `hud.h`) adds the mutator, observer and HLTV gates.
  `V_VVVVVVFlipAmount` eases 0..1 over 0.2 s (snaps on death, map change and
  hitches). `V_CalcNormalRefdef` rolls the view, viewmodel and third-person
  camera by `180 * amount`, rolls `pparams->forward/right/up` too (sound
  panning, iron sight, sway), glides the eye height through the hull during
  the roll, flips view bob and `minime`'s offset, and skips stair-step
  smoothing while flipped.
- **Client input.** Mouse X/Y (`inputw32.cpp`) and the turn/look keys
  (`CL_AdjustAngles`) invert while flipped, XOR'd with
  `mirror`/`upsidedown`/`topsyturvy`. Strafe keys are not swapped (pm does
  it). While the mutator is on `CL_AdjustAngles` also zeroes view roll: a
  server `fixangle` (portal, loopback) copies `pev->angles` with its 180
  roll, which the stock ±50 clamp would otherwise leave at 50 forever.
- **Player model (`StudioModelRenderer.cpp`).** `StudioDrawPlayer` treats a
  normalized roll in (90, 270) as flipped (the local player uses
  `VVVVVV_LocalFlipped()` and gets roll 180 or 0 forced). For flipped
  players the pitch handed to `StudioPlayerBlend` is negated and the four
  torso yaw controllers are mirrored (`255 - c`), because aim blend and
  torso twist are model-space and would otherwise point the wrong way on an
  upside down body.
- **Bots.** `vvv` is `0` for `FL_FAKECLIENT` (grave_bot jumps to navigate
  and has no ceiling waypoints), so bots move normally.
- **Known limits.** The flip transition itself is unanimated for other
  players beyond engine angle interpolation; client-side event effects
  (shell ejection) use unrolled angles; maps with open sky let players walk
  on the sky brush; floating name/health bars stay above the origin.

### 3.30 `discomode` GoldenEye 007 GameShark disco colours
`MUTATOR_DISCOMODE` is client-only and lives in
`cl_dll/mutator_discomode.cpp`: a file-local class `CDiscoMode` with one
static instance, reached through `DiscoMode_CaptureScene` /
`DiscoMode_Draw` (declared in `hud.h`). The server only carries the
name-table entry; no `MutatorAllowed` filter, so it is allowed in every mode
and in the Chaos pool. The HUD icon alias reuses the `inverse` rect.

- **What it recreates.** A GoldenEye 007 GameShark code that made the game
  "flash rapidly with shifting, psychedelic colors". The N64 drew level and
  character polygons as `TEXEL0 * SHADE` with per-vertex shade colours, so
  scrambling those colours repaints every polygon in a bright colour that
  changes every frame while the texture still shows through. Only the look
  is simulated; nothing from the game is used.
- **Look.** Every polygon (world, brush entities, players, monsters, items,
  the viewmodel) is painted one fully saturated solid colour, mostly flat
  with faint texture and lighting detail. The palette cuts to a new one
  `DISCOMODE_BEAT_HZ` (10) times a second with a short brightness kick, and
  the hues keep rotating between cuts. About half of the beats
  (`DISCOMODE_RAINBOW_CHANCE`) also sweep a world-space rainbow (random
  direction, 128..512 unit wavelength) across every surface. Sprites, beams
  and particles take the colour of the surface behind them. The HUD is
  untouched.
- **Two hooks.** Same split as `linemode`. `DiscoMode_CaptureScene` runs
  from `tri.cpp::HUD_DrawNormalTriangles` right after
  `LineMode_CaptureScene` and records `GL_VIEWPORT`, `GL_DEPTH_RANGE`,
  `GL_PROJECTION_MATRIX` and `GL_MODELVIEW_MATRIX` (the world view matrix at
  that point); non-perspective passes are skipped and the largest viewport
  wins. `DiscoMode_Draw` runs at the top of `cdll_int.cpp::HUD_Redraw`
  between `LineMode_Draw` and `Predator_Draw` (then `Blur_Draw`): it copies that viewport's colour
  (`GL_RGB8`, unit 1) and depth (`GL_DEPTH_COMPONENT24`, unit 0) into
  nearest-filtered `GL_TEXTURE_2D` textures and draws one full-screen
  GLSL 1.10 quad over it. The capture flag is consumed every `HUD_Redraw`.
- **Plane per pixel.** Depth is normalized by the captured depth range (so
  `gl_ztrick` works) and unprojected to a view-space position with
  `P[0]`, `P[5]`, `P[8]`, `P[9]`, `P[10]` and `P[14]`. The normal is the
  cross product of a horizontal and a vertical tangent; each tangent is a
  one-sided difference toward the neighbour whose two-sample extrapolation
  lands closest to the centre depth, so pixels on a polygon edge keep their
  own polygon's normal. The sample distance is
  `max(1, round(viewportHeight / 720))` pixels. Normal and position go to
  world space through the modelview rotation columns, and a world normal
  within about 5° of an axis (`DISCOMODE_AXIS_SNAP`) is snapped to it, so
  depth noise cannot speckle the axial brushwork most maps are made of.
- **Colour.** `hue = phase + dot(n, palette.xyz) + dot(n, p) * palette.w +
  dot(p, sweep.xyz) * sweep.w`, with `p` the world position relative to the
  eye at the start of the beat. That anchor keeps every plane on one hue for
  the whole beat even while the player moves, and keeps shader coordinates
  small. `palette.xyz` gives the axes hues of ±1/12, ±3/12 and ±5/12
  (shuffled, random signs, sometimes times 5), so the six faces of an axial
  box always land on six different hues; `palette.w` (1/256..1/48 per unit,
  random sign) separates parallel planes such as stair treads. The scene
  pixel is 75% desaturated (`DISCOMODE_DESATURATE`), pulled halfway to mid
  grey (`DISCOMODE_DETAIL` 0.5; 0 = flat colour, 1 = full texture) and
  multiplied by the hue with a 2x gain, the N64-style modulate. Each beat
  starts `DISCOMODE_FLASH` (35%) brighter and fades back; the hue phase turns
  at `DISCOMODE_CYCLE_HZ` (0.75/s).
- **Beat clock.** `gEngfuncs.GetAbsoluteTime()`, so it keeps flashing while
  the game is paused. Palettes are rolled locally with the engine RNG, so
  every client sees its own colours and nothing goes over the network.
- **GL plumbing.** Its own copy of the `linemode` GL 2.0 loader (adds
  `glUniform3f` / `glUniform4f`); the program is built lazily and
  re-validated with `glIsProgram`, texture names with `glIsTexture`. Each
  draw saves `GL_CURRENT_PROGRAM`, `GL_ACTIVE_TEXTURE` and unit 1's
  `GL_TEXTURE_BINDING_2D` (rebound explicitly, the engine caches it for
  lightmaps), and wraps the pass in the same `glPushAttrib` mask as
  `linemode`.
- **Failure handling.** Missing entry points, compile/link errors (info log
  printed) or a rejected copy (checked with `glGetError` once per
  allocation) print `discomode: <reason>, effect disabled` and turn the
  effect off for the session. No-op on Xash (`g_fXashEngine`), on non-OpenGL
  renderers (`IEngineStudio.IsHardware() != 1`) and on macOS (stubs).
- **Lifecycle.** Both hooks read `MutatorEnabled(MUTATOR_DISCOMODE)` every
  frame, so add, expiry, `clear` (254), pause/restore and late join need no
  kickoffs. Nothing in the engine is modified.
- **Interactions.** `linemode` runs first: its white faces take the beat's
  colours and its black ink turns into dark shades of them. `blur` runs
  after, so each colour cut leaves a fading trail. Later passes (`mirror`,
  `fadetoblack`, `cl_screeneffects` colour correction for
  `inverse`/`oldtime`/`sildenafil`) act on the disco image; `oldtime` greys
  it out again. `myfavtexture` only changes the detail under the colours.
- **Photosensitivity.** Full-screen colour cuts at 10 Hz are the point of
  the effect, but that rate can trigger photosensitive seizures, so the
  `readme.txt` and `server_commands.txt` entries say "rapid flashing". Lower
  `DISCOMODE_BEAT_HZ` and `DISCOMODE_FLASH` to tone it down.
- **Mode filters.** None; all filter sites in §3.4 reviewed 2026-10-17. It
  is client-only and touches no `pev` field, loadout, round state or
  objective. In Prop Hunt, props and real items are the same model and get
  coloured by the same per-plane rule, so nothing gives a prop away. Glow
  shells and team tints (CtF, CtC, Busters, Loot, Cold Skull) lose their
  colour but keep their brightness, which `oldtime` already does in every
  mode. The name contains no blocked name and is inside none. Accepted side
  effects: the `DISCOMODE_DETAIL` floor lifts black to mid-bright colour, so
  `lightsout` and dark map corners become readable, and halved luminance
  contrast makes translucent players (Shidden dealters, `invisible`) a little
  harder to spot.
- **Known limits.** Colour is per plane, not per BSP face, so coplanar faces
  share one colour. Features thinner than twice the sample distance and very
  distant sloped surfaces can speckle. The viewmodel's squeezed depth range
  makes its reconstructed positions wrong but still planar per facet, so it
  gets solid facet colours that shift as the view turns.

### 3.31 `xray` GoldenEye 007 GameShark see-through geometry
`MUTATOR_XRAY` is client-only and lives in `cl_dll/mutator_xray.cpp`: a
file-local class `CXRay` with one static instance behind the `XRay_*` hooks
declared in `hud.h`. The server only carries the name-table entry and the
Prop Hunt block. The HUD icon alias reuses the `invisible` rect.

- **What it recreates.** A GoldenEye 007 GameShark code that "disabled or
  heavily glitched the standard texture drawing layers on walls, floors, and
  ceilings", so solid surfaces looked transparent or semi-translucent and the
  rooms and characters behind them showed through. Only the look is
  simulated.
- **Look.** The world and brush entities (doors, `func_wall`, breakables,
  trains) within `XRAY_PEEL_DISTANCE` (384 units of eye-space depth) turn
  see-through: faces at `XRAY_SURFACE_ALPHA` (40%), their creases and
  silhouettes at `XRAY_EDGE_ALPHA` (85%) so near walls read as panes of
  glass, ramping back to solid between `XRAY_FADE_START` (half, 192 units)
  and 384 units. Behind them show the rest of the map as cut-away rooms
  (back faces are culled), players, monsters, items and sprites, over black
  void where there is no geometry. The viewmodel and HUD are unchanged.
- **Why two views.** The engine draws the world itself, opaque and depth
  writing, with no client hook in between, and a post-process only sees what
  was drawn. So the view is rendered twice a frame through the engine's
  `ref_params_t::nextView` loop, the same loop the spectator inset and the
  portal renderer use.
- **Per frame.**
  1. `XRay_RequestSecondView` (last in `view.cpp::V_CalcRefdef`) runs only
     for the normal player view: not for intermission, spectators/HLTV
     (their inset owns `nextView`), `onlyClientDraw`, or when another
     feature has already chained a view (portal passes come first and xray
     chains after the last one). It builds the shader if needed, saves the
     final `ref_params_t` and sets `nextView = 1`.
  2. The first view renders normally; `XRay_NormalTriangles` captures its
     viewport, depth range and projection.
  3. The engine calls `V_CalcRefdef` again. `XRay_BeginSecondView` (first in
     `V_CalcRefdef`) restores the saved params instead of running
     `V_CalcNormalRefdef` again (punch decay, bob and step smoothing must not
     tick twice), sets `nextView = 0`, copies the finished first view's
     colour (`GL_RGB8`, unit 1) and depth (`GL_DEPTH_COMPONENT24`, unit 0),
     clears the colour inside the viewport to black, enables
     `GL_CLIP_PLANE0 = (0, 0, -1, -384)` (specified under an identity
     modelview, so it stays in eye space whatever matrices the engine loads)
     and writes `r_novis` `.value = 1`.
  4. In the second view `R_MarkLeaves` marks every leaf and the world and
     solid brush entities are drawn minus everything nearer than 384 units.
     The `GameStudioModelRenderer.cpp` wrappers turn the clip plane off
     around every studio model, so models are never peeled.
     `XRay_NormalTriangles` then turns the clip plane off and restores
     `r_novis`, so transparent entities, beams and the mod's particles draw
     in both views.
  5. `XRay_TransparentTriangles` (last in `HUD_DrawTransparentTriangles`)
     draws one full-screen GLSL 1.10 quad with the first view's colour and a
     per-pixel opacity, blended `SRC_ALPHA, ONE_MINUS_SRC_ALPHA` over the
     second view.
  6. The engine draws the viewmodel (identical in both views) on top.
- **Opacity.** From the first view's depth `d` (normalized by its depth
  range): `dist = P[14] / (2d - 1 + P[10])`,
  `opacity = max(mix(0.4, 1, smoothstep(192, 384, dist)), edge * 0.85)`.
  `edge` is the `linemode` second-difference crease test (§3.27) with the
  same threshold, noise floor and resolution-scaled line weight; samples that
  touch the viewmodel are ignored so the gun gets no solid halo. Pixels with
  `d <= XRAY_VIEWMODEL_DEPTH` (0.3, the viewmodel's squeezed range) are
  copied opaque. At the peel distance both views agree, so there is no seam.
- **Why the blend is inside the 3D frame.** Engine screen fades
  (`UTIL_ScreenFade`, `sleepy`) are drawn after the views, before
  `HUD_Redraw`. Blending at `HUD_Redraw` would lay the unfaded first view
  back over them.
- **Second-view draws only render.** The wrappers strip `STUDIO_EVENTS` (no
  doubled muzzle flashes, shells or event sounds), skip `StudioDrawPlayer`
  under `sanic` (it only steers per-player temp sprites), and restore each
  player's `gaitframe` / `gaityaw` / `prevgaitorigin` after the draw so idle
  legs do not animate at double speed. The `w_battery` glow dlight in
  `StudioDrawModel` is skipped in the second view.
- **GL state.** Same loader and failure pattern as `linemode` /
  `discomode`. The copy and the blend save `GL_CURRENT_PROGRAM`, the active
  unit and unit 1's binding and run inside `glPushAttrib`; the clip plane is
  set outside it. Clip plane and `r_novis` are also cleared by
  `XRay_EndFrame` at the top of `HUD_Redraw` and whenever `V_CalcRefdef`
  finds that a requested view never came, so neither can leak into 2D
  drawing or the next frame.
- **Failure handling.** Missing entry points, compile/link errors (info log
  printed) or a rejected copy (checked once per texture allocation) print
  `xray: <reason>, effect disabled` and turn the effect off for the session;
  a rejected copy also leaves that second view unpeeled, so the frame looks
  normal. No-op on Xash (`g_fXashEngine`), on non-OpenGL renderers and on
  macOS (stubs). Without an `r_novis` cvar it still works, but only leaves in
  the PVS are drawn, so more of what lies behind walls is void.
- **Lifecycle.** All hooks read `MutatorEnabled(MUTATOR_XRAY)` every frame;
  add, expiry, `clear` (254), pause/restore and late join need no kickoffs.
  `r_novis` is only forced from the start of the second view to its
  `HUD_DrawNormalTriangles`.
- **Interactions.** `linemode`, `discomode` and `blur` run at `HUD_Redraw`
  on the blended image; `linemode` and `discomode` read the second view's
  depth, so they trace and colour the peeled layer (what is behind the near
  walls, plus models). `myfavtexture`, `fog` and `lightsout` apply to both
  views. `invisible`, the cloak rune and Shidden dealters keep their render
  modes and stay hard to see through a 40% wall. While `nobackgrounds` is on
  `CXRay::Active()` returns false: both use `GL_CLIP_PLANE0`, and with no
  world drawn there is nothing to peel (§3.33).
- **Cost.** Two scene renders a frame, the second over the whole map (no
  PVS), plus two full-screen copies and one blend.
- **Mode filters.** Blocked in Prop Hunt (`CHalfLifePropHunt::MutatorAllowed`):
  hunters would see props through walls, and `StudioDrawPlayer` lowers a
  prop's entity origin by 36 units on every draw, so a second draw would put
  it 72 units down. All other filter sites in §3.4 reviewed 2026-10-18: no
  block needed. It is client-only and touches no `pev` field, loadout, round
  state or objective; seeing through walls is symmetric for both teams in
  CtF, CtC, KtS, Cold Spot and Cold Skull, and for everyone in FFA, Arena,
  LMS, Chilldemic, Horde and Jesus vs Santa. Shidden dealters stay
  `kRenderTransAlpha`. The name contains no blocked name and is inside none.
- **Known limits.** The peel is one plane at a fixed depth: everything
  nearer than 384 units turns see-through at once (including the floor at
  your feet) and only geometry beyond it shows through, so rooms in between
  are skipped. The server only sends entities in each player's PVS, so
  players and items in sealed-off rooms are missing from rooms drawn behind
  walls. Brush entities with a render mode (glass, fences, `func_illusionary`,
  water) are drawn with the transparent entities, after the clip plane is
  off, so they stay as they are. Engine particles drawn after
  `HUD_DrawTransparentTriangles` are not covered by the blend: near ones draw
  slightly brighter, ones behind the near walls show at full strength.

### 3.32 `virtualboy` Nintendo Virtual Boy display
`MUTATOR_VIRTUALBOY` is client-only and lives in
`cl_dll/mutator_virtualboy.cpp`: a file-local class `CVirtualBoy` with one
static instance behind `VirtualBoy_CaptureScene` / `VirtualBoy_Draw` /
`VirtualBoy_DrawHud` (declared in `hud.h`). The server only carries the
name-table entry and the Shidden block. The HUD icon alias reuses the
`oldtime` rect.

- **What it recreates.** Nintendo's 1995 Virtual Boy: a 384x224 display of
  red LEDs on black with four shades (off and three brightness levels), on
  which many games drew their worlds as red wireframes (Red Alarm). Only the
  look is simulated: no stereoscopic 3D and no flicker.
- **Grid.** The 3D view is redrawn as square LED cells of
  `round(viewportHeight / VIRTUALBOY_ROWS)` whole pixels (224 rows, min 1):
  216 rows of 384 cells at 1920x1080, 240 rows at 720p and 1440p. The grid is
  centred in the viewport, with partial cells at the edges. Every pixel of a
  cell gets the same shade.
- **Fill.** Four colour taps around the cell centre (a quarter cell apart)
  are averaged to luminance, lifted by `pow(l, VIRTUALBOY_GAMMA)` (0.8) times
  `VIRTUALBOY_GAIN` (1.4) because most maps are dark, and quantized to shades
  0..`VIRTUALBOY_FILL_LEVELS` (2) with a 4x4 ordered (Bayer) dither in cell
  space (`VIRTUALBOY_DITHER` 1 = full, 0 = plain rounding). Surfaces never
  reach the brightest shade; it is kept for the wires.
- **Wires.** The `linemode` depth test (§3.27) at the cell centre, with
  samples half a cell away, so edges come out about one cell wide. Same
  crease threshold (`VIRTUALBOY_CREASE_SLOPE` 0.5) and noise floor
  (`VIRTUALBOY_DEPTH_ULPS` 6). Full ink lights shade 3 up close and fades to
  shade 2 (`VIRTUALBOY_WIRE_FAR_LEVEL`) between 512 and 2048 units of
  eye-space distance (from depth, as in `xray`); weak creases round to the
  dimmer shades. A cell shows the brighter of fill and wire.
- **Colour and LEDs.** Shades 1..3 are LED brightness
  `VIRTUALBOY_SHADE_1..3` (0.30, 0.60, 1.00) in pure red `(r, 0, 0)`. On cells
  of 3+ pixels the last `max(1, cell / 5)` pixel rows and columns are darkened
  (`VIRTUALBOY_ROW_GAP` 55% between LED rows, `VIRTUALBOY_COLUMN_GAP` 25%
  between mirror scan columns), and a vignette darkens the corners by up to
  `VIRTUALBOY_VIGNETTE` (50%), the inside of the visor.
- **Three hooks.** `VirtualBoy_CaptureScene` runs from
  `tri.cpp::HUD_DrawNormalTriangles` right after `Predator_CaptureScene` and
  records the viewport, depth range, `P[10]`, `P[14]`, `far/(far-near)` and
  the view-space tangent per pixel (perspective passes only, largest viewport
  wins, like `linemode`). `VirtualBoy_Draw` runs at the top of
  `cdll_int.cpp::HUD_Redraw` right after `Blur_Draw`: it copies that
  viewport's colour (`GL_RGB8`, unit 1) and depth (`GL_DEPTH_COMPONENT24`,
  unit 0) into nearest-filtered `GL_TEXTURE_2D` textures and draws one
  full-screen GLSL 1.10 quad. `VirtualBoy_DrawHud` runs right after
  `gHUD.Redraw`, before the `cl_screeneffects` colour corrector, and only on
  frames whose 3D pass ran: it copies the window (current `GL_VIEWPORT`) into
  a third texture and redraws it as `(max(r, g, b), 0, 0)`. The 3D view is
  already pure red, so nothing changes there; every `CHud` element (numbers,
  icons, chat, radar, status icons, `nohud`'s icon, `fadetoblack`'s
  overlay) turns red at its own brightness, so it stays readable. Both
  passes share one program; `u_hud` picks the branch.
- **Why last.** It is the display, so it runs after `linemode`, `discomode`,
  `predator` and `blur`: whatever they drew ends up as four red shades, and `blur`'s
  history keeps the pre-display image.
- **GL plumbing.** Same GL 2.0 loader, lazy program build, `glIsProgram` /
  `glIsTexture` revalidation and `glPushAttrib` mask as `discomode`; each
  pass saves `GL_CURRENT_PROGRAM`, the active unit and unit 1's binding and
  rebinds unit 1 explicitly. Each copy target (scene colour, scene depth, HUD
  colour) is specified on first use and on resize, and that first copy is
  checked with `glGetError`.
- **Failure handling.** Missing entry points, compile/link errors (info log
  printed) or a rejected copy print `virtualboy: <reason>, effect disabled`
  and turn the effect off for the session; the HUD pass never runs without
  the 3D pass. No-op on Xash (`g_fXashEngine`), on non-OpenGL renderers and
  on macOS (stubs).
- **Lifecycle.** All hooks read `MutatorEnabled(MUTATOR_VIRTUALBOY)` every
  frame; add, expiry, `clear` (254), pause/restore and late join need no
  kickoffs. Nothing in the engine is modified.
- **Interactions.** `linemode` turns the fill flat mid red with dark creases,
  and the wires light the same creases on top. `discomode` survives only as
  its brightness flashes in the fill. `blur` trails show in the fill.
  With `xray` the fill is the blended image and the wires trace the peeled
  second view's depth. Engine screen fades and `UTIL_ScreenFade` flashes are
  drawn before `HUD_Redraw`, so they become red shades. `mirror` (inside
  `gHUD.Redraw`) flips the red image. The colour corrector runs after both
  passes: `oldtime` greys the red, `inverse` turns it into cyan on white and
  `sildenafil` tints it.
- **Cost.** Scene pass: two copies and one full-screen draw with 4 colour and
  9 depth taps per pixel. HUD pass: one copy and one single-tap draw.
- **Mode filters.** Blocked in Shidden (`CHalfLifeShidden::MutatorAllowed`):
  dealters are `kRenderTransAlpha` at renderamt 50+ (`player.cpp`), GoldSrc
  writes depth for translucent studio models, and the wires would draw a
  bright outline around every dealter while the fill hides their faint
  body. All other filter sites in §3.4 reviewed 2026-10-20: no block needed.
  It is client-only and touches no `pev` field, loadout, round state or
  objective. Team colours (CtF, CtC, Teamplay, Busters, Cold Skull glow
  shells, team-coloured HUD) lose their hue but keep their brightness, which
  `oldtime` already does in every mode; the VGUI scoreboard keeps its
  colours. In Prop Hunt props and real objects are drawn once, the same way,
  so nothing gives a prop away (unlike `xray`). `invisible` and cloak rune
  players get the same outline; those are opt-in combinations and are not
  blocked. The name contains no blocked name and is inside none. `linemode`
  and `discomode` likely expose Shidden dealters the same way; left for the
  regression pass (§9 step 6).
- **Known limits.** VGUI panels (scoreboard, menus, vote panels, MOTD,
  cookie wall, BSOD) and engine overlays (console, net graph) are drawn by
  the engine after `HUD_Redraw` and keep their colours. HUD drawn over a
  shade-3 cell cannot be told apart from it. The dither pattern is fixed to
  the screen, so it crawls a little over moving surfaces. Sprites, beams and
  particles do not write depth, so they only show in the fill.

### 3.33 `nobackgrounds` GoldenEye 007 GameShark no background
`MUTATOR_NOBACKGROUNDS` is client-only and lives in
`cl_dll/mutator_nobackgrounds.cpp`: file-local state behind six
`NoBackgrounds_*` hooks declared in `hud.h`. The server only carries the
name-table entry and the Prop Hunt and Shidden blocks. The HUD icon alias
reuses the `lightsout` rect.

- **What it recreates.** The GoldenEye 007 GameShark code that stopped the
  level geometry from drawing: characters, vehicles, doors, glass and other
  objects float over the flat colour under the level's sky. Only the look is
  simulated; the world still blocks movement, bullets and line of sight
  checks on the server, in `pm_shared` and for bots.
- **What is hidden.** Everything the engine draws between `R_Clear` and
  `HUD_DrawNormalTriangles` except studio models: the world (walls, floors,
  ceilings, `func_detail` and anything else compiled into worldspawn), the
  sky, world water and world decals (bullet holes, sprays). None of it
  writes depth, so models behind walls show.
- **What still draws.** Studio models (players, monsters, items, weapons,
  `env_model` / `cycler` props, gibs, temp entity models), every brush
  entity (`func_door`, `func_wall`, `func_breakable`, `func_train`, glass,
  `func_water`, `func_illusionary`), sprites, beams, particles, the
  viewmodel and the HUD.
- **Per view.**
  1. `NoBackgrounds_BeginView` runs last in `view.cpp::V_CalcRefdef`, after
     `XRay_RequestSecondView`, so it covers the normal view and every
     portal renderer pass. It does nothing for `onlyClientDraw` (overview
     map), spectators and HLTV (`pparams->spectator`, `g_iUser1`,
     `IsSpectateOnly`; their inset owns `nextView`), Xash, non-OpenGL
     renderers or when the mutator is off. Otherwise it clears the colour
     buffer to the backdrop (scissor off, inside `glPushAttrib`) and enables
     `GL_CLIP_PLANE0 = (0, 0, 0, -1)`, specified under an identity
     modelview. `-w < 0` for every vertex, so nothing passes.
  2. The engine clears depth (`gl_clear 0` leaves colour alone, which is why
     step 1 clears it) and draws the world and the solid entity list. The
     `GameStudioModelRenderer.cpp` wrappers (`R_StudioDrawModel`,
     `R_StudioDrawPlayer`) turn the plane off around every studio draw
     (`NoBackgrounds_BeginStudio` / `EndStudio`).
  3. `NoBackgrounds_NormalTriangles`, first in
     `tri.cpp::HUD_DrawNormalTriangles`, turns the plane off. Transparent
     entities, beams, particles and the viewmodel draw normally after it.
  4. `NoBackgrounds_EndFrame` at the top of `HUD_Redraw` turns it off again
     in case a view never reached `HUD_DrawNormalTriangles`, and undoes the
     render mode moves below.
- **Brush entities and sprites.** The engine draws opaque brush entities
  and sprites in the same list as studio models, between the world and
  `HUD_DrawNormalTriangles`, with no client callback, and sprites never go
  through the studio wrappers. `NoBackgrounds_AddEntity` (in
  `entity.cpp::HUD_AddEntity`, every frame) switches every `ET_NORMAL`
  (packet), `ET_TEMPENTITY` (client temp entity) and `ET_FRAGMENTED`
  (static, split across BSP leaves) entity with a `mod_brush` or
  `mod_sprite` model and `kRenderNormal` to `kRenderTransAlpha` (Hammer
  "Solid") with `renderamt = 255`. That moves it to the transparent pass,
  after the plane is off, still opaque (brushes lit and depth writing).
  The amount has to be set: normal-mode entities often carry 0, and the
  engine skips transparent entities with no blend. `ET_BEAM` is skipped
  because beams keep their beam type and flags in `rendermode`; `ET_PLAYER`
  is always a studio model. Entities that already have a render mode are
  untouched. This keeps `sanic` working: its per-player sprite is a
  `kRenderNormal` temp entity created in `StudioDrawPlayer` instead of the
  model.
- **Undoing the move.** Temp and static entities are client owned, so no
  server update would put them back. Each moved entity and its old amount
  are recorded (up to `NOBACKGROUNDS_MAX_MOVED`, 2048 a frame), and
  `NoBackgrounds_EndFrame` restores `kRenderNormal` and the amount after
  the frame, unless something else changed the entity in between (the
  `sanic` death fade sets its own `kRenderTransAlpha` amount, which is
  kept). The next frame moves it again.
- **Backdrop.** `CFog::GetActiveColor` (new, `fog.cpp`) returns the current
  fog colour while `gmsgFog` has set a start or end distance (the `fog`
  mutator, `env_fog`); then the backdrop is that colour and models fade into
  it. Otherwise it is `NOBACKGROUNDS_BACKDROP_R/G/B` (0.09, 0.24, 0.50),
  the GoldenEye blue under the sky.
- **Lifecycle.** All hooks read `MutatorEnabled(MUTATOR_NOBACKGROUNDS)`
  every frame; add, expiry, `clear` (254), pause/restore and late join need
  no kickoffs. Nothing in the engine is modified.
- **Interactions.** `xray` stays off while both are on (`CXRay::Active()`).
  `linemode`, `discomode`, `predator`, `blur` and `virtualboy` run on the result:
  `linemode` and `virtualboy` trace only models and brush entities, the
  backdrop is far depth. `myfavtexture` only shows on brush entities.
  `lightsout` darkens the models; the backdrop stays. `invisible` and cloak
  rune players are easier to spot against the flat backdrop; those are
  opt-in combinations.
- **Cost.** One colour clear per view. The world is still sent to the GPU
  and clipped, so frame rate is about the same as without the mutator.
- **Mode filters.** Blocked in Prop Hunt
  (`CHalfLifePropHunt::MutatorAllowed`): with no walls every prop in the
  PVS is in plain sight from anywhere, as with `xray`. Blocked in Shidden
  (`CHalfLifeShidden::MutatorAllowed`): the dealters' `kRenderTransAlpha`
  bodies stand out against a flat backdrop and through every wall. All
  other filter sites in §3.4 reviewed 2026-10-21: no block needed. It is
  client-only and touches no `pev` field, loadout, round state or
  objective; seeing across the map is symmetric for both teams in CtF, CtC,
  KtS, Cold Spot, Cold Skull, Busters and Teamplay, and for everyone in
  FFA, Arena, LMS, Chilldemic, Gun Game, Instagib, Loot, Horde, Jesus vs
  Santa and Snowball. Single player is allowed (the GameShark code was a
  single player cheat), though ledges, pits and hazards in worldspawn are
  invisible. The name contains no blocked name and is inside none.
- **Known limits.** The server only sends entities in each player's PVS,
  so objects pop in and out as the PVS changes, much like GoldenEye's
  rooms. Spectators, HLTV and the overview map see the normal world.
  Masked (`{`) textures on brush entities that had `kRenderNormal` now cut
  out their transparent pixels, and opaque sprites may cut out pixels by
  alpha too. With `gl_clear 1` the engine clears the
  colour again after `V_CalcRefdef`, so the backdrop is the engine's clear
  colour instead.

### 3.34 Movement mutators (`autorun`, `backwards`, `ducked`, `fly`, `heavy`, `noduck`, `nojump`, `pinball`, `planted`, `pogo`)
Ten mutators that change how players move: `nojump` (no one can jump),
`noduck` (no one can crouch), `ducked` (everyone is held crouched),
`autorun` (forward is always held; you can only steer and strafe), `fly`
(noclip-style flight that still collides), `backwards` (movement keys
swapped), `heavy` (double gravity), `planted` (no moving while a fire button
is held), `pinball` (hard wall hits bounce you back) and `pogo` (every
landing jumps again). They all live in shared movement (`pm_shared.c`),
which runs on the server and in client prediction, so the client needs
nothing beyond the name and icon entries. HUD icons reuse the `megarun`
(autorun), `mirror` (backwards), `minime` (ducked), `noclip` (fly),
`astronaut` (heavy), `stahp` (noduck, nojump), `ricochet` (pinball),
`turrets` (planted) and `superjump` (pogo) rects.

- **State.** `CBasePlayer::SyncMoveMutators` (top of every `PreThink`, and
  in `Spawn` and `Restore`) builds the `MV_*` bits from `pm_shared.h`
  (`MV_NOJUMP`, `MV_NODUCK`, `MV_DUCKED`, `MV_FLY`, `MV_AUTORUN`,
  `MV_BACKWARDS`, `MV_HEAVY`, `MV_PLANTED`, `MV_PINBALL`, `MV_POGO`) into
  `m_iMoveMutators` and writes them to physinfo `mv` when they change.
  `noduck` wins over `ducked`. Bots (`FL_FAKECLIENT`) never get `fly`,
  `autorun` or `backwards`: grave_bot steers by its waypoints and stops for
  lifts and doors. During intermission (`g_fGameOver`) every bit is 0,
  because a forced duck would count as the button press that ends the
  intermission (`m_iEndIntermissionButtonHit`).
- **pm_shared.** `PM_ApplyMoveMutators`, first thing in `PM_PlayerMove`,
  reads `mv` (treated as 0 for spectators, observers, limbo `iuser3 > 0` and
  the dead) and edits `pmove->cmd` before `PM_CheckParamters`: `nojump`
  clears `IN_JUMP` out of deep water (jump still swims up at
  `waterlevel >= 2`), `noduck` clears `IN_DUCK`, `ducked` sets it, and
  `autorun` sets `forwardmove` to `pmove->maxspeed`, which
  `PM_CheckParamters` scales down to the player's own speed and still
  zeroes for `FL_FROZEN` / `FL_ONTRAIN`. `PM_Duck` then crouches and
  uncrouches as usual: switching `noduck` on (or `ducked` off) stands the
  player up as soon as there is headroom. Ladders read the move buttons, not
  `forwardmove`, so `autorun`, `backwards`, `planted` and hitstun edit
  `IN_FORWARD` / `IN_BACK` / `IN_MOVELEFT` / `IN_MOVERIGHT` too. Order:
  nojump, noduck/ducked, autorun, backwards (so autorun + backwards runs
  backwards for ever), then planted/hitstun, which win over everything.
  `g_bPmJumpBlocked` records that nojump, planted or hitstun took jump
  away, so `pogo` does not put it back.
- **Server buttons.** pm only edits its own copy of the usercmd, so
  `CBasePlayer::ApplyMoveMutatorButtons` (top of `PreThink`, before
  `m_afButtonPressed` is computed) applies the same edits to
  `pev->button` for alive, active players. Jump-driven code (`Jump`, the
  triple-jump flips, `ClimbingPhysics`), duck animations and the forward
  double-tap slide all see the filtered buttons. `autorun` sets
  `IN_FORWARD` and clears `IN_BACK`, so the double-tap slide cannot fire
  and a driven `func_vehicle` keeps accelerating. `backwards` swaps
  forward/back and left/right, `planted` and hitstun clear the move buttons
  and jump, and `pogo` sets `IN_JUMP` while on the ground (so the jump
  animation and triple-jump count still run).
- **backwards.** `forwardmove` and `sidemove` are negated and the move
  buttons swapped. Mouse and turn keys are untouched.
- **heavy.** `PM_AddCorrectGravity` and `PM_FixupGravityVelocity` multiply
  the player's gravity by `PM_HEAVY_GRAVITY` (2). Jump speed is unchanged,
  so jumps reach half the height, and the same drop lands twice as fast,
  so fall damage comes sooner. Stacks with `astronaut` (`sv_gravity`) and
  `stomponhead` (`pev->gravity`).
- **planted.** While `IN_ATTACK` or `IN_ATTACK2` is held, forward, side and
  up moves are zeroed and jump (and fly rise/sink) is cleared, on the
  ground, in the air and in water. Momentum is kept, so friction stops a
  grounded player.
- **pinball.** `PM_FlyMove` records the last wall plane it hit
  (`|normal.z| < 0.7`) in `g_vPmWallNormal`. After the walk/air move (and
  in `PM_FlyMutatorMove`), `PM_PinballBounce` compares the velocity from
  before the move with the result: if the player was going into the wall
  faster than `PINBALL_MIN_SPEED` (150) and the move took most of that
  away, the speed into the wall is replaced by a kick away from it of
  1.5x the impact speed (`PINBALL_BOUNCE`, at least `PINBALL_MIN_KICK`
  450), keeping the speed along the wall. In the walk/air move the player
  is also popped `PINBALL_HOP` (200) off the floor and `onground` cleared:
  first playtest showed a plain mirror died at once on the ground, because
  friction and ground acceleration (holding forward into the wall) ate it
  within a few frames, while in the air both are weak. Fly gets the kick
  without the hop.
  Slower hits slide as usual, and stairs keep their speed (the step-up move
  is not stopped), so they never bounce. Underwater movement is unchanged.
- **pogo.** In the not-underwater walk branch, while on the ground (not on a
  ladder, not `FL_FROZEN`, jump not blocked) `IN_JUMP` is forced and
  `oldbuttons` cleared, so `PM_Jump` fires on every landing at the normal
  jump height. `PM_PreventMegaBunnyJumping` still caps the speed. The
  in-air double jump still needs a real press. With `vvvvvv` every landing
  flips gravity.
- **nojump.** Besides the jump itself, the in-air double jump and the
  ladder jump-off (all in `PM_Jump` / the ladder branch), the four flips
  and the hurricane kick (`Start*Flip`, `StartHurricaneKick`, which launch
  the player 300-400 units/s up) return early, and wall climb needs
  `IN_JUMP`. `vvvvvv` uses jump as its only control, so it does nothing
  while `nojump` is on.
- **fly.** `PM_Flying()` is true while `MV_FLY` is set, the player is in
  `MOVETYPE_WALK` (or the ladder `MOVETYPE_FLY`, which `PM_PlayerMove` turns
  back into WALK) and not driving a train. While flying, ladders are not
  detected, a `vvvvvv` flip is undone, and the `MOVETYPE_WALK` case runs
  `PM_FlyMutatorMove` instead of gravity, `PM_Jump` and walk/air movement
  (it first clears `waterjumptime` and `FL_WATERJUMP`: a water jump in
  progress would block `PM_Accelerate`, and only the walk branch counts it
  down, so a player who turns fly on mid water-jump could not steer):
  - friction on every axis (`sv_friction * pev->friction`, so `ice` makes
    flight slippery), then `PM_Accelerate` toward the view direction
    including pitch, like noclip. Jump adds `maxspeed` up, duck adds
    `maxspeed` down while airborne, using the buttons as the client sent
    them (`g_iPmFlyButtons`), so they work under `nojump`, `noduck` and
    `ducked`. `FL_FROZEN` blocks rise and sink. `megarun` (`haste`) scales
    the speed by 1.5.
  - on a floor with no upward intent the move is flattened, so walking
    speed does not depend on pitch; looking up or holding jump lifts off.
  - `PM_FlyMove` does the collision slide (world, players, entities,
    touch list). When a wall blocks it, the move is tried again one
    `sv_stepsize` higher and kept only if it ends on top of a step and gets
    further, so stairs still work.
  - In the air duck only sinks: `IN_DUCK` is cleared before `PM_Duck` (and
    in `pev->button`), unless `ducked` is on. On a floor duck crouches as
    usual, so vents can still be entered.
  - `pmove->flFallVelocity` and the server's `m_flFallVelocity` stay 0.
    `m_fFlyFallGrace` (set when `MV_FLY` turns off) skips fall damage on
    the next landing, like `m_fGravityFlipFallGrace`, so a mutator expiry
    mid-air does not kill. `Jump` and `ClimbingPhysics` return early while
    flying. `noclip` (`MOVETYPE_NOCLIP`) takes priority over `fly`.
- **Mode filters.** `autorun` and `pogo` are blocked in Prop Hunt
  (`CHalfLifePropHunt::MutatorAllowed`): props hide by standing still.
  Everything else is allowed everywhere; all filter sites in §3.4 reviewed
  2026-10-22 (first five) and 2026-10-24 (`backwards`, `heavy`, `pinball`,
  `planted`, `pogo`). CtC and Loot block `noclip` because it passes through walls;
  `fly` still collides, so it is allowed there. In Prop Hunt `fly`,
  `nojump`, `noduck`, `ducked`, `backwards`, `heavy`, `pinball` and
  `planted` apply to props and hunters alike (a still prop stays still),
  props could already crouch, and none of them touch `fuser1` / `fuser4`.
  In Horde and single player `fly` lets players hover out of melee reach,
  which makes it easier but does not break the mode (`noclip` is allowed
  there too); `heavy` and `nojump` can make a jump-only route in single
  player unreachable until the mutator expires. Round freezes (Prop Hunt
  hunters, Shidden fart freeze, ice freeze) use `FL_FROZEN`, which zeroes
  `autorun` and fly rise/sink and stops `pogo`. No mode reads
  `IN_JUMP` / `IN_DUCK` / the move buttons for an objective; JvS Jesus
  loses only the jump boost out of water. None of the names contains a
  blocked name or is inside another mutator name.
- **Known limits.** Built, not yet tested in game. While flying, walking
  off a ledge or down stairs floats the player instead of stepping down,
  and other players see the airborne animation. Bots keep normal movement
  under `fly`, `autorun` and `backwards`, so they fall where humans hover.
  `pinball` and `pogo` apply to bots and may make them bounce around
  corners and lifts.

### 3.35 `hitstun` GoldenEye 007 hit stun
`MUTATOR_HITSTUN` recreates GoldenEye 007's hit reaction without new
animations: when a living player or monster takes damage it cannot move or
attack for `HITSTUN_TIME` (0.3 s). After a stun ends the victim cannot be
stunned again for `HITSTUN_RECOVERY` (0.4 s), so automatic fire stuns about
half the time instead of locking the victim down. HUD icon reuses the
`goldeneye` rect.

- **Trigger.** `CBaseMonster::ApplyHitStun` (`combat.cpp`), called from
  `CBaseMonster::TakeDamage` once the hit took health and the victim
  survived (players reach it through `CBasePlayer::TakeDamage`, so god mode
  and full armor absorption do not stun; scripted monsters return earlier),
  and from `CBaseTurret::TakeDamage` / `CSentry::TakeDamage`. It skips
  self damage (rocket jumps, `dontshoot`, poison ticks) and damage over
  time (`HITSTUN_IGNORE_DMG`: burn, drown, paralyze, nerve gas, poison,
  radiation, acid, slow burn/freeze), which would otherwise stun for as
  long as it ticks. It sets `m_flHitStunEnd` (new `CBaseMonster` member)
  and, for players, raises `m_flNextAttack` to the end of the stun.
- **Players.** `SyncMoveMutators` sets `m_fHitStunned` and
  `pev->maxspeed = HITSTUN_MAXSPEED` (1, `pm_shared.h`) while stunned and
  back to 0 after (the mod never sets `maxspeed` otherwise). `maxspeed` is
  clientdata, so client prediction stops in step with the server.
  `PM_ApplyMoveMutators` sees `clientmaxspeed == HITSTUN_MAXSPEED` and
  clears moves, move buttons (ladders) and jump; `ApplyMoveMutatorButtons`
  does the same to `pev->button`. `m_flNextAttack` blocks
  `ItemPostFrame` (weapons, predicted on the client through
  `cd->m_flNextAttack`) and `ImpulseCommands` (kicks, punches, grenade and
  weapon throws, flips, slide, grappling hook, +use). `AutoMelee` and
  `CFuncTank::ControllerPostFrame` (mounted guns) run on their own
  cooldowns, so they check `IsHitStunned()` directly. Knockback still
  pushes the player. Spawn clears the stun.
- **Monsters.** `CBaseMonster::CallMonsterThink` (the think every
  `MonsterInit` monster uses, now out of line in `monsters.cpp`) skips
  `MonsterThink` while `IsHitStunned()`: no AI, schedules, `Move()` or
  animation events, so no shots or melee hits land; the current animation
  keeps playing, and `MOVETYPE_FLY` monsters have their velocity zeroed.
  On the next think `StudioFrameAdvance` only covers 0.1 s, so events from
  the stun window are dropped, not replayed. `CBaseTurret::ActiveThink`
  (turrets and the `turrets` mutator sentries) returns right after
  advancing the animation while stunned, so they neither track nor fire.
  Monsters with their own think functions (snarks, hornets, Apache, other
  non-`MonsterThink` entities) are not stunned.
- **Mode filters.** None; all filter sites in §3.4 reviewed 2026-10-24.
  The recovery window keeps the 1 vs many modes (Jesus vs Santa's Jesus,
  the Shidden dealter, the Busters buster) playable under focused fire;
  Instagib and Gun Game one-shot kills leave nobody to stun; Prop Hunt
  hunter self-penalties are self damage and do not stun; Horde and single
  player monsters get the GoldenEye guard flinch. The name contains no
  blocked name and is inside none.
- **Known limits.** Built, not yet tested in game. Bots are stunned like
  players. A player stunned during a reload finishes it after the stun.

### 3.36 `predator` Predator thermal vision
`MUTATOR_PREDATOR` is client-only and lives in
`cl_dll/mutator_predator.cpp`: a file-local class `CPredator` with one
static instance behind six `Predator_*` hooks declared in `hud.h`. The
server only carries the name-table entry and the Prop Hunt and Shidden
blocks. The HUD icon alias reuses the `invisible` rect.

- **What it recreates.** The hunter's thermal vision in Predator (1987): a
  grainy, banded false colour picture where the cold world is dark blue
  and living bodies are solid red blobs that fade through orange, yellow,
  green and cyan into a glow around them. Nothing in GoldSrc knows about
  heat, so it is faked from what the client knows about each studio model
  plus the finished frame's colour and depth.
- **Palette.** 16 bands (`PREDATOR_BANDS`) over heat 0..1, fully saturated:
  black navy, deep blue (0.15), violet blue (0.30), azure (0.42), cyan
  (0.52), green (0.62), yellow (0.72), orange (0.82), red (0.92), pinkish
  white (1.0). Sensor grain of ±`PREDATOR_GRAIN` / 2 heat (0.025; 40% of
  that on models, so bodies stay solid) is added before banding, so band
  edges crawl a little, and a vignette darkens the corners by up to
  `PREDATOR_VIGNETTE`.
- **Heat mask pass.** `StudioRenderFinal_Hardware` asks
  `Predator_StudioHeat(entity, rendermode)` once per draw; a value ≥ 0 makes
  it call `Predator_DrawHeat(heat)` right after every
  `IEngineStudio.StudioDrawPoints()`, still inside the fake viewmodel's
  `glDepthRange` bracket. `DrawHeat` binds a private framebuffer (RGBA8
  colour texture + 24-bit depth renderbuffer, sized to the viewport's
  right/top edge), forces blending off and depth writes on, keeps the
  engine's depth func (the first draw of a frame clears depth to 1, or to 0
  under a `GL_GREATER`/`GL_GEQUAL` func as `gl_ztrick` uses), binds the heat
  program and calls `StudioDrawPoints()` again: the engine re-sends the same
  vertices, textures and alpha test, so the mask gets the model's pixels.
  The vertex shader is `ftransform()`. The fragment shader discards texels
  with alpha < 0.5 (masked textures), writes the window depth as a 24-bit
  integer in RGB and `0.5 + heat / 2` in alpha (always passes the engine's
  `GL_GREATER 0.5` alpha test). Heat is the entity heat plus
  `PREDATOR_TEXTURE_DETAIL` (0.04) per unit of texture luminance around 0.45
  and `PREDATOR_LIGHT_DETAIL` (0.05) per unit of vertex lighting around 0.5:
  a hint of shape, kept small so bodies read as one blob.
- **Entity heat.** In order:
  - additive models (`kRenderTransAdd`, which includes every glow shell
    pass) and other translucent models below renderamt 128
    (`PREDATOR_MIN_RENDERAMT`) get no pass: invisible players and cloak runes
    stay invisible;
  - an ice shell (`rendercolor` = `FREEZE_ICE_COLOR` (0, 115, 230), which
    `StudioRenderModel` leaves set while it draws the body) is 0.38 on a
    player, monster or the viewmodel;
  - the viewmodel (and `EF_VIEWMODEL` fakes) 0.62 (green, so the big
    on-screen weapon does not drown the view);
  - players (`ent->player` or index 1..maxclients) 0.89 and monsters
    (`SOLID_SLIDEBOX`) 0.87 while alive, just under the white band. A
    player is dead at `health <= 0` (networked for the radar) or
    `MOVETYPE_TOSS`; a monster at `MOVETYPE_TOSS` (`CBaseMonster::BecomeDead`).
    `MOVETYPE_NONE` keeps the last state: `PlayerDeathThink` switches a
    settled player body from TOSS to NONE, while barnacles and frozen or
    intermission players are NONE and alive. (Reading NONE as alive made a
    settled body count as respawned, so the body queue copy fell back to
    half cooled: the jump from red to green at respawn.) From the death on
    the body cools linearly to 0.50 over `PREDATOR_COOL_TIME` (25 s),
    measured from the last time it was seen alive (a body first seen dead
    starts half cooled). Times are kept per entity index and reset when
    client time goes backwards (level change). Players are also scanned
    once per frame from `BeginView` (fresh states only; `EF_NODRAW`
    observers and stale or missing states only mark the player untracked),
    so deaths are seen even when the player is not drawn (local player,
    death cam);
  - player corpses in the body queue (`CopyToBodyQue`: `kRenderFxDeadPlayer`,
    `renderamt` = the owner's index, no player index, not `SOLID_SLIDEBOX`,
    drawn through `StudioDrawPlayer`) keep cooling from their owner's
    death instead of reading as cold objects. The copy happens at death cam
    start or respawn, after the death, so each player keeps its latest death
    time and first respawn sighting through the respawn. A small table
    (`PREDATOR_MAX_CORPSES`, keyed by corpse entity) holds each slot's
    owner, cooling start, last sighting and origin; the slot restarts when
    its owner changes, it jumps more than `PREDATOR_CORPSE_JUMP` (64 units)
    between sightings (queue slot reused) or client time goes backwards.
    A restart takes the owner's latest death, so the copied body carries on
    from the exact heat the dying player had. It starts half cooled
    instead when that death is unknown or may be stale: the owner came
    back to life after it and then went untracked (out of the PVS,
    `EF_NODRAW`), the only way a later death could be missed;
  - temp entity models (index 0: gibs, shells) 0.68;
  - entities with `EF_BRIGHTLIGHT`, `EF_DIMLIGHT` or `EF_LIGHT`,
    `MOVETYPE_FLYMISSILE`, `MOVETYPE_BOUNCEMISSILE`, or `MOVETYPE_FLY`
    moving faster than 450 units/s (rockets, hornets, bolts; from
    `curstate`/`prevstate` origin and `msg_time`) 1.0;
  - `MOVETYPE_BOUNCE` (grenades, satchels) 0.70;
  - everything else (items, weapons, props, tripmines, carried objects)
    0.50.
  Weapons and hats drawn as part of a player are part of that player.
- **Display pass.** `Predator_Draw` runs at the top of `HUD_Redraw` after
  `DiscoMode_Draw` and before `Blur_Draw`. It copies the captured viewport's
  colour (`GL_RGB8`, unit 1) and depth (`GL_DEPTH_COMPONENT24`, unit 0),
  binds the mask on unit 2 and draws one GLSL 1.10 quad.
  - *Model test.* A pixel is a model pixel when its mask alpha is set and the
    scene is not nearer than the mask by more than `PREDATOR_DEPTH_SLACK`
    (1%) of the eye distance plus `PREDATOR_DEPTH_SLACK_UNITS` (2), both
    depths linearised with the captured `P[10]`, `P[14]` and depth range. It
    is deliberately not an exact depth match: the first version compared
    depths to 3 steps, and in game (MSAA resolve or sample positions; also
    16-bit depth) the scene depth sits a fraction of a pixel off the mask,
    so only camera-facing triangles matched and bodies came out as scattered
    hot slivers (reproduced off-game with a 0.4 px offset). World geometry
    and brush entities in front of a model still hide its heat.
  - *Heat field.* 24 taps on three rings of eight (`PREDATOR_RING_RADIUS`
    1.6% of the view height, min 2 px; 2× and 3.5× that; weights 1, 0.6,
    0.3; each ring turned against the last) give the covered fraction
    `inside` and the mean heat `near` of the model pixels around. A model
    pixel runs from `PREDATOR_EDGE_HEAT` (80%) of its heat at the rim to
    100% where the whole field is covered, so a body has a red core and an
    orange-yellow rim. Any other pixel takes the larger of the environment
    heat and the glow `near · inside^0.55 · PREDATOR_HALO` (1.15), which
    flares green and cyan out of the model and fades into the blues about
    3.5 rings away, one contiguous bloom.
- **Environment heat.** A nine-tap soft sample (±`PREDATOR_ENV_BLUR` px,
  2 at 720p, scaled with the view height) of the scene colour gives
  luminance `l`: heat = 0.04 + 0.22 · smoothstep(0, 0.85, l) + 0.14 ·
  smoothstep(0.9, 1, l), plus `PREDATOR_ENV_DETAIL` (0.35) × (centre
  luminance − `l`) so surfaces keep a little texture. White snow lands in
  deep blue, only near white lights reach violet blue. Distance (from depth
  and `P[10]`, `P[14]`, as in `virtualboy`) pulls it 75% of the way to the
  0.10 ambient between 512 and 3072 units, and beyond half the far plane
  (`far = P[14] / (P[10] + 1)`) it falls to the 0.02 sky heat. Last,
  0.65 · max(r − b, 0) · l is added after the cooling: fire, explosion and
  lava colours stay hot (cyan to green) even though additive sprites draw
  no depth and would otherwise take the distance of the wall behind them.
  The coldest model (0.50 × 80% at its rim) still sits above any ordinary
  wall.
- **Frame state.** The mask is per frame: `Predator_BeginView` (last in
  `V_CalcRefdef`, skipped for `onlyClientDraw` views) opens a frame after
  `HUD_Redraw` closed the previous one, the first heat draw clears the mask,
  later views of the same frame (spectator insets) keep writing into it, and
  `Predator_EndFrame` at the top of `HUD_Redraw` closes it before anything
  in `HUD_Redraw` can draw a model. The display only reads the mask on frames
  that wrote it. `xray`'s second view gets no heat pass (its models match the
  first view's).
- **GL plumbing.** Shader entry points as in `discomode`/`virtualboy`, plus
  framebuffer objects: core / `GL_ARB_framebuffer_object` names (draw
  framebuffer only, the engine's read framebuffer stays bound) when the
  version is 3+ or the extension is listed, else the `EXT` names on
  `GL_FRAMEBUFFER`. Both programs are built lazily and revalidated with
  `glIsProgram`. Every heat draw saves and restores `GL_CURRENT_PROGRAM` and
  the draw framebuffer binding and wraps its state in `glPushAttrib`; the
  mask target is created without disturbing the active unit's texture or
  the renderbuffer binding. The display pass restores units 1 and 2
  explicitly.
- **Failure handling.** Missing entry points, compile/link errors (info log
  printed), an incomplete framebuffer or a rejected copy print `predator:
  <reason>, effect disabled` and turn the effect off for the session. No-op
  on Xash (`g_fXashEngine`), on non-OpenGL renderers and on macOS (stubs).
- **Lifecycle.** All hooks read `MutatorEnabled(MUTATOR_PREDATOR)` every
  frame; add, expiry, `clear` (254), pause/restore and late join need no
  kickoffs. Nothing in the engine is modified.
- **Interactions.** The HUD keeps its colours. `linemode` and `discomode`
  run first, so their images only change the environment's luminance;
  `linemode` keeps its HUD upright while `predator` is on (like
  `discomode`/`virtualboy`). `blur` runs after it, so the trails are in
  thermal colours. `virtualboy` runs last and turns the thermal image into
  red shades. With `nobackgrounds` the backdrop is environment heat and the
  models glow over it. `invisible` players and cloak runes stay invisible
  until they attack (renderamt over 128), then show full body heat; that
  combination is opt-in and is not blocked. The colour corrector runs after
  it (`oldtime` greys the bands, `inverse` inverts them).
- **Cost.** Every opaque or mostly opaque studio model is drawn twice (once
  into the mask). Display pass: two copies and one full-screen draw with
  about 60 texture fetches per pixel (25 mask + scene depth pairs, 9 colour).
- **Mode filters.** Blocked in Prop Hunt (`CHalfLifePropHunt::MutatorAllowed`:
  disguised props are players, so they would glow body hot next to the cold
  real props) and Shidden (`CHalfLifeShidden::MutatorAllowed`: dealters are
  `kRenderTransAlpha`, and their renderamt goes from 50 to 250+ every time
  they attack, so they would flare red with a halo). All other filter sites
  in §3.4 reviewed 2026-11-08: no block needed. It is client-only and
  touches no `pev` field, loadout, round state or objective. Team colours
  (CtF, CtC, Teamplay, Busters, Cold Skull glow shells) are lost, as with
  `oldtime` and `virtualboy`; glow shells are additive passes and carry no
  heat. Chilldemic skeletons, Jesus vs Santa, Horde monsters and Busters'
  buster read as normal bodies. The name contains no blocked name and is
  inside none.
- **Known limits.** First in-game test (2026-11-08) showed fragmented heat
  (the exact depth match above) and an environment that was too bright;
  both fixed and re-verified off-game on a GL 4.3 driver with a 0.4 px
  offset between the passes, not yet re-tested in game. A model up to 1%
  of its distance (+2 units) behind a wall can show heat through it. The
  rim gradient and glow are in screen space, so they are the same width at
  any distance and run together where models overlap. Multisampled read
  buffers reject the copy (same as `virtualboy`). VGUI panels and engine
  overlays keep their colours. Brush entities (doors, trains, breakables)
  are environment, not models. A studio texture with the additive flag that
  turns blending on inside `StudioDrawPoints` can drop heat on those
  pixels. Water and sky are only detected by colour and distance. A body
  queue slot reused for the same owner within 64 units of its last spot
  keeps the older cooling start.

### 3.37 GoldenEye 007 monster cheats (`cantaim`, `fastanimation`, `rocketenemies`, `weakenemies`)
Four server-only mutators that recreate GoldenEye 007 cheat menu options on
monsters: "Enemy cannot aim", "Fast animation", "Enemy rockets" and a
one-hit "weak enemies". They only make sense where there are monsters, so
they are single player and Horde only. The helpers live on `CBaseMonster`
in `monsters.cpp` (tuning `#define`s above `IsMutatorEnemy`); the client
only carries the `sMutators[]` rows and the HUD icons, which reuse the
`autoaim` (`cantaim`), `fastweapons` (`fastanimation`), `rockets`
(`rocketenemies`) and `skeleton` (`weakenemies`) rects.

- **Who counts as an enemy.** `CBaseMonster::IsMutatorEnemy`: not a
  player, `Classify()` is not `CLASS_NONE`, `CLASS_PLAYER`,
  `CLASS_HUMAN_PASSIVE`, `CLASS_INSECT`, `CLASS_PLAYER_ALLY` or
  `CLASS_PLAYER_BIOWEAPON`, and `pev->owner` is not a client. Barneys,
  scientists, roaches, rats, player snarks and hornets, and anything a
  player owns are left alone; grunts, assassins, aliens, turrets that are
  on (`CLASS_MACHINE`), the Apache and alien hornets count. `cantaim`,
  `rocketenemies` and `weakenemies` apply to enemies only;
  `fastanimation` applies to every non-player monster.
- **`cantaim`.** `CantAimDirection( vecDir, fMelee )` returns the
  direction (or a launch velocity, the length is kept) thrown to one side
  by a tangent of 0.20-0.50 (about 11-27°) plus a little up or down, or
  0.80-1.60 (about 39-58°) for melee and leaps, so a shot can still
  connect at point blank but goes wide at range. Unchanged when the
  mutator is off or the monster is no enemy. Call sites:
  `CBaseEntity::FireBullets` (every monster gun: grunts, assassins,
  turrets, the Apache), `CBaseMonster::CheckTraceHullAttack` (claws,
  bites, punches, whips of zombies, bullsquids, agrunts, vortigaunts,
  panthers), `CGargantua::GargantuaCheckTraceHullAttack` and `StompAttack`,
  `CISlave::ZapBeam`, agrunt hornets (`CHornet::StartTrack` also turns an
  enemy's hornet into a straight `StartDart` so it cannot home back on),
  bullsquid spit, controller energy balls (the homing head ball steers to
  a point 96-160 units off its target, outside its 64 unit zap range),
  big momma mortar, headcrab leap (horizontal only, the height is kept),
  grunt grenade toss and launcher, assassin grenade toss. Enemy rockets
  pass through it too.
- **`weakenemies`.** `WeakEnemyDamage( flDamage )` raises any positive
  damage to an enemy to its remaining health. Applied to `flTake` in
  `CBaseMonster::TakeDamage` (after `fadetoblack` scaling, so knockback
  still uses the real damage), `CBaseTurret::TakeDamage`,
  `CSentry::TakeDamage` and `CApache::TakeDamage`.
  `CGargantua::TraceAttack` stops zeroing non-blast damage while it is
  on, so bullets count as hits. A monster in a scripted sequence still
  survives (`MONSTERSTATE_SCRIPT` returns early, as before). Big Momma
  applies it herself at the top of `CBigMomma::TakeDamage`, before her
  node guard (which keeps her at `flDamage + 1` health and advances her
  path until `bits_MEMORY_PATH_FINISHED`), and sets the transient
  `m_fWeakEnemyApplied` around the base call so it is not applied twice.
  So each hit moves her to her next node and only kills her once the path
  is done; every `NodeReach` target still fires. A future override with
  a similar survival guard needs the same treatment.
- **`rocketenemies`.** `FireEnemyRocket( vecSrc, vecDir )` launches one
  red `rpg_rocket` (`CRpgRocket::CreateRpgRocket`, owner = the monster,
  `pev->dmg` halved by `ROCKETENEMIES_DAMAGE_SCALE`) with
  `weapons/rocketfire1.wav` and a muzzle flash, then holds the monster
  for 2.5-4.5 s (`m_flNextEnemyRocket`, saved). Two triggers share that
  cooldown: `CBaseEntity::FireBullets` from an enemy fires the rocket
  instead of the bullets (bursts in between fire nothing), and
  `RocketEnemiesThink`, run every think through `MonsterCheatsThink`,
  fires at the monster's enemy when it is a living player more than 160
  units away with a clear line from `EyePosition()` (`Center()` when the
  monster has no `view_ofs`). Monsters on `CallMonsterThink` also need
  `bits_COND_SEE_ENEMY` (view cone); the Nihilanth, tentacles and the
  Apache run their own thinks without AI conditions and call
  `MonsterCheatsThink( FALSE )` at the end of them (`CNihilanth::HuntThink`,
  `CTentacle::Cycle`, `CApache::HuntThink`), so the clear-line trace is
  their sight check. So headcrabs, zombies, houndeyes and the Nihilanth
  fire rockets too; tentacles never do (they hunt by sound and keep no
  `m_hEnemy`). Turrets fire them through `FireBullets` only.
  `rocketcrowbar` turns these into drunk rockets like every other rocket.
- **`MonsterCheatsThink( fNeedSight )`.** The per-think entry point:
  returns while `IsFrozen()` or `IsHitStunned()`, then runs
  `UpdateFastAnimation` and `RocketEnemiesThink`. `CallMonsterThink`
  calls it with `TRUE` after `MonsterThink` (its frozen and stunned paths
  return earlier); the three custom thinks above call it with `FALSE`.
  The tentacle's scripted branch returns before it, as `MonsterThink`
  handles that state.
- **`fastanimation`.** `UpdateFastAnimation`, run from
  `MonsterCheatsThink` while `FastAnimationActive()` (mutator on, not a
  player, not scripted, not frozen), multiplies `pev->framerate` by
  2 and remembers the scaled rate in `m_flFastAnimFramerate`; when game
  code sets another rate (a new sequence) it is scaled again on the next
  think, and when the mutator ends the rate is halved back. The framerate
  drives the server animation, the client animation, anim events (so
  attacks come twice as fast) and `CBaseMonster::Move` distance;
  `ChangeYaw` turns twice as fast while it is applied. Every rate change
  goes through `SetFramerateKeepEvents`, which rescales
  `m_flLastEventCheck` around `pev->animtime` by old / new rate:
  `DispatchAnimEvents` stores how far it already looked ahead as a time and
  turns it back into a frame with the current rate, so without the rescale
  a faster rate skips the events in between and a slower one replays them.
  A sequence reset needs nothing extra (`ResetSequenceInfo` puts the cursor
  on `animtime`). Monsters in a
  scripted sequence are left at their authored rate. It never runs while
  frozen or hit stunned, so the freeze keeps restoring the rate it saved.
  `m_fFastAnimation` and `m_flFastAnimFramerate` are in the save table,
  so a single player save does not double the rate again on load.
  The Nihilanth and tentacles set a new rate on their own thinks
  (sequence changes, the tentacle's sound-driven speed); it is scaled on
  top. For the Apache only the rotor animation speeds up; its flight and
  weapons run on their own timers. Turrets are the exception:
  `CTurret` uses `pev->framerate` as barrel spin state (spin-up steps it
  and tests `>= 1.0`, spin-down tests `== 1.0`), so scaling it would
  break them. Instead `CBaseTurret::ActiveThink` thinks every 0.05 s
  instead of 0.1 s while `FastAnimationActive()`, which doubles tracking
  (`MoveTurret` turns a fixed step per call), firing and spin-up; longer
  waits such as the 1 s spin-up delay are left alone.
- **Mode filters.** `CHalfLifeMultiplay::MutatorAllowed` returns
  `g_GameMode == GAME_HORDE` for all four, so the base refuses them in
  every multiplayer mode but Horde; the ten mode overrides chain to the
  base and refuse them too. `CHalfLifeRules` (single player) allows them.
  All filter sites in §3.4 reviewed 2026-12-02. Horde: monsters are the
  whole mode; `weakenemies` cuts through its `hardness` health scaling
  and the Horde gargantua damage scale on purpose, `rocketenemies` can
  hit other survivors (rockets are owned by the monster). Every other
  multiplayer mode either has no monsters or only incidental ones (the
  `turrets` sentries), so nothing is lost. The names contain no blocked
  name and are inside none (`rocketenemies` is not `rockets`).
- **Known limits.** Built, not yet tested in game. Not covered by
  `cantaim`: houndeye sonic blasts (radius, nothing to aim), gargantua
  flames, ichthyosaur and leech bites (touch), barnacle tongues,
  tentacles and the Nihilanth; panther climbing leaps are not attacks and
  are left alone. `weakenemies` skips the Nihilanth, the Osprey and
  tentacles (own `TakeDamage`, boss or scripted kills) and turrets that
  are off (`CLASS_NONE`). Enemy rockets steer to a visible player laser
  spot like any `rpg_rocket`. `fastanimation` doubles a rate that game
  code sets to exactly the scaled value only once (it reads as already
  scaled). The vote grid shows all four in every mode; outside Horde the
  vote result is refused by `MutatorAllowed` like any blocked mutator.

---

## 4. Wire protocol

The server drives the client over five user messages. All names are ≤ 8
chars to satisfy engine limits.

### `gmsgAddMutator` — mutator add / clear / restore
Payload framing (server → client):
- **Batch mode** (default): a sequence of `BYTE mutatorId, SHORT timeSeconds`
  pairs, terminated when `READ_OK()` returns false. `mutatorId == 255` slots
  are ignored (padding sentinel). `mutatorId == -1` is a defensive break.
- **Clear-all** (single frame): `BYTE 254, SHORT 0`. Client wipes its list and
  reverts special client-only kickoffs (third-person cam, tinnitus loop, iron
  sight forcing).
- `SHORT time == 0` means permanent (`timeToLive = -1` on the client).
- `SHORT time > 0` is the remaining seconds (`timeToLive = m_flTime + time`).

Consumer logic in `MsgFunc_AddMut`:
- Deduplicates by `mutatorId` — an existing node has its `startTime` /
  `timeToLive` updated in place (fixes former duplicate-alloc leak).
- Kicks off client-only side effects:
  - `MUTATOR_THIRDPERSON` → `CAM_ToThirdPerson()`. The client-only third person
    body fade then applies ([client.md](client.md#third-person-body-fade)).
  - `MUTATOR_TINNITUS` → `gEngfuncs.pfnClientCmd("tinnitus_start\n")`.
  - `MUTATOR_CLOSEUP` → `g_IronSight = TRUE` (forces iron-sight FOV).
- Plays `horse_neigh.wav`.
- Invalidates the status-icon list via `m_StatusIcons.DrawMutators()`.

`MsgFunc_StatusIcon` is a *separate* message used only for the timed icon
sprites — mutator icons are actually driven by `EnableIcon` calls issued from
`ToggleMutatorIcon` on the client's own `Draw` tick (see §5).

### `gmsgChaos` — chaos-bar control
Single `BYTE increment`. `0` clears the client's chaos bar. `> 0` restarts the
bar (`m_ChaosStartTime = m_flTime`, `m_ChaosIncrement = value`,
`m_ChaosTime = m_flTime + value`). The bar animates linearly across the left
edge of the screen for the entire increment.

### `gmsgVoteMutator` — mutator vote panel toggle
`BYTE timer` (`0` = close), optional `BYTE gameMode` for panel context.
Handled in `TeamFortressViewport::MsgFunc_VoteMutator`, opens
`CVoteMutatorPanel`.

Related: `gmsgVote` / `gmsgVoteFor` carry the per-player vote number
(1..`MAX_MUTATORS + 2`) so the tally labels stay live.

### `gmsgCookies` — cookie wall (instant mutator)
`MSG_ONE`, single `BYTE allowDisconnect` (`0` for the listen-server host).
Handled in `TeamFortressViewport::MsgFunc_Cookies`, opens `CCookiesPanel`
(`MENU_COOKIES`). See §3.3.1.

### `gmsgBSOD` — blue screen of death (instant mutator)
`MSG_ONE`, no payload (registered with size `0`). Handled in
`TeamFortressViewport::MsgFunc_BSOD`, opens `CBSODPanel` (`MENU_BSOD`).
See §3.3.2.

---

## 5. Client pipeline

### 5.1 Message intake
`CHud::MsgFunc_AddMut` and `MsgFunc_Chaos` (in `hud_msg.cpp`) mutate
`gHUD.m_Mutators` and the chaos-bar timers. `MsgFunc_InitHUD` frees the whole
list on level start (fixes prior null-without-free leak) and zeroes the chaos
timers.

### 5.2 Per-frame HUD upkeep — `CHudStatusIcons::Draw`
- Draws the left-edge chaos bar when `m_ChaosTime > m_flTime` and pipes seconds
  through the FVox timer callout.
- Draws up to `max` icons (2/3/4 depending on `ScreenHeight`) using
  `SPR_DrawAdditive` and a per-icon timer bar clipped from `startTime` and
  `timeToLive`.
- Center icon stack: `EnableIcon` routes `cam_*` and `rune_*` icons and the
  names in `s_szCenterIcons[]` (currently `longjump`) into `m_CenterIconList`
  instead of the left column, so they never use or show in its slots. The
  list is a
  FIFO queue (`MAX_CENTERICONS` 12; `DisableIcon` closes gaps).
  `DrawCenterIcons` shows the first `MAX_CENTERICONS_VISIBLE` (3) as one row
  centered on `ScreenWidth / 2`. Its bottom (icon, timer bar, label) sits on
  the health / HEV / ammo baseline; under `cl_hudbend` the centre-anchored
  row is lifted as one piece by the bend field (see
  [hud_effects.md](hud_effects.md)). Queued icons beyond three appear as earlier ones are removed. Add
  new special icons to `s_szCenterIcons[]` in `status_icons.cpp`.
- Icon tint in the center stack comes from `StatusIconColor(name)`
  (`cl_dll/util.cpp`), which returns `HudColor()` except for `cam_` and
  `rune_` icons. Objective `cam_` icons keep a fixed color whatever the HUD
  hue: green `cam_chumtoad`/
  `cam_virus`/`cam_zone`/`cam_prop`, red `cam_buster`/`cam_danger`, yellow
  `cam_winner`/`cam_dribble`, orange `cam_loot`, and `cam_flag` in the carried
  flag's color (blue for a red-team carrier, red for a blue-team carrier).
  `longjump` keeps the HUD hue. `rune_*` icons use the HUD color nearest
  their player shell (`dlls/items.cpp`): purple `RGB_PURPLEISH` frag/strength,
  red vampire, green protect, magenta `RGB_MAGENTAISH` regen, blue gravity,
  yellow haste/ammo/hornet/slauncher, and white `RGB_WHITEISH` cloak (no shell).
- Every 1 s (`m_flCheckMutators`) it prunes expired nodes:
  - `MUTATOR_THIRDPERSON` → `CAM_ToFirstPerson`.
  - `MUTATOR_TINNITUS` → `tinnitus_stop`.
  - `MUTATOR_CLOSEUP` → `g_IronSight = FALSE`.
  - Node is `delete`d after unlink.
- Re-calls `DrawMutators()` which iterates every mutator id and calls
  `ToggleMutatorIcon(id, sMutators[id-1].name)`. That helper adds or removes
  the sprite via `EnableIcon`/`DisableIcon`, guarded by an `m_LastMutatorStatus`
  cache so we do not re-add every frame.
- The `longjump` icon is no longer a mutator icon (the `longjump` mutator
  became an instant on 2026-11-15). It is only shown by the
  `item_longjump` pickup's `StatusIcon` message (map pickup, `randomitem`
  or the `longjump` instant), stays in `s_szCenterIcons[]` and keeps its
  `hud.txt` sprite.

### 5.3 Client-only effect surfaces
Where each mutator lands on the client:

- **View/roll (view.cpp):** `MCCLANE` (view roll -180 permanently),
  `UPSIDEDOWN` (roll +180), `AMIDEAD` (roll +80), `DRUNK` (continuous sway +
  periodic punch kicks), `TOPSYTURVY` in singleplayer (roll 180 while alive).
  `MINIME` also adjusts view height. `VVVVVV` eases a +180 roll of the view,
  viewmodel and third-person camera while the local player is on the
  ceiling (§3.29).
- **Input inversion (inputw32.cpp + input.cpp):** `MIRROR`, `TOPSYTURVY`,
  `UPSIDEDOWN` flip mouse axes appropriately so the world stays controllable.
  `VVVVVV` toggles the mouse/turn/look inversion while flipped.
  `NOMOUSE` suppresses mouse look and mouse buttons for alive, active,
  non-spectator players only.
- **Post-process (colorcor.cpp):** `OLDTIME` and `INVERSE` (colour negation /
  black-and-white), `ASTRONAUT` (blue tint), `SILDENAFIL` (blue boost).
- **HP blackout (hud_redraw.cpp):** `FADETOBLACK` draws a fullscreen black
  overlay using missing-health percentage for alive active non-observer local
  players, capped just below fully black. `DrawFadeToBlackOverlay` restores
  `GL_TEXTURE_2D`, `GL_DEPTH_TEST` and `glColor4f(1,1,1,1)` before returning —
  the raw-GL HUD passes and VGUI that run after it inherit this state. While
  `LineMode_HudInverted()` is true it draws white instead (§3.27).
- **World textures (mutator_myfavtexture.cpp):** `MYFAVTEXTURE` swaps every
  world/brush `texture_t` GL id to a tiled replacement texture and restores
  the originals when the mutator ends (§3.25).
- **Health/armor HUD (mutator_goldeneye.cpp, health.cpp, battery.cpp):**
  `GOLDENEYE` hides the health/armor numbers and icons and draws GoldenEye
  007 curved segmented bars for a few seconds after each hit (§3.26).
- **Line Mode (mutator_linemode.cpp, tri.cpp, cdll_int.cpp):** `LINEMODE`
  copies the depth buffer after the 3D view and redraws it as black edge
  lines on white with a GLSL pass before the HUD, inverted while the HUD
  draws and inverted back after it so the HUD shows as black ink (§3.27).
- **Disco mode (mutator_discomode.cpp, tri.cpp, cdll_int.cpp):** `DISCOMODE`
  copies the colour and depth buffers after the 3D view and repaints every
  polygon in a solid psychedelic colour picked from its depth-reconstructed
  world plane, re-rolled 10 times a second, before the HUD (§3.30).
- **Thermal vision (mutator_predator.cpp, StudioModelRenderer.cpp, view.cpp,
  tri.cpp, cdll_int.cpp):** `PREDATOR` draws every studio model body part a
  second time into a heat mask framebuffer, then redraws the finished 3D view
  in Predator false colours from the scene colour, depth and that mask,
  between `discomode` and `blur` (§3.36).
- **Motion blur (mutator_blur.cpp, cdll_int.cpp):** `BLUR` blends the
  previous blurred frame over the finished 3D view and copies the result back
  as history, before the HUD (§3.28).
- **See-through geometry (mutator_xray.cpp, view.cpp, tri.cpp,
  GameStudioModelRenderer.cpp):** `XRAY` renders the view twice a frame, the
  second time with the near world clipped away, and blends the first view
  back over it before the viewmodel (§3.31).
- **Virtual Boy display (mutator_virtualboy.cpp, tri.cpp, cdll_int.cpp):**
  `VIRTUALBOY` redraws the finished 3D view as dithered red LED cells with
  bright red depth-edge wires, last of the passes before the HUD, then turns
  the window red monochrome again after the HUD so it matches (§3.32).
- **No background (mutator_nobackgrounds.cpp, view.cpp, tri.cpp,
  GameStudioModelRenderer.cpp, entity.cpp, cdll_int.cpp):**
  `NOBACKGROUNDS` clears each player view to a flat backdrop and clips the
  world away with a reject-everything user clip plane until
  `HUD_DrawNormalTriangles`; studio models are exempt and opaque brush
  entities and sprites move to the transparent pass (§3.33).
- **Cookie wall (vgui_CookiesWindow.cpp):** instant mutator 4
  (`accept all cookies`) opens the
  `CCookiesPanel` VGUI menu from `gmsgCookies` (§3.3.1).
- **Blue screen (vgui_BSODWindow.cpp):** instant mutator 6 (`bsod`) opens the
  `CBSODPanel` VGUI menu from `gmsgBSOD` and plays `bsod.wav` (§3.3.2).
- **StudioModelRenderer.cpp (per-bone):** `BIGHEAD` (scale head/arm bones 3x),
  `MINIME` (0.5x whole skeleton + -8 z), `PAPER` (Y-axis to 10 %), `CRATE`
  (swap model to `models/box.mdl`), `SANIC` (spawn a persistent
  `sprites/sanic.spr` temp entity in place of the player).
- **Radar (radar.cpp):** `NORADAR` hides the client radar.
- **Lifebar (lifebar.cpp):** `PAINTBALL` recolours the damage FX.
- **Ammo/hud_redraw:** `RICOCHET`, `INFINITEAMMO` UI hints.
- **Audio (mutator_tinnitus.cpp):** ducks all sounds to 5 % while
  `g_bTinnitusActive`, replays `tinnitus_buzz.wav` every 41 s on `CHAN_STATIC`.
  Uses `Tinnitus_Hook` / `Tinnitus_Unhook` to swap `pEventAPI->EV_PlaySound`.

### 5.4 Vote panel — `CVoteMutatorPanel`
Grid of buttons keyed to `MAX_MUTATORS_CL`:
- Skips button creation for the currently-disabled mutators
  (`slowmo`, `speedup`, `topsyturvy`, `itemsexplode`, `explosiveai`) so the
  panel matches `CHalfLifeMultiplay::MutatorAllowed`.
- `RANDOM` (vote id `MUTATOR_VOTE_RANDOM` = `MAX_MUTATORS + 1`) is pinned to grid slot 0 (row 0 left); `CHAOS` is row 0 right.
- `INSTANT MUTATORS` (vote id `MUTATOR_VOTE_INSTANT` = `MAX_MUTATORS + 2`) and
  `CLEAR` (vote id `MUTATOR_VOTE_CLEAR` = `MAX_MUTATORS + 3`, subtitle
  "No mutators, please.") are injected right after `CHAOS`, at row 1 left and
  row 1 right; every other mutator follows them. Both come from the
  `s_MutatorSpecialSlots[]` table and share one build/update path.
- Selecting a button executes `vote N` on the client, which the shared
  `client.cpp::Vote()` handler forwards back to the server as a
  `gmsgVoteFor(client, vote)`.

Server tally (`CheckMutatorRTV` and the intermission
`VOTE_MUTATORS_OPEN → VOTE_MAPS_TRANSITION` transition) both call
`TallyMutatorVotes()`, which picks the top three votes among real mutators,
RANDOM and INSTANT (CLEAR is never ranked):
- **CLEAR first:** if CLEAR has votes and ties or beats the most-voted other
  option, nothing applies: `sv_mutatorlist ""` and `sv_instantmutators 0`.
  Because a mutator vote already clears the running mutators when it opens,
  CLEAR effectively keeps the game mutator-free.
- If any of them is the `RANDOM` sentinel it is replaced by
  `RandomizeMutator()` (which itself invokes `MutatorAllowed`).
- If any of them is `INSTANT` the server sets `sv_instantmutators 1`, else `0`.
- Real mutator winners are baked into `sv_mutatorlist` as
  `"name 0;name 0;name 0"` (permanent). The next-map `MutatorsThink` then
  drains them one at a time and turns each into a proper `mutators_t` node.

The intermission voting state machine keeps mutator voting at
`VOTE_MUTATORS_TRANSITION` (3) → `VOTE_MUTATORS_OPEN` (4). Timing is
proportional to `voting.value`.

---

## 6. Voting and RTV interactions

There are two distinct entry points into the mutator vote:

1. **Intermission auto-vote.** `CHalfLifeMultiplay::Think()` drives
   intermission phases; when it reaches `VOTE_MUTATORS_TRANSITION` it broadcasts
   `gmsgVoteMutator(voting.value, gameMode)`, sets `m_iVoteUnderway` to
   `VOTE_MUTATORS_OPEN`, and plays `CLIENT_SOUND_VOTEMUTATOR`. Timing budget:
   `(voting.value * 4) + 12` seconds from the start of intermission (the game-
   options phase now takes the earlier slot; see [game_options_system.md](game_options_system.md)).

2. **Rock-The-Vote.** `rtv mutator` (chat) or the RTV console command sets
   `m_fMutatorVoteTime = time + voting.value` and opens a client panel via
   `VoteForMutator()`. `CheckMutatorRTV()` polls each tick until the deadline
   expires, then runs the same tally logic.

Both paths:
- Wipe existing mutators (`sv_addmutator clear` in RTV; the map change wipes
  it naturally in intermission).
- Force `sv_instantmutators 0` before opening.
- Push results through `sv_mutatorlist` (permanent duration).
- Bots receive a synthesized `Vote()` call using `RandomizeMutator()` so an
  all-bot server still concludes the vote.

---

## 7. Round-based mutator pause / restore

Round-based modes have a lull between rounds — spectator cams, countdowns,
respawn queues. Left unmodified the mutator TTLs would tick down during that
lull, which is unfair (a "Low Gravity 30s" applied at round start would run
out before round 2 even begins). The pause/restore system freezes state
between rounds.

### 7.1 State
```
BOOL          m_bMutatorsPaused;         // guard against double-pause
mutators_t   *m_SavedMutators;           // deep copy of m_Mutators
float         m_flSavedChaosMutatorTime; // chaos remaining time when paused
float         m_flPausedTimeDelta;       // gpGlobals->time when pause began
```

### 7.2 `PauseMutators()`
Guarded by `m_bMutatorsPaused` (early-return if already paused).
1. Save chaos remaining = `m_flChaosMutatorTime - gpGlobals->time` (0 if off).
2. Deep-copy every `m_Mutators` node into `m_SavedMutators` (id + TTL).
3. Force every active mutator to expire immediately by writing
   `timeToLive = gpGlobals->time - 1.0f`. `MutatorsThink`'s normal expiration
   pass will now free them cleanly with `delete`.
4. Zero `m_flChaosMutatorTime` and broadcast `gmsgChaos(0)` to hide the bar.
5. Broadcast `gmsgAddMutator(254, 0)` so clients wipe their HUD list.
6. Log to console.

### 7.3 `RestoreMutators()`
Guarded by `!m_bMutatorsPaused` (early-return if not paused).
1. Compute `pauseDuration = gpGlobals->time - m_flPausedTimeDelta`.
2. Iterate `m_Mutators` and free any leftover expired nodes (defensive — the
   pass in `MutatorsThink` normally cleared them already).
3. Rebuild `m_Mutators` from `m_SavedMutators`:
   - Permanent (`timeToLive == -1`) → keep as `-1`.
   - Positive TTL → `timeToLive + pauseDuration` (shift forward by the pause
     length, preserving remaining time).
   - Zero / negative TTL → reset to `gpGlobals->time + sv_mutatortime`.
4. For each restored node broadcast `gmsgAddMutator(id, remaining)` where
   `remaining` is `0` for permanent or `max(1, timeToLive - now)` otherwise.
5. If `m_flSavedChaosMutatorTime > 0`, restart the chaos timer and broadcast
   `gmsgChaos((int)remaining)`.
6. `FreeMutatorChain` on the saved list, reset all pause-state fields.
7. `m_flDetectedMutatorChange = gpGlobals->time + 0.5` so `EnvMutators()` and
   per-player fix-ups run again shortly after unpause.

### 7.4 Where they are called
| Callsite | Mode |
|---|---|
| `multiplay_gamerules.cpp::GoToIntermission()` | Global catch-all (any mode ending the match) |
| `arena_gamerules.cpp` × 4 | Constructor, round-end, winner detection, mid-round abort |
| `chilldemic_gamerules.cpp` × 3 (+1 restore) | Constructor, round-end, respawn round begin |
| `horde_gamerules.cpp` × 3 (+1 restore) | Constructor, wave transitions |
| `jvs_gamerules.cpp` × 3 (+1 restore) | Constructor, round lifecycle |
| `lms_gamerules.cpp` × 3 (+1 restore) | Constructor, elimination transitions |
| `loot_gamerules.cpp` × 2 (+1 restore) | Constructor & round start; end via `GoToIntermission` |
| `prophunt_gamerules.cpp` × 3 (+1 restore) | Constructor, seek/hide phases |
| `shidden_gamerules.cpp` × 3 (+1 restore) | Constructor, hunter/prey transitions |

Pattern: pause in the constructor (mode boots into the countdown/warm-up
phase); pause again on round-end / winner detection; **restore** exactly once
at the `g_GameInProgress = TRUE` transition. `GoToIntermission()` provides the
final catch-all for map end.

### 7.5 What is *not* affected
Continuous modes (Deathmatch / TDM / CTF / Cold Skulls / Freeze Tag / Gun Game
/ Instagib / OITC / Sticks & Stones) never call the pause helpers — their
mutators tick normally throughout play.

---

## 8. Mutator catalogue

**Legend for scope:** S=server-only effect, C=client-only effect, SC=both.
**Weapon** means `GiveMutators` grants a weapon (see §3.8).
**World-cvar** means `EnvMutators` slams a cvar (§3.6).
**Filtered by:** modes that reject the mutator via `MutatorAllowed`.

Newly added mutators:
- `fadetoblack` (`MUTATOR_FADETOBLACK`) is a global risk/reward mutator with
  HP-based client blackout and low-health outgoing damage scaling (documented
  in §3.23).
- `nelliaschoice` (`MUTATOR_NELLIASCHOICE`) assigns a random non-movement danger
  key that detonates the pressing player (documented in §3.24).
- `nohud` (`MUTATOR_NOHUD`) suppresses all client HUD/crosshair rendering except
  the mutator's own status icon.
- `myfavtexture` (`MUTATOR_MYFAVTEXTURE`) renders one replacement texture on
  every world/brush surface (documented in §3.25).
- `goldeneye` (`MUTATOR_GOLDENEYE`) replaces the health/armor numbers with
  GoldenEye 007 styled curved bars shown briefly when hurt (documented in
  §3.26).
- `linemode` (`MUTATOR_LINEMODE`) renders GoldenEye 007's hidden Line Mode,
  black traced edges on a white world (documented in §3.27).
- `blur` (`MUTATOR_BLUR`) renders frame-feedback motion blur on the 3D view
  (documented in §3.28).
- `vvvvvv` (`MUTATOR_VVVVVV`) turns jump into a gravity flip so players walk
  on the ceiling upside down (documented in §3.29).
- `discomode` (`MUTATOR_DISCOMODE`) repaints every polygon in flashing,
  shifting psychedelic colours like the GoldenEye 007 GameShark code
  (documented in §3.30).
- `xray` (`MUTATOR_XRAY`) turns nearby walls, floors and ceilings
  semi-transparent like the GoldenEye 007 GameShark see-through geometry
  code (documented in §3.31).
- `virtualboy` (`MUTATOR_VIRTUALBOY`) shows the game as a Nintendo Virtual
  Boy would, red LED shades on black with red wireframe edges and a red HUD
  (documented in §3.32).
- `nobackgrounds` (`MUTATOR_NOBACKGROUNDS`) stops the level geometry from
  drawing while players, objects, doors and glass still draw over a flat
  backdrop, like the GoldenEye 007 GameShark no background code
  (documented in §3.33).
- `autorun`, `ducked`, `fly`, `noduck` and `nojump` (`MUTATOR_AUTORUN`,
  `MUTATOR_DUCKED`, `MUTATOR_FLY`, `MUTATOR_NODUCK`, `MUTATOR_NOJUMP`) change
  how players move through shared movement and physinfo `mv` (documented in
  §3.34).
- `backwards`, `heavy`, `pinball`, `planted` and `pogo` add five more
  physinfo `mv` movement bits (documented in §3.34).
- `hitstun` (`MUTATOR_HITSTUN`) freezes a hurt player or monster for a
  moment, like GoldenEye 007 (documented in §3.35).
- `predator` (`MUTATOR_PREDATOR`) shows the game through Predator (1987)
  thermal vision, hot bodies in red and yellow on a cold blue world
  (documented in §3.36).
- `cantaim`, `fastanimation`, `rocketenemies` and `weakenemies`
  (`MUTATOR_CANTAIM`, `MUTATOR_FASTANIMATION`, `MUTATOR_ROCKETENEMIES`,
  `MUTATOR_WEAKENEMIES`) recreate GoldenEye 007 cheats on monsters, single
  player and Horde only (documented in §3.37).

### Chaos / meta
| ID | Name | Scope | Effect | Filtered by |
|---:|---|---|---|---|
| 1 | `chaos` | S | Not a real mutator — enabling it starts the periodic chaos cadence (`m_flChaosMutatorTime`). Cleared with `unchaos`. | — |
| 119 | `three` | S | Not a mutator — special token in `sv_addmutator` that fires `AddRandomMutator` three times. | — |

### Movement / physics (world cvars or physinfo)
| ID | Name | Scope | Effect |
|---:|---|---|---|
| 5 | `astronaut` | SC | `sv_gravity = 199`; client colour-cor slight blue tint. |
| 7 | `autorun` (physinfo `mv`) | SC | Forward is always held: pm sets `forwardmove` to max speed, the server sets `IN_FORWARD` and clears `IN_BACK`; players can only steer and strafe. Bots excluded. Blocked in Prop Hunt (§3.34). |
| 8 | `backwards` (physinfo `mv`) | SC | Movement keys swapped: `forwardmove` / `sidemove` negated and the move buttons swapped in pm and `pev->button`; mouse untouched. Bots excluded (§3.34). |
| 11 | `bigfoot` | S | `sv_stepsize = 192`. |
| 26 | `ducked` (physinfo `mv`) | SC | Everyone is held crouched (`IN_DUCK` forced in pm and `pev->button`); `noduck` wins when both are on (§3.34). |
| 36 | `fly` (physinfo `mv`) | SC | Noclip-style flight that still collides: look to steer, jump rises, duck sinks in the air, stairs still step up, no gravity or fall damage, fall-damage grace on the landing after it ends. Bots excluded (§3.34). |
| 45 | `heavy` (physinfo `mv`) | SC | Double player gravity in `PM_AddCorrectGravity` / `PM_FixupGravityVelocity`: half-height jumps and harder landings (§3.34). |
| 47 | `ice` | S | Per-spawn `friction = 0.3`; slippery movement. |
| 56 | `lightsout` | S | Lightstyle 0 blackout, force flashlight on, sky→(1,1,1). |
| 62 | `megarun` (physinfo `haste=1`) | SC | Player haste; pm_shared reads `canHaste`. |
| 70 | `noclip` | S | `MOVETYPE_NOCLIP` for players; kills bystanders on off-toggle. |
| 71 | `noduck` (physinfo `mv`) | SC | No one can crouch (`IN_DUCK` cleared in pm and `pev->button`); wins over `ducked` (§3.34). |
| 73 | `nojump` (physinfo `mv`) | SC | No one can jump out of deep water (`IN_JUMP` cleared in pm and `pev->button`); flips, wall climb and the hurricane kick are off too, and `vvvvvv` does nothing (§3.34). |
| 74 | `nomouse` | C | Disables mouse look and mouse buttons for alive, active, non-spectator players; dead/spectator and UI flows are unaffected. |
| 83 | `pinball` (physinfo `mv`) | SC | A hard wall hit (over 150 units/s into the wall) kicks the player back off the wall at 1.5x the impact speed (at least 450) and pops them 200 units/s off the floor, so friction cannot eat it; stairs and slower hits are unchanged (§3.34). |
| 85 | `planted` (physinfo `mv`) | SC | While a fire button is held the player cannot move, jump, swim or fly; momentum is kept (§3.34). |
| 87 | `pogo` (physinfo `mv`) | SC | Every landing jumps again (forced `IN_JUMP` on the ground); `nojump`, `planted` firing, hitstun and `FL_FROZEN` stop it. Blocked in Prop Hunt (§3.34). |
| 91 | `pushy` | S | `WeaponMutators` gives -recoil impulse on every shot. |
| 103 | `sanic` | C | Replaces player model with sanic sprite. Filtered by Prop Hunt, Shidden (the opaque sprite marks props and invisible dealters). |
| 106 | `skyhook` | S | Grappling-hook-style gameplay tweak (`AllowGrapplingHook`). |
| 108 | `slide` | S | Forces alive active players into continuous Selaco slide loops; each cycle restarts immediately while active, and removal force-breaks active slides. |
| 109 | `slowbullets` | S | `sv_slowbullets = 2`. |
| 110 | `slowmo` | S | `sys_timescale = 0.49`. **Blocked in `MutatorAllowed` — treat as disabled.** |
| 114 | `speedup` | S | `sys_timescale = 1.49`. **Blocked in `MutatorAllowed`.** |
| 116 | `stomponhead` | S | Any active player who lands on another player's head instantly gibs the victim; players use Shidden-like low gravity (`pev->gravity = 0.70`) while active. |
| 117 | `superjump` | S | `sv_jumpheight = 299`. |
| 122 | `topsyturvy` (physinfo `topsy=1`) | SC | Player upside-down. **Blocked in `MutatorAllowed` for MP.** |
| 125 | `upsidedown` | C | View roll 180 + mouse inversion. |
| 131 | `vvvvvv` (physinfo `vvv=1`) | SC | Jump flips gravity: fall to the ceiling and walk on it upside down, jump again to return. Predicted in `pm_shared` via `pmove->fuser1`; rolled camera, input and player model; no fall damage; bots excluded. Blocked in Prop Hunt (§3.29). |
| 132 | `waterhurt` | S | Any active non-spectator player touching water is instantly gibbed; checks `waterlevel > 0` and accepts `CONTENT_WATER` plus current-water contents (texture-independent water detection). |

### Combat modifiers
| ID | Name | Scope | Effect |
|---:|---|---|---|
| 2 | `999` | S | Force HP/armour/max_health to 999. Filtered by Chilldemic, CtC, Instagib, Loot. |
| 3 | `amidead` | C | View roll 80° (drunken lean). |
| 6 | `autoaim` | S | Client-driven aim assist; off-toggle calls `ResetAutoaim`. |
| 9 | `barrels` | S/Weapon | Grants `weapon_gravitygun`; barrels become props. |
| 10 | `berserker` | S/Weapon | Grants `weapon_chainsaw`. |
| 14 | `busters` | S/Weapon | Grants `weapon_egon`. |
| 15 | `cantaim` | S | GoldenEye 007 "Enemy cannot aim": hostile monsters' bullets, rockets, beams, spit, hornets (fly straight, no homing), controller balls and grenade tosses go 11-27° wide; melee traces and headcrab leaps 39-58°. Single player and Horde only (§3.37). |
| 16 | `chumxplode` | S | Chumtoads explode; gated by CtC/Loot filters. |
| 17 | `closeup` | C | Force iron-sight FOV. |
| 19 | `cowboy` | S/Weapon | Grants `weapon_dual_sawedoff`. |
| 22 | `dealter` | S | Per-frame damage to non-suit players (rot effect). |
| 24 | `dontshoot` | S/Weapon | Grants `weapon_fingergun`; every trigger pull damages the shooter (see `WeaponMutators`). |
| 29 | `explosiveai` | S | Sets `g_ExplosiveAI`. **Blocked in `MutatorAllowed`.** |
| 31 | `fastanimation` | S | GoldenEye 007 "Fast animation": every monster's `pev->framerate` is doubled after its think (Nihilanth, tentacles and the Apache rotor included), so animation, anim-event attacks and `Move()` run at 2x; `ChangeYaw` turns 2x; turrets think twice as often instead. Scripted sequences keep their timing. Single player and Horde only (§3.37). |
| 32 | `fastweapons` | S | Weapon time-scaling. |
| 33 | `firebullets` | S | Ignites victims on hit. |
| 34 | `firestarter` | S/Weapon | Grants `weapon_flamethrower`. |
| 35 | `floorislava` | S | Standing on map floors/brushes ignites the player on a short cadence (timed burn via `PlayerBurn`). |
| 39 | `godmode` | S/Weapon | Sets `FL_GODMODE`; grants `weapon_vice` (special melee). |
| 41 | `goldenguns` | S | One-hit-kill damage bonus. Client also forces first-person weapon finish to gold (sleeve color remains independently resolved). |
| 42 | `grenades` | S | 1/11 fire chance to also throw a grenade. |
| 44 | `headshot` | S | Only a headshot final blow can kill another player; other lethal PvP hits are clamped to leave the victim at 1 HP and award no frag. |
| 46 | `hitstun` | S | A living player or monster that takes damage cannot move or attack for 0.3 s, then cannot be stunned again for 0.4 s; self damage and damage over time do not stun. Players via predicted `pev->maxspeed` + `m_flNextAttack`, monsters via `CallMonsterThink`, turrets via `ActiveThink` (§3.35). |
| 48 | `infiniteammo` | S | `sv_infiniteammo = 2`. |
| 49 | `instagib` | S/Weapon | Grants `weapon_zapgun`. |
| 52 | `itemsexplode` | S | Weapons/items become destructible; iterates `entityList[]`. **Blocked in `MutatorAllowed`.** |
| 66 | `napkinstory` | S | (napkin_story reference — melee/scoring tweak.) |
| 68 | `nelliaschoice` | S | One non-movement key (`use`, `secondary attack`, `reload`, `alt1`, `ironsight`, `score`) is randomly selected while active; pressing that key detonates and kills the active non-observer player. |
| 67 | `negativepi` | SC | Central math override mutator: all shared PI references resolve to `-1.0` while active (server `dlls/util.h::M_PI`, client `cl_dll/hud.h::M_PI`, and PM shared math via `pm_shared/pm_math.c`). Server replicates state through player physinfo key `negpi` so prediction and server movement agree. Direct `2π`/`π/180` callsites route through `M_PI` (e.g. `napalm_pool.cpp`, `lifebar.cpp`, `radar.cpp`). |
| 76 | `noreload` | S | No reload cycles. |
| 78 | `notthebees` | S | Sets `m_iNotTheBees`; hornetgun swarms exit players on damage. |
| 80 | `pacifist` | S | Player-vs-player kills award +1 frag to the victim, do not increment victim deaths, and award no killer frag credit. |
| 81 | `paintball` | SC | Paintball-style hit FX. |
| 86 | `plumber` | S/Weapon | Grants `weapon_dual_wrench`. |
| 88 | `portal` | S/Weapon | Grants `weapon_ashpod`. |
| 92 | `railguns` | S/Weapon | Grants `weapon_dual_railgun` + full uranium. |
| 93 | `randomweapon` | S | `mp_randomweapon = 2`; per-spawn random loadout. |
| 96 | `revive` | S | First lethal player-vs-player frag per spawn immediately revives the victim in-place with default spawn loadout; killer gains no frag and victim gains no death increment. |
| 97 | `ricochet` | S | Bullets bounce (up to N ricochets). |
| 98 | `rocketbees` | S/Weapon | Grants `weapon_hornetgun`; bee projectiles explode. |
| 99 | `rocketcrowbar` | S/Weapon | Grants `weapon_rocketcrowbar`. |
| 100 | `rocketenemies` | S | GoldenEye 007 "Enemy rockets": hostile monsters' `FireBullets` becomes one red `rpg_rocket` (half player damage) per 2.5-4.5 s cooldown, and every hostile monster (the Nihilanth and Apache included, tentacles excepted) that sees a player over 160 units away fires one on the same cooldown. Single player and Horde only (§3.37). |
| 101 | `rocketjump` | S | Self-fired rockets cap self-damage, get stronger lift when detonated below the player, and do not apply self-burn DOT from the blast. |
| 102 | `rockets` | S | 1/11 fire chance to also throw a rocket (via `ThrowRocket`). |
| 111 | `slowweapons` | S | Weapon time-scaling. |
| 113 | `snowballs` | S | 1/11 fire chance to also throw a snowball. |
| 115 | `stahp` | S | `UTIL_IsMovementBlocked` returns TRUE (see util.h) — freezes movement. |
| 112 | `snarkbar` | S/Weapon | Ensures players have `weapon_crowbar`; thrown `flying_crowbar` impacts spawn five owner-attributed `monster_snark` entities with collision-safe spawn retries near the contact point. |
| 123 | `triplebang` | S/SC | Central `ItemPostFrame` burst mutator: bullet-style, projectile-launcher, requested sci-fi projectile families (crossbow/freezegun/rpg, gauss, hornetgun, railgun including dual variants where applicable), fists, and melee (crowbar, rocketcrowbar, knife, wrench, dual wrench) fire three shots in queued succession (`~0.15s` between shots) with one-trigger ammo cost; other eligible weapons use immediate central fallback. |
| 124 | `turrets` | S | Auto-turrets fire at everyone. |
| 127 | `vested` | S/Weapon | Grants `weapon_vest` (explosive vest). |
| 128 | `victor` | S | Fragged player's dropped `weaponbox` glides to the fragger with victor-only pickup while active; pull ends on victor death/disconnect, mutator disable, or 10 s timeout. |
| 130 | `volatile` | S | Sets `m_iVolatile`; damage cascades. |
| 133 | `weakenemies` | S | Any hit that takes health from a hostile monster, turret or Apache takes all of it (`WeakEnemyDamage`); gargantuas stop shrugging off bullets. Single player and Horde only (§3.37). |

### Visual / HUD
| ID | Name | Scope | Effect |
|---:|---|---|---|
| 12 | `bighead` | C | Head/arm bones scaled 3× in `StudioModelRenderer`. |
| 13 | `blur` | C | Frame-feedback motion blur (GSChaos `CFeatureBlur` port): the previous blurred frame is blended over the finished 3D view and copied back as history before the HUD, so movement leaves fading trails. OpenGL only; other renderers draw normally (§3.28). |
| 18 | `coolflesh` | SC | Frostbite / freeze cosmetic. |
| 20 | `crate` | C | Player model becomes `models/box.mdl`. |
| 21 | `credits` | S | Enters "credits" mode on players (`m_iCreditMode = 1`). |
| 23 | `discomode` | C | GoldenEye 007 GameShark disco colours: every polygon (world, brush entities, models, viewmodel) is repainted one solid saturated colour picked from its depth-reconstructed world plane, cut to a new palette 10 times a second, hue-cycling in between, sometimes swept with a world-space rainbow; texture detail shows faintly. GLSL pass before the HUD; OpenGL 2.0 only, other renderers draw normally (§3.30). |
| 25 | `drunk` | C | Continuously sways/spins first-person view and injects periodic punch bursts for disorientation. |
| 37 | `fog` | S | Broadcasts `gmsgFog(50,200,125,125,125,0)`. |
| 40 | `goldeneye` | C | Removes health/armor numbers, icons and separator; GoldenEye 007 curved segmented health (left, yellow->red) and armor (right, light blue->blue) bars flash up for ~3 s when hurt, bright = current, dim = capacity. OpenGL only; other renderers keep the classic HUD (§3.26). |
| 43 | `halflife` | S | `HIDEHUD_ICE` hides Cold Ice HUD elements and forces vanilla first-person visual style (normal weapon + orange sleeves). |
| 50 | `inverse` | C | Colour-corrector negates output. |
| 51 | `invisible` | S | `MakeInvisible` / `MakeVisible` on players. |
| 53 | `jack` | C | Jack-in-the-box head cosmetic (blocked in PropHunt). |
| 54 | `jeepathon` | S | Every player becomes a jeep bodygroup. |
| 55 | `jope` | S | Player names swapped to "Jope"; original saved in info-key `j`. |
| 57 | `linemode` | C | GoldenEye 007 hidden Line Mode: the 3D view washes out to white and silhouettes/creases of the world, brush entities and models are traced in black via a real-time depth-buffer GLSL pass before the HUD. OpenGL 2.0 only; other renderers draw normally (§3.27). |
| 58 | `loopback` | S | Damage returns to the attacker (wormhole). |
| 59 | `marshmellow` | C | Marshmallow head (blocked in PropHunt). |
| 60 | `maxpack` | S | Max ammo pickups. |
| 61 | `mcclane` | C | View roll -180 permanently. |
| 63 | `minime` | C | Player model scaled to 0.5×, view offset. |
| 64 | `mirror` | C | Mouse X inverted; view mirrored. |
| 65 | `myfavtexture` | C | Every world/brush surface renders one replacement texture (`AAATRIGGER` from `halflife.wad`, checker fallback); OpenGL only (§3.25). |
| 69 | `nobackgrounds` | C | GoldenEye 007 GameShark no background: each player view is cleared to a flat GoldenEye-blue backdrop (the fog colour while fog is on) and a reject-everything user clip plane hides the world, sky, world water and decals until `HUD_DrawNormalTriangles`; studio models are exempt and opaque brush entities and sprites move to the transparent pass, so players, objects, doors and glass still draw and are visible across the map. Collision unchanged. OpenGL only, other renderers draw normally; `xray` stands down while it is on. Blocked in Prop Hunt and Shidden (§3.33). |
| 72 | `nohud` | C | Hides all client HUD elements and crosshairs while still drawing only the left-side `nohud` status icon. |
| 75 | `noradar` | C | Hides radar HUD. |
| 77 | `notify` | S | Notification/phone effect. |
| 79 | `oldtime` | C | Black-and-white colour correction. |
| 82 | `paper` | C | Player bones flattened to 10 % Y-axis. |
| 84 | `piratehat` | C | Pirate cosmetic (blocked in PropHunt). |
| 89 | `predator` | C | Predator (1987) thermal vision: every studio model body part is drawn again into a heat mask (depth + heat); the 3D view is redrawn in banded false colour from dark blue to red and white. Living players and monsters run hot, corpses cool over 25 s, missiles burn, frozen targets go cold, items and props stay lukewarm; the world is cold, warmed by lights and fire, cooled by distance; bodies are solid red blobs with an orange-yellow rim and a green-cyan glow around them. OpenGL 2.0 + FBO only, other renderers draw normally. Blocked in Prop Hunt and Shidden (§3.36). |
| 90 | `pumpkin` | C | Pumpkin cosmetic (blocked in PropHunt). |
| 94 | `rats` | S | Spawns `monster_rat` entities with `iuser1 = MUTATOR_RATS`. |
| 104 | `santahat` | S/C | Santa cosmetic + periodic `next_santa_sound` (blocked in PropHunt). |
| 105 | `sildenafil` | C | Colour-corrector blue boost. |
| 107 | `sleepy` | S | Every 3 seconds, applies a black HUD fade pulse (`UTIL_ScreenFade`) to active human players (non-bot, non-spectator, `deadflag == DEAD_NO`). |
| 118 | `thirdperson` | C | `CAM_ToThirdPerson` on add; reverts on remove/clear (blocked in most round modes). The camera's local body fade applies while it is active ([client.md](client.md#third-person-body-fade)). |
| 120 | `tinnitus` | SC | Physinfo `prop=2` (footstep silencer) + client audio ducking + buzz loop. |
| 121 | `toilet` | S | Player becomes toilet or camera bodygroup (blocked in PropHunt). |
| 129 | `virtualboy` | C | Nintendo Virtual Boy display: the 3D view is redrawn as square red LED cells about 224 rows high in four shades with ordered dither, geometric edges light up as bright red wires that dim with distance, LED gaps and a visor vignette; after the HUD the whole window is turned red monochrome so the HUD matches. OpenGL 2.0 only, other renderers draw normally. Blocked in Shidden (§3.32). |
| 134 | `xray` | C | GoldenEye 007 GameShark see-through geometry: the view is drawn twice a frame, the second time with the world and brush entities within 384 units clipped away and `r_novis` forced, then the first view is blended back at 40% (edges 85%, solid again by the peel distance), so nearby walls, floors and ceilings show the rooms, players and items behind them over black void. OpenGL 2.0 only, other renderers draw normally. Blocked in Prop Hunt (§3.31). |

**Note:** Certain names in `g_szMutators[]` do not match their `MUTATOR_*`
identifier stem — e.g. `MUTATOR_MEGASPEED` uses the string `"megarun"`,
`MUTATOR_MARSHMELLO` uses `"marshmellow"`, `MUTATOR_NAPKIN` uses
`"napkinstory"`. When adding new mutators keep the mapping consistent between
`common/const.h`, `dlls/gamerules.cpp::g_szMutators[]`, and
`cl_dll/vgui_TeamFortressViewport.cpp::sMutators[]` — the three arrays are
addressed by `MUTATOR_* - 1` and must remain 1:1.

---

## 9. Adding a new mutator (checklist)

The procedure to follow is the `mutator` skill,
[`.github/skills/mutator/SKILL.md`](../../.github/skills/mutator/SKILL.md).
This section is the reference behind its full-mutator steps; update both
when the procedure changes.

1. **ID (shared).** Insert the new mutator in alphabetical order in
   `common/const.h` (matching `g_szMutators[]` token order) and renumber every
   following `MUTATOR_*` define so IDs remain contiguous. Apply the same
   insert + renumber to the bot's copy in
   `workspace/grave-bot-src/common/const.h` (separate project, not picked up
   by the mod build, so drift is silent).
2. **Server name table.** Insert the internal string into the alphabetically
   correct position in
   `dlls/gamerules.cpp::g_szMutators[]`. Must be lowercase, unique, and match
   the substring compare used by `sv_addmutator` / `sv_chaosfilter` /
   `MutatorAllowed`.
3. **Client display table.** Insert `{ "name", "short description" }` at the
   same alphabetical/index position in
   `cl_dll/vgui_TeamFortressViewport.cpp::sMutators[]`. Do
   not reorder existing entries. The description is the English fallback:
   add `CI_MD_<name>` with the same text to `redist/titles.txt` and translate
   it in every overlay (see [localization.md](localization.md) §2.3).
4. **Settings + command docs.** Update `workspace/redist/settings.scr` mutator
  list to insert the same mutator at the matching alphabetical position, and
  renumber every following numeric value.
  Also update `workspace/redist/server_commands.txt` under `sv_addmutator`
  with the same mutator name and a brief description, kept in alphabetical
  order with the surrounding mutators, and add the same line with a
  translated description to the `server_commands.txt` copies in every
  language overlay (`redist_ru/`, `redist_de/`, `redist_es/`).
5. **Max sentinels.** Ensure sentinel macros point to the final mutator after
   renumbering (`MAX_MUTATORS` in `gamerules.h` and `MAX_MUTATORS_CL` in
   `common/const.h`).
6. **Mode filter review (mandatory, full and instant mutators).** Every new
   mutator gets an explicit pass over every game mode before it ships, even
   when the expected answer is "allowed everywhere":
   - **Read every filter site** in the §3.4 matrix: the base
     `CHalfLifeMultiplay::MutatorAllowed` (including its Snowball block),
     single-player `CHalfLifeRules::MutatorAllowed`, and all ten mode
     overrides. The modes with no override (FFA, Teamplay, Arena, LMS, Cold
     Skull, Cold Spot, Horde, Jesus vs Santa, Snowball) count as well: if the
     mutator breaks one of them, give it an override.
   - **Check each mode against what the mutator touches**: shared `pev`
     fields (`fuser1..4`, `iuser*`, `rendermode` / `renderfx` / glow shells,
     `gravity`, `health` / `armorvalue`), disguise or visibility rules (Prop
     Hunt props, Shidden dealters), loadout and progression (Gun Game,
     Instagib, Loot, Busters, Snowball), round and elimination flow (Arena,
     LMS, Chilldemic, Horde, Jesus vs Santa, Shidden, Prop Hunt), objectives
     (CtC, CtF, KtS, Cold Spot, Cold Skull), and HUD or camera state that
     the mode owns. The mode spoke docs (`workspace/ai/<mode>_gamerules.md`)
     list most of these.
   - **Block** with the two-line `strstr(...) || atoi(...) == MUTATOR_FOO`
     return-`FALSE` test (§3.4) before the `return
     CHalfLifeMultiplay::MutatorAllowed(mutator);` chain, in alphabetical
     place with a one-line reason comment when it is not obvious (see the
     `vvvvvv` block in `CHalfLifePropHunt::MutatorAllowed`). Universally
     broken mutators go in the base filter; opt-in ones go in the
     `sv_chaosfilter` default.
   - **Substring check.** Filters use `strstr` on canonical names, so make
     sure the new name does not contain an already blocked name (it would be
     blocked too) and is not contained in another mutator's name (blocking it
     would block that one too).
   - **Instant mutators** have no `MutatorAllowed` path. Gate inside the
     instant: reuse a related full mutator's filter as a proxy
     (`InstantWeaponsAllowed()` = `MutatorAllowed("randomweapon")`, pet
     chumtoad = `MutatorAllowed("chumxplode")`), respect per-player rules
     (`CanHaveNamedItem`, `CanHavePlayerItem`, `CanHavePlayerAmmo`,
     `IsAllowedToDropWeapon`, `AllowRuneSpawn`), re-roll single-player-only
     instants under `IsMultiplayer()`, and print `[Mutators] <Name>: nothing
     allowed here!` when a mode refuses it. Also insert it at its
     alphabetical place in `instant_mutator_e` and renumber every later
     instant and every index list (§3.3).
   - **Record the result** in the mutator's own section as a **Mode
     filters** line: what is blocked where and why, or "none; all filter
     sites reviewed <date>" with the reasoning for the risky modes. When a
     block is added, update the §3.4 matrix and the mode's spoke doc in the
     same change.
   - **Regression pass pending.** Every mutator except `discomode`, `xray`,
     `virtualboy`, `nobackgrounds`, `autorun`, `ducked`, `fly`, `noduck`,
     `nojump`, `backwards`, `heavy`, `hitstun`, `pinball`, `planted`,
     `pogo`, `predator`, `cantaim`, `fastanimation`, `rocketenemies` and
     `weakenemies`, and the instants that
     existed before the volleys (everything except `knifevolley`,
     `pipevolley`, `wrenchvolley`, `drugparty`, `nukeparty`, `proxparty`,
     `kaboom`, `noarmor`, `longjump`, `freezer` and `insurrection`) predate
     this rule and have not all been reviewed this way (the owner plans a
     dedicated pass). Do not treat today's filters as complete coverage.
7. **Effect wiring.**
   - Purely visual: `MutatorEnabled(MUTATOR_FOOBAR)` checks in the appropriate
     client file (`StudioModelRenderer.cpp`, `view.cpp`, `colorcor.cpp`, etc.).
   - Gameplay: `MutatorEnabled` checks in the server hot paths. If the check
     needs to be *very* hot (per-projectile), mirror it as a `BOOL`
     alongside `m_iNotTheBees` / `m_iDontShoot` / `m_iVolatile` and toggle it
     in the `m_flDetectedMutatorChange` apply block.
   - World cvar: extend `EnvMutators` with an on/off pair that also restores
     the pre-mutator default. Never rely on hard-coded default values —
     capture the pre-mutator value at map start.
   - Weapon grant: extend `GiveMutators`. Use `HasNamedPlayerItem` guards.
     Do not `SelectItem` inside a Give path if the mode may be spectator or
     paused.
   - Client-only kickoff: extend `MsgFunc_AddMut` (the `mutatorId == ...`
     ladder) and its mirror inside the `254` clear-all branch and the
     `CHudStatusIcons::Draw` expiry loop.
   - New source file (e.g. client `cl_dll/mutator_<name>.cpp` or
     `cl_dll/vgui_<Name>Window.cpp`): register it in all three build lists in
     the same change. Client: `src/projects/vs2019/hl_cdll.vcxproj`
     (`ClCompile`), `hl_cdll.vcxproj.filters` (`ClCompile` with
     `<Filter>Source Files\cl_dll</Filter>`), and `src/linux/Makefile.hl_cdll`
     (`$(HL1_OBJ_DIR)/<name>.o`). Server: `hldll.vcxproj`,
     `hldll.vcxproj.filters` (`Source Files\dlls`) and `src/linux/Makefile.hldll`.
     A file missing from `.filters` still builds, so the gap is silent; the
     `mutator_tinnitus`, `mutator_myfavtexture`, `mutator_goldeneye`,
     `mutator_linemode` and `mutator_blur` adds all missed it until 2026-10-14.
8. **VGUI vote panel.** No code change needed unless the mutator should be
   *hidden* from the vote grid; if so add a `strstr(sMutators[i].name, ...)`
   skip in `CVoteMutatorPanel` constructor (matching the existing
   slowmo/speedup/topsyturvy/itemsexplode/explosiveai list).
9. **Pause/restore.** Nothing to change — the pause system operates on IDs
   and TTLs, not on effects.
10. **Documentation.** Add a row to the catalogue in §8 and update any relevant
  spoke doc (`workspace/ai/voting_system.md`,
  `workspace/ai/gamerules.md`, mode-specific docs when the mutator is
  permanently associated with a mode). Also add/update the mutator entry in
  `workspace/redist/readme.txt` under the current version's New Mutators list
  with name + short description. If the mutator adds `titles.txt` entries,
  `Ice_*` resource tokens or command-menu buttons, add their twins in every
  overlay (`workspace/redist_ru/`, `redist_de/`, `redist_es/`) in the same change
  ([localization.md](localization.md) §3). Update the game manual in the same
  change ([manual.md](manual.md)): a timed mutator gets its entry on its
  `mutators-a.json`/`mutators-b.json` page, a row in `mutator-list` and the
  filter matrix on `mut-filters` (`mutators-c.json`); an instant gets its row on
  `instant-mutators` and its `mut-instant-*` page. Renumber every "vX.Y index"
  the insert shifts (`mutator-list`, `instant-mutators`, per-mutator pages,
  `sp.json`), then rebuild with `Build-Manual`.
11. **Build.** Windows: `workspace/Build-Windows.ps1`. Linux:
   `workspace/build-linux.sh`. Both DLLs must rebuild (`ice.dll` and
   `client.dll`) so the shared const.h change is picked up on both sides.
   If the change added a source file, confirm the `.vcxproj` and
   `.vcxproj.filters` item lists still match (see the project audit snippet in
   [cir.md](cir.md#adding-a-source-file)).

---

## 10. Known pitfalls & invariants

- **Symmetric IDs and ordering.** `MUTATOR_*` values are on the wire. Keep
  `common/const.h`, `grave-bot-src/common/const.h`,
  `dlls/gamerules.cpp::g_szMutators[]`,
  `cl_dll/vgui_TeamFortressViewport.cpp::sMutators[]`, and
  `workspace/redist/settings.scr` mutator IDs synchronized. Canonical order is
  alphabetical; inserting a new mutator requires renumbering all later IDs in
  every one of those lists in the same change. Keep
  `workspace/redist/server_commands.txt` mutator bullets alphabetized too, with
  matching mutator names and descriptions, and update
  `workspace/redist/readme.txt` New Mutators release notes with the new mutator
  name/description.
- **HUD sprite declaration count.** The first line of
  `workspace/sprites/hud.txt` is the sprite declaration total. Any add/remove
  of a sprite alias (including mutator icons like `pacifist`) must update that
  number, or trailing entries can fail to load.
- **List memory (server).** `MutatorsThink` used to `unlink` nodes without
  `delete` — resulting in a heap leak per expiration. The current code deletes
  cleanly; do not remove the `delete m;` calls in the expiration pass, the
  destructor's `FreeMutatorChain`, or the equivalent frees in
  `PauseMutators`/`RestoreMutators`. `CGameRules::~CGameRules()` also
  destroys both lists because `g_pGameRules` is `delete`d and reallocated on
  every map change.
- **List memory (client).** The same bug existed in
  `cl_dll/status_icons.cpp` (unlink without `delete`) and
  `hud_msg.cpp::MsgFunc_InitHUD` (nulling without freeing). Both are fixed.
  `MsgFunc_AddMut` also has a duplicate-alloc guard — a repeat mutator id in
  the payload updates the existing node instead of leaking a new one.
- **String-pool leak.** Do not go back to unconditional
  `gpGlobals->startspot = ALLOC_STRING(szMutators)`. The engine's string pool
  has no free path — you leak one string per tick otherwise. The current code
  only allocates when the value actually changes.
- **Runes and precache.** Even with `mp_allowrunes 0`, runtime rune creation
  (mutators, JvS, snowball path) can still occur; `CWorld::Precache` must
  always call `PrecacheRunes()` or `PF_precache_model_I` will fatal on
  `models/w_runes.mdl`. Applies to mutators that give runes as side effects.
- **Physinfo keys.** `topsy`, `haste`, `prop` and `vvv` are read by
  `pm_shared/pm_shared.c` on both sides. Server writes them via
  `g_engfuncs.pfnSetPhysicsKeyValue`. Keep the key names in sync — a typo
  silently disables the effect. Predicted per-player movement state must live
  in a `pmove` user field that the engine copies back on the server and
  `UpdateClientData` sends (`vvvvvv` uses `fuser1`); `iuser4` is not free
  (pm double jump vs `cd->iuser4 = m_iWeapons2`).
- **Third-person / iron sight / tinnitus.** The three "kickoff" mutators
  need explicit *stop* paths in three places: the client's expiry pass in
  `CHudStatusIcons::Draw`, the `254` clear-all branch of `MsgFunc_AddMut`, and
  `MsgFunc_InitHUD` (level start). Missing one causes the effect to persist
  after the mutator ends.
- **Vote synthetic slots.** `RANDOM` is `MAX_MUTATORS + 1`; `INSTANT MUTATORS`
  is `MAX_MUTATORS + 2`; `CLEAR` is `MAX_MUTATORS + 3` (`MUTATOR_VOTE_*` in
  `common/const.h`). Do not confuse them for real IDs — they never end up
  in `g_szMutators[]` and must not be pushed through
  `sv_addmutator`/`sv_mutatorlist`. They shift automatically when a mutator is
  added because they are defined from `MAX_MUTATORS_CL`; a compile-time check
  in `multiplay_gamerules.cpp` catches `MAX_MUTATORS` drifting from them.
- **JOPE cleanup.** `MUTATOR_JOPE` writes to the client info-key `j` as a
  backup slot for the original `netname`. If a player reconnects while JOPE is
  paused (round-based), the info-key persists — the restore path handles this
  by re-triggering `m_flDetectedMutatorChange`, which reruns the JOPE apply
  loop. Removing that scheduled reapply will strand players as "Jope".
- **`EnvMutators` cvar guards.** Every cvar override in `EnvMutators` is
  fenced with a "current value == mutator value" check. This is intentional:
  server admins may run with `sv_gravity != 800`, `sv_stepsize != 18`,
  `sys_timescale != 1`, etc., and the fence prevents mutator toggling from
  clobbering their custom defaults. Preserve that pattern when adding new
  world-cvar mutators.
- **Removing map entities at runtime.** Stock brush classes keep raw pointers
  to each other (`CFuncTrackChange::m_train`, and before 2026-10-15
  `CFuncTankControls::m_pTank` and `CPlatTrigger::m_pPlatform`). Before a
  mutator deletes a class of map entity, check who points at it and give the
  target an `UpdateOnRemove` cleanup or the holder an `EHANDLE`. Stop looping
  `CHAN_STATIC` sounds first too; clients keep playing them after the entity
  is freed (§3.3.3).
- **Giving things at runtime.** Anything an instant mutator hands out must be
  precached at map start (`item_healthkit` was not until 2026-10-16), and
  runes must go through `CWorldRunes::GiveRune`, not `GiveNamedItem`
  (§3.3.4). Mode-owned runes (JvS Jesus) must be skipped by instants that
  replace or drop runes.
- **Spawning monsters at runtime.** A monster an instant creates must be
  precached in `W_Precache` (every map, every mode), and anything that
  outlives the instant needs a tag and a removal in `RemoveAndFillItems`, or
  round-based modes carry it into the next round (`insurrection`, §3.3.9).
  Set spawn-time fields (`pev->weapons`, spawnflags) before
  `DispatchSpawn`, free a refused edict with `REMOVE_ENTITY`, and set AI
  state (`m_hEnemy`, ideal state) after it, because `MonsterInit` resets it.
  Gate on `FAllowMonsters()`.
- **Instant indices are alphabetical.** `instant_mutator_e` values follow
  the ASCII order of the instants' operator-facing names (§3.3), the same
  policy as `MUTATOR_*` IDs. A new instant is inserted at its alphabetical
  place, with its `case` at the same position in the `AddInstantMutator`
  switch, and every later value shifts by one; never append it at the end to
  keep the old numbers. Renumber every list in the same change:
  `server_commands.txt` (list + the `allguns` note, English and every overlay copy), `settings.scr`,
  `readme.txt`, this doc (§3.3 list, §3.3.1-§3.3.5, §5.3),
  `vgui_system.md` and the manual's index tables ([manual.md](manual.md)). Operator configs that use `sv_addinstantmutator <n>` must
  be rechecked after an update.
- **Removing owned weapons.** `RemovePlayerItem` unlinks the weapon and
  clears `m_pLastItem` and `m_pLastRef` (holster-mode last weapon), so
  callers can `Kill()` it without `SelectLastItem` later promoting a freed
  entity. Keep both clears there rather than at each call site.
- **Screen-space render passes.** `linemode`, `discomode`, `predator`,
  `blur` and `virtualboy` run at the top of `HUD_Redraw` in that order, each
  reading the back buffer the previous one left; `virtualboy` is the display
  and stays last. A new pass that needs the 3D frame without the HUD
  belongs in the same spot (before `virtualboy`); one that needs the world projection must capture
  it in `HUD_DrawNormalTriangles`, because `HUD_Redraw` runs in 2D state. A
  pass that binds a texture on a unit other than the active one must rebind
  that unit's previous texture: the engine caches per-unit bindings
  (lightmaps live on unit 1; `predator` also binds unit 2 and restores it). `LineMode_DrawHud` and `VirtualBoy_DrawHud`
  are the only passes after `gHUD.Redraw`; the virtualboy one assumes the 3D
  area is already pure red. While `LineMode_HudInverted()` is true the HUD
  draws over an inverted image, so any dark overlay drawn during
  `gHUD.Redraw` has to draw white then (see `DrawFadeToBlackOverlay`); a new
  pass that recolours the 3D view must be added to the `invert` exceptions in
  `LineMode_Draw`, as `discomode`, `predator` and `virtualboy` are.
- **Second studio passes.** `predator` re-runs `IEngineStudio.StudioDrawPoints()`
  for every body part into its own framebuffer (§3.36). A change to
  `StudioRenderFinal_Hardware` must keep that call right after the engine's
  `StudioDrawPoints()` and inside the same `glDepthRange` / cull bracket, or
  the mask depth stops matching the scene depth and models lose their heat.
- **Extra views per frame.** `xray` (and the portal renderer) make the
  engine render more than one view a frame, so `V_CalcRefdef`,
  `HUD_DrawNormalTriangles`, `HUD_DrawTransparentTriangles` and every studio
  draw can run more than once. Per-frame logic in `V_CalcNormalRefdef` must
  not run for the xray view (it reuses the saved params), and code in
  `StudioDrawModel` / `StudioDrawPlayer` that allocates, plays or advances
  something per call needs a `XRay_SecondView()` guard or must be time
  gated (§3.31).
- **`GL_CLIP_PLANE0` is shared.** `xray` and `nobackgrounds` both enable
  it inside `V_CalcRefdef` and switch it off around studio draws and in
  `HUD_DrawNormalTriangles`; `xray` stands down while `nobackgrounds` is on.
  A new feature that needs a user clip plane must use another plane or join
  that arbitration, and must turn it off again in `HUD_Redraw` so it never
  reaches 2D drawing (§3.31, §3.33).

---

## 11. Cross-links

- Round-based mode docs (each covers where they pause/restore):
  `workspace/ai/arena_gamerules.md`, `chilldemic_gamerules.md`,
  `horde_gamerules.md`, `jvs_gamerules.md` (JVS / Iceman),
  `lms_gamerules.md`, `loot_gamerules.md`, `prophunt_gamerules.md`,
  `shidden_gamerules.md`.
- Voting umbrella: `workspace/ai/voting_system.md`.
- Server side gamerules umbrella: `workspace/ai/gamerules.md`.
- Client umbrella: `workspace/ai/client.md`, `workspace/ai/vgui_system.md`.
- Runes: `workspace/ai/runes.md` (mutators that grant runes must precache).
- Particles: `workspace/ai/particle_system.md` (mutator FX often use aurora
  particle definitions).

## 12. Deprecated / superseded docs

- `workspace/ai/mutator_pause_system.md` (removed) — content merged into §7 of
  this file. Existing references in [cir.md](cir.md) and [server.md](server.md)
  have been redirected here.
