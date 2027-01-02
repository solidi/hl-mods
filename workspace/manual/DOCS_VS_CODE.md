# Cold Ice Remastered — docs vs code (audited at v1.2, status kept current from v1.3)

This file lists the places where the documentation or the game files disagree with what the code actually does. Every
item gives the file and line, so it can be checked. They were found while writing the manual.

## Status in v1.3

The audit below was made against the v1.2 release, and its file:line references are for tag `ciremastered-v1.2.0`
(`changelog.txt` lines are for the v1.2 file; the v1.3 changelog has 144 more lines at the top). The v1.3 code changes
(src `960ff353..` v1.3: voting timings and idle close, the Teamplay vote fix, vote validation, Loot respawns and crate
placement, the punch fix; Grave Bot's mod-folder lookup) were checked against every item:

- **Fixed in v1.3:**
  - §0 item 1, *a Teamplay vote loads Free for All*: the vote and the gameplay RTV now write `mp_gamemode teamplay`
    (`dlls/multiplay_gamerules.cpp`, `CHalfLifeMultiplay::Think` and `CheckGameplayRTV`).
  - §0 item 32, *Grave Bot hard-codes the folder name*: Grave Bot now loads `<mod folder>/dlls/ice.dll` for any folder
    that holds Cold Ice's library (`gravebot/dlls/h_export.cpp`, `GiveFnptrsToDll`; commit `cdffe24`).
- **Still true after a rewrite:** §5, the `dlls/loot_gamerules.cpp` crate-health comment (now line 49) still says 25;
  the code sets 50.
- **Changed defaults** that items below quote: `mp_voting` is 15 (was 30), the gap between vote phases is 2 s (was
  3 s), `mp_chattime` is 5 (was 10), and `settings.scr` offers 15 for `mp_voting`. New cvar `mp_voteidleclose`
  (default 5) is documented in `server_commands.txt`.
- **Still open:** every other item. When a later release fixes one, move it to the "Fixed" list above with the
  release number, and update the manual page that warns about it.

The code is the reference. The manual describes what the code does, and notes the disagreement wherever a reader would
notice it.

**Sources compared**
- **The SDK:** the `solidi/coldice-remastered` repository at tag `ciremastered-v1.2.0` (commit `960ff35`, the exact v1.2
  release). It has no design documents of its own. Its "docs" are the code comments, `.github/copilot-instructions.md`,
  `projects/readme.txt` and the README.
- **The game folder `ice_v1_2`:**
  - `readme.txt`, `changelog.txt`, `credits.txt`, `client_commands.txt`, `server_commands.txt`;
  - `objectives.txt`, `modes/*.txt`, `gameoptions.txt`, `serveroptions.txt`, `botoptions.txt`;
  - `commandmenu.txt`, `titles.txt`, `skill.cfg`, `mapcycle.txt`, `settings.scr` (options only);
  - `coldiceremastered.fgd`, `gfx/shell/kb_*.lst`, `resource/*.txt`, `maps/*.txt`, the 41 maps' entity data;
  - `pak0.pak` (HUD lists, models, sounds).
- **The other five folders:**
  - `ice_v1_2_sp` (the single-player game);
  - `ice_v1_2_hd` (listing only);
  - the German, Russian and Spanish overlays.
- **Grave Bot**, the bot DLL the game loads first (`liblist.gam` `gamedll "dlls/grave_bot.dll"`). Its source is not in the
  SDK. The public `solidi/grave_bot` repository (latest commit, 3 Dec 2026; no v1.2 tag) was read as a reference. Items
  that rely on it say "Grave Bot".

**Paths and marks**
- Paths are relative to the SDK root (`dlls/…`, `cl_dll/…`, `pm_shared/…`).
- Paths starting with `game/` are files in `ice_v1_2` or its `pak0.pak`.
- `gravebot/…` is Grave Bot's repository.
- **Verified** marks items the editor re-checked in the code after a writer reported them.
- Everything is from reading code; nothing was run in the game.

---

## 0. The ones a player, host or mapper will notice

**Votes and game modes**

1. **A Teamplay vote loads Free for All.** When Teamplay wins the end-of-game mode vote or an RTV, the server writes
   `mp_gamemode 0` and `mp_teamplay 1` (`dlls/multiplay_gamerules.cpp:563-565, 1680-1683`). At the next map,
   `CWorld::SetGameMode` reads `0` as index 0, which is ffa. It then resets `mp_teamplay` to 0 and writes
   `mp_gamemode ffa` (`dlls/world.cpp:784-851`). Workaround: set `mp_gamemode teamplay` by hand. Verified.
2. **`mp_randomgamemodes 1` overrides every vote.** It rewrites `mp_gamemode` at every map load, a restart included
   (`dlls/world.cpp:774-778`). Mode votes and manual changes therefore have no effect while it is on. Verified.
3. **The message of the day is never sent.** The only `SendMOTDToClient` call is commented out
   (`dlls/multiplay_gamerules.cpp:2487-2488`). So `motd.txt`, the per-mode `motdfile` (`modes/<mode>.txt`,
   `world.cpp:839/850`), `cl_oldmotd` and `motd_display_time` have no visible effect. Verified.
4. **Per-mode configs.**
   - Every mode except ffa runs `exec <mode>.cfg` at map start (`world.cpp:~837`). None ship, so hosts can create
     them.
   - No `game.cfg` or `server.cfg` ships either, though the code runs `game.cfg` (`dlls/gamerules.cpp:594`).
5. **`mp_fraglimit` is only cleared in five modes**: Busters, Capture the Chumtoad, CTF, Cold Spot and GunGame
   (`multiplay_gamerules.cpp:936-941`). Elsewhere a frag limit can end the map early:
   - In Last Man Standing, where lives are stored as frags, a limit at or below `mp_startwithlives` ends the map
     when a round starts.
   - In Arena, Horde and Cold Skulls it can also end the map early.
   - A limit voted for another mode stays set. Verified.

**Mutators**

6. **Chaos adds one mutator at a time.** It adds one every `sv_mutatortime` seconds while fewer than `sv_mutatorcount`
   mutators run (capped at 7, `dlls/gamerules.cpp:3463-3468`). `server_commands.txt:159` says "three mutators every 30
   seconds". `changelog.txt:670` calls the cvar `sv_mutatoramount`; the real name is `sv_mutatorcount`
   (`game.cpp:101`). Verified.
7. **Spawning at the world origin.** While any mutator runs, the server mirrors the mutator ids into
   `gpGlobals->startspot` (`gamerules.cpp:3453-3459`). The spawn fallback (`player.cpp:5116-5128`) then searches for
   an entity with that name instead of `info_player_start`. In two cases a player spawns at the world origin:
   - in single player, at a (re)spawn, a level start, or when the noclip mutator ends;
   - on a multiplayer map with no `info_player_deathmatch`. Verified.
8. **The `sv_chaosfilter` match also catches other names.** It is a substring test (`gamerules.cpp:1267`,
   `multiplay_gamerules.cpp:430`):
   - filtering `nelliaschoice` also filters `ice`;
   - filtering `ammoregen` also filters `regen`.
9. **Mutator descriptions that are wrong:**
   - **cowboy** gives dual sawed-offs, not "dual cannons" (`gamerules.cpp:1026-1035`; `server_commands.txt:163`,
     `changelog.txt:661`). Verified.
   - **superjump** raises `sv_jumpheight` to 299 from 45, about 6.6× the height, not "three times". It resets to 45,
     not to the host's value (`gamerules.cpp:717-725`). Verified.
   - **rocketbees:** only 1 hornet hit in 3 explodes, and the other two do **no** damage (`dlls/hornet.cpp:465-489`).
     Verified.
   - **dontshoot** only hurts the shooter, and the shot still fires (`gamerules.cpp:819-842`). Verified.
   - **goldenguns:**
     - The 900-damage table is only in the multiplayer rules (`multiplay_gamerules.cpp:222-261`).
     - The crowbar swing, fists, Shoryuken and kick are not boosted, and single player gets no boost.
   - **noreload** blocks reloading (`weapons.cpp:2140`); its vote subtitle says "no need to reload".
   - **infiniteammo** sets `sv_infiniteammo 2`, so you still reload (`gamerules.cpp:3752-3754`). Verified.
   - **turrets, barrels and rats** spawn only alongside runes (`dlls/items.cpp:1341-1400`). So nothing appears with
     `mp_allowrunes 0`, in Prop Hunt or in single player. Barrels are never "flaming" (`barrel.cpp:136,210`).
   - **waterhurt** is a plain gib with no blast; slime and lava don't count (`player.cpp:4879-4886`).
   - **stomponhead** gibs anyone you land next to, teammates included (`player.cpp:4723-4726`).
   - **slowweapons** slows firing ×6 in single player but the client predicts ×3 (`singleplay_gamerules.cpp:86-88`,
     `cl_dll/cl_util.h:290`). Verified.
10. **The itemsexplode list has three typos** (`gamerules.cpp:1110-1144`):
    - a missing comma after `"weapon_knife"` merges it with `"weapon_wrench"`;
    - `"weapon_12gauage"`;
    - `"weapon_grenade"`.

    Knives, wrenches, 12 gauges and hand grenades on the ground never explode. Verified.

**Weapons**

11. **The weapon respawn shuffle** (`dlls/weapons.cpp:878-892`):
    - It lists `weapon_python`, but every Python renames itself `weapon_357` at spawn (`python.cpp:74`). So the 73
      .357s placed on 37 maps never re-roll.
    - A missing comma (`:886`) glues `"weapon_dual_mag60" "weapon_smg"` into one name. Verified.
12. **Weapons you can't take disappear.** Walking over a weapon you can't take (you own it and its ammo is full, or it
    uses no ammo) deletes it with no respawn (`weapons.cpp:1060-1068`). This also defeats `mp_weaponstay`. Verified.
13. **Throwing (`impulse 216`) with `mp_weaponstay` on keeps the weapon.** The explosive is created
    (`weapons.cpp:3838-3846`) before `DropPlayerItem` returns early (`player.cpp:9063`), so you get the blast and keep
    the weapon.
14. **`cl_awt` does nothing.** Its check is only reached from an explicit `impulse 216`
    (`multiplay_gamerules.cpp:2278`, `weapons.cpp:3845` vs `1765, 2460`). `client_commands.txt:21` says it "auto
    throws weapon on empty". Verified.
15. **The spawn melee weapon is only random in Free for All.** Every other mode gives the crowbar
    (`multiplay_gamerules.cpp:2997-3010`); `readme.txt:169` says it is always random. Verified.
16. **The weapon skin default is not blue.** `cl_weaponmodel` defaults to 0, the real skin
    (`cl_dll/StudioModelRenderer.cpp:73`). The blue look comes from the blue sleeves (`readme.txt:171`).
17. **`impulse 205` on the dual sawed-offs selects them again**, so you can't swap back to the single
    (`dual_sawedoff.cpp:288-290`). Verified.
18. **Under `mp_dualsonly`, map weapons become only 8 of the 12 duals**
    (`multiplay_gamerules.cpp:3880-3906`, missing the dual chaingun, hornetgun and railgun). Respawns use all 12
    (`weapons.cpp:952-958`).
19. **Snowball Fight has no snowball trade-in.** No code trades snowballs for off-hand grenades
    (`server_commands.txt:48`, `changelog.txt:1031`). `ThrowSnowball(TRUE)` is never called (`weapons.cpp:3145`).
20. **`mp_ggsteallevel` steals a level only with the knife.** The knife entity must be the inflictor
    (`gungame_gamerules.cpp:373-375`), so in practice only the zoomed knife snipe steals. `server_commands.txt:52`
    says "punch", and punch kills score nothing. Verified.
21. **The 12 gauge's secondary fire only pumps and plays a voice line** (`gauge_shotgun.cpp`).
22. **Sniper rifle scope:** it works only in multiplayer (`sniper_rifle.cpp:170-172`).
23. **Nuke:** its "explodes on command" camera mode never works: `pNukeRocket` is never assigned (`nuke.cpp:551`,
    `613-619`). Verified.

**Moves, items and player**

24. **The grappling hook:**
    - **It resets the owner's gravity to 1**, cancelling the gravity rune's 0.6 (`grapplinghook.cpp:387, 445, 479`).
      Verified.
    - **It is never allowed in single player** (`singleplay_gamerules.cpp:512-515`), though the readme mentions it
      there. Verified.
25. **Cheat impulses with `sv_cheats 0` kill you.** `impulse 101` or any other cheat impulse sets off a vest explosion
    on the player (`player.cpp:7810-7826`). Verified.
26. **Rune settings:**
    - **The runes vote applies only at the next map.** The rune spawner is created only at map start
      (`world.cpp:548`), although `serveroptions.txt:28-34` marks the vote `restart 0`. Verified.
    - **`mp_allowrunes` 2+:** `settings.scr:549` offers `mp_allowrunes` as an on/off box, although 2 and above are
      valid.
27. **`fog_on` / `fog_off` only exist in debug builds** (`#ifdef _DEBUG`, `dlls/client.cpp:2285-2558`). They are
    still listed in `client_commands.txt:73-74` and wired to the command menu's "Map Fog" button. Verified.
28. **`cl_weather` takes 0–3**, with default 3 (500/650/800 drops a second; `cl_dll/hud.cpp:703`, `rain.cpp:168-187`).
    `client_commands.txt:70` says `[0|1]`. Verified.
29. **The glow overlays probably never draw.** The `*_light.mdl` overlays (`cl_glowmodels`) exist only inside
    `pak0.pak`, but they are opened with `fopen` on the game folder (`StudioModelRenderer.cpp:1700-1720`), which can't
    see into a pak. Verified.

**Bots (Grave Bot)**

30. **Adding bots:**
    - **`addbot` is refused while `sv_defaultbots` is 0**, which is its default (`gravebot/dlls/dll.cpp:148,
      1518-1527`). Use a positive number, or `-1` for manual mode, then `addbot`. Verified.
    - **Bot commands are not server commands.** On a dedicated server they only work through the `gravebot` cvar
      (`dll.cpp:1019-1081`).
31. **turrets makes bots hold fire.** Mutator checks use a plain `strstr` of `"<id>;"` (`gravebot/dlls/util.cpp:
    740-746`). So "24;" (dontshoot) matches inside "124;" (turrets), and bots barely fire while turrets runs. Verified.
32. **Grave Bot hard-codes the folder name `ice_v1_2`** (`gravebot/dlls/dll.h:12`), so a renamed folder won't load
    `ice.dll`. Verified.
33. **Bots never use the tripmine** (it is missing from the weapon table) and **never chat** (`LoadBotChat` is never
    called). `grave_bot.cfg` runs only on the first map after start (`dll.cpp:955-960`). Verified.

**Building the SDK**

34. **A Windows build straight from the SDK leaves out the grappling hook and the guarded weapons.**
    - **The cause:** `projects/vs2019/hldll.vcxproj:60,82` use `$(GrapplingHook);$(Weapons);$(BuildValues)`, which
      nothing in the repository defines. `.github/workflows/windows.yml:34` doesn't pass them either.
    - **What is lost:** 22 `GRAPPLING_HOOK` blocks and 50 weapon `LINK_ENTITY_TO_CLASS` guards. For example,
      `mp_grapplinghook`, `mp_grapplinghookdeploytime` and `mp_grabsky` are registered only `#if defined(GRAPPLING_HOOK)`
      (`game.cpp:724-728`).
    - **Linux is fine:** `linux/Makefile.hldll` defines all 54 macros.
    - **The fix:** pass them to msbuild (`/p:GrapplingHook=GRAPPLING_HOOK /p:Weapons="…"`). Verified.
35. **The Linux CI build is unoptimised.** It passes `CFG=Release`, but the Makefile tests lowercase `release`, so it
    builds without `-O3` (`.github/workflows/linux.yml:37,41` vs `linux/Makefile:39`). It also uploads only
    `client.so`. Verified.

---

## 1. Game docs (readme, changelog, credits, command lists) vs code

**`readme.txt`**
- **Line 17:** says "frosty_party"; the map is `frost_party` (`maps/frost_party.bsp`, `mapcycle.txt:15`).
- **Line 125:** "hurting a monster makes them fight back for five seconds". Hurting any monster makes *all* monsters
  hostile to that player for 5 s, because there is one timer per player (`player.cpp:6918-6921`,
  `combat.cpp:1397-1406`).
- **Line 169:** the random melee weapon (§0, 15) and the hook in single player (§0, 24). The spawn loadout also gives
  `mp_spawnweaponlist` (`weapon_9mmhandgun`) plus 68 rounds of 9mm (`game.cpp:49`, `multiplay_gamerules.cpp:3014-3026`).
- **Line 171:** the skins (§0, 16).
- **Lines 29, 67, 81:** `expcrowbar` also makes thrown crowbars explode; `waterhurt` (§0, 9); `kaboom` skips
  trigger-only, unbreakable and already-broken breakables (`gamerules.cpp:2321-2326`).

**`changelog.txt`**
- **`:24`** `defroster` and `quadfrost` were taken out of the rotation, and they are still out of `mapcycle.txt`
  (intended).
- **`:56`** "Surprise Me" is labelled RANDOM.
- **`:138`** "more props than hunters": the teams alternate (`prophunt_gamerules.cpp:984`).
- **`:158`** a 12% launcher chance: the code uses 1 in 9 (`multiplay_gamerules.cpp:3918`).
- **`:233`** "hold to charge, release to fire" (railgun nova): it fires by itself at full 3 s charge, and releasing
  early cancels it (`railgun.cpp:349-352, 505-510`).
- **`:421`** `sk_hornet_damage` is really `sk_hornet_dmg` (`gamerules.cpp:563`).
- **`:476`** hot potato is placed 64 units in front, not "at everyone's feet" (`gamerules.cpp:2841`).
- **`:503`** "24 spawns": 15 maps have more (frostfire 36, comet 34).
- **`:597`** "5 New Maps", then lists 6.
- **`:709`** every map plays a track, but `thetemple` has no `trigger_mp3audio`.
- **`:766`** "fog in select maps": only snowyard has an `env_fog`. Worldspawn fog keys in seven maps are never read
  (`world.cpp:859-927`).
- **`:792`** a disconnected player's vote still counts. Ballots are only cleared in `ClientConnected`
  (`multiplay_gamerules.cpp:2350-2358`).
- **`:806`** portals are symmetric, not "entry/exit".
- **`:836-837`** the nuke (§0, 23). The shooter is spared only in `mp_nukemode 2`; mode 1 hurts him (`nuke.cpp:245`).
- **`:846`** barrels still explode on fast touches (`barrel.cpp:163,177`).
- **`:899`** a mode change restarts the map immediately; the 5 s delay is commented out (`gamerules.cpp:3870-3887`).
- **`:944`** airstrike credit only comes from a `trigger_multiple` that targets `strike_mm`
  (`triggers.cpp:1009, 1150`). On doublefrost and quadfrost the airstrike is fired by a button, so nobody gets credit.
- **`:1183`** "bounfire" vs "boundfire" (`maps/frostfire.txt`).
- **`:1317`** the PPK has iron sights, but the client skips every `v_dual_*` model (`cl_dll/view.cpp:2520`). The
  handgun uses `v_dual_handgun.mdl`, so you get only the spread bonus.

**`credits.txt`**
- **`:45`** "Rapturer" vs "Jope" (`maps/coldice.txt`).
- **`:46`** "Apo" vs Richard "Devious" Haworth (`maps/furrow.txt`).
- **`:65`** "bounfire".
- **`:108`** "Marc" vs "Mark" Laidlaw (`maps/defroster.txt:11`).

**`client_commands.txt`**
- **`:10, :78, :100`** the `*_status` commands only work for the listen host or with `sv_cheats`
  (`client.cpp:2212-2214, 2261-2268`).
- **`:18`** `cl_antivomit` also turns off all screen shake (`cl_dll/view.cpp:768`).
- **`:21`** `cl_awt` (§0, 14).
- **`:48`** `cl_minfo` no longer covers rune messages; those were removed (`changelog.txt:276`). It only gates
  weapon-name, taunt and mutator HUD messages (`player.cpp:9350`).
- **`:55`** `cl_portalmirror` only works in single player, because portal positions are only sent when deathmatch is 0
  (`player.cpp:8456`).
- **`:62`** `cl_thirdcamera 0` also blocks the `thirdperson` command and mutator (`in_camera.cpp:440`).
- **`:70`** `cl_weather` (§0, 28). **`:73-74`** fog (§0, 27).
- **`:79`** `help` / `help_more` only print "See client_commands.txt" (`client.cpp:2577`).
- **`:103`** `vote` asks to end the match (`client.cpp:486,512`).
- **Undocumented:**
  - the commands `vote <n>`, `voteopt`, `votesrvopt`, `votebotopt`;
  - `impulse 217` / `218` (hook out and in, `player.cpp:6181-6203`);
  - the cvars `cl_rollangle`, `cl_rollspeed`, `colorcor_*` (integers, so on/off only, `colorcor.cpp:168-170`);
  - `cl_ifov` and `cl_vmx`/`y`/`z`, which are registered but never read (`hud.cpp:725-734`).
- **`cl_screeneffects`** only gates colour correction (`cdll_int.cpp:278`) and the mirror flip (`hud_redraw.cpp:212`),
  not the shader effects. Under `mirror`, the controls flip even with it at 0 (`input.cpp:641,710`).

**`server_commands.txt`**
- **`:3-4`** `help_server` and `help_server_more` are client commands that print a pointer to the file
  (`client.cpp:2581`).
- **`:5-17`** the bot commands, see §6.
- **`:21, 26, 27, 63, 64`** the spot cvars (`mp_ctfspawn1/2`, `mp_ktsspawn1/2`, `mp_coldspotspawn`) are classnames,
  not entity names (`ctf_gamerules.cpp:527`, `kts_gamerules.cpp:1173`, `coldspot_gamerules.cpp:310`).
- **`:28`** `mp_dualsonly` (§0, 18): melee weapons are exempt, and only fists and duals can be given
  (`multiplay_gamerules.cpp:3784-3790`).
- **`:48`** snowball trade-in (§0, 19). **`:52`** `mp_ggsteallevel` (§0, 20).
- **`:57`** `mp_holsterweapons` is the weapon-switch delay; it has nothing to do with `impulse 219`.
- **`:58`** `mp_hunterselfcost`: hunters also lose 1 HP each time a weapon fires, with no lower limit
  (`weapons.cpp:1653, 1704`).
- **`:66`** the `mp_moreblood` clamp overwrites itself, so 0 acts as 1 and values above 5 are used as they are
  (`weapons.cpp:170-171`).
- **`:67`** the nuke's reload package always kills map-wide in modes 1 and 2 (`tripmine.cpp`
  `CProxMine::DelayDeathThink`).
