# Weapons — AI Context Spoke

Cross-cutting reference for everything that registers a `weapon_*` classname. Most weapons have a server-side authority half (in `workspace/src/dlls/`) and a client-side prediction half (in `workspace/src/cl_dll/`, primarily `ev_hldm.cpp` + `wpn_shared/` mirrors). This file documents the **mechanics** they share and inventories every `weapon_*` entity.

> Parents: [server.md](server.md), [client.md](client.md). Sister docs: [player.md](player.md) (impulse abilities), [gravebot_combat.md](gravebot_combat.md) (bot weapon use), [runes.md](runes.md) (rune-modified fire behaviour).

## File Map

- `workspace/src/dlls/weapons.{h,cpp}` — `CBasePlayerItem`, `CBasePlayerWeapon`, the `ItemPostFrame` dispatcher, weapon registry (`ItemInfoArray`), `CGrenade` base, and shared helpers (`ApplyMultiDamage`, `EjectBrass`, `W_Precache`, throw helpers).
- `workspace/src/dlls/<weapon>.cpp` — one file per weapon (a few share, e.g. `mp5.cpp` covers `weapon_mp5` and `weapon_9mmAR`).
- `workspace/src/dlls/ggrenade.cpp` — core grenade entity logic (`CGrenade`) plus specialized throwable entities such as `freezegrenade`.
- `workspace/src/dlls/napalm_pool.cpp` — persistent flame-hazard entity used by flamethrower reload fuel-dump mode (`napalm_pool`).
- `workspace/src/dlls/wpn_shared/hl_wpn_glock.cpp` — the only HLSDK-shared weapon kept under `wpn_shared/`.
- `workspace/src/dlls/dual_*.cpp` — akimbo variants spawned by the Dualizer mutator (one per base weapon).
- `workspace/src/cl_dll/ev_hldm.cpp` — client prediction events (`EV_FireXxx`). A new server weapon that fires while held by the local player must register a matching event here or it will feel laggy.
- `workspace/src/cl_dll/hl/hl_events.cpp` — event-script hook table (`gEngfuncs.pfnHookEvent("events/<name>.sc", EV_FireXxx)`).
- `workspace/redist/events/*.sc` — event script stubs loaded by both server `PRECACHE_EVENT` and client `HookEvent`.
- `workspace/src/cl_dll/wpn_shared/` — client mirrors of select weapons (used by Half-Life predicted weapons).

## Viewmodel Skin Matrix (Client)

Weapon finish and HEV sleeve color are now resolved as separate client dimensions.

- Weapon finish cvar: `cl_weaponmodel` (`0..5`)
- Sleeve cvar: `cl_sleevemodel` (`0..4`)
- Runtime composition for first-person `v_*.mdl` uses:
	- `combinedSkin = weaponIndex * 5 + sleeveIndex`
- Compatibility fallback exists: if a model has fewer skin families than `combinedSkin`, client falls back to weapon-only skin until that QC/model is migrated.

Implications for weapon assets:

- Each `v_*.qc` texturegroup must expose 30 rows (6 weapon finishes x 5 sleeve colors) in the same deterministic row order used by the formula above.
- Client event visuals that previously keyed off raw skin indexes should use the shared helper `UseIceVisualStyle()` so mutator overrides (`HALFLIFE`) and forced viewmodel finishes (`GOLDENGUNS`) remain consistent.

### Shared HD Sleeve Texture Workflow

Some HD QCs reference shared sleeve textures under `models/hd/` (for example `iceSleeve_*.bmp` and `iceSleeveExt_*.bmp`) instead of model-local texture files.

- Color correction strategy used by current content:
	- Use the blue variant (`iceSleeve_blue.bmp` / `iceSleeveExt_blue.bmp`) as a structure template.
	- Preserve the target color image (red/yellow/green) for non-gray regions.
	- Transplant gray detail regions from the blue template into the target variant.
- Keep outputs as 8bpp indexed BMP to avoid compile/runtime incompatibilities.
- `$texturegroup` row 0 token names must match the actual SMD mesh token names for each sleeve/hand slot. If row 0 references a different token family (for example row 0 uses `GLOVED_sleeve_orange` while the SMD still uses `GLOVED_sleeve_blue`), studiomdl keeps the source token and that slot appears "stuck" across rows.
- If orange must be the first sleeve row for a model, retoken the SMD sleeve slot(s) to orange first, then keep QC rows in the expected orange/blue/red/yellow/green order.
- Rebuild caveat: touching only shared textures may not trigger recompiles because `Compile-Model` compares timestamps inside each model folder. Touch dependent QCs (or run a clean model build) to force all affected MDLs to refresh.

## CBasePlayerWeapon Mechanics

All player weapons derive from `CBasePlayerWeapon` (in `weapons.h`). The base provides:

- **`ItemInfo`** — registered through `GetItemInfo(ItemInfo *p)`. Fields: `pszName`, `iMaxAmmo1/2`, `pszAmmo1/2`, `iMaxClip` (or `WEAPON_NOCLIP`), `iSlot`/`iPosition` (HUD), `iId` (must match a `WEAPON_*` enum in `weapons.h`), `iFlags` (`ITEM_FLAG_*`), `iWeight`, `pszDisplayName`.
- **Lifecycle hooks** — `Spawn`, `Precache`, `FallInit`, `Materialize`, `Respawn`, `AddToPlayer`, `Deploy`/`DeployLowKey`, `Holster`, `RetireWeapon`, `DestroyItem`.
- **Per-frame dispatch** — `ItemPostFrame()` (in `weapons.cpp`) reads `m_pPlayer->pev->button` and calls into the per-weapon virtuals.

### Virtual entry points (in firing-priority order inside `ItemPostFrame`)

| Virtual | Button | Notes |
|---------|--------|-------|
| `PrimaryAttack()` | `IN_ATTACK` | Gate `m_flNextPrimaryAttack`. Multiply final delay by `g_pGameRules->WeaponMultipler()`. |
| `SecondaryAttack()` | `IN_ATTACK2` | Gate `m_flNextSecondaryAttack`. |
| `Reload()` | `IN_RELOAD` | Only fires when `iMaxClip() != WEAPON_NOCLIP` **or** the weapon overrides `AcceptReload()` to `TRUE` (see below). |
| `WeaponIdle()` | none | Called when no fire buttons; gate `m_flTimeWeaponIdle`. |
| `SemiAuto()` | — | Return `TRUE` if the weapon should require button release between shots; default `FALSE`. |
| `UseDecrement()` | — | Return `TRUE` when client predicts the weapon. Standard pattern: `#if defined( CLIENT_WEAPONS ) return TRUE; #else return FALSE; #endif`. |
| `AcceptReload()` | — | New (see Proximity Mines / Freeze Grenades / Snowball / Vest / Napalm Fuel Dump / Melee Smash / Portal clear / Gauss EMP vent / Egon and Railgun charged modes / Nuke suicide plant / Vice drug package, below). Default `FALSE`. Return `TRUE` to force `IN_RELOAD` to invoke `Reload()` even on `WEAPON_NOCLIP` weapons. Used by `CCrowbar` / `CWrench` / `CDualWrench` (charged smash), `CSatchel` (prox mine), `CTripmine` (prox mine), `CHandGrenade` (freeze throw), `CSnowball` (repack one snowball), `CVest` (enable proximity trigger mode), `CFlameThrower` and `CDualFlameThrower` (fuel dump), `CGauss` (EMP vent), `CEgon` (nova ball), `CRailgun` and `CDualRailgun` (charged rail + nuclear endpoint blast), `CAshpod` (portal clear), `CNuke` (suicide-plant package), and `CVice` (drug package throw). Knife zoom uses `Reload()` but does not rely on `AcceptReload()` (it uses the `iMaxClip = 1` hack instead). |

### Quick Recipe: Third Attack Through `Reload()` (Server + Client)

Use this when a weapon needs a third fire mode on `IN_RELOAD`.

1. **Server dispatch contract (required):**
  - Override `AcceptReload()` to return `TRUE` for `WEAPON_NOCLIP` weapons.
  - Implement `Reload()` in the weapon class (`workspace/src/dlls/<weapon>.cpp`).
2. **Choose input semantics explicitly:**
  - **Press-edge action:** gate with `m_pPlayer->m_afButtonPressed & IN_RELOAD` (portal clear, zapgun laser, chainsaw triple slash start).
  - **Hold action:** allow per-frame `Reload()` re-entry while `m_pPlayer->pev->button & IN_RELOAD` (egon/rail charge, hivehand fast recharge).
3. **Set all cooldown clocks inside `Reload()`:**
  - Update `m_flNextPrimaryAttack`, `m_flNextSecondaryAttack`, and `m_pPlayer->m_flNextAttack` together.
  - If this is a predicted weapon, missing `m_pPlayer->m_flNextAttack` often causes base `ItemPostFrame()` timing side-effects.
4. **Server authority for gameplay:**
  - Keep traces, damage, entity spawning, and state transitions under server authority (`#ifndef CLIENT_DLL` where appropriate).
  - If follow-up shots are timed (burst/combo), server can schedule them with think callbacks.
5. **Client prediction for visuals (critical):**
  - Register/predict visual events in `ev_hldm.cpp` + `hl_events.cpp` + `redist/events/*.sc`.
  - Do not rely on server-only think callbacks for local viewmodel animation cadence; mirror delayed local playback with `PLAYBACK_EVENT_FULL(..., delay, ...)` when needed (chainsaw/fingergun pattern).
6. **Prediction state sync (only when custom fields are used by predicted logic):**
  - Wire custom weapon fields through server [client.cpp `GetWeaponData`](workspace/src/dlls/client.cpp) and client [hl_weapons.cpp `HUD_WeaponsPostThink`](workspace/src/cl_dll/hl/hl_weapons.cpp).
  - Add corresponding `weapon_data_t` fields to both `workspace/redist/delta.lst` and `workspace/src/network/delta.lst` or values are dropped on the wire.
7. **Regression checklist:**
  - Tap reload, hold reload, and release mid-action paths.
  - Primary/secondary recover correctly after reload mode exits.
  - Underwater/invalid-surface/insufficient-ammo deny paths set sane cooldowns.
  - Weapon switch during reload mode does not leak state/sounds/thinks.

### Ammo accounting

- `iMaxClip = WEAPON_NOCLIP` (-1) means the weapon has no clip; ammo is consumed directly out of `m_pPlayer->m_rgAmmo[m_iPrimaryAmmoType]`.
- `iMaxClip > 0` enables `m_iClip` and the engine reload machinery (`m_fInReload`, `DefaultReload`).
- `pszAmmo1 = NULL` + `iMaxAmmo1 = -1` means the weapon never consumes ammo (knife, fists, wrench).
- `ITEM_FLAG_EXHAUSTIBLE` removes the weapon from inventory when ammo is exhausted (satchel, tripmine, snark, handgrenade).
- `ITEM_FLAG_LIMITINWORLD` caps how many copies can exist as world entities at once.
- The client crosshair ammo warning (`RELOAD` / `LOW AMMO` / `NO AMMO`, `cl_crosshairammo`) reads `iClip`, `iMaxClip`, the reserve and `iMax1`, so a weapon's `GetItemInfo` clip and max values decide when it shows. `iMax1 <= 1` (vest, nuke, CtC chumtoad) never shows `LOW AMMO`. Weapons whose ammo does not behave like ammo (regenerating hornets, gathered snowballs, the CtC chumtoad objective) are special-cased by classname in `GetCrosshairAmmoWarning`; add a new one there. See [client.md → Crosshair Ammo Overlay](client.md#crosshair-ammo-overlay).

### Helpers used everywhere

- `DefaultDeploy(viewmdl, weaponmdl, anim, animExt, skiplocal=0, body=0)` — view/weapon model swap + anim, sets `m_pPlayer->m_szAnimExtention`. Pair with `DefaultHolster(anim, body)`.
- `DefaultReload(clipSize, anim, delay, body)` — sets `m_fInReload`, animates, and `ItemPostFrame()` finishes the swap after `m_flNextAttack`.
- `SendWeaponAnim(anim, skiplocal=1, body=0)` — client-predicted when `CLIENT_WEAPONS` is defined.
- `GetNextAttackDelay(delay)` — accurate timer that rolls over float precision near match boundaries.
- `EjectBrassLate()` / `EjectShotShellLate()` — schedule shell-eject TEs via `m_flEjectBrass` / `m_flEjectShotShell`.
- `ThrowGrenade()`, `ThrowSnowball()`, `ThrowRocket()` — used by the “off-hand grenade” (impulse 209) and several gamerules; see [player.md](player.md).

### Off-hand moves and holstered players

