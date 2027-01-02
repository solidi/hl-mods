Cold Ice Remastered Edition

This project is a modern open-sourced rebuild of Cold Ice 1.75, a popular Half-Life mod back in 1999. Set in a winter scene, its philosophy is to deliver deathmatch that doesn't take itself seriously. Only in this mod will you find voiceover cameos from Samuel L. Jackson, Hans Gruber, and "Leeroy Jenkins" by Ben Schulz. Its ethos delivers an explosively frantic fast-paced gameplay that was and always will be Cold Ice.

The whole story: https://medium.com/super-jump/building-a-popular-half-life-mod-during-the-rise-of-counter-strike-fec6a5b9fd8f?sk=6d1427b3f1d832df06bd5b07aaa456bb
Library game code: https://github.com/solidi/coldice-remastered
Project redist and assets: https://github.com/solidi/hl-mods
Join us on Discord: https://discord.gg/Hu2Q6pcJn3

This mod features works from the community. Without their dedication and hard work, this mod wouldn't look good. See the thanks section below for details!

v1.3 Features:

- Gameplay Improvements
    - Loot
        - Unlocked respawns until the loot is found
        - After the loot is found, each team has limited reinforcements (2 per player)
        - Crates spawn only in playable areas
        - Faster rounds: fewer crates (2 per player), and the loot is exposed halfway through the round
    - Voting
        - Shorter end-of-match voting: each vote screen now lasts 15 seconds (was 30), with 2-second gaps between screens (was 3)
        - The post-vote wait before the next map is 5 seconds (was 10)
        - One idle player no longer holds up a vote: with 3 or more players, once everyone else has voted the vote closes after 5 seconds without a new vote ("mp_voteidleclose", 0 to turn off)
        - Winning a vote for Teamplay now loads Teamplay instead of Deathmatch
        - The map vote no longer labels every map "(medium)" when the server's mapcycle.txt has no size tags: a map without a valid \size\ tag shows its name alone, and the server console warns about it
    - Respawn
        - A player fragged at high speed (explosive push, thrown body) no longer keeps part of that momentum after respawning: no landing slam or view kick at the spawn point
    - Horde
        - Spectators now see the survivors-remaining count
    - Prop Hunt
        - Removed lifebars from props
    - Shidden
        - Respect godmode when dealing farts
- New Maps
    - "brr_dm" - a cool reskin of HL25's xen_dm by Surreal
- Map Improvements
    - Optimized numerous angles and height spawn spots
- Weapon Improvements
    - Chaingun clip reload fixed
- Bot Improvements
    - Fixed bot skin randomization
    - Improved waypoint file handling
- Rune Improvements
    - Keep gravity from gravity rune after using hook
- HUD Improvements
    - "cl_hudbend" (experimental) reworked: the corner HUD elements now curve smoothly toward the screen centre as if seen through a glass bubble, with or without "cl_hudscale"; the crosshair stays put and wide sprites bend instead of shearing
    - "cl_hudbend 1" is now the intended bend (higher values bend more) and "cl_hudbend -1" bends the mirror way; the objective lines at the top left and the pickup history stay flat with their text
    - The topsyturvy mutator now shows its status icon
- Game Manual
    - The complete offline game manual now ships with the mod: open manual/cir_manual.html in any browser (see "Manual" below)
- General patches and stability fixes

- See more on our living roadmap: https://github.com/solidi/hl-mods/blob/master/workspace/plan/roadmap.md

Installation:

- For Steam: Place ice_v1_3, ice_v1_3_hd, ice_v1_3_sp, and any language overlay folder (ice_v1_3_russian, ice_v1_3_german, or ice_v1_3_spanish) in the same folder where hl.exe is installed.
    - Each ice_v1_3_<language> folder holds that language's translation (menus, HUD text, game mode descriptions). Steam loads it automatically when its language is set to Russian, Spanish, German, etc.
    - See this guide for a step-by-step guide on how to install this mod: https://steamcommunity.com/sharedfiles/filedetails/?id=174908119
- For Xash3d: Since Xash3d does not support SD/HD model switching, install the ice_vx folder first where xash3d.exe is located. Then copy ice_vx_hd contents, and paste them over the ice_vx folder, overwriting the SD models.

How to Play:

Start or join a Cold Ice server. You will spawn with fists and a randomly selected melee weapon. Don't forget you have an off-handed grapple hook and iron sights! (See below). Server and client options below will dictate gameplay. Then, have fun.

If you dislike the "blue" theme, this mod has the option to switch to real skins! Use cl_weaponmodel (see below).

Manual:

The complete game manual is included: open manual/cir_manual.html (inside the ice_v1_3 folder) in any web browser. It is one file and needs no internet. It covers every weapon, game mode, mutator, map, rune, move, vote, bot setting, client and server command, plus mapping and modding with the SDK. Press "/" in the manual to search.

Dedicated Server:

Cold Ice Remastered can be launched as a dedicated server, following the normal commands. We suggest a "-heapsize" of at least 524288.

Commands:

For a list of client commands, see client_commands.txt; for a list of server commands, see server_commands.txt.

Report Bugs:

Please report defects by creating an issue here or in discord: https://github.com/solidi/hl-mods/issues

Credits:

For acknowledgements and contributor credits, please see credits.txt