- **`:68`** `mp_prophealth` is a hit counter that loses 5 per hit (`prophunt_gamerules.cpp:1184-1190`).
- **`:78`** `mp_rtvcooldown` also applies after failed requests and at map start (`client.cpp:706-742`).
- **`:79`** `mp_rtvtime` is the signature window (`client.cpp:470`); the vote window is `mp_voting`.
- **`:86`** `mp_voting` also turns chat RTV on and off; the end-of-game votes need 10 or more
  (`multiplay_gamerules.cpp:479, 4110`).
- **`:87`** `sv_acrobatics` also covers the hurricane kick (`player.cpp:6680`); the slide mutator ignores it.
- **`:140`** `sv_addmutator` also takes v1.2 numbers and the word `clear` (`gamerules.cpp:3244-3290`).
- **`:145`** "999" also multiplies airstrike damage ×10 (`triggers.cpp:1012-1013`).
- **`:149, 152, 159, 162, 163, 168, 173, 178, 185, 187, 192, 200, 207, 220-275`** the mutator details are on each
  mutator's entry in the manual. Examples:
  - `explosiveai` is single player only (`multiplay_gamerules.cpp:6642-6646`);
  - `halflife`'s `HIDEHUD_ICE` is never tested by the client;
  - `minime` and `paper` are client drawing only;
  - `notthebees`: players in multiplayer, monsters in single player.