`StartKick`, `StartPunch`, `ThrowGrenade` (and the `EndKick` / `EndPunch` cleanup) are `CBasePlayerWeapon` methods, so they need a weapon instance. Callers get it from `CBasePlayer::GetOffhandWeapon()`, never by casting `m_pActiveItem`: it returns the active weapon, or, while the player is holstered (impulse 219, `m_pActiveItem == NULL`), an inventory weapon that only stands in for the empty hands. Inside these methods `m_pPlayer->m_pActiveItem != this` means "proxy": the punch uses the free-hand `EFLAG_PUNCH` overlay, `CanKick` / `CanPunch` / attack timers of the proxy are ignored, and `Holster()` / `Deploy()` / `DeployLowKey()` are never called on it. `EndPunch` only redeploys the weapon that is still in hand. The punch ends from `CBasePlayer::PreThink` (`m_fPunchEndTime`), not a weapon think, and `CBasePlayerWeapon::ItemPostFrame` refuses a reload while that weapon's punch is in flight (`m_fPunchEndTime` set and `m_hPunchItem == this`): `EndPunch`'s `DeployLowKey` would cancel it through `DefaultDeploy`. `AutoMelee` likewise skips while the active weapon is reloading. See [player.md §4.13](player.md#413-holster-impulse-219).

### Prediction (`CLIENT_WEAPONS`)

When `CLIENT_WEAPONS` is defined, predicted weapons save `m_flNextPrimaryAttack`, `m_flNextSecondaryAttack`, `m_flTimeWeaponIdle` as `FIELD_FLOAT` (raw, not time-relative) — see `CBasePlayerWeapon::m_SaveData` in `weapons.cpp`. Always rebuild **both DLLs** when toggling this define; mismatched builds fail silently.

### Railgun Event Pattern (authoritative damage, client-rendered trail)

`weapon_railgun` and `weapon_dual_railgun` are now wired like Gauss for responsiveness:

1. Server weapon code (`railgun.cpp`, `dual_railgun.cpp`) precaches an event (`events/railgun.sc`, `events/dual_railgun.sc`) and stores the index (`m_usRailgunFire`).
2. `PrimaryAttack`/`SecondaryAttack` call `StartFire` in both builds (no `#ifndef CLIENT_DLL` gate around the first shot), so local prediction can emit effects immediately.
3. `Fire()` always calls `PLAYBACK_EVENT_FULL(FEV_NOTHOST, ...)` and carries only compact metadata (damage/side). This keeps local effects instant while preventing duplicate owner playback from server.
4. Server stays authoritative for gameplay: hit traces, reflection math, damage, decals, and recoil velocity remain under `#ifndef CLIENT_DLL`.
5. Client visuals live in `ev_hldm.cpp` (`EV_FireRailgun`, `EV_FireDualRailgun`): the callback rebuilds the spiral beam trail, impact glow, and impact sprite trail from predicted traces.
6. Client event registration is mandatory in `hl_events.cpp`, and both `events/*.sc` files must exist in `workspace/redist/events/`.

Dual secondary note: the first barrel is predicted immediately; the delayed off-hand barrel still fires server-authoritatively for damage, and a client-side delayed playback event keeps the second visual responsive.

### Railgun Charged Reload Nova (`+reload` on railgun / dual railgun)

`weapon_railgun` and `weapon_dual_railgun` now expose a hold-to-charge third mode through `Reload()` (`AcceptReload() == TRUE`) while remaining no-clip uranium weapons.

1. Charge gate: both weapons require at least `50` uranium, reject underwater charge, and block normal fire while charging.
2. Charge timing: hold `+reload` for `3.0s` (`RAIL_NOVA_CHARGE_TIME` / `DUAL_RAIL_NOVA_CHARGE_TIME`). Sound uses `weapons/egon_windup2.wav` on `CHAN_STATIC` with pitch ramp (`90 -> 185`).
3. Charge anim:
  - Single railgun: starts `RAILGUN_SPINUP`, then loops `RAILGUN_SPIN` with subtle punch jitter.
  - Dual railgun: loops `DUAL_RAILGUN_IDLE` during charge with the same jitter/pitch ramp.
4. Single charged release (`CRailgun::FireChargedShot`):
  - Consumes `50` ammo once.
  - Fires the normal rail trace (`StartFire`) so the expected rail hit still happens.
  - Computes first impact point from a forward trace and spawns a nuclear-style blast at that endpoint (beam disk + cylinder + explosion sprite, shake, `nuke_explosion.wav`).
  - Applies server-authoritative radial damage: `220` in radius `280` (`DMG_RADIATION | DMG_BLAST | DMG_ALWAYSGIB`).
5. Dual charged release (`CDualRailgun`):
  - Right barrel fires first (`FireChargedRight`), consumes `50` ammo total, and spawns right-side endpoint nuke.
  - Left barrel fires `0.5s` later via `FireThink` (`FireChargedLeft`) and spawns a second endpoint nuke.
  - Internal state uses `m_fInAttack == 1` (charging) and `m_fInAttack == 2` (waiting for delayed left shot).
6. Cancel paths: releasing reload, idling out, holstering, water transition, or ammo shortfall cancels charge, stops the static loop, and plays the egon-off stop cue when appropriate.

### Egon Nova Ball Third Mode (`+reload` on egon)

`weapon_egon` now has a reload-held super mode that coexists with normal beam primary/secondary behavior.

1. Charge gate: `Reload()` requires at least `50` uranium, rejects underwater charge, and calls `EndAttack()` first if the regular Egon beam is currently active.
2. Charge timing/audio: hold `+reload` for `3.0s` (`EGON_NOVA_CHARGE_TIME`) with startup loop pitch ramp (`weapons/egon_windup2.wav`, `90 -> 185`).
3. Charge visuals: reload charge continuously drives attack-style anims (`EGON_FIRE1..4`) plus recoil shake while held.
4. Fire path (`CEgon::FireNovaShot`):
  - Consumes `50` uranium and spawns `egon_nova_ball`.
  - Projectile uses `sprites/nhth1.spr`, flies at `350u/s`, leaves a beam-follow trail, and expires after `5.0s` if nothing is hit.
5. Aura damage while flying (`CEgonNovaBall::DealAuraDamage`):
  - Ticks every `0.25s` in a `280u` sphere.
  - Damages visible enemy living targets (players/monsters only, teammates/owner excluded) for `24` per tick (`DMG_ENERGYBEAM | DMG_NEVERGIB`).
  - Emits a per-target lightning trace beam (`TE_BEAMPOINTS`) so multiple simultaneous aura links render correctly.
6. Supernova detonation (`CEgonNovaBall::DoSupernova`):
  - Triggers on touch, water contact, or lifetime timeout.
  - Plays nuclear FX stack (disk/cylinder ring, explosion sprite, shake, `nuke_explosion.wav`).
  - Applies LOS-checked radial falloff damage to enemy living targets and breakables up to `320` within `380u` (`DMG_ENERGYBEAM | DMG_BLAST | DMG_ALWAYSGIB`).
7. Cancel paths: releasing reload before full charge, idling, or holstering cancels charge, stops the static startup loop, and cleanly returns to standard Egon idle/fire flow.

### Gauss EMP Vent (`+reload` on gauss)

`weapon_gauss` now exposes a reload-held third mode that vents stored charge as a non-damaging EMP pulse.

1. Input/state wiring:
  - `CGauss` now overrides `AcceptReload() == TRUE`.
  - Holding `+reload` enters a Gauss-style wind-up (`GAUSS_SPINUP` -> `GAUSS_SPIN`) using the existing spin event/pitch ramp.
  - Release is resolved in `WeaponIdle()` before normal idle selection, mirroring other hold-and-release third modes.
2. Charge duration and radius:
  - Starting EMP charge consumes `5` uranium immediately, even for very short taps.
  - While `+reload` is held, EMP spin drains additional uranium over time (`0.10s` MP / `0.30s` SP cadence).
  - Hold duration can be indefinite (no self-zap timeout).
  - Effective EMP radius scales with held time and clamps at `512u`.
3. Pulse visuals/audio:
  - On release, the player emits a radial disk pulse (`TE_BEAMDISK` + `TE_BEAMCYLINDER`) centered on the player.
  - Ring radius uses the exact final EMP radius value (same clamped `96..512` result used for entity disruption range).
  - Center flash sprite switches by `mp_icesprites` (`icesprites` cvar): orange (`sprites/hotglow.spr`) or ice (`sprites/ice_hotglow.spr`).
  - Spin loop is stopped through the normal reliable Gauss stop event, then release uses `GAUSS_FIRE2` + discharge audio.
4. EMP disruption behavior (server-authoritative):
  - Always disarms/removes in-range `monster_proxmine`, `monster_tripmine`, `monster_satchel`, and owner-linked `ent_portal` pairs.
  - Also expires active explosive/projectile entities (grenades/rockets/flak/plasma/napalm/snarks/chumtoads and related thrown projectiles).
  - Armed vests in range are neutralized via `CVest::DisarmForEMP()` (proximity mode + pending detonation are canceled).
5. Damage policy:
  - EMP pulse does **not** apply direct player damage; its effect is utility/disruption only.

### FreezeGun Shock-Combo Pattern (authoritative combo, client-rendered laser)

`weapon_freezegun` now has a primary plasma orb and a secondary hitscan ice laser with UT99-style combo behavior.

1. Server weapon code (`freezegun.cpp`) precaches and uses two events: `events/freezegun.sc` (primary plasma shot) and `events/freezegun_laser.sc` (secondary laser beam).
2. Primary attack remains projectile-authoritative: it spawns `plasma` via `CPlasma::CreatePlasmaRocket` and broadcasts the primary event for local responsiveness.
3. Secondary attack is server-authoritative hitscan with 1 ammo per shot. It traces forward, then falls back to a proximity-to-beam plasma search (`FindPlasmaTargetAlongBeam`) so fast-moving plasma still registers reliably.
4. On plasma hit, `CPlasma::DetonateByLaser(pAttacker)` reassigns plasma ownership to the laser shooter before explosion, so kill/attacker credit goes to the combo shooter (including when detonating another player's plasma).
5. Immediate secondary after primary requires a base-dispatch exception in `weapons.cpp::ItemPostFrame()`. The default path syncs secondary cooldown to primary after `PrimaryAttack`; Freezegun resets `m_flNextSecondaryAttack` back to `0.0f` in that branch.
6. Secondary beam alignment intentionally uses level view angles (`v_angle`) and does not include `punchangle`, preventing rapid follow-up shots from drifting off the plasma path.
7. Client visuals are driven by `EV_FireFreezeGunLaser` (`cl_dll/ev_hldm.cpp`) and event hook registration in `cl_dll/hl/hl_events.cpp`; shipping requires `workspace/redist/events/freezegun_laser.sc`.

### Shared freeze (players and monsters)

Every freeze runs through `CBaseMonster`, so players (`CBasePlayer : CBaseMonster`) and monsters share one mechanic, the same pattern as hitstun's `ApplyHitStun`. Code: `CBaseMonster::CanIceFreeze` / `Freeze` / `FreezeThink` / `Thaw` / `ClearFreeze` / `IceShatterEffect` and the free functions `IceExplode` / `IceShatter` in `combat.cpp`; constants and state in `basemonster.h`. Never freeze by poking `renderamt`, `rendercolor` or `FL_FROZEN` directly: call `Freeze()` / `Thaw()`.

| Source | Call | Effect |
|--------|------|--------|
| Freeze gun plasma (`plasma.cpp`, 100u splash) | `RadiusDamage(... DMG_FREEZE)` → `IceExplode` | Stacks `FREEZE_HIT_TIME`, ice shell, can shatter |
| Freeze grenade (`ggrenade.cpp`, 128u) | `IceExplode` via splash, then `Freeze(3s, no stack)` top-up | Top-up also freezes the thrower; never shatters by itself |
| Snow bomb (`snowbomb.cpp`, 160u) | `RadiusDamage(... DMG_FREEZE)` → `IceExplode` | Same as plasma |
| Shidden fart (`shidden_gamerules.cpp`) | `Freeze(5s, no stack, green, shell 25)` | Players only, see [shidden_gamerules.md](shidden_gamerules.md) |
| `DMG_CONFUSE` (zapgun, finger gun) | `Confuse()` → `Freeze(1.8-2.5s, no stack, no shell)` | Players only; only re-applies when < 0.5s is left |

- **Stacking.** `Freeze(flDuration, fStack, color, shellMax)` sets the end time to `left + flDuration` (stack) or `max(left, flDuration)`, capped at `FREEZE_MAX_TIME` (6s). The freeze decays in real time, so how many hits shatter depends on the time between them: each `IceExplode` hit adds `FREEZE_HIT_TIME` (1.5s), and a hit that leaves more than `FREEZE_SHATTER_TIME` (4.5s) shatters the target (4 hits in quick succession). `freezing.wav` plays when less than 0.5s was left; players also get a blue screen fade.
- **Ice shell.** `kRenderFxGlowShell` in the freeze color, `renderamt` = 0.1s ticks left, capped by the freeze's shell max (`FREEZE_SHELL_MAX` 60 for ice, 25 for the fart), so it thins as the freeze runs out. Duration and shell thickness are independent. `renderfx` / `renderamt` / `rendercolor` from before the freeze are saved on the first `Freeze()` and restored by `Thaw()` (only when a shell was drawn).
- **Melee finisher.** Kick, slide (both paths), shoryuken and dual wrench call `IceShatter(attacker, target)`, which shatters a target that `IsFrozen()` (any freeze, not the `EnableControl(FALSE)` hold) and returns the extra damage.
- **Shatter.** `IceExplode` / `IceShatter` stamp `m_flIceShatterTime` and return `max(health, max_health) * 4`. `Killed()` in the same frame (`IceShatterPending()`) throws glass (`TE_BREAKMODEL`, `g_Glass`) instead of a body. Players: `EF_NODRAW`, `GIB_NEVER`. Monsters: `GIB_CLEAR` → `CallGibMonster` ignores the violence cvars → base `GibMonster` skips flesh gibs and `bodysplat.wav` and removes the monster. Subclass `GibMonster` work still runs (grunts drop their gun, controllers remove their balls). A target that survives the hit (headshot mutator, damage scaling) stays frozen and visible.
- **Who can freeze (`CanIceFreeze`).** Needs `takedamage`, `health > 0`, no `FL_GODMODE`, no `EF_NODRAW`. Players: `IsAlive()` (includes `DEAD_FAKING`), not the armored man, `FPlayerCanTakeDamage` (has side effects in Shidden, Prop Hunt and KTS). Monsters: `FL_MONSTER`, `DEAD_NO`, not `MONSTERSTATE_SCRIPT` (TakeDamage won't kill a scripted monster), and the think must be `CBaseMonster::CallMonsterThink`, since that is what ticks the freeze. Turrets, Apache, Osprey, Nihilanth, tentacles, barnacles, rats, snarks, chumtoads and hornets use their own thinks and are not frozen. Bosses on the standard think (Gargantua, Big Momma) can be frozen and shattered. Self hits are skipped by `IceExplode` / `IceShatter`, not by `CanIceFreeze`.
- **Players.** `CBasePlayer::PostThink` calls `FreezeThink()` (alive only). `FL_FROZEN` holds them (pmove, weapons, `ACT_FROZEN`, the impulse 205-216 gate) and is reasserted every 0.1s tick. `Thaw()` leaves `FL_FROZEN` set while `m_bControlFrozen` (`EnableControl(FALSE)`) holds the player. `pev->iuser4` mirrors the ticks left for grave_bot (`> 0` frozen, `-1` clear). `Killed()` thaws before `PlayerKilled` so mode cleanup sees the pre-freeze render state; `Spawn()` calls `ClearFreeze()`. `PostThink` also drops a stale `FL_FROZEN` that has neither a freeze nor a control hold behind it.
- **Monsters.** `CallMonsterThink` calls `FreezeThink()` first; while `IsFrozen()` it skips `MonsterThink` (no `RunAI`, schedules, `Move()` or anim events), keeps `framerate` at 0 so the model holds the frame it was on (monsters have no freeze animation), and calls `StudioFrameAdvance()` to keep `animtime` current so thawing doesn't jump frames or `Move()` a long interval. `Thaw()` restores the saved `framerate`. Freeze fields are in `CBaseMonster::m_SaveData`, so single player saves keep frozen monsters frozen.
- **No attacks while frozen.** Think-driven attacks (anim events, `RunTask` damage) stop with the skipped think. Touch attacks fire from the engine, so `CBaseMonster::Touch` drops them while a monster `IsFrozen()` (headcrab and panther `LeapTouch`, ichthyosaur `BiteTouch`). `m_pfnTouch` itself is left alone, so the callback works again after the thaw. A headcrab that lands during the freeze does no damage, because `LeapTouch` ignores it once on the ground and then clears itself. `StopFrozenMovement()` runs when the freeze lands and on every frozen think. It cancels leap and charge momentum (horizontal velocity, any upward velocity, `avelocity`), so a frozen leaper drops straight down under normal gravity. `MOVETYPE_FLY` fliers and swimmers stop dead. Overrides that replace `Touch()` without calling the base skip the gate. Only `CTalkMonster` does that, and its touch just flags a player push. The client stubs `CBaseMonster::Touch` in `cl_dll/hl/hl_baseentity.cpp`.
- **Removed.** `CBasePlayer::m_iFreezeCounter` / `m_fThawTime`. The counter doubled as `renderamt`, which made the Shidden freeze last 2.5s instead of 5s, made a transparent player (`renderamt` 255) shatter on the first hit, and let a kick on any `FL_FROZEN` player (including `EnableControl` holds) force a shatter.

### Fingergun Burst Secondary Pattern (authoritative confusion, rapid burst playback)

`weapon_fingergun` keeps primary behavior but now adds a zapgun-style burst on secondary.

1. `SecondaryAttack()` fires one immediate `FingerFire()` and sets `m_iBurstShotsRemaining = 2` (`FINGERGUN_BURST_SHOT_COUNT - 1`).
2. Follow-up shots are server-think driven through `BurstThink()` with `FINGERGUN_BURST_SHOT_GAP = 0.10s`.
3. Burst state is reset in `Spawn`, `Deploy`, `DeployLowKey`, `Holster`, and `PrimaryAttack` so queued shots cannot leak across state transitions.
4. Both primary and burst shots share the same helper (`FingerFire`), so trace/damage/event behavior remains identical per shot (`DMG_CONFUSE` path).
5. Shared underwater lockout (`FINGERGUN_UNDERWATER_LOCKOUT = 0.15s`) blocks both primary and secondary.
6. Client builds mirror delayed owner-side feedback for burst shots 2 and 3 with delayed `PLAYBACK_EVENT_FULL(FEV_NOTHOST, ...)` calls, keeping perceived cadence aligned with server-think firing.

### CGrenade

`weapons.h` declares `CGrenade : public CBaseMonster` as the projectile base for thrown/timed explosives. Key entry points:

- `ShootTimed`, `ShootContact`, `ShootSatchelCharge`, `ShootTimedCluster` — factories.
- `Explode(Vector, Vector)` / `Explode(TraceResult*, int)` — TE_EXPLOSION + `RadiusDamage`.
- `BounceTouch`, `SlideTouch`, `ExplodeTouch`, `DangerSoundThink`, `Detonate`, `DetonateUse`, `TumbleThink`.
- `UseSatchelCharges(pevOwner, SATCHELCODE)` — detonate / release all `monster_satchel` belonging to a player.

### Explosion-Seeded Napalm Residue (`napalm_pool` from `CGrenade::Explode`)

Explosions that already produce the lingering center flame sprite now also attempt to seed a small number of `napalm_pool` entities on nearby static floor/wall surfaces.

1. Hook point: `ggrenade.cpp::CGrenade::Explode(TraceResult*, int)` now calls `CNapalmPool::DeployExplosionPools(...)` immediately after `RadiusDamage`.
2. Scale input: the helper receives both explosion damage (`pev->dmg`) and blast radius (`pev->dmg * 2.5f`) so pool budget scales with blast size.
3. Conservative count policy:
  - Desired pools = `floor(radius / 140)` clamped to `1..4`.
  - Hard local cap: no spawn when `>=10` pools already exist nearby.
  - Hard global cap: no spawn when `>=72` pools exist in the world.
  - Spacing guard: each candidate rejects if another pool is already within `52u`.
4. Surface patterning:
  - Radial probe pattern over a clamped pattern radius (`56..220u`) around the blast.
  - Per-angle floor probe (downward trace) plus wall probe (horizontal trace).
  - Wall deposits require mostly non-horizontal normals (`|normal.z| <= 0.70`) so ceilings/floors are not double-counted as wall placements.
  - Fallback: if all probes fail, one center floor probe is attempted.
5. Owner attribution + disconnect safety:
  - Pools use the explosion attacker as owner when that owner edict is still valid.
  - If owner is missing/freed or a disconnected player, spawn proceeds ownerless to avoid stale pointers.
  - Runtime burn attribution now also guards raw `pev->owner` against freed edicts before reading it.
6. Per-pool strength is intentionally modest and clamped:
  - Damage per tick = `flDamage * 0.008`, clamped to `0.8..1.5`.
  - Pool radius = `flRadius * 0.18`, clamped to `36..56`.

This keeps visual/gameplay follow-through for blasts while limiting entity growth under heavy explosive spam.

## User-Message Registry (weapon-relevant)

User messages registered in `player.cpp::LinkUserMessages()` that weapons depend on: `CurWeapon`, `AmmoX`, `AmmoPickup`, `WeapPickup`, `WeaponList`, `HideWeapon`, plus per-feature ones (e.g. `Brass`, `EjectBr`, `Crosshair`). Remember the **≤10-char name limit** (≤8 safe). Long payloads must be chunked — see [server.md → User-Message Registry](server.md#user-message-registry).

## Weapon Inventory (every `LINK_ENTITY_TO_CLASS( weapon_*, … )`)

Numbers in parentheses are `iSlot.iPosition` from each `GetItemInfo`. “Dual_*” weapons are spawned by the Dualizer mutator; you normally don’t put them in maps.

### Slot 1 — Melee
- `weapon_crowbar` → `CCrowbar` (`crowbar.cpp`) — while the `expcrowbar` mutator is active it gains an explode-on-contact swing, and its throw secondary + charged smash degrade to plain swings (see [Explosive Crowbar](#explosive-crowbar-expcrowbar-mutator)).
- `weapon_crowbar` → `CCrowbar` (`crowbar.cpp`) — when mutator `snarkbar` is active, thrown crowbar (`flying_crowbar`) impacts spawn five owner-attributed snarks around the impact with collision-safe placement retries.
- Thrown `flying_crowbar` / `flying_knife` / `flying_wrench` drop their weapon in a weaponbox on impact. Projectiles flagged `SF_FLYING_VOLLEY` (`weapons.h`), which the `knifevolley` / `pipevolley` / `wrenchvolley` instant mutators throw, vanish instead, and a volley crowbar skips the `snarkbar` wave. See [mutator_system.md §3.3.5](mutator_system.md).
- `weapon_knife` → `CKnife` (`knife.cpp`) — `+reload` toggles 30° sniper-style zoom; `+attack2` charges a thrown knife; `iMaxClip = 1` is a deliberate hack to force server-side reload routing.
- `weapon_wrench` → `CWrench` (`wrench.cpp`), `weapon_dual_wrench` → `CDualWrench` (`dual_wrench.cpp`)
- `weapon_chainsaw` → `CChainsaw` (`chainsaw.cpp`) — three attack modes: `+attack` does a standard close-range slash, `+attack2` runs the rev/loop thrust that can launch the player forward and add upward wall-climb boost when contacting brush surfaces, and `+reload` triggers a rapid 3-hit slash combo (`0.10s` spacing) with a deliberately longer post-combo cooldown than a normal primary slash.
- `weapon_rocketcrowbar` → `CRocketCrowbar` (`rocket_crowbar.cpp`) — melee/launcher hybrid: `+attack` swings, `+attack2` spawns a `CDrunkRocket`, and `+reload` remotely detonates your live thrown drunk rockets with a confirmation click (`buttons/blip1.wav`). Pro tip: **Use RELOAD button to detonate your drunk rockets**.
- `weapon_fists` → `CFists` (`fists.cpp`)
- `weapon_fingergun` → `CFingerGun` (`fingergun.cpp`) — joke gun used by some mutators. `+attack` fires a single confuse shot; `+attack2` fires a rapid 3-shot burst (`bang-bang-bang`) to improve hit reliability for brief confusion/freeze-style control. Both modes are blocked underwater.

### Slot 2 — Pistols / sidearms
- `weapon_glock`, `weapon_9mmhandgun` → `CGlock` (`wpn_shared/hl_wpn_glock.cpp`), `weapon_dual_glock` → `CDualGlock`
- `weapon_python`, `weapon_357` → `CPython` (`python.cpp`)
- `weapon_deagle` → `CDeagle` (`deagle.cpp`), `weapon_dual_deagle` → `CDualDeagle`
- `weapon_mag60` → `CMag60` (`mag60.cpp`), `weapon_dual_mag60` → `CDualMag60`
- `weapon_freezegun` → `CFreezeGun` (`freezegun.cpp`) — (planned) plasma-orb primary with a secondary ice laser that can detonate flying plasma for a mid-air freeze blast.
- `weapon_zapgun` → `CZapgun` (`zapgun.cpp`) — primary fires the classic zap tracer; secondary fires a delayed 3-shot burst (`pew-pew-pew` cadence); `+reload` fires a stun laser that applies finger-gun style confusion and renders as a client event beam. The laser beam is red in normal skin mode and blue when ice skins are active. All three fire modes are blocked underwater.

### Slot 3 — SMG / chain / shotguns
- `weapon_mp5`, `weapon_9mmAR` → `CMP5` (`mp5.cpp`) — primary `9mm`, secondary `ARgrenades` (M203).
- `weapon_smg` → `CSMG` (`smg.cpp`), `weapon_dual_smg` → `CDualSMG`
- `weapon_chaingun` → `CChaingun` (`chaingun.cpp`), `weapon_dual_chaingun` → `CDualChaingun` — both now have three functions: `+attack` fires, `+attack2` pre-revs without firing, and **hold `+reload` to pre-rev**; releasing reload grants a 1.0s bonus window (no windup + tighter cone) on primary fire.
- `weapon_shotgun` → `CShotgun` (`shotgun.cpp`)
- `weapon_sawedoff` → `CSawedOff` (`sawedoff.cpp`), `weapon_dual_sawedoff` → `CDualSawedOff`
- `weapon_12gauge` → `C12Gauge` (`gauge_shotgun.cpp`)
- `weapon_usas` → `CUsas` (`usas.cpp`), `weapon_dual_usas` → `CDualUsas` — full-auto shotgun.

### Slot 4 — Heavy / energy / explosive
- `weapon_crossbow` → `CCrossbow` (`crossbow.cpp`)
- `weapon_sniperrifle` → `CSniperRifle` (`sniper_rifle.cpp`)
- `weapon_railgun` → `CRailgun` (`railgun.cpp`), `weapon_dual_railgun` → `CDualRailgun` — beam/trail/glow are client event-driven (`EV_FireRailgun`, `EV_FireDualRailgun`) while hit/damage remains server-authoritative; `+reload` adds a 3-second charged mode costing 50 uranium that fires rail + endpoint nuke blast (dual: right now, left after 0.5s with a second nuke).
- `weapon_gauss` → `CGauss` (`gauss.cpp`) — primary hitscan beam, classic charge-up secondary, and a reload-held EMP vent pulse that scales to `512u` and disables nearby explosives/portals/armed vests without direct player damage.
- `weapon_egon` → `CEgon` (`egon.cpp`) — `+reload` adds a 3-second charged nova ball (50 uranium) that flies with periodic aura lightning damage and detonates in a nuke-style supernova on hit/water/timeout.
- `weapon_hornetgun` → `CHgun` (`hornetgun.cpp`), `weapon_dual_hornetgun` → `CDualHgun` — passive hornet trickle-recharges automatically; **holding `+reload` doubles the recharge rate** and plays the `func_healthcharger` loop for audible feedback (see below). Tracking hornets only seek players the active gamerules treat as hostile (see [Hornet Targeting](#hornet-targeting-gamerules-aware)).
- `weapon_flamethrower` → `CFlameThrower` (`flamethrower.cpp`), `weapon_dual_flamethrower` → `CDualFlameThrower` — `+reload` now performs a fuel dump that splats persistent `napalm_pool` hazards onto world/static surfaces (single: 3 pools, dual: 6 pools).
- `weapon_rpg` → `CRpg` (`rpg.cpp`), `weapon_dual_rpg` → `CDualRpg`
- `weapon_glauncher` → `CGrenadeLauncher` (`glauncher.cpp`) — `+reload` while clip is full now cycles primary payload mode (contact default, bounce, cluster, freeze, sticky prox satchel, sticky drug satchel); mode is shown on HUD, persists across holster/deploy, and resets after weapon loss/reacquire.
- `weapon_cannon` → `CCannon` (`cannon.cpp`) — `+reload` now fires a close-range defensive shockwave (2 rockets, radial knockback, projectile swat, no underwater effect).
- `weapon_nuke` → `CNuke` (`nuke.cpp`) — primary/secondary still launch the tactical nuke rocket (secondary = camera mode), and `+reload` now throws a sticky satchel-style nuclear package that arms as a proximity self-destruct trap.

### Slot 5 — Throwables / placeables
- `weapon_handgrenade` → `CHandGrenade` (`handgrenade.cpp`) — `+attack` throws a cluster grenade, `+attack2` throws a timed grenade, **`+reload` throws `freezegrenade`**. These timed throwables now detonate immediately when they touch a living player/monster; they still bounce/roll on non-living collision.
- `weapon_satchel` → `CSatchel` (`satchel.cpp`) — radio-detonated; **+reload deploys a proximity mine** (see below). Cold Ice variant: when a thrown satchel comes to rest it morphs into a `monster_human_assassin` decoy.
- `weapon_tripmine` → `CTripmine` (`tripmine.cpp`, slot 5/pos 3) — laser-beam mine; **+reload deploys a proximity mine** (see below).
- `weapon_snark` → `CSqueak` (`squeakgrenade.cpp`) — `+attack` throws one, `+attack2` dumps all carried snarks, and `+reload` remotely detonates your live thrown snarks with a confirmation click (`buttons/blip1.wav`). Detonation split: normal timer/impact pops keep the classic weaker snark blast, while explicit `+reload` detonation upgrades to hand-grenade-like blast damage/radius and emits a small explosion sprite + ring effect.
- `weapon_chumtoad` → `CChumtoad` (`chumtoad.cpp`) — variant snark. `+attack` throws one, `+attack2` dumps all carried chumtoads, and `+reload` remotely detonates your live thrown `monster_chumtoad` entities with a confirmation click (`buttons/blip1.wav`). Detonation split: normal timer/impact pops keep the classic weaker chumtoad blast, while explicit `+reload` detonation upgrades to hand-grenade-like blast damage/radius and emits a small explosion sprite + ring effect. In CtC mode this intentionally does **not** detonate objective charm toads (`monster_ctctoad`). Pro tip: **Use RELOAD button to detonate your thrown chumtoads**.
- `weapon_snowball` → `CSnowball` (`snowball.cpp`) — three-mode throwable: `+attack` performs a quick throw (fixed-speed lob), `+attack2` primes a held throw (release to throw with charge-based velocity), and **`+reload` repacks +1 snowball ammo** (up to `SNOWBALL_MAX_CARRY`) via holster/draw timing.
- `weapon_vest` → `CVest` (`vest.cpp`) — wearable suicide explosive with a third-mode `+reload` proximity trigger (see below).

### Special / utility
- `weapon_gravitygun` → `CGravityGun` (`gravitygun.cpp`) — `+reload` performs a short-range force-push burst that can launch multiple nearby valid targets (players/monsters/movable entities) with strong knockback + lift; successful bursts play a sonic-ring visual stack.
- `weapon_ashpod`, `weapon_portalgun` → `CAshpod` (`ashpod.cpp`) — `+reload` now performs **Portal clear**: removes both live owner-linked `ent_portal` entities (if present), plays a confirmation click (`buttons/blip1.wav`) on success, and plays a deny sound (`common/wpn_denyselect.wav`) when no portals were active. The action is press-edge gated with a small cooldown to avoid spam while holding reload.
- `weapon_vice` → `CVice` (`vice.cpp`) — `+attack` smokes (self-poison), `+attack2` drinks (self-poison), and `+reload` throws a short-range sticky drug package that arms as a proximity poison/confusion trap. Throwing the package consumes the Vice weapon (one-use utility drop).

## Grenade Launcher Full-Clip Mode Select (`+reload` on `weapon_glauncher`)

`weapon_glauncher` keeps normal reload behavior while the clip is not full. When the clip is full, reload is repurposed as a press-edge mode cycle for **primary fire only**.

### Modes (primary only)

1. Contact grenade (default)
2. Timed bounce grenade
3. Cluster grenade
4. Freeze grenade (`freezegrenade`)
5. Sticky proximity satchel package (`SF_SATCHEL_PROX_PACKAGE`, non-nuclear)
6. Sticky drug satchel package (`SF_SATCHEL_DRUG_PACKAGE`)

### Behavior

1. Secondary fire is unchanged (existing cluster/snowbomb behavior remains).
2. Every mode cycle prints center-HUD text with the newly selected mode.
3. Deploy and low-key deploy always print the currently active mode.
4. Selection persists while the weapon remains owned (holster/deploy safe).
5. Losing and re-acquiring the weapon resets mode to default contact.

## Chaingun Reload Pre-Rev (`+reload` on `weapon_chaingun` and `weapon_dual_chaingun`)

`weapon_chaingun` and `weapon_dual_chaingun` now use reload as a third function while preserving normal magazine reload behavior.

1. Normal reload path is unchanged when the clip is below max and reserve `9mm` exists (`DefaultReload` still runs).
2. If no top-off reload can happen (for example full clip), holding `+reload` now spins the barrels up without firing.
3. Releasing `+reload` arms a 1.0s bonus window.
4. `+attack` during that window skips the normal `0.4s` windup and uses a tighter base spread cone (`2°` instead of `3°`).
5. The bonus stays active for the full 1.0s window and then expires; on expiry, chaingun returns to the normal spin state flow.

## Gravitygun Force Push (`+reload` on `weapon_gravitygun`)

`weapon_gravitygun` now exposes a third mode via `Reload()` (`AcceptReload() == TRUE`): a short-range, mostly-utility sonic shove that focuses on displacement over raw damage.

### Wiring

1. `CGravityGun::Reload()` is called from base `ItemPostFrame()` when `IN_RELOAD` is held (no clip weapon + `AcceptReload`).
2. The mode is gated by `m_flNextRepulseTime`, because reload dispatch can re-enter every frame while the button is held.
3. Gameplay authority is server-side (`#ifndef CLIENT_DLL`); client path only advances `m_flNextAttack` to keep timing sane under prediction.

### Targeting and hit qualification

1. Burst origin is computed from the attacker origin (`pev->origin + forward * 36 + up * 28`), not from weapon model bones.
2. The attack first processes the currently held entity (if any), then scans a sphere of `180u` (`GRAVITYGUN_REPULSE_RADIUS`) for additional targets.
3. Allowed targets:
  - alive players,
  - alive monsters,
  - non-static movable entities.
4. Exclusions include owner, `worldspawn`, `SOLID_NOT`, `MOVETYPE_FOLLOW`, and static/non-physical movetypes (`NONE`/`PUSH`/`NOCLIP`).
5. LOS is required per target via `UTIL_TraceLine` from burst origin to target center.

### Knockback profile

1. Launch vector blends outward direction, a forward bias, and an upward bias.
2. Force scales by distance (`1150..1900`) and adds explicit vertical uplift (`220..420`) so victims are clearly lifted off the ground.
3. Damage is intentionally light (`8`) with `DMG_SONIC | DMG_NEVERGIB`; design intent is control/spacing, not lethality.

### Feedback and visuals

1. Success path (`>=1` target pushed):
  - `GRAVITYGUN_FIRE` anim,
  - `weapons/rocketfire1.wav`,
  - broadcast TE stack: `TE_BEAMDISK` + `TE_BEAMCYLINDER` + `TE_SPRITE` + `TE_DLIGHT`.
2. Fail path (`0` targets):
  - `GRAVITYGUN_PICKUP` anim,
  - `common/wpn_denyselect.wav`.
3. Burst sprites are precached from mod-local assets with fallback chain:
  - beam: `sprites/sanic.spr` -> `sprites/lgtning.spr` -> `sprites/glowbig.spr`
  - flash: `sprites/glowbig.spr` -> `sprites/animglow01.spr`

### Cooldowns

1. Success cooldown: `0.85s * WeaponMultipler()`.
2. Fail cooldown: `0.45s * WeaponMultipler()`.
3. `Reload()` updates all relevant clocks together:
  - `m_pPlayer->m_flNextAttack`
  - `m_flNextPrimaryAttack`
  - `m_flNextSecondaryAttack`
  - `m_flNextRepulseTime`

### Debug / maintenance note

- Developer trace (`developer > 0`) logs target count, burst origin, and sprite indexes per burst.
- Known failure signature: `beamSprite=0 flashSprite=0` means precache indexes were wiped before use. In this weapon, indices must not be zeroed after `Precache()` inside `Spawn()`.

## Cannon Shockwave Reload (`+reload` on `weapon_cannon`)

`weapon_cannon` now exposes reload as an instant defensive utility burst when enough rocket ammo is available.

### Wiring

1. `CCannon` now overrides `AcceptReload() == TRUE` and implements `Reload()` as a press-edge action (`m_afButtonPressed & IN_RELOAD`) to avoid hold-repeat spam.
2. Client reload dispatch was aligned with server behavior in `hl_weapons.cpp` (`iMaxClip() != WEAPON_NOCLIP || AcceptReload()`), so no-clip reload modes predict consistently.
3. `Reload()` is blocked underwater (`waterlevel == 3`) and when fewer than `2` rockets are available.

### Costs and cooldowns

1. Ammo cost: `2` rockets per shockwave.
2. Success cooldown: `4.5s * WeaponMultipler()`.
3. Fail cooldown (underwater/insufficient ammo): `0.45s * WeaponMultipler()`.

### Radius, knockback, and damage

1. Radius: `180u` around the player (`pev->origin + up * 36`).
2. Players and monsters are pushed radially away from the player in a full 360-degree protection ring, with modest upward lift.
3. Push strength is intentionally lighter than gravitygun repulse (`900..1450` force, `150..280` uplift, distance-scaled).
4. Light utility damage is applied to living targets only (`6`, `DMG_SONIC | DMG_NEVERGIB`).

### Projectile swat behavior

1. Nearby live projectiles/explosive entities inside the radius are also repulsed.
2. This includes common grenade/rocket/flak/plasma/hornet/snark/chumtoad/disc/flying-melee projectile classes plus generic dynamic bounce/fly/toss entities.
3. Projectile swat does not apply damage; it only redirects velocity.

### FX and player feedback

1. Burst visual stack reuses the gravity push language (`TE_BEAMDISK`, `TE_BEAMCYLINDER`, `TE_SPRITE`, `TE_DLIGHT`) with the same ice/non-ice color split.
2. Burst uses `weapons/rocketfire1.wav`; underwater denial uses `common/wpn_denyselect.wav`.
3. Client HUD pro tip was added for cannon: "Use RELOAD to blast a close-range shockwave".

## Cannon Flak Bounce Audio Culling (`flak` touch in `cannon.cpp`)

`CFlak::FlakTouch()` now applies layered audio culling so cannon flak still gives impact feedback without turning dense flak clouds into a full-volume sound wall.

1. The existing per-shard touch cadence gate is preserved (`m_flNextAttack`, `0.25s`), so one flak shard cannot spam bounce audio on rapid repeated contacts.
2. A new shared global gate (`CANNON_FLAK_BOUNCE_SOUND_GLOBAL_COOLDOWN = 0.06s`) limits how often any flak shard may emit `debris/concrete2.wav` in aggregate.
3. Bounce audio now requires a meaningful impact speed (`CANNON_FLAK_BOUNCE_SOUND_MIN_SPEED = 280u/s`) to suppress low-energy scrape chatter.
4. Playback switched to `EMIT_SOUND_DYN` with impact-scaled volume (`0.55` normal bounce, `0.80` hard bounce) plus small pitch variance, keeping bounce presence while reducing harsh chorus spikes.
5. Gameplay authority is unchanged: only audio emission is culled; touch velocity damping and damage timing continue through the same `FlakTouch()` path.

## Nuke Suicide Plant (`+reload` on `weapon_nuke`)

`weapon_nuke` now has a third fire mode through reload: a satchel-style sticky nuclear trap that is owner-safe and proximity-triggered.

### Wiring

1. `CNuke` now overrides `AcceptReload() == TRUE`, so no-clip reload dispatch is enabled.
2. `CNuke::Reload()` is press-edge gated (`m_afButtonPressed & IN_RELOAD`) and consumes `1` nuke ammo on launch.
3. Reload launch uses `monster_satchel` as the carrier package (thrown forward with player-velocity inherit), plays `weapons/glauncher.wav` as the launch thump, and applies standard attack cooldown clocks.
4. The thrown satchel is tagged with `SF_SATCHEL_NUKE_PACKAGE` so `CSatchelCharge::SatchelSlide()` treats it as a sticky payload instead of a decoy:
  - first non-owner brush/entity touch sticks immediately,
  - impact plays the satchel ground/wall bounce sound,
  - touch converts the package into `monster_proxmine` via `DeployProxMineAt(..., bNuclear=TRUE)`.
5. `CProxMine` reads `SF_PROXMINE_NUCLEAR` and switches to nuclear behavior:
  - larger detect radius (`PROXMINE_NUCLEAR_DETECT_RADIUS`),
  - team filtering disabled (owner is still exempt),
  - detonation uses nuke TE stack + `nuke_explosion.wav`,
  - kill pass executes over all living players/monsters except the real owner, producing the intended owner immunity while all others die.
6. Nuclear package indicator lights are always blue and intentionally ignore `icesprites`; this keeps the mine’s indicator identity distinct from standard red prox mines and Vice green drug mines.

### Reuse / mutator hook

- Proxmine deployment is now split into shared helpers:
  - `DeployProxMine(pPlayer, bNuclear, bDrug)` (trace + mount),
  - `DeployProxMineAt(pPlayer, origin, normal, bNuclear, bDrug)` (direct mount).
- This is the switch point for future mutators that want satchel/tripmine/proxmine deployments to become nuclear without adding a second mine class.

## Vice Sticky Drug Package (`+reload` on `weapon_vice`)

`weapon_vice` now has a third route via reload: a short-range sticky packet that converts into a proxmine-backed drug cloud trap.

### Wiring

1. `CVice` now exposes `Reload()` and `AcceptReload() == TRUE` for explicit third-mode dispatch.
2. Reload is press-edge gated (`m_afButtonPressed & IN_RELOAD`) and throws a `monster_satchel` carrier with `SF_SATCHEL_DRUG_PACKAGE`.
3. Satchel touch conversion reuses the same path as nuclear package conversion and mounts a `monster_proxmine` through `DeployProxMineAt(..., bNuclear=FALSE, bDrug=TRUE)`.
4. On successful throw, the player loses `weapon_vice` immediately (`m_iWeapons2` bit cleared + destroy path), making the mode intentionally single-use per pickup.

### Drug proxmine behavior

1. Detect radius is short-range (`PROXMINE_DRUG_DETECT_RADIUS`), smaller than normal proxmine.
2. On trigger, blast visuals use a small ring + dlight + sprite burst:
  - **green** in normal mode,
  - **blue** when `icesprites` is enabled.
3. After blast, the mine runs a brief lingering cloud (`PROXMINE_DRUG_DURATION`) that ticks (`PROXMINE_DRUG_TICK_INTERVAL`) poison + confusion damage (`DMG_POISON | DMG_CONFUSE`) in a compact radius (`PROXMINE_DRUG_RADIUS`), creating a short confusion-lock window.
4. Indicator light color is always **green** for drug mines and does not change with `icesprites`.

## Explosive Crowbar (`expcrowbar` mutator)

`MUTATOR_EXPCROWBAR` turns the ordinary `weapon_crowbar` into a demolition tool for the duration of the mutator. The primary swing is unchanged apart from the added blast. The throw secondary (`+attack2`) and the charged reload smash (`+reload`) are temporarily **folded into the primary swing** while the mutator is active, because the borrowed view model has no animations for them — see Caveats.

### Wiring

1. `crowbar.cpp` owns the whole feature. `ExplosiveCrowbarActive()` is the single gate and resolves through `g_pGameRules->MutatorEnabled()` on the server and the client-side `MutatorEnabled()` (declared `extern bool` for the `CLIENT_DLL` build) so prediction agrees with authority.
2. `CGameRules::GiveMutators` grants `weapon_crowbar` when the mutator is active and the player does not already own one. It intentionally does **not** `SelectItem` — the existing loadout is left alone.
3. `CCrowbar::Deploy` / `DeployLowKey` route through `CCrowbar::DeployExplosive`, which deploys `models/v_rocketcrowbar.mdl` and then overrides `m_pPlayer->pev->team` to `WEAPON_ROCKETCROWBAR - 1`. `pev->team` is the p_weapons bodygroup selector (`StudioModelRenderer.cpp` copies it into `curstate.body` for the player weapon model), and `DefaultDeploy` always writes `m_iId - 1` there, so the override must happen after the base call.
4. `CCrowbar::Precache` unconditionally precaches `models/v_rocketcrowbar.mdl`. Without it, `MODEL_INDEX` returns 0 when the mutator flips on mid-round and the player ends up with no viewmodel at all.
5. Toggle handling lives in the mutator apply block in `gamerules.cpp` (`m_flDetectedMutatorChange`): if the active item is `weapon_crowbar` and the current `pev->viewmodel` does not match the model the current mutator state wants, the item is re-`Deploy()`ed. Comparing viewmodel strings keeps this idempotent, so unrelated mutator churn does not spam redeploys, and the mutator expiring restores `models/v_crowbar.mdl` plus the crowbar p_weapons index. The redeploy also clears `m_flStartThrow` / `m_flSmashStart`, so a charge or throw in flight when the mutator flips cannot resolve against the wrong view model.
6. `CCrowbar::SecondaryAttack()` and `CCrowbar::Reload()` both short-circuit into `PrimaryAttack()` on `ExplosiveCrowbarActive()`, so all three buttons swing. The gates sit **after** the GunGame redirect (which does the same thing) and before any throw/charge state is set. Each one then mirrors the cooldown `Swing()` wrote so the base dispatcher produces a normal swing cadence rather than a free-running one: secondary copies `m_flNextPrimaryAttack` into `m_flNextSecondaryAttack` (the secondary branch of `ItemPostFrame` re-syncs both from the *secondary* value), and reload copies it into `m_pPlayer->m_flNextAttack` (the reload branch re-syncs all three from *that*). `AcceptReload()` still returns `TRUE`.

### Blast

`ExplosiveCrowbarBlast( pevInflictor, pevAttacker, pTrace )` (server-only) is fired from two places:

1. `CCrowbar::Swing()` — immediately after `ApplyMultiDamage`, on any swing that connects (`tr.flFraction < 1.0`). It is placed before the `!pEntity->IsAlive()` early-return so killing blows still detonate. Whiffed swings do nothing.
2. `CFlyingCrowbar::SpinTouch()` — on any impact of a thrown crowbar, using the crowbar as inflictor and the stored `m_hOwner` as attacker. `SpinTouch` now snapshots `UTIL_GetGlobalTrace()` at entry so the impact plane survives the sound/spark effects that run before the blast. This path currently only fires for crowbars already airborne when the mutator turned on, since the throw itself is gated off — keep it wired so re-enabling the throw needs no further work.

Blast profile:

| Knob | Value |
|---|---|
| Damage | `100` (`EXPCROWBAR_BLAST_DAMAGE`) |
| Radius | `250u` (`EXPCROWBAR_BLAST_RADIUS`) |
| Damage type | `DMG_BLAST \| DMG_BURN` |
| Self damage | none — `RadiusDamage( …, ignoreAttacker = TRUE )` |

Visuals reuse the standard explosion stack: `TE_EXPLOSION` with the ice/normal fireball split off `icesprites`, `g_sModelIndexWExplosion` underwater, a scorch (or paintball) decal, and a `bits_SOUND_COMBAT` entry so monsters react.

### Caveats

- **Throw and smash temporarily degrade to a swing.** `v_rocketcrowbar.mdl` only ships sequences `0..11` (`idle1`, `draw_lowkey`, `draw`, `holster`, four attack pairs, `idle2`, `idle3`); it has no `pull_back` (12) or `throw` (13). Rather than let the studio renderer clamp those requests to a wrong pose, `SecondaryAttack()` and `Reload()` route into `PrimaryAttack()` while the mutator is active. To restore the real modes, copy `pull_back.smd` / `throw.smd` from `workspace/models/v_crowbar/` into `workspace/models/v_rocketcrowbar/`, append the matching `$sequence` lines to both `v_rocketcrowbar.qc` files (base and `models/hd/`), rebuild the models, then drop the two `ExplosiveCrowbarActive()` redirects.
- Because `ignoreAttacker` exempts the attacker entirely, the swinger also receives no blast *impulse*. Teammates are not exempt.
- No other weapon gets this ability — the gate is entirely inside `crowbar.cpp`. `weapon_rocketcrowbar` is a separate weapon and is unaffected.

## Melee Charged Smash (`+reload` on crowbar / wrench / dual wrench)

`weapon_crowbar` (`CCrowbar`), `weapon_wrench` (`CWrench`) and `weapon_dual_wrench` (`CDualWrench`) expose a third fire option via `IN_RELOAD`: a **hold-to-charge fatal smash** that reuses the existing throw pull-back and throw-release animations without actually throwing the weapon.

`CKnife` intentionally does **not** participate: its `+reload` is still the sniper-style 30° zoom toggle. If you add a new melee weapon that should smash, replicate the crowbar wiring; the knife is the sole opt-out.

`CCrowbar` additionally folds the smash (and its throw secondary) back into a plain primary swing while the `expcrowbar` mutator is active — the borrowed `v_rocketcrowbar.mdl` has no `pull_back` / `throw` sequences. See [Explosive Crowbar](#explosive-crowbar-expcrowbar-mutator).

### Wiring

1. Each participating class overrides `AcceptReload() == TRUE`. All three are `WEAPON_NOCLIP`.
2. Each class stores two private timers (per-class, not save-restored):
   - `float m_flSmashStart` — the moment `+reload` was first pressed. `0` when idle.
   - `float m_flNextSmashCharge` — post-smash cooldown gate. `Reload()` bails while `gpGlobals->time < m_flNextSmashCharge`.
   Both are reset to `0` in `Spawn`, `Deploy`, `DeployLowKey` and `Holster`.
   Both fields live on `CBaseEntity` (in `cbase.h`, next to `m_flStartThrow`) so they can be networked through `weapon_data_t`. See the "Client prediction sync" note below — without it, client-side prediction wipes the values every prediction frame and the cooldown/anim visibly breaks.
3. `Reload()` is the charge-start / charge-hold path (called every frame `IN_RELOAD` is held because none of these weapons set `m_fInReload`):
   - Redirects to `PrimaryAttack()` in GunGame (same gate the throw secondary uses).
   - No-ops if the throw pull-back (`m_flStartThrow > 0`) is already active — the two mutually exclusive third-modes never interleave.
   - No-ops while inside the post-smash cooldown window. This is the key anti-spam gate: without it, tapping `+reload` re-triggers a smash every frame (per-frame `Reload()` dispatch from `ItemPostFrame`).
   - First frame the button is held (`m_flSmashStart == 0`): plays `*_PULL_BACK` on the viewmodel, applies a small `punchangle`, records `m_flSmashStart = gpGlobals->time`, and parks `m_flTimeWeaponIdle` far in the future (`+5s`) so the idle picker cannot steal the anim mid-charge.
   - Subsequent frames while held: only re-parks `m_flTimeWeaponIdle`.
4. `PrimaryAttack()` and `SecondaryAttack()` short-circuit while `m_flSmashStart > 0` so a lingering timer from the previous frame can't be interrupted by a mash.
5. Release is resolved inside `WeaponIdle()` — the check is placed **before** the standard `m_flTimeWeaponIdle > UTIL_WeaponTimeBase()` guard. On the first idle tick where `IN_RELOAD` is no longer held:
   - `flChargeTime = gpGlobals->time - m_flSmashStart` is computed, then `m_flSmashStart = 0`.
   - `flChargeTime >= 1.0f` → `Smash( TRUE )` (fatal path).
   - Anything shorter (tap-cheat) → `Smash( FALSE )` — same throw animation and same execution path, only the damage and cooldown differ.
6. `Holster()` clears `m_flSmashStart` so switching weapons mid-charge cannot fire a stray smash on redeploy. `m_flNextSmashCharge` is also cleared so a fresh deploy is instantly responsive.

### `Smash( int fFatal )` behavior (server-authoritative)

- **Animation is always the throw release** (`CROWBAR_THROW2` / `WRENCH_THROW2` / `DUAL_WRENCH_THROW`), for both the fatal and tap paths. This guarantees the viewmodel continues cleanly from the `*_PULL_BACK` pose that was playing during charge — swapping to a `*_ATTACK*HIT` anim on tap-release would snap the pose mid-swing.
- Larger `punchangle` when fatal.
- Traces `48u` forward from `GetGunPosition()`, upgrading to a `head_hull` sweep + `UTIL_FindHullIntersection` if the line trace misses (same pattern as `Swing()`).
- **Does not fire the `m_usCrowbar` / `m_usWrench` event.** The client-side callbacks for those events (`EV_Crowbar`, `EV_Wrench`, `EV_FireDualWrench` in [ev_hldm.cpp](workspace/src/cl_dll/ev_hldm.cpp)) call `EV_WeaponAnimation(*_ATTACK*MISS)` for the local player. `FEV_NOTHOST` does **not** suppress this — it only tells the server to skip the host when relaying; the client's own prediction still runs the callback. Firing the event would immediately overwrite the `*_THROW2` viewmodel pose with a randomized swing miss. Sounds and decals are emitted directly by `Smash()` on the server (broadcast via `EMIT_SOUND` / `DecalGunshot`), so nothing is lost.
- Living/damageable target hit:
  - `fFatal` → `TraceAttack` with `9999.0f` damage and `DMG_CLUB | DMG_ALWAYSGIB`. `DMG_ALWAYSGIB` guarantees a gib on kill regardless of overkill margin.
  - Tap fallback → normal `plrDmgCrowbar` / `plrDmgWrench` / `plrDmgWrench * 2` (dual) with `DMG_CLUB`. This is the "cheat" branch: throw anim plays, but damage is only a regular swing.
  - Applies a forward velocity punch on flesh (`200..700` u/s depending on weapon and fatality).
  - Plays the `*_hitbod*.wav` sample matched to that weapon.
- Non-flesh target (machines, breakables, etc.) and world/brush hit both **decal with `BULLET_PLAYER_WRENCH`** regardless of which weapon fired. The wrench decal is the largest melee impact mark in the shipping decal set, so any smash release visually reads as an extreme-force hit even from a crowbar or knife-sized weapon. The decal is dropped inline with a direct `DecalGunshot(&tr, BULLET_PLAYER_WRENCH)` call (server-only, inside `#ifndef CLIENT_DLL`), replacing the earlier deferred-`Smack` path that would have used the weapon's own smaller decal.
- Brush hit: plays `TEXTURETYPE_PlaySound` for surface material, then a harder `*_hit2.wav` variant when fatal (louder impact for the "wall crack" feel), else the standard `*_hit1.wav`.
- Whiff (nothing in reach): plays the standard `*_miss1.wav` whoosh.
- Cooldowns after the smash resolves:
  - `m_flNextPrimaryAttack = m_flNextSecondaryAttack = GetNextAttackDelay( fFatal ? 0.9 : 0.5 )`
  - `m_flTimeWeaponIdle = UTIL_WeaponTimeBase() + 1.0`
  - `m_flNextSmashCharge = gpGlobals->time + ( fFatal ? 0.5 : 0.3 )` — this is the tap-spam gate. `+reload` is inert for 0.3s after any tap and 0.5s after a fatal smash.

### Design notes / gotchas

- **Tap-and-hold anim reuse.** Because tap-release uses `Smash(FALSE)` instead of `Swing(1)`, the viewmodel plays the same `*_THROW2` anim in both branches. There is no path from a charged pull-back into a swing anim in these three weapons.
- **Charge cannot interleave with the throw.** `Reload()` bails if `m_flStartThrow > 0` and `SecondaryAttack()` / `PrimaryAttack()` bail if `m_flSmashStart > 0`. Base `ItemPostFrame()` already dispatches at most one of `IN_ATTACK2` / `IN_ATTACK` / `IN_RELOAD` per frame, so cross-mode contention is limited to the exact release frame — the guards cover it.
- **Cooldown gate is the primary anti-cheese.** Without `m_flNextSmashCharge`, per-frame `Reload()` re-entry lets a spam-tapper fire smashes as fast as their client tick, because the base attack cooldowns don't apply to reload dispatch. Don't remove it.
- **Underwater is not blocked.** The throw secondary is disabled in `waterlevel == 3`; the smash is intentionally allowed underwater since nothing is thrown and it is a pure melee.
- **No save/restore for `m_flSmashStart` / `m_flNextSmashCharge`.** A round restart or level transition mid-charge simply drops the charge back to idle. This matches the treatment of `m_iFirePhase` and similar cosmetic timers elsewhere.
- **No new client event / prediction.** Only the server plays sounds/spawns decals; the client uses the pre-existing melee event to trigger visuals. The 0.5–0.9s post-smash attack cooldown covers the round-trip latency for anim/damage feedback.
- **Client prediction sync (critical).** `HUD_WeaponsPostThink` in [hl_weapons.cpp](workspace/src/cl_dll/hl/hl_weapons.cpp) rebuilds every predicted weapon's state from `weapon_data_t` each prediction frame. Any weapon field that is not copied through `weapon_data_t` gets zeroed on the client between frames. The smash pair is wired as:
  - `m_flSmashStart` ↔ `weapon_data_t::fuser4`
  - `m_flNextSmashCharge` ↔ `weapon_data_t::m_fReloadTime` (unused elsewhere)
  Both are written in server [client.cpp `GetWeaponData`](workspace/src/dlls/client.cpp) and read/written in client `HUD_TxferPredictionData`.
  **Do not forget the delta list.** The engine's delta compressor drops any `weapon_data_t` field that lacks a `DEFINE_DELTA` entry in [redist/delta.lst](workspace/redist/delta.lst) (and its source copy [src/network/delta.lst](workspace/src/network/delta.lst)). `fuser4` was added to that block for this feature; `m_fReloadTime` was already there. If you add another custom float and skip the sync — or the delta entry — the symptom is exactly what motivated this pass: the anim looks like a normal swing (because client-side `m_flSmashStart` was 0 by release so `Smash()` wasn't invoked in prediction) and the cooldown gate fires on the server only (so `+reload` can be tapped every frame without visible resistance).
- **Knife opt-out is intentional.** The user-facing 30° sniper zoom on `weapon_knife` was originally implemented via `Reload()` and is kept as-is. If you flip that call site to a smash, you also need to fix `CKnife::Holster()`, which invokes `Reload()` to un-zoom — a naive smash rewrite there would fire a smash on holster.

## Napalm Fuel Dump (`napalm_pool`, spawned by flamethrower `+reload`)

Both flamethrowers use `AcceptReload() == TRUE`, so `IN_RELOAD` dispatches a third fire option that places persistent napalm hazards. Placement, ammo drain, animation, sound and event playback are all server-authoritative; there is no client-side prediction for this reload path.

### Wiring

1. `CFlameThrower::Reload()` and `CDualFlameThrower::Reload()` first terminate active stream state (`EndAttack`) and clear `pev->playerclass` so hold-fire and reload states cannot overlap.
2. Client build (`CLIENT_DLL`) branches early: it only advances `m_flNextAttack` / `m_flNextPrimaryAttack` / `m_flNextSecondaryAttack` / `m_flTimeWeaponIdle` so `ItemPostFrame` will not re-enter `Reload()`. No client prediction, no client-side `PlayEmptySound`, no client `PLAYBACK_EVENT`. (Historic client trace/prediction attempts caused false empty-clicks and PM stack warnings.)
3. Server build performs `CNapalmPool::CanDeployPools(m_pPlayer)` — a forward `UTIL_TraceLine` from `GetGunPosition()` out to `NAPALM_TRACE_DISTANCE` (`320u`) that only accepts hits on `MOVETYPE_NONE` / `MOVETYPE_PUSH` non-conveyor surfaces (`IsValidNapalmSurface`). On failure, server calls `PlayEmptySound()` and applies a short cooldown (`+0.25s`).
4. On success, server calls `CNapalmPool::DeployPools(pPlayer, iDesiredPools, damage, radius)` which fans discrete pool entities over the impact plane using tangent/bitangent vectors from the base hit normal. Per-pool placement re-traces from `+24u` above the target to `-32u` below along the base normal and validates the sub-surface, so pools on uneven geometry are dropped instead of hovering.
5. Pool counts are asymmetric by weapon:
	- Single flamethrower (`FLAMETHROWER_NAPALM_POOL_COUNT`): up to **3** pools per reload.
	- Dual flamethrower (`DUAL_FLAMETHROWER_NAPALM_POOL_COUNT`): up to **6** pools per reload.
6. Ammo is consumed as `iPoolsSpawned * <POOL_COUNT>` per weapon (so each pool "costs" a full pool-count worth of fuel), clamped at 0. Partial placement is allowed when some probe spots fail.
7. Each pool has independent lifetime bookkeeping; default burn time is **5 seconds per entity** (`NAPALM_DEFAULT_LIFETIME`).
8. Reload cooldown is `1.5s` for both flamethrowers (`FLAMETHROWER_NAPALM_COOLDOWN` / `DUAL_FLAMETHROWER_NAPALM_COOLDOWN`). `m_flTimeWeaponIdle` is pushed to `cooldown + 0.5s` so the end sound plays cleanly before the idle animation resumes.

### Feedback effect (server-driven, broadcast to host)

On a successful reload, the server plays a brief primary-attack-style flame stream burst that ends when the napalm is considered thrown. All three events use `flags = 0` (not `FEV_NOTHOST`) so the host also receives them — required because there is no client prediction for this reload:

1. `PLAYBACK_EVENT_FULL(0, edict, m_usFlameStream, delay=0.0, ..., bparam1=1)` → `flameburst.wav` startup puff + `FLAMETHROWER_FIRE3` weapon anim (`EV_FireFlameStream` in `ev_hldm.cpp`).
2. `PLAYBACK_EVENT_FULL(0, edict, m_usFlameStream, delay=0.05, ..., iparam1=1, iparam2=1)` → looping `flamerun.wav` on `CHAN_STATIC`.
3. `PLAYBACK_EVENT_FULL(FEV_GLOBAL | FEV_RELIABLE, edict, m_usFlameThrowerEnd, delay=<STARTUP_TIME=1.5s>, ..., iparam1=1)` → scheduled stop of `CHAN_STATIC` + `flamethrowerend.wav` (`EV_EndFlameThrower`).

The visual flame stream is driven by the client Aurora particle system (`aurora/fburst*.aur`, spraytype `FlameThrFlame*`) attached per player index. Emission is gated on the target player's networked `curstate.playerclass`. Reload sets `m_pPlayer->pev->playerclass = 1` server-side to turn the emitter on; `CFlameThrower::WeaponIdle` / `CDualFlameThrower::WeaponIdle` reset it to `0` the next frame `ItemPostFrame` runs (after `m_flNextAttack` cooldown), which naturally ends the flame in sync with `flamethrowerend.wav`. No explicit stop is required from `Reload()`.

### Pool behavior

- Classname: `napalm_pool`.
- Tick cadence: think every `0.05s`, damage gate `NAPALM_DAMAGE_INTERVAL = 0.3s`, FX gate `NAPALM_FX_INTERVAL = 0.15s`.
- Radius: `48u` per pool (medium spread).
- Damage profile: `DMG_BURN | DMG_NEVERGIB` DoT to living players/monsters with line-of-sight checks; per-tick damage supplied by the calling weapon (currently `1.0` for both).
- Friendly-fire semantics: hazard hurts everyone in range (owner and teammates included).
- Surface scope: pools support floor/wall/ceiling placement but reject dynamic/non-static anchors (`FL_CONVEYOR`, non-`MOVETYPE_NONE`/`MOVETYPE_PUSH`).
- Persistence: `Save`/`Restore` implemented explicitly (not via `IMPLEMENT_SAVERESTORE`) covering expire/damage/FX timers, damage-per-tick, radius, surface normal and owner EHANDLE.

### Integration points

- Round cleanup: `CHalfLifeMultiplay::RemoveAndFillItems` removes `napalm_pool` entities on reset.
- GunGame cleanup: leveling past flamethrower tiers deactivates both `flameball` and `napalm_pool` owned by the player.
- Grave-bot registration: `grave-bot-src/dlls/linkfunc.cpp` includes `LINK_ENTITY_TO_FUNC(napalm_pool)` so bot DLL classname dispatch is valid.
- Grave-bot hazard logic: `BotAssessGrenades` detects `napalm_pool` entities but no longer assigns them as `pBotEnemy` (that competed with real player targeting and did nothing useful — pools are not shootable). Per-frame steering is done by `BotAvoidNapalmPools` (`bot_combat.cpp`), called from `BotThink` right after grenade assessment. It scans within `BOT_NAPALM_DANGER_RADIUS = 160u`, picks the nearest pool, and installs a tangent `avoid_dir` (perpendicular to the pool→bot line, biased toward the current waypoint / `v_goal` and outward from the pool) plus a 0.5s `f_ignore_wpt_time`/`f_do_avoid_time` window using the existing `pAvoid` obstacle-strafe path in `bot.cpp`. Inside `BOT_NAPALM_TOUCH_RADIUS = 96u` the outward-bias weight is raised so the bot retreats harder than it circles.

## Freeze Grenade (`freezegrenade`, thrown by `weapon_handgrenade` reload)

`freezegrenade` is a grenade-physics projectile entity defined in `ggrenade.cpp` (`CFreezeGrenade`) and launched from `CHandGrenade::Reload()`.

### Wiring

1. `CHandGrenade` overrides `AcceptReload()` to `TRUE`, so no-clip grenade weapons can consume `IN_RELOAD`.
2. `CHandGrenade::Reload()` arms throw state `m_fireState == 2` and reuses pin-pull timing.
3. `CHandGrenade::WeaponIdle()` resolves throw mode:
	- `m_fireState == 0` → `CGrenade::ShootTimedCluster`
	- `m_fireState == 1` → `CGrenade::ShootTimed`
	- `m_fireState == 2` → `CFreezeGrenade::ShootTimed`
4. Thrown timed/cluster/freeze projectiles are tagged with spawnflags so `CGrenade::BounceTouch` can branch payload behavior. On collision with an alive client/monster they detonate immediately; on world/static collisions they keep normal bounce/roll behavior until timer detonation.
5. `CFreezeGrenade::FreezeDetonate()` emits a white ring (`TE_BEAMCYLINDER`), white flash sprite (`TE_SPRITE`), and cool-tint dlight, then applies `RadiusDamage(..., DMG_BLAST | DMG_FREEZE | DMG_NEVERGIB)` with low base damage.

### Gameplay effect

- **Health damage:** intentionally low (chip damage only).
- **Contact behavior:** direct hits on living targets trigger immediate freeze explosion; non-living impacts keep grenade physics and timed fuse behavior.
- **Control effect:** targets hit by the blast (players and monsters) get a freeze stack via `DMG_FREEZE` (`IceExplode`), then `FreezeDetonate` tops every visible target, the thrower included, up to 3s through the shared freeze (see "Shared freeze" above).
- **Cleanup:** classname `freezegrenade` is removed by `CHalfLifeMultiplay::RemoveAndFillItems` on round reset.

## Snowball Reload / Third Option (`+reload` on `weapon_snowball`)

`weapon_snowball` uses `AcceptReload() == TRUE`, so `IN_RELOAD` is dispatched even though it is a no-clip throwable.

### Wiring

1. `CSnowball::Reload()` is a self-repack action, not a magazine fill. It gives `+1` `Snowball` ammo (server-side `GiveAmmo`) up to `SNOWBALL_MAX_CARRY`.
2. Reload runs a two-phase anim/state flow: holster (`m_fireState = 1`) then draw (`m_fireState = 2`), then returns to idle (`m_fireState = 0`).
3. During reload state (`m_fireState != 0`), `PrimaryAttack()` and `SecondaryAttack()` are ignored to prevent mixed throw/reload state.
4. `SecondaryAttack()` with zero ammo now falls through to `Reload()` instead of no-oping, so right-click cannot get stuck at low ammo.
5. Reload completion clears throw state (`m_flStartThrow = 0`, `m_flReleaseThrow = -1`) before returning to idle.

### Gameplay notes

- This effectively gives snowball a "third option" alongside quick throw and charged throw.
- Because `weapon_snowball` is marked `ITEM_FLAG_SELECTONEMPTY`, it can still be reselected empty and then reloaded.

## Vest Proximity Mode (`+reload` on `weapon_vest`)

`weapon_vest` now uses `AcceptReload() == TRUE`, so `IN_RELOAD` acts as a third firing option that arms proximity detonation mode.

### Wiring

1. `CVest::Reload()` plays the detonation-button animation (`VEST_RADIO_FIRE`) and a click (`buttons/blip1.wav`), then enables the `cam_danger` status icon.
2. Reload also enables a world-visible warning indicator: a red `sprites/glow01.spr` attached to the wearer (`SetAttachment(..., 2)`, chest-ish point on current player models).
3. While armed, `CVest::ProximityThink()` scans at 0.1 s cadence, but target acquisition is hard-capped at **256 units** even when mutators inflate vest damage.
4. A target only counts if it is alive, damageable, vulnerable (not godmode/spawn-protected/invisibility-protected), and has clear line of sight (trace must hit the target, not world geometry/brushes).
5. When a valid target is seen, the vest indicator blink interval speeds up proportionally as distance closes (far = slower blink, near = faster blink).
6. Proximity ignition no longer triggers at outer radius; it starts only when nearest valid target distance is `<= (vest damage * 0.5)`.
7. On ignition, the vest plays the Leeroy line (`vest_attack.wav`) and runs the accelerated proximity detonation timing (1.0 s total vs 2.0 s manual path).
8. `SecondaryAttack()` cancels proximity mode at any time, clears `cam_danger`, removes the blinking indicator, and retires the weapon.
9. On vest detonation (`GoneThink`) the warning icon and blinking indicator are explicitly removed before kill/explosion cleanup.

## Proximity Mines (`+reload` on satchel & tripmine)

Both `weapon_satchel` and `weapon_tripmine` deploy a **proximity mine** when the player hits `IN_RELOAD`. The mine is the `monster_proxmine` entity (`CProxMine`, defined in `tripmine.cpp`).

### Wiring

1. `CBasePlayerWeapon::AcceptReload()` defaults to `FALSE`. `CSatchel` and `CTripmine` override it to return `TRUE`.
2. `ItemPostFrame()`'s reload branch was changed from `iMaxClip() != WEAPON_NOCLIP` to `(iMaxClip() != WEAPON_NOCLIP || AcceptReload())`, so the dispatcher will call `Reload()` on these no-clip weapons.
3. `CSatchel::Reload()` and `CTripmine::Reload()` trace 128 units forward from the gun position. On a valid static surface (`MOVETYPE_NONE` / `MOVETYPE_PUSH`, non-conveyor) they create `monster_proxmine` at the impact, decrement ammo, play the place animation, and gate `m_flNextAttack` for 1 s.
4. `CSatchel` refuses to place a mine while the radio detonator is out (`m_chargeReady != 0`).
5. Shared deploy helpers now accept mode toggles (`bNuclear`, `bDrug`) and can also mount directly at a chosen point/normal (`DeployProxMineAt`), which is how nuke reload, vice reload, and grenade-launcher sticky primary modes convert satchel packages into proxmine variants.

### `CProxMine` lifecycle

- `Spawn` — mounts to the model already in place (`models/v_tripmine.mdl`, `body=3`, `TRIPMINE_WORLD` sequence), starts `mine_deploy.wav` + `mine_charge.wav`, schedules `PowerupThink` with a 2.5 s power-up timer.
- `PowerupThink` — traces back to find the host surface, then on arm time it goes `SOLID_BBOX`, plays `mine_activate.wav`, calls `MakeIndicator()` to attach a `sprites/glow01.spr` glow sprite, and hands off to `ProxThink`.
- `MakeIndicator` color coding is mode-specific and never tied to `icesprites`: normal proxmine = red, drug proxmine = green, nuclear proxmine = blue.
- `ProxThink` — every 50 ms blinks the indicator (220 → 32 alpha at 0.5 s rate) and every 150 ms scans `UTIL_FindEntityInSphere` for any living `IsPlayer()`/`FL_MONSTER` target inside `PROXMINE_DETECT_RADIUS` (200 u). The owner and same-team players (via `g_pGameRules->PlayerRelationship`) are skipped; a line-of-sight trace must clear before detonation.
- `Killed` / `DelayDeathThink` — short random delay, then mode-specific detonation:
  - normal proxmine: classic tripmine-style blast,
  - drug proxmine: small colored blast + short poison/confusion cloud ticks,
  - nuclear proxmine: nuke TE stack + owner-safe kill-all pulse.
- `TakeDamage` — quietly disarms (no explosion) if shot while still powering up.
- Party mines (`SF_PROXMINE_PARTY`, dropped under every player by the `drugparty` / `nukeparty` / `proxparty` instant mutators through `DeployProxMineAt(..., bParty = TRUE)`): find their surface ignoring players, also trigger on and hit their placer, keep the placer's frag credit in `Killed` whoever sets them off, and are removed `PROXMINE_PARTY_LIFETIME` (10 s) after arming. See [mutator_system.md §3.3.6](mutator_system.md).

### Tuning knobs

All in `tripmine.cpp`:

| Constant | Value | Meaning |
|----------|-------|--------|
| `PROXMINE_ARM_TIME` | `2.5f` s | Time from placement until the mine becomes solid + active. |
| `PROXMINE_SCAN_RATE` | `0.15f` s | Period between proximity scans. |
| `PROXMINE_DETECT_RADIUS` | `200.0f` u | Sphere radius for target search. |
| `PROXMINE_BLINK_RATE` | `0.5f` s | Indicator blink period. |

### Caveats

- The indicator sprite is attached via `SetAttachment(edict(), 0)`; the underlying `models/v_tripmine.mdl` has no real attachment 0, so the glow rides on the model origin. That’s fine for a small glow but if you want to perch it on a panel of the model add an attachment in the QC.
- The trip-mine model has the world `body=3` selected for the placed look; `CProxMine` keeps that body.
- `monster_proxmine` is precached by both `CSatchel::Precache` and `CTripmine::Precache` via `UTIL_PrecacheOther("monster_proxmine")`. If you script-spawn a proxmine from a context where neither weapon was precached (custom map logic, third-party deployer), call `UTIL_PrecacheOther("monster_proxmine")` first.
- There is no client prediction event for the proxmine deploy. The 1-second post-place gate hides the latency.

## Hivehand Hold-Reload Recharge (`+reload` on hornetgun / dual hornetgun)

Both `weapon_hornetgun` (`CHgun`) and `weapon_dual_hornetgun` (`CDualHgun`) already trickle-charge hornet ammo automatically via `Reload()` calls made from `PrimaryAttack()`, `SecondaryAttack()`, and `WeaponIdle()`. Holding `IN_RELOAD` upgrades that passive trickle to an active fast-charge state with `func_healthcharger` audio feedback.

### Wiring

1. Both classes override `AcceptReload()` to return `TRUE` so `CBasePlayerWeapon::ItemPostFrame()` will dispatch `IN_RELOAD` into `Reload()` even though the weapons are `WEAPON_NOCLIP`. Neither weapon sets `m_fInReload`, so the dispatcher calls `Reload()` every frame the button is held.
2. `Reload()` inspects `m_pPlayer->pev->button & IN_RELOAD` to distinguish the **active** path (player is holding reload) from the **passive** path (called from the attack/idle helpers).
3. Two lightweight per-weapon state fields (`int m_iChargeSoundOn`, `float m_flChargeNextEmpty`) track the looping-sound state and throttle the empty-deny sound. They are not save/restored — same policy as the existing `m_iFirePhase`.
4. `Precache()` adds `PRECACHE_SOUND("items/medcharge4.wav")` and `PRECACHE_SOUND("items/medshotno1.wav")` alongside the existing hornet precache.
5. `Holster()` explicitly `STOP_SOUND`s the loop and clears `m_iChargeSoundOn` so switching weapons mid-charge doesn't leave a stuck static-channel sound.

### Charge rate

Active hold-reload runs at exactly 2x the passive rate — half the passive interval per hornet:

| Weapon | Passive interval | Active interval |
|--------|------------------|-----------------|
| `weapon_hornetgun` | `0.5s * g_pGameRules->WeaponMultipler()` | `0.25s * g_pGameRules->WeaponMultipler()` |
| `weapon_dual_hornetgun` | `0.25s * g_pGameRules->WeaponMultipler()` | `0.125s * g_pGameRules->WeaponMultipler()` |

The `while` loop against `m_flRechargeTime < gpGlobals->time` is preserved so ticks catch up correctly across variable frame times, and `m_flRechargeTime` is still only advanced under `#ifndef CLIENT_DLL` (client prediction only changes `m_rgAmmo`).

### Audio feedback (mirrors `func_healthcharger`)

- Start of active charge: `EMIT_SOUND(player, CHAN_STATIC, "items/medcharge4.wav")` — matches the loop channel/sample the real health charger uses.
- End of active charge (ammo just hit cap): `STOP_SOUND(player, CHAN_STATIC, "items/medcharge4.wav")` then `EMIT_SOUND(player, CHAN_ITEM, "items/medshotno1.wav")` as a "full" chime.
- `+reload` pressed while already full: no charge, no loop; play `items/medshotno1.wav` throttled by `m_flChargeNextEmpty` (0.62s cooldown, matching the sample length) so continuous hold doesn't spam.
- Player releases `+reload` mid-charge: the passive path (called from `WeaponIdle()` or the attack helpers the next frame) issues `STOP_SOUND` and clears `m_iChargeSoundOn`.

Sounds are emitted on the player edict (`ENT(m_pPlayer->pev)`), same edict/channel pattern used by `CGravityGun` for its own loop. No client prediction event is added; the audio is server-broadcast and the ammo tick is already predicted through `m_rgAmmo`.

### Caveats

- `PrimaryAttack()` and `SecondaryAttack()` short-circuit while `IN_RELOAD` is held — they call `Reload()` for the charge tick, bump `m_flNextPrimaryAttack` / `m_flNextSecondaryAttack` by `0.1s`, and return. Without this gate, holding attack + reload cycled shots at the fast-charge rate. Firing resumes the frame reload is released.
- Both classes still set `ITEM_FLAG_NOAUTORELOAD` so no auto-reload path collides with the manual reload dispatch.
- If you add a new hivehand-family weapon (e.g., a third variant), replicate the header additions (`AcceptReload()`, `m_iChargeSoundOn`, `m_flChargeNextEmpty`), the two `PRECACHE_SOUND` calls, the `Holster()` stop-sound guard, and the `IN_RELOAD` fire-gate in both attack functions — otherwise the loop can leak across weapon switches or the weapon will still fire while charging.

## Hornet Targeting (gamerules-aware)

Tracking hornets (`hornet` / `CHornet`, [hornet.cpp](../src/dlls/hornet.cpp)) acquire targets via `Look(512)` + `BestVisibleEnemy()`, both of which consult `CHornet::IRelationship()`. That override is the single place where hornet target rules live.

**Blood.** `CHornet::Spawn` sets `m_bloodColor = BLOOD_COLOR_GREEN` (palette 195, yellow alien blood, same as the agrunt and headcrab). Every blood path (hit sprays, drips, decals, gibs) reads `BloodColor()`, and a `CBaseMonster` that never sets `m_bloodColor` gets `0`, which is black in the palette. Snarks and chumtoads (`CSqueakGrenade`, `CChumtoadGrenade`, `CCaptureChumtoad`) still have this unset default.

### `CHornet::IRelationship` rules (in order)

1. Same `modelindex` (other hornets) → `R_NO` (stock).
2. `pTarget->pev->takedamage == DAMAGE_NO` → `R_NO`. Skips spectators, the loose CtC `monster_ctctoad`, and other undamageable `FL_MONSTER` entities.
2b. **Invisible player** → `R_NO` (applies to all hornets, any owner): `EF_NODRAW`, or `rendermode == kRenderTransAlpha` with `renderamt < HORNET_CLOAK_REVEAL_ALPHA` (128, `hornet.h`). Covers the cloak rune, the Invisible mutator, and Shidden dealters (all via `kRenderTransAlpha`). `CBasePlayer::PostThink` drives a cloaked player's `renderamt` from weapon next-attack timers (≈50 idle, up to 255 right after firing), so an attacking cloaked player is briefly trackable and the per-tick revalidation drops the lock once they re-cloak.
3. **Player target + player owner** (`pev->owner` has `FL_CLIENT`):
   - the owner itself → `R_NO` (tracking hornets pass through their owner, so chasing them was wasted flight);
   - `g_pGameRules->PlayerRelationship(owner, target) == GR_TEAMMATE` → `R_NO`;
   - `!g_pGameRules->ShouldAutoAim(owner, target->edict())` → `R_NO`.
4. Otherwise falls through to the stock `CBaseMonster::IRelationship` class table (`CLASS_PLAYER_BIOWEAPON` row).

Monster-owned hornets (alien grunt) and hornets with no owner skip step 3 and keep stock behavior.

### Per-tick revalidation (`TrackTarget`)

Before the `m_hEnemy == NULL` re-acquire, `m_hEnemy` is cleared if it is no longer `IsAlive()` or, for players, if `IRelationship()` now returns `R_NO`. This covers a CtC holder dropping the toad mid-flight, team swaps (Chilldemic infection, Prop Hunt conversion, Loot team changes), and targets dying — the hornet then re-acquires a valid target instead of homing on stale state.

### Contact vs. targeting

`TrackTouch` intentionally uses `CBaseMonster::IRelationship()` (stock table), **not** the gamerules-aware override. Contact with a non-target player still runs `DieTouch` → `TakeDamage`, so friendly-fire / immunity is decided by `FPlayerCanTakeDamage` exactly as before (e.g. FF-on teamplay still damages teammates on collision; CtC chasers take no damage). Only *seeking* is gamerules-aware.

### Why `ShouldAutoAim` + `PlayerRelationship` (not `FPlayerCanTakeDamage`)

`FPlayerCanTakeDamage` has side effects in several modes and must never be called from a scanner or targeting predicate:

| Mode | Side effect inside `FPlayerCanTakeDamage` |
|------|-------------------------------------------|
| Shidden | Fart-freeze calls `Freeze()` (green glow, `FL_FROZEN`), sound, screen fade, center-print |
| Prop Hunt | Subtracts `PROP_DAMAGE_PROXY` HP from props, plays pain sound, converts prop → hunter |
| KTS | Strips the dribbler via `DropCharm` |

`ShouldAutoAim` and `PlayerRelationship` are pure in every mode. Both are checked because Loot does not override `ShouldAutoAim` (base returns `TRUE` for all players) — its teammates are only excluded via `PlayerRelationship`.

### Resulting behavior per mode

| Mode(s) | Player-fired hornets track |
|---------|----------------------------|
| FFA, Arena, Cold Skull, GunGame, Instagib, Snowball, LMS (FFA) | Any alive non-owner player |
| Teamplay, CTF, Cold Spot, LMS (teams), Busters, Chilldemic, JvS, Prop Hunt, Shidden, KTS, Loot | Enemy-team players only |
| CtC | Chumtoad holders only (`ShouldAutoAim` is holder-only; chasers are `GR_TEAMMATE`); the loose toad is ignored (`DAMAGE_NO`) |
| Horde | Monsters only (`ShouldAutoAim` returns `TRUE` only for `monster_*`) |

Spawn-protected players are skipped by `BestVisibleEnemy`'s `FL_GODMODE` check. Cloaked players are skipped unless revealed by attacking (rule 2b). Contact with a cloaked player still damages them normally.

### Adding a new mode

If a mode has non-team roles (like CtC holder vs. chasers), make `ShouldAutoAim` and/or `PlayerRelationship` express "who is hostile to whom" — hornets (and aim-assist) pick it up automatically. Do not add mode-specific checks to `hornet.cpp`.

## Conventions / Lessons

- **Add a `weapon_*` class:** new `.cpp`, declare in `weapons.h`, append a `WEAPON_*` enum if needed, add to `W_Precache`, implement `GetItemInfo` with a fresh slot/position, and add a client mirror in `wpn_shared` only if it’s a Half-Life predicted weapon. Don't forget the `monster_*` projectile, if any.
- **For non-hitscan visual effects, prefer event callbacks over server temp-entity spam.** Keep gameplay traces/damage on server, then mirror visuals in `ev_hldm.cpp` through `PLAYBACK_EVENT_FULL` + `hl_events.cpp` hook (railguns are the reference implementation).
- **If a weapon needs asymmetric fire cadence (e.g., instant secondary after slower primary), audit `ItemPostFrame()` as well as weapon-local timers.** The base dispatcher may overwrite one attack timer with the other after `PrimaryAttack()`/`SecondaryAttack()`.
- **Reload semantics on no-clip weapons:** override `AcceptReload()` to `TRUE` and implement `Reload()` — that’s the entire contract.
- **Do not gate manual weapon selection on auto-switch prefs.** `cl_aws` (`m_iAutoWepSwitch`) is for auto-pickup switching (used by `FShouldSwitchWeapon`) and must not block `CBasePlayer::SelectItem`; otherwise players with `cl_aws 0` can no longer switch weapons manually (wheel, `invnext`/`invprev`, or slot binds), which often appears as a join-time "weapon switch broken" report.
- **Zapgun multi-mode pattern:** keep gameplay authoritative (burst tracers + stun trace in server `dlls`) and emit client event callbacks for beam visuals/snappy feel (`ev_hldm.cpp` + `hl_events.cpp`).
- **Burst-on-secondary pattern (Zapgun/Fingergun):** fire one shot immediately, queue remaining shots with a short-gap think callback, and mirror delayed local playback in `CLIENT_DLL` so owner animation/audio stays in phase.
- **Don't mutate state inside `Holster()` without also clearing `m_pPlayer->m_iWeapons*` for `ITEM_FLAG_EXHAUSTIBLE` weapons.** See `CSatchel::Holster` and `CTripmine::Holster` for the canonical pattern.
- **Floating weapons:** `floatingweapons` cvar selects an alternate world-sequence (see `CSatchel::Spawn`, `CTripmine::Spawn`).
- **World pickups glow on the client** (`cl_weaponglow`, [client.md → Pickup Weapon Glow](client.md#pickup-weapon-glow)). The client spots a pickup by its model plus `MOVETYPE_TOSS` + `SOLID_TRIGGER`. If you change the movetype or solid of a landed weapon or weapon box, its glow changes too. If you add a non-pickup `TOSS` + `TRIGGER` entity with a pickup model, it will glow. Use a different movetype or solid for it.
- **Test with bots.** The Grave bot has hand-tuned weapon-use logic — see [gravebot_combat.md](gravebot_combat.md). New weapons that don't appear in its preference tables fall through to the default melee logic.

## Checklist: adding a new `monster_*` projectile/placeable

When you add a server-side entity that players can place or that lingers in the world (mines, satchels, sentries, etc.), touch **every** site below or you'll get latent bugs (no precache crash, bots ignoring it, ghosts surviving round restart, gungame leaving live mines after rotation):

1. **`LINK_ENTITY_TO_CLASS`** in the entity's `.cpp` (server) — _and_ **`LINK_ENTITY_TO_FUNC`** in [grave-bot-src/dlls/linkfunc.cpp](../grave-bot-src/dlls/linkfunc.cpp). The bot DLL has its own LINK table; missing entries cause `CreateNamedEntity` to fail when the bot loads.
2. **Precache.** Add `UTIL_PrecacheOther("monster_xxx")` to the `Precache()` of every weapon/spawner that creates it. See `CTripmine::Precache`, `CSatchel::Precache`.
3. **`CHalfLifeMultiplay::RemoveAndFillItems`** (multiplay_gamerules.cpp ~line 1063) — append the classname to `pRemoveThese[]` so map restarts sweep player-placed instances. Add a tripmine-style special case if the entity has a beam/sprite/sound that needs explicit teardown.
4. **Bot threat scanning** — [grave-bot-src/dlls/bot_combat.cpp](../grave-bot-src/dlls/bot_combat.cpp) `BotAssessGrenades` keeps an allowlist of hazard classnames. Both branches (`CRABBED_DLL` and default) need the new classname or bots will not react/avoid correctly.
5. **Gungame rotation** — [src/dlls/gungame_gamerules.cpp](../src/dlls/gungame_gamerules.cpp) `IPointsForKill` calls `DeactivateItems(pAttacker, "monster_xxx")` / `DeactivateSatchels(pAttacker)` when the player advances past the parent weapon. If your projectile descends from `weapon_satchel` or `weapon_tripmine`, hook the cleanup there too. See [gungame_gamerules.md](gungame_gamerules.md).
6. **Save/Restore** — `IMPLEMENT_SAVERESTORE` + `TYPEDESCRIPTION m_SaveData[]` for any persisted fields. Single-player isn't the only case; round restarts on dedicated servers also serialise.
7. **FGD** (if level designers can place it directly) — `cir/maps/cir.fgd` and any per-mod FGDs.