- **`:284`** `sv_breakabletime` (default 20) also works in single player: campaign breakables respawn and fire their
  targets again (`func_break.cpp:645-647, 822-829`).
- **`:286`** `sv_defaultbots`, see §6.
- **`:287`** `sv_disallowlist` is a substring match (`cbase.cpp:162`).
- **Omitted:** `mp_scorelimit` (used by 7 modes), `mp_chattime`, `mp_roundtimeleft`.
- **The language copies:** `client_commands.txt` and `server_commands.txt` in the three language folders list the same
  entries and repeat the same mistakes.

## 2. Mode texts, option files, menus and translations vs code

**`modes/*.txt`, `objectives.txt`**
- **`arena.txt`** "last to stand": a round ends at `mp_roundfraglimit` frags, and the champion stays.
- **`lms.txt`** describes free-for-all only, but `mp_royaleteam` defaults to 1 (`game.cpp:110`).
- **`coldspot.txt`** "a point per second for the team": it is one point per 10 s of uncontested hold, per player.
- **`coldskull.txt`** "lose half": you keep 2/3.
- **`ctc.txt:3`** time counts only while moving faster than 50 u/s, and the interval is `mp_ctcsecondsforpoint`
  (`ctc_gamerules.cpp:646-673`).
- **`jvs.txt:9,11`** "most damage": the code counts frags (`jvs_gamerules.cpp:47-129`).
- **`objectives.txt`:** all 216 keys are used, and every language file has the same keys.

**`gameoptions.txt`, `serveroptions.txt`, `botoptions.txt`**
- All three say the file is re-read at map start or when it changes. Each is read once per server run
  (`multiplay_gamerules.cpp:5299-5303, 5686-5701`; the comments at `gamerules.h:732,765` are wrong the same way).
- GunGame "Level Ten/Thirty/Forty" use the values 9/29/39.
- The coldskull "Round Limit" row (`:121-128`) sets the skull target (`mp_fraglimit`).
- Horde "Score Limit" counts wave wins.
- KTS "Score Limit 3 Points" can end after one goal, because each goal gives points to every player
  (`kts_gamerules.cpp:1467-1488`).
- `serveroptions.txt` "Runes", see §0, 26.

**`settings.scr` (Create Server) vs `game.cpp` defaults**
- `mp_teamlist`: "iceman;commando" vs "iceman;santa;gina;frost".
- `mp_roundwaittime`: 15 vs 10.
- `mp_ggstartlevel`: 1 vs 0.
- `mp_fraglimit` / `mp_timelimit`: 30 / 20 vs 0.
- The `mp_voting` slider runs 10–120, so voting can't be switched off there.
- `sv_defaultbots` runs 0–31, so manual mode (−1) can't be chosen.
- The mutator choice "none" = `0` prints `Mutator "0" is unknown`.
- Missing options: `mp_scorelimit`, `mp_chattime`.
- Spelling: "Battle Royal".

**`titles.txt`**
- No `CI_MD_` subtitles for `explosiveai`, `itemsexplode`, `slowmo`, `speedup` or `topsyturvy`
  (`vgui_VoteMutatorWindow.cpp:174`).
- `CI_Tip_KNIFE_TIP`: reload only toggles the zoom; the snipe is primary fire while zoomed (`knife.cpp:178-244`).
- `CI_Tip_WRENCH_TIP` holds the taunt tip. The feign and taunt tips name keys 7 and 8; `kb_def.lst` binds 8 and 9.
- `CI_Tip_RPG_TIP`: the laser toggle needs a full clip (`rpg.cpp:339`).
- `:2662`, `:2630`: the Prop Hunt decoy messages are given in the wrong cases (`prophunt_gamerules.cpp:139-224,
  1370-1393`).
- `CI_Gg_YouNeedFragsTo` gets a weapon name, not a level.
- The English file sets `CI_VguiCharset` to `cyrillic` (`:4225`), so accented Latin letters in VGUI menus show as "?"
  on English clients.
- The `:1286-1287` comment says 128 bytes; the buffer is 256 (`text_message.cpp:418`).
- Mode names differ between files: "Santas vs. Jesus", "Stealth Hidden", "CATCH THE CHUMTOAD".
- All 773 entries exist in every language.

**`commandmenu.txt`, `gfx/shell/kb_act.lst`, `resource/*.txt`**
- `commandmenu.txt`:
  - `:37` "max 40 menus": `MAX_MENUS` is 80.
  - The Weapons submenu uses key 4 twice (View Model is mouse-only).
  - `:95` sends `cl_voiceoverpath \'\'`, which probably stores literal quote characters.
  - "Map Fog" (§0, 27).
- `kb_act.lst:72` `use weapon_12gauage` and `:94` `use weapon_grenade` are wrong classnames, so those Controls binds do
  nothing.
- `resource/ice_v1_2_english.txt`:
  - `:79` and `:120` are unterminated values, and `Ice_SpawnProtection` is defined twice. The German file has the same
    faults.
  - `:116` "CTF Min. Distance (secs.)" is in units.
  - `:192` "Hortnetguns".
- `gameinfo.txt:17` `max_edicts 4096` vs the client's `MAX_EDICTS 2048` (`common/com_model.h:19`).
- `ice_v1_2_sp/liblist.gam:16` names `dlls/ice.dylib`, which isn't shipped.
- Both `liblist.gam` files set `mpentity` twice.

## 3. The FGD (`coldiceremastered.fgd`) vs code

- **Entities that don't exist in the code:**
  - `monster_panthereye` (`:3454`); the code links `monster_panther` and `monster_diablo`
    (`panthereye.cpp:275-276`);
  - `monster_handgrenade` (`:2193`);
  - `monster_satchelcharge` (`:2541`); the code uses `monster_satchel`.
- **Missing entities:** none of Cold Ice's 40 own weapon classnames, `weapon_mp5`/`weapon_glock`/`weapon_python`,
  `ammo_egonclip`, or the ammo aliases. Editor models point at `w_*.mdl` files that v1.2 doesn't ship; the game uses
  bodies of `w_weapons.mdl`, `w_items.mdl` and `w_ammo.mdl`.
- **`spawnobject`** offers 0–21, but the code accepts 0–63. The code's own comments repeat "35", so from
  `weapon_12gauge` on they are off by one (`func_break.cpp:38-103`).
- **`func_breakable`/`func_pushable` `explosion` 0/1:** the code looks for the words "directed"/"random", so choice 1
  does nothing (`func_break.cpp:110-118`).
- **`func_rotating`:** the code reads `Volume` (`bmodels.cpp:322`, a case-sensitive compare). The FGD and all 57
  shipped fans write `volume`, so fans always play at full volume.
- **Keys the code ignores:**
  - `trigger_monsterjump` `speed`/`height` (always 200/150, `triggers.cpp:614-617`);
  - `sounds` on six trigger classes;
  - door flag 4;
  - `momentary_door` lock keys;
  - `delay`/`killtarget` on items, `game_counter` and others;
  - `button_target` `master`;
  - `cycler_weapon` triggers;
  - `info_player_deathmatch` `target`;
  - `changetarget`.
- **Keys and flags the code reads but the FGD lacks:**
  - `func_tank` flags 2/4/8, `func_tracktrain` 4, `func_pendulum` 2;
  - `info_node` `hinttype`/`activity`;
  - `light` `pitch`;
  - `light_environment` `pattern`/`style`;
  - `TriggerCondition` 5/6;
  - Cold Ice's new `trigger_hurt` damage bits (`cbase.h:644-648`).
- **`func_vehicle`:**
  - its base `TexLightType` is undefined;
  - `sounds` 0 becomes 3 (`vehicle.cpp:872-873`);
  - `speed` defaults to 165, not 64;
  - `acceleration` is read and then forced to 5;
  - `bank` is unused.
- **`monster_barrel`:**
  - its `base(Monster)` keys are unread, and flag 1 does nothing;
  - it draws `w_items.mdl` body 5/6;
  - it explodes by itself after 25 s (`barrel.cpp:72-142`).
- **`env_fog` and weather:**
  - `env_fog` `startdist` defaults to 0, not 1.
  - `env_snow`/`env_rain` have no `Use`, so a `targetname` does nothing.
  - `player.cpp:8366-8374` looks for `func_rain`/`func_snow`, which don't exist.
- **Other models:** `monster_sentry`, `item_longjump` and `weaponbox` use models other than the FGD's
  (`turret.cpp:1207`, `items.cpp:444`, `weapons.cpp:2567`).

## 4. Game files vs code (maps, models, sounds, HUD)

**Maps**
- **themill** places `ammo_glbarrel`, which isn't a class, so it is dropped at load.
- **CTF with the default markers** (`weapon_9mmAR` and `weapon_shotgun`):
  - on suspension both bases fall back to random spawns;
  - on glupshitto the red base always does (the markers are 383 units apart, under 512);
  - on ice_pit it happens half the time.
- **KTS on suspension** can retry the red goal forever (`kts_gamerules.cpp:1150-1197`).
- **frozen_bunker:**
  - it has an `env_snow` but no sky, so no snow is drawn;
  - a leftover `trigger_changelevel` to `c3a1b` is still there;
  - it uses `gibmodel med_crategibs.mdl`, which isn't shipped.
- **Entity mistakes:**
  - canyon's `game_text` uses `/n`;
  - drift and latenightxmas have `trigger_camera`s that are never triggered;
  - both mortar towers on doublefrost and quadfrost target `tower2_cannon_targ`;
  - snowtransit's `scripted_sequence`s point at grunts that don't exist;
  - frosty has two spawns at the same spot;
  - `overviews/cold_base.txt` has `ROTATED -1`.
- **Skies from Half-Life:** training's `desert` and latenightxmas's `space` skies come from Half-Life's folder.
- **`maps/<map>.txt` is never shown.** It is read only by the team menu and the map-briefing window, which never open:
  the server never sends `VGUIMenu`, and no command-menu button opens them.
- **Names in the map files:**
  - frosty's worldspawn title is "Frostrite (remaster of Frenzy)";
  - defroster's is "de_lister";
  - `maps/frozenwarehouse_detail.txt` begins "Detail txtures for frosty".
- **Unread keys:** `trigger_mp3audio` `health`, and the vehicle `acceleration`/`bank` keys in the maps.
- **Charger keys and `dmdelay`:**
  - Six chargers set `CustomJuice`/`CustomRechargeTime`, which the code doesn't read.
  - The chargers' `dmdelay` is overwritten with the game rules' 60/30 s (`healthkit.cpp:153/258`, `h_battery.cpp:79/194`).

**HUD lists (`pak0.pak` `sprites/`)**
- **Half-Life art:** nine weapon pictures come from sheets the mod doesn't ship, so the game shows Half-Life's own art:
  - `640hud2.spr`: crossbow, gauss, egon, hornet gun, RPG;
  - `640hud3.spr`: hand grenade, satchel, tripmine, snark.

  Eight weapons have no list of their own and use Half-Life's.
- **Missing icons:**
  - `hud.txt` has no icon for the `three` mutator (`status_icons.cpp`); `topsyturvy` reuses the `upsidedown` rect.
  - There is no `d_fingergun`, `d_` portal or dual-hivehand kill icon.
  - `weapon_fists.txt` has no crosshair.
  - The fingergun has no world-model body, so a dropped fingergun shows as a crowbar.

**Sounds and models**
- **Silent draw announcements:** the view models' draw announcements for most duals, the zapgun, sawed-off,
  fingergun, rocket crowbar, single RPG and hivehand exist only in `sound/hev/`. With the default
  `cl_voiceoverpath ""` they are silent. With `hev`, other lines go silent instead.
- **Missing or unused files:**
  - The `ricochet` mutator plays `dischit.wav`, which is neither precached nor shipped (`disc.cpp:234`).
  - The `myfavtexture` mutator loads `xeno.wad`, which is not in the Cold Ice folders.
  - Unused sounds and models in `pak0` are listed on the weapon pages.

## 5. Code comments vs code

- **`dlls/loot_gamerules.cpp:48`** says crate health is 25; the code sets 50 (`:88`).
- **`dlls/glauncher.cpp:355`** says the snowbomb "explodes into 6 snowballs"; that loop is commented out
  (`snowbomb.cpp:132-149`).
- **`dlls/combat.cpp:1361-1363`** says the kick and wrench shatter frozen targets. Only the Shoryuken, dual wrench,
  slide and flips do.
- **`dlls/flying_snowball.cpp:107`** says the owner is cleared later; it never is.
- **`dlls/func_break.cpp:75-90`:** the `spawnobject` numbering repeats 35.
- **`dlls/buttons.cpp:37`:** the comment for flag 256 is backwards.
- **`cl_dll/rain.cpp:55`** says "0 snow, 1 rain"; the code is the other way round.
- **`cl_dll/mutator_tinnitus.cpp:8-11`** says the server sends `tinnitus_start`/`stop`; the client sends them itself.
- **`cl_dll/portalrenderer.cpp:17-19`** calls itself `waterrenderer.cpp`.
- **Missing design docs:** comments in many files point to `ai/*.md` or `workspace/ai/*.md` design documents, which
  are not in the repository.
- **Repository docs:**
  - `README.md:4` shows a macOS CI badge; there is no `macOS.yml`.
  - `.github/copilot-instructions.md` rule 5 vs `hldll.vcxproj.filters`, which lacks `flying_snowball.cpp`,
    `loot_gamerules.cpp/.h` and `snowbomb.cpp`.
  - `projects/readme.txt` says "vs2019", but `hldll.vcxproj` uses the v143 (VS 2022) toolset.
- **`dlls/multiplay_gamerules.cpp:340`** declares `szGameModeList[TOTAL_GAME_MODES]` (18); the array has 19.

## 6. Grave Bot (separate repository) and its documents

- **`server_commands.txt` bot entries:**
  - `bot_reaction_time` is a multiplier, default 2.0 (`dll.cpp:338, 1997-2016`).
  - `bot_reaction_time_min/max` take `<skill> <seconds>` (`dll.cpp:2046-2089`).
  - `bot_speed` is a multiplier (`dll.cpp:1743-1764`).
  - `botmaxspeed` is a cap, and 0 turns it off.
  - `bot_si_defend` is a Science & Industry leftover with no effect.
  - `sv_defaultbots` takes any positive number, and a negative value means manual mode (`dll.cpp:1103-1119`).
- **`grave_bot_commands.txt`:**
  - `autowaypoint` takes `on`/`off`.
  - `waypoint distance` needs three numbers.
  - The reaction examples are far below the defaults.
  - It lists HLDM skins, while the code uses 28 Cold Ice models.
  - Several commands are missing.
- **`grave_bot_readme.txt`** is the v0.3 readme; the code is `0.4b4-APG`.
- **Weapon table:**
  - The cannon is given `ammo_flak` and the dual Glocks `ammo_9mm`; neither exists.
  - The nuke is given `ammo_rpgclip`, which can't refill it.
  - The sniper rifle is given `ammo_crossbow`.
- **Models:** the random-model bookkeeping array holds 10 entries for 28 models (`bot.cpp:107, 667-679`).
- **Unchecked copies and files:**
  - waypoint item names use an unchecked `strcpy` into 19 bytes;
  - `dump_research` uses an unchecked `fopen`.
- **`kickall`** is sent to the server console, where it isn't an engine command.
- **Interface:** `h_export.cpp:482` returns the inverse of `ice.dll`'s `GetNewDLLFunctions` result.
- **Forwarding:** `linkfunc.cpp` doesn't forward `trip_beam`, `my_monster` or `monster_player`.

## 7. Claims corrected while checking the writers' work

- **The editor's brief said the HUD list depends on which alias classname you use.** Aliased weapons rename themselves
  at spawn: glock → `weapon_9mmhandgun`, mp5 → `weapon_9mmAR`, python → `weapon_357`, portalgun → `weapon_ashpod`.
  Either name therefore gives the same weapon and HUD list. Two mapping pages that repeated the mistake were corrected.
- **The brief said Half-Life's lists point into Cold Ice's restyled sheets.** Only the .357, 9mmAR and shotgun do; nine
  pictures are Half-Life's own (§4).
- **A mapping writer said CTF's blue base falls back on datafloe and frozen_bunker** because they place `weapon_mp5`.
  That weapon becomes `weapon_9mmAR` at spawn, so the base works. Corrected.
- **Several pages presented `fog_on`/`fog_off` as working and the MOTD as shown on joining.** Both were corrected
  (§0, 3 and 27).
- **The brief counted 46 weapon lists in `pak0.pak`.** It holds 45 plus `hud.txt`.
- **A writer's report said `sk_plr_xbow_bolt1-3` are registered but unread.** Those names exist only in comments; the
  registered cvars are `sk_plr_xbow_bolt_client1-3` and `sk_plr_xbow_bolt_monster1-3`. The claim never reached the
  manual.
