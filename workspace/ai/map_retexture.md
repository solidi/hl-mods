# Map Retexture ("Cold Ice reskin") Context

How Valve-style HLDM maps get their winter Cold Ice reskin: the procedure, the
evidence mined from 20 original → final map pairs, the tools, and the state
of each reskin done with them. Read this before reskinning a map, and add
in-game test feedback to the map's log (§9). frost_party (§8, §9) is the
worked example; copy its file set for the next map. cryotamination (§11)
and rimewaste (§12) show add-on recolours, and rimewaste shows
colour-coded zones and stock colour twins. brr_dm (§13) is the worked
example for a core map (in `workspace/maps/`, not an add-on) that came with
its own loose WAD and was renamed.

The procedure to follow is the `map-retexture` skill
([`.github/skills/map-retexture/SKILL.md`](../../.github/skills/map-retexture/SKILL.md));
§0 and §2 below are the reference behind it. Update both when the procedure
changes.

## 0. Checklist (one line per operation)

Every reskin produces the same set of files and goes through the same
steps. Details are in §2; `<m>` is the map name.

| # | Operation | Output | Done when |
|---|---|---|---|
| 0 | Name and register the map (core or add-on, §2 step 0) | build scripts, workflows, manifest, mapcycle | every build path names `<m>` |
| 0a | Map WAD (loose `<orig>.wad` beside the map, §5) | `wads/<m>/*.bmp` (core) or `add-ons/<m>/wads/<m>/` | only textures no base WAD has, plus recolours |
| 1 | Pin the original map | git ref noted in §10 | rebuild starts from it |
| 2 | Swap textures (rules in §1) | `ai/retexture/<m>_swaps.csv` | `-Check`: no `HOT` you didn't decide to keep, no `MISSING` |
| 3 | Gray ladders | `{ladder1`/`{ladder3a`/`{ladder3b` → `{ladder2` rows in the swaps CSV | no `{ladder1`/`{ladder3a`/`{ladder3b` faces left |
| 4 | Sky, warm lights/sprites, hand-edit carry-overs | `-SkyName`, `ai/retexture/<m>_entities.csv` | `-Check`: no `SKY`/`WARM` |
| 5 | Snow + music | `ai/retexture/<m>_add.ent` | `-Check`: no `NO-WEATHER`/`NO-MUSIC` |
| 6 | Single-face fixes (indoor snow, scales) | `ai/retexture/<m>_faces.csv` | `-Check`: no `INDOOR-SNOW` you didn't decide to keep |
| 7 | Icicles (4-8 strips) | `ai/retexture/<m>_icicles.ent` + `.csv` | `-Check`: no `NO-ICICLES` |
| 8 | Spawns to 24+ | `ai/retexture/<m>_spawns.ent` | `-Check`: no `SPAWNS` |
| 9 | Rebuild + compile test | `add-ons/<m>/maps/<m>/<m>.map`, copy in `maps/<m>/` | hlcsg/hlbsp log: no missing textures, no leak, no warnings the original lacks |
| 10 | Detail textures | `detailed-textures/maps/<m>_detail.txt` | every TGA exists (exact case), `scan-gaps` 0 |
| 11 | Overview | `add-ons/<m>/redist/overviews/<m>.bmp` + `.txt` | shows in the in-game overview/radar |
| 12 | Description (optional) | `add-ons/<m>/maps/<m>/<m>.txt` | maintainer's call |
| 13 | Build registration | `Build-Maps.ps1`, `manifest`, add-on workflow arrays | release packaging finds every file |
| 13a | Game manual | a `map-<m>` page and a `maps-list` row in `workspace/manual/source/parts/maps.json` (spawns, modes, entities, History bullet), then `Build-Manual` ([manual.md](manual.md)) | `Test-Manual` passes |
| 14 | In-game review | log entry in §9 / §10 | maintainer approves |

## 1. Style target (from the maintainer)

- Natural earth tones, the look of `coldice.wad`: stone, brick, rock, wood, snow.
- Swap hot colours (yellow, orange) for blue, white or red wherever an
  equivalent exists. Yellow lights become white. Yellow/black hazard stripes
  become red/white (`stripes4`/`stripes5` in halflife.wad).
- **This is stricter than the older reskins** (§3.4): they mostly kept hazard
  stripes, chargers, ladders, warm lights and yellow silo walls. For new maps,
  follow the maintainer's preference; `-Check` lists what is left (`HOT`) and
  how the reskins handled each texture.
- **Ladders are gray:** in halflife.wad `{ladder2` is the gray ladder;
  `{ladder1` is red rust and `{ladder3a`/`{ladder3b` are yellow (84% hot).
  Swap `{ladder1`, `{ladder3a` and `{ladder3b` → `{ladder2` (snowyard did
  `{ladder3a` → `{ladder2`). All four are 32x32 with the same rail/rung
  layout, so a name-only swap (`fit=0`) keeps the rungs aligned.
  `{ladder1b` → `{ladder2b` (both 48x32) for the narrow version. This
  overrides the older reskins, which mostly kept `{ladder1`; snowcross kept
  crossfire's yellow `{ladder3a`. (An earlier version of this guide named
  `{ladder3a` as the gray one; it isn't — check textures by their pixels,
  e.g. `-Check`'s `HOT` list or a contact sheet, not by their names.)
- **Colour-coded zones stay distinct.** When a map marks its areas with
  painted bands or panels (rimewaste: red north corridor, orange centre,
  tan/yellow south), give each zone its own cool colour instead of one blue
  everywhere, keeping the original's light/dark order. rimewaste used bright
  sky blue (the lightest), slate/steel blue and muted indigo (the darkest).
  Map one source colour to one target colour across the whole map.
- **Vegetation is rimed** (maintainer, rimewaste round 7): green grass,
  vines and leaves become frozen plants, not deleted and not left green.
  No Cold Ice WAD has frozen grass or vines, so recolour them into the
  add-on WAD with `Recolor-Texture.ps1 -FromHue 300..190 -ToHue 200
  -MinSat 0.05 -SatScale 0.3 -ValScale 1.6` (keeps the `{` mask; settings
  in §12 round 7). Whole trees can use the coldice `{cir_tree01-06`.
- **Desaturated warm reads yellow too.** `-Check`'s `HOT` counts only
  saturated yellow/orange (saturation above about 0.3). Beige panels
  (`c2a4_h2*`: hue 53, saturation 0.15, light) and pale yellow lamp art
  (`+0~light2a`, `~light3f`: saturation 0.3) score 0, yet a corridor built
  from them looks yellow in game. hlrad tints bounced light by the surface
  colour, so the whole tunnel glows yellow (rimewaste round 5). During
  inventory, plot or list the large wall/ceiling textures with a warm mean
  hue (20-75°) even at low saturation, and check them on screenshots.
- A coldice "twin" may fix only part of a texture: `cir_wall12` turns
  `c2a4_h2e`'s red pipe blue but keeps the beige panels. Compare the whole
  image, and recolour when the twin leaves the warm part.
- Be a little conservative otherwise: keep neutral greys, trims, signage,
  tool textures and functional art (chargers, toggled lights) unless they
  are hot.
- Best references: `training2` (from `training`), `snowyard` (from
  `stalkyard`), `bounce2` (the only Xen/alien reskin, see §4).

## 2. Procedure for a new map

1. **Original in, never edit by hand.** Keep the untouched source map
   (commit it or note its git ref). Every step regenerates the map from it
   with `Retexture-Map.ps1`, so the work is reproducible and reviewable.
   Note the original's `"wad"` and `"skyname"` keys and whether the add-on
   ships its own WAD (`add-ons/<m>/wads/<m>/*.bmp`): the base build can't
   use that WAD (§5), so prefer swaps to base-WAD textures. When no base
   texture fits, recolour into the add-on WAD as cryotamination did (§11).
   Rebuild template (run from `workspace/`; frost_party's
   concrete command is in §9):

   ```powershell
   git -C add-ons show <ref>:<m>/maps/<m>/<m>.map > $env:TEMP\<m>.map
   pwsh .\powershell\Retexture-Map.ps1 -In $env:TEMP\<m>.map -Out add-ons\<m>\maps\<m>\<m>.map `
     -Swaps .\ai\retexture\<m>_swaps.csv -SkyName <cirdaymont1|cirnightmont1> -Wad '<base WADs used>' `
     -FaceOverrides .\ai\retexture\<m>_faces.csv -EntityEdits .\ai\retexture\<m>_entities.csv `
     -AddEntities .\ai\retexture\<m>_add.ent,.\ai\retexture\<m>_icicles.ent,.\ai\retexture\<m>_spawns.ent -Check
   Copy-Item add-ons\<m>\maps\<m>\<m>.map maps\<m>\ -Force
   ```

   Leave out the switches whose files don't exist yet. The swaps CSV header
   is `old,new,fit,group` (+ optional `surface`, `scale`); `group` is a free
   label for the reasoning (see `frost_party_swaps.csv`).
2. **Inventory.** List the map's textures by face count (and look at them:
   see §6 for contact sheets). Run `Retexture-Map.ps1 -In <orig> -Check` for
   hot textures, warm lights, sky and missing snow/music.
3. **Draft the swap CSV** (`ai/retexture/<map>_swaps.csv`):
   - Start from re-tinted twins (§4): same art, blue, safest.
   - For every other texture, look it up in
     [`swap_candidates.csv`](retexture/swap_candidates.csv): `verdict`
     (keep / change / mixed), how many maps kept it, and the targets humans
     chose (with maps). `seed_swaps.csv` lists only reliably changed
     textures with the most common target. Treat both as a menu, not an
     answer (§3.2).
   - Follow the family moves that recur across maps (§3.3).
   - Use `surface` rules when one texture must go two ways (outdoor ground
     → snow, indoor floor → pavement).
   - **Ground open to the sky becomes snow** (it is snowing in every Cold
     Ice map): a ground texture (dirt, grass, pavement, outdoor concrete,
     rock tops) whose face has sky straight above it converts, even if
     part of the face is under an overhang. Don't split brushes to snow
     only the open part. Run with `-OutFraction 0.25`: the default
     centre-ray test leaves large, partly overhung yard faces as dirt
     (cryotamination round 2, §11).
   - Use `scale` from [`target_scales.csv`](retexture/target_scales.csv) for
     targets that are usually drawn at a different scale (`cir_wall06` and
     `cir_mount01` at 2, `cir_metal08` often 0.5).
   - Add the ladder rows (§1): `{ladder1,{ladder2,0,ladders` and the same
     for `{ladder3a`/`{ladder3b`.
   - Xen maps: list every `c2a5mound*`/flesh brush on an indoor floor now
     (frost_party lesson, §9 round 2) instead of waiting for review.
4. **Entities** (`<map>_entities.csv`, `<map>_add.ent`): Cold Ice sky,
   `env_snow`, `trigger_mp3audio`, warm `light`/`light_spot`/
   `light_environment`/`env_sprite` colours → white/cyan (§3.5). The script
   renames `info_texlights` keys of swapped light textures by itself.
5. **Icicles** (§7.2): run `New-Icicles.ps1` on the original to place a few
   `{ICICLE1` strips under outdoor roof edges, review its candidates CSV,
   and pass the `.ent` to `-AddEntities`. Sparingly: about 4-8 strips.
6. **Run with `-Check`** and work through the findings: `INDOOR-SNOW`
   (swapped snow on a roofed floor surrounded by non-snow floor) → `surface`
   rule or `-FaceOverrides`; `HOT` → swap or accept; `LIGHT-TEXTURE` → pick a
   light texture with a `lights.rad`/texlights entry; `NO-ICICLES` → step 5.
7. **Compile test** with hlcsg + hlbsp and the `Select-Wad-List` cfg (§6).
   Compile the original too: its warnings are the baseline. A LEAK naming
   an added entity means that entity sits outside the world (rimewaste's
   first spawn pick on an outer roof).
8. **Detail textures:** write `detailed-textures/maps/<map>_detail.txt` for
   the **reskinned** texture set, not the original's (procedure: the
   `detail-textures` skill, `.github/skills/detail-textures/SKILL.md`, which
   mirrors `detailed-textures/ai/detail_textures.md` "Procedure" and
   "After a Cold Ice reskin"). Re-tinted twins reuse their HL original's detail TGA. Named
   detail TGAs are layout-specific: reuse one only on same-layout textures,
   otherwise use a tileable material (`dt_metal1`, `wall_generic`,
   `rockout`, ...). Map the `+a`/`-1…` frames too. Run `scan-gaps.ps1`
   with explicit paths (`-DetailDir .\maps -MapsDir ..\add-ons\<m>\maps`
   from `detailed-textures/`). The file lives in the `detailed-textures`
   submodule: commit it there.
9. **Spawns (after all geometry decisions):** Cold Ice maps carry at least 24
   `info_player_deathmatch` for large games; stock HLDM maps have 16-20.
   Run `New-Spawns.ps1 -Target 24` on the original (§7.1), review the report
   (existing spawns: stuck / no floor / inside hurt-push-water / facing a
   wall), and append the `.ent` with `-AddEntities`. `-Check` reports `SPAWNS`
   until there are 24.
10. **Overview:** `add-ons/<m>/redist/overviews/<m>.bmp` (1024x768, 8-bit
   palettised, 787,510 bytes like every existing one) plus `<m>.txt`.
   `New-Overview.ps1` renders both from the reskinned `.map` (§6), so run it
   after the last geometry/texture change. The older overviews were captured
   in the engine's overview mode instead (`dev_overview 1` on a local server
   with the compiled map), with `ZOOM`, `ORIGIN` and `ROTATED` read from it
   and `HEIGHT` set to the map's floor level. Either way, review it in game.
   RESGen lists both files in the map's `.res`
   automatically, and `Package-Map`/`Copy-Addons.ps1` ship them from there.
   frost_party's `.txt` (captured in game):

   ```
   global
   {
   	ZOOM	2.52
   	ORIGIN	-160.67 	95.19	-447.98
   	ROTATED	1
   }

   layer
   {
   	IMAGE	"overviews/frost_party.bmp"
   	HEIGHT	-1537
   }
   ```
11. **Description (optional):** `add-ons/<m>/maps/<m>/<m>.txt` is the
   in-game map info (`Name / by / Background / credits / moddb link`). The
   original's text usually describes the un-reskinned setting; a winter
   rewording is the maintainer's call.
12. **Build registration** (once per new map, done first, as the skill's
   step 0): the full lists for a core map (`workspace/maps/<m>/`, like
   storm and brr_dm) and for an add-on (`add-ons/<m>`, like rimewaste,
   including the uncommitted `steam.ps1`/`steam_dedicated.ps1` `addons`
   arrays) are in the skill. Anything the manifest lists but the map
   doesn't ship fails packaging, so leave `maps\<m>.gbw` out until the
   waypoints are recorded.
13. **In-game review** by the maintainer. Log the feedback (§9) and fix it in
   the CSVs, never in the output map. Before each rebuild, diff it against
   the current map: anything that differs besides the requested change is a
   hand edit (e.g. a tuned `trigger_hurt`) that must move into the CSVs first.

## 3. Evidence from 20 original → final map pairs

[`Find-RetexturePairs.ps1`](../powershell/Find-RetexturePairs.ps1) pairs
every folder in `workspace/maps/` holding both versions (`<folder>.map` =
final, any other `.map` = original): bounce2←bounce, chillworks←gasworks,
cold_base←dmc_dm3, comet←comet_old (revision), datafloe←datacore,
defroster←dm_lister, doublefrost←doublecross, drift←de_dust,
frostmill←rustmill, frosty←frenzy, frozen_bunker←lambda_bunker,
glacialcore←rapidcore, ice_pit←snark_pit, overflow←undertow,
snow_camp←boot_camp, snowcross←crossfire, snowtransit←subtransit,
snowyard←stalkyard, suspension←ci_suspension, thechill←thehill. Results:
[`retexture/mined/summary.md`](retexture/mined/summary.md) (coverage, held-out
evaluation, change drivers, family moves, entity changes per map),
[`pairs_mined.csv`](retexture/pairs_mined.csv),
[`swap_candidates.csv`](retexture/swap_candidates.csv),
[`seed_swaps.csv`](retexture/seed_swaps.csv),
[`target_scales.csv`](retexture/target_scales.csv), and per-map
`mined/<map>.pairs.csv`.

### 3.1 Pairing works despite editing

Faces pair by plane plus overlap area of the rebuilt face polygons, so
re-saved, split and merged brushes still pair. Comparing raw plane strings
found 0 matches for stalkyard/snowyard. Coverage of the final maps' face area:
95-99% for straight reskins (defroster, frozen_bunker, ice_pit, snow_camp,
snowcross, snowtransit), 60-85% for most, 29-51% where the layout was
reworked (bounce2, overflow, snowyard, suspension, glacialcore, cold_base,
drift). Low coverage only loses data, it does not invent pairs. drift and
bounce2 are shifted copies (offsets -496 -720 0 and 1072 -64 0, detected
automatically).

### 3.2 There is no universal 1:1 table

The same source texture goes to different targets in different maps:
`c3a1_w5d` was kept in 4 maps, became `cir_wall10` in frozen_bunker and
`cir_wall17` in thechill. `c1a4i_w1c` became `cir_wall10`, `cir_wall15` or
`cir_rocks04`, or was kept. How much of a map changes ranges from 98% of the
paired faces (defroster) to 11% (snowcross).
Held-out test (rules from 18 maps applied to the 19th): the keep-vs-change
verdict agrees with the human on 48% of faces (a coin flip), the seed table
covers 14% of human-changed faces, its target is exact on 20% of those and
the right family on 28%, and it wrongly changes 20% of faces humans kept.
**So the mined tables are a menu of precedents, and judgement per map is
still required.** What is reliable:
- **Almost always kept** (≥4 maps; `{ladder1` is now swapped to gray, §1):
  `black`, `+0medkit`, `medkitedge1`,
  `+0recharge`, `rechargeedge1`, `{ladder1`, `{grate4a`, `stripes2`,
  `crete3_flr04`, `crete2_flr01`, `crete2_flr03c`, `lab1_trim3`,
  `c2a4x_glu`, `+0~fifts_lght5`, `silo2_wet4`, `generic012`, `c3a2a_tnk1b`,
  `out_wall2c`, `c1a4b_w1`, `c3a2_telepad`.
- **Almost always changed**: `xcrate10a/b/d` → `cir_crate32/33/34`,
  `-0crete2_flr04` → `cir_floor05`, `+a~fifties_lgt2` → `~light5a`,
  `+0~fifts_lght01` → `+0~fifts_lght06`, `nwbarrel` → `cir_barrel01`,
  `lab1_w8ceil1` → `cir_w8ceil1`, `-0babtech_c5` → `cir_metal02`.
- **Most used targets** (maps): `cir_snow01` (15), `cir_metal06` (12),
  `cir_metal08` (11), `cir_wall10` (11), `cir_snow02` (10), `cir_wall15`,
  `cir_floor06`, `cir_wall07`, `cir_brick09` (9), `cir_brick15`,
  `cir_floor05`, `cir_path01` (8).

### 3.3 Family moves that recur

`out_grnd*` → `cir_snow*` (7 maps), `c3a1_w*` → `cir_wall*` (7) or
`cir_metal*` (8) or `cir_rocks*` (4), `c1a4i_w*` → `cir_wall*` (4),
`crete2_flr*` → `cir_floor*` (3), `c1a1c_w*` → `cir_brick*` (3),
`c2a4e_w*` → `cir_metal*` (3), `generic*` → `cir_metal*` (3),
`out_rk*` → `cir_mount*` (2), `silo2_w*` → `cir_wall*` (2),
`c1a0_labw*` → `cir_labw*` (2), `sand*` → `cir_snow*` (2), Counter-Strike
sand walls/trims → `cir_brick*` (drift), stone/wood sets → `cir_rocks*`,
`cir_sanstone*`, `cir_wood*` (defroster).

### 3.4 What drives a change

- Region barely matters: 59-70% of faces changed in every
  floor/wall/ceiling × in/out class.
- Colour does, but not how the maintainer now wants: moderately warm
  sources (10-30% yellow/orange pixels) changed 79% of the time, strongly hot
  ones (≥30%) only 37%, because those are stripes, chargers, ladders, lights
  and signs that the older reskins kept on purpose.

### 3.5 Alignment and scale

On swapped faces (8 maps, faces ≥90% overlapped): 48% kept byte-identical
alignment, 12% only moved offsets, 12% changed axes (rotation), 27% changed
scale to an artistic value, and **1% rescaled by the texture-size ratio**.
Kept faces were 92% identical (editor drift). So: default `fit=0` (name-only),
and set `scale` to the target's usual scale where it matters
(`target_scales.csv`; e.g. `cir_wall06` 2 2 in 60% of uses, `cir_mount01`
2 2, `cir_metal08` 1/0.5/0.25, `cir_wall10` 1 1.2). Use `fit=1` only when
artwork must line up with the brush (panels, crates, sphincters).

**Crates** (maintainer preference, rimewaste round 3): crates become
snowyard's steel crates: `cir_crate11` (blue stripe) on the sides,
`cir_crate10` (plain) as a variant, and `cir_crate15` (plain steel) on the
lids. Swap the sides with `fit=1`. When the original art isn't square
(half-height 64x48 crates such as `crate09`), `fit=1` squashes the 80x80
crate to one whole image per original tile rather than cropping it. First
check that the original is one tile per side with the offsets on the box
edges (measure the texel span of each face); otherwise use `-FaceOverrides`
with an explicit alignment. A plain lid only needs a scale (0.8 = one
80x80 lid per 64x64 top).

### 3.6 Entity conventions

- **Sky:** day originals (`desert`, `2desert`, `morningdew`, `alien1`, `dmcw`)
  → `cirdaymont1`; night ones (`night`, `morning`, `des`) → `cirnightmont1`;
  `sky_wasteland02` went either way. frostmill uses `cirsnowlake1`;
  `dusk` → `cirduskmont1` (cryotamination).
- **Snow:** `env_snow` was added in 13 of 20 maps.
- **Music:** every map has `trigger_mp3audio` (track list in §7).
- **Sun:** `light_environment` → `170 255 255` in 6 maps (cold_base,
  defroster, drift, frostmill, ice_pit, snow_camp), usually with more
  brightness; otherwise `250 250 250` (doublefrost, snowcross) or a blue
  (`25 75 175`, `0 170 255`).
- **Warm point lights → white/cyan:** `219 130 64` → `255 255 255`
  (bounce2), `243 218 114` → `190 255 255` (chillworks spots),
  `199 166 65` → `170 255 255` (overflow), `240 200 150` → `170 255 255`
  (snow_camp), `247 249 180` → `255 255 225` (frosty).
- **Sprites follow their light:** `244 241 136` → `255 255 225` (frosty),
  `199 166 65` → `170 170 255` (overflow), `241 165 11` → `241 241 241`
  (frost_party).

## 4. Derived ("re-tinted") textures: 1:1 Half-Life → Cold Ice

Several custom WADs hold blue/frosted versions of stock HL textures that keep
the same layout and size. These are the safest swaps. Found by
perceptual-hash matching of WAD contents (similarity > 0.85):

| WAD | Derived texture ← HL original |
|---|---|
| glacialcore | `cir_labw1/3/4/5/6/7/7b` ← `c1a0_labw*`, `cir_flr1` ← `c1a1_flr1`, `cir_flr2c`/`bir_flr2c` ← `c1a1_flr2c`, `cir_c1c` ← `c1a4_c1c`, `cir_ceil01` ← `c3a2_ceil`, `cir_ceil02` ← `babtech_ceil01`, `cir_bktb` ← `c1a1_bktb`, `cir_brd5` ← `lab3_brd5`, `cir_ca1x2b` ← `ca1x2b`, `cir_gdoor01` ← `lab1_door01`, `cir_elev1_dr/trim` ← `elev1_dr/trim`, `cir_introdr1a/b` ← `introdr1a`, `cir_labflrb/c` ← `c1a0_labflr*`, `cir_w2` ← `ca1x_w2`, `cir_generic015n` ← `generic015n`, `cir_generic95c` ← `generic95`, `cir_silo2b` ← `c1a4_silo2b`, `cirte4_flr02` ← `crete4_flr02`, `cir_drk_ceil*` ← `drkmtlt_ceil01*`, `cir_frostgrate` ← `frostgrate`, `cirlab1_w8flr1c/d` ← `lab1_w8flr1c/d`, `cir_pan3a` ← `c1a4_pan3a`, `bir_bordl9` ← `babtech_bordl9` |
| datafloe | `cir_pan1/2/2b` ← `c2a4_pan1/2`, `cir_pan3` ← `c2a4x_pan3`, `cir_h2e*` ← `c2a4x_h2e*`, `cir_gen95c` ← `generic95c`, `cir_c4d2` ← `lab1_c4d2`, `cir_brd3d` ← `lab1_brd3d`, `cir_1x2b` ← `ca1x2b`, `cir_dedge` ← `c1a1dooredge`, `cir_gen72` ← `generic72`, `cir_map1/2` ← `lab1_map1/2`, `cir_pow` ← `c1a4_pow`, `cir_w1b` ← `c2a4e_w1`, `cir_w8a` ← `lab3_w8a` |
| coldice | `cir_floor06` ← `tnnl_flr1b`, `cir_outdoor01` ← `c2a5_dr`, `cir_brick15` ← `crete3_flr05b`, `cir_wall06`/`cir_stone11` ← `c3a1_w5b`, `cir_wall12/13/14` ← `c2a4_h2e*/h2f`, `cir_crate31/32/34/35` ← `xcrate9*`, `cir_mount04` ← `out_rk3`, `cir_sign04/05` ← `sign18-25` |
| spacepirate | `snowsphinc` ← Xen sphincter (used 379x in bounce2), `crete_flr_snow`, `gnd_snow`, `helpad_snow` |
| halflife (stock colour twins) | `tnnl_w5e` ← `tnnl_w5e2`/`tnnl_w5e3`, `tnnl_w5f` ← `tnnl_w5f2`/`tnnl_w5f3` (slate-blue band ← yellow/orange band); `c3a2a_w1a/c/b/d/e/f` ← `c3a2a_w2a/b/c/d/e/f` (blue ← orange lower half); `-Nsilo2_p2` ← `-Nsilo2_p2b` (blue-grey ← rust); `c1a1_dr3` ← `c1a1_dr3b` (white ← yellow); `lab1_trim3` ← `lab1_trim4`; `{rail1c`/`{rail2` ← `{rail1b`/`{rail1`; `{ladder2` ← `{ladder1`/`{ladder3a`/`{ladder3b` |

Before recolouring or picking a different texture, check the hot texture's
own family in halflife.wad for a cool colour variant: Valve shipped many
textures in several paint colours with identical layout, so a name-only
(`fit=0`) swap is exact. List the family (`tnnl_w5*`, `c3a2a_w*`, ...) and
look at it on a contact sheet.

The mined pairs confirm the twins are used as twins (`c1a0_labw*` →
`cir_labw*` in datafloe and glacialcore, `lab1_w8ceil1` → `cir_w8ceil1`,
`ca1x2b` → `cir_ca1x2b`/`cir_1x2b`, `crete4_flr02` → `cirte4_flr02`).

## 5. Pitfalls

- **Liquids must be `func_water` entities.** Water, slime or lava built as
  worldspawn brushes swims fine, but the client weather code
  (`cl_dll/rain.cpp`) asks `PM_WaterEntity` for the entity under each drop,
  gets the world (0) and spams "Rain error: water is not func_water entity"
  while it snows. xen_dm's lake was 45 world brushes. `-Check` flags them as
  `WORLD-WATER`; rebuild with `-WaterEntities`.
- **Overhangs class outer walls "in".** `wall-out` means a vertical ray from
  the face reaches the sky, so a cliff or pillar side under any overhang
  (brr_dm's central shaft) takes the indoor rule and the mountain turns
  patchy. On an outdoor rock map, give walls a plain `wall` row (any
  exposure) and leave the indoor texture to ceilings (the fallback row).
- **A platform reads as one surface: no snow/rock seam across one level.**
  The sky ray splits a ledge that runs under an overhang into snow (open)
  and covered-floor rock, with a hard straight seam where the brushes meet.
  Players see the whole ledge at once, so the covered part looks like a
  mistake. When a covered floor face is coplanar with snow and shares an
  edge with it (same platform, same height), give it the snow too: a
  `<m>_faces.csv` row per face, not a new swap rule (the swap rule is right
  for real cave floors). Keep the rock only where a wall or a step
  separates it from the snow. Accept the `INDOOR-SNOW` this leaves when one
  face also runs into a covered room (brr_dm face 583). Found in brr_dm
  round 3 (both spots were style calls by the maintainer).
- **Duplicate names across WADs resolve first-wins** in the `wads.cfg` order
  that `Compile-Map.psm1` writes (`coldice, datafloe, thetemple, glacialcore,
  latenightxmas, storm, brr_dm, decals, halflife, icerink, liquids, spacepirate,
  spraypaint, xeno`). `cir_w4`, `cir_labw8` and `cir_w8ceil1` exist in both
  datafloe and glacialcore with different art. datafloe wins, so
  glacialcore's `cir_w4` (128x144) can never be used: you get datafloe's
  160x128 white wall instead. `Retexture-Map.ps1` warns on such targets.
- The map's `"wad"` key is ignored by the build (`-wadconfig all`); it only
  matters for opening the map in Hammer/J.A.C.K.
- The add-on WAD (`wads/<map>.wad`, built by `Build-Wads.ps1` from
  `add-ons/<m>/wads/<m>/*.bmp`) is *not* in the normal compile WAD list,
  only in the `-NoWad` list of `Compile-Map.psm1` (`quadfrost.wad`,
  `cryotamination.wad`). CI builds add-on maps with `-NoWad`, which embeds
  the textures in the BSP, so clients don't need the WAD. A reskin that
  needs a texture no base WAD has (a recolour) can add a BMP there:
  1. Add it to the add-on's BMP folder (8-bit, palettised; a palette-only
     edit keeps the layout and the `{` mask colour 255). Name it `cir_*`,
     at most 15 characters, and not already in any WAD, including the
     other add-on WADs, because every add-on WAD is in the one `-NoWad`
     list. Give a recolour of a texture another add-on also recoloured a
     colour suffix (rimewaste's `cir_c1a4i_w1s`/`cir_c1a4i_w1v` next to
     cryotamination's `cir_c1a4i_w1a`). Make it with
     `powershell/Recolor-Texture.ps1` (§6). An identical copy under the same
     name (rimewaste's `{cir_rustyrail` from cryotamination) is harmless.
  2. Copy it to `wads/<m>/` (or run `Copy-Addons.ps1`) and rebuild with
     `Compile-Wad`.
  3. Add `wads/<m>.wad` to the `-NoWad` list.
  4. Pass `-AddonWad <m>` to `Retexture-Map.ps1` and `New-Overview.ps1`.
  5. Compile-test with that list and `-nowadtextures`.

  Otherwise the reskin must resolve entirely from the base WADs.
- **A core map's own WAD** (`wads/<m>.wad`, like `storm.wad` and
  `brr_dm.wad`) is in *both* `Compile-Map.psm1` lists and in
  `Retex.Wads.CompileOrder` (`RetextureLib.cs`), after `storm`. The core
  build references it externally, so it ships in `redist/` (manifest line
  `<m>.wad`, `.gitignore` `*/redist/<m>.wad` and `*/wads/<m>.wad`, a
  `Compile-Wad` line in `Build-Wads.ps1`); the HLDM release (`maps.yml`,
  `-NoWad`) embeds it. Because it loads before `halflife.wad` and
  `xeno.wad`, a stock name in it would shadow the stock texture for
  every map: unpack the original's loose WAD with `Expand-Wad.ps1
  -UsedBy <orig>.map -SkipBase`, which keeps only textures no base WAD
  has (and drops tool textures). HL25 maps often ship a loose WAD that
  only repeats stock textures (xen_dm's 19 were all in `xeno.wad` /
  `halflife.wad`, byte-identical), so the folder may end up holding only
  the reskin's recolours. With no textures left at all, skip the WAD
  (as defroster does).
- Light textures emit what `maps/lights.rad`, `info_texlights` or a
  `light` + `_tex` entity (below) say, not what they look like.
  For example, `~LIGHT5F` (a yellow texture) is overridden to teal 90 190 140
  for Training 2, and `~LIGHT5A` is the "Cold Ice" 200 200 255 light.
  Swapping a light texture changes the lighting, so pick replacements that
  have emission data (`-Check` reports `LIGHT-TEXTURE` otherwise). The
  reverse matters too: a lamp with no rad entry starts emitting the rad
  value when swapped to a listed texture (`~LIGHT3B` 5000, `+0~LIGHT1`
  3000). To change only a lamp's colour, recolour it into the add-on WAD
  (`~cir_light3f`) and carry its emission entry over to the new name.
- **`light` entities with `"_tex"` are texture emitters (VHLT).** hlcsg
  converts any `light*` entity that has a `_tex` key into a
  `light_surface` (`ZHLT_ENTITY_LIGHTSURFACE`, `vhlt/common/bspfile.cpp`).
  Every face with that texture then emits the entity's `_light`, and
  `_texcolor` sets the colour of light the face bounces. The `origin`
  doesn't matter (when several match, hlrad picks the nearest per face;
  `_frange`/`_fdist` filter). HL25-era maps (disposal = rimewaste: 17 of
  them in a sealed box at x≈3000) light their lamps this way instead of
  through `lights.rad`. A swap that renames the texture leaves the emitter
  matching nothing, and the lamps go dark (rimewaste round 6: tunnels
  pitch black, 948 of 1309 direct lights lost). `Retexture-Map.ps1` now
  renames `_tex` values with the swap and `-Check` reports stale ones
  (`TEXLIGHTS light _tex ...`). Recolour the emitter's `_light` and
  `_texcolor` with the texture. If two old textures swap to one new name,
  give their emitters the same values.
- **`info_texlights` overrides `lights.rad`** per texture name. If a light
  texture is swapped and its key is left alone, the new texture falls back
  to `lights.rad` (in frost_party v1 `+0~generic86b` became 20000 instead of
  1526). `Retexture-Map.ps1` now renames the keys to the new names itself.
- **Glowing liquids emit through `lights.rad` too** (`!TOXICGRN 20 220 75
  125`). A swap to a liquid without an entry (`!waterblue`) goes dark. The
  automatic rename only covers existing `info_texlights` keys, so add a
  second `info_texlights` entity in `<m>_add.ent` (hlrad reads every one)
  with the new name and a cool colour (rimewaste: `"!waterblue" "120 200
  255 125"`).
- **Lamp colour also lives in entities, not just textures.** Yellow halos
  come from `env_sprite` glows (`sprites/glow03.spr`, `rendercolor` such as
  `241 165 11`), and the cast light comes from `light`/`light_spot`
  `_light` values. The texture swap alone leaves yellow lamps (§3.6).
- **Masked/derived art carries its own background.** `snowsphinc` is a
  sphincter on *white snow*, whereas `c4a1a_sphinc1` sits on flesh. Ground
  under and around Xen props (`c2a5mound*`) becomes snow when swapped,
  which is fine outdoors, but indoor rooms show snow pads. `-Check` reports
  them as `INDOOR-SNOW`; fix them with a `floor-in` surface rule or
  `-FaceOverrides`.
- `+0`/`+a` toggled/animated textures need the whole family in the WAD.
  Only swap to another family that has the same frames
  (`+0~tnnl_lgt3`/`+a~tnnl_lgt3`, `+0~generic86b`/`+a~generic86b` exist).
  When no cool family exists, recolour the frame the map shows and ship
  the other frame as a plain copy under the new family name (rimewaste:
  green `+abuttonlite` → `+acir_btnlite` cool white, red off frame copied
  as `+0cir_btnlite`). Names stay at most 15 characters including the
  `+0`/`+a`.
- **Decals can't be baked, so never ship a custom decal.** `infodecal`
  textures are looked up by name in `decals.wad` of the game folder at
  load time. `-nowadtextures` embeds brush textures only, never decals.
  Every map also ships to HLDM (`valve/`, the "Individual Maps Release"
  in `maps.yml`), whose stock `decals.wad` has only Valve's decals, and the
  map package can't carry its own (it would replace Valve's for every
  map). A decal's pixels are its opacity (index 0 clear … 254 solid), and
  palette index 255 is its tint: rimewaste's "PROCESSING AREA 3" stencil
  `{C2A5G` is `255 127 0`. To change a decal's colour, **bake it**:
  `powershell/New-DecalOverlay.ps1` turns the decal into a masked brush
  texture (`{cir_*`, in the add-on WAD, embedded by `-NoWad`) and writes
  one thin `func_illusionary` plate (rendermode 4) per face the engine
  would paint. Those are solid faces within 4 units of the origin, using
  the face's own texture axes, so corners and slanted faces match. Remove
  the infodecals with an `-EntityEdits` row
  `infodecal,texture,<name>,!remove,,` and append the `.ent`. Keep stock
  decals as they are. `-Check` doesn't look at decals, so list the map's
  `infodecal` textures with their tint during inventory (§12 round 4).
  (`Recolor-Texture.ps1 -DecalColor` still exists, but a recoloured
  `{CIR_*` decal only works inside Cold Ice.)
- **Small indicator lights count.** Tiny glowing squares (`+abuttonlite`
  on stairs and panels) are few pixels but hundreds of faces, and they set
  the colour of a corridor. Treat green/yellow ones as hot. They usually
  carry an `env_glow` sprite each (rimewaste: 120 `21 251 163` glows at
  scale 0.35); recolour the glow with the texture. The maintainer's
  palette for these: cool white (`225 240 255`) where the larger lamps are
  already blue.
- Keep the `!`/`{`/`+`/`~` prefix class when swapping (water, masked,
  animated, light).
- `null` is a ZHLT tool texture (zhlt.wad, not in the compile list); it is
  fine. Original maps can contain editor junk such as `-1.#IND` in texture
  axes; the tools read it as 0.
- **Entity count:** reskins add entities (24+ spawns, icicle strips, snow,
  music, texlights). The bot waypoint generator `BSP_tool` (`bsp-tools`
  submodule, run by `Compile-WPT`) had a fixed `MAX_MAP_ENTITIES 1024`.
  rimewaste reached 1031 and the build looped on "Could not wpt". The limit
  is now 4096 (`BSP_tool/bspfile.h`), and `Compile-WPT` skips the `.wpt`
  after 3 failed attempts instead of retrying forever. vhlt allows 16384.
- `workspace/maps/<addon>/` is a gitignored unpacked copy. Edit
  `workspace/add-ons/<addon>/maps/<addon>/<addon>.map` (submodule) and copy
  it over.

## 6. Tooling

All tools (`Retexture-Map.ps1`, `Find-RetexturePairs.ps1`, `New-Icicles.ps1`, `New-Spawns.ps1`, `New-Overview.ps1`) share [`powershell/Retexture/RetextureLib.cs`](../powershell/Retexture/RetextureLib.cs)
(loaded with `Add-Type`): a Valve220 `.map` parser, face polygons rebuilt
from brush planes, face classification (floor/wall/ceiling by normal; `out`
when a vertical ray from the face reaches sky or the void), plane +
overlap face matching, map-offset detection, ray casting and point-in-solid tests, outdoor ledge detection, and WAD loading in compile
order with per-texture size, duplicate names and colour stats (share of
yellow/orange, red, blue and white pixels).

- **`Retexture-Map.ps1 -In <orig> [-Out <map> -Swaps <csv>] [-Check]`**
  - Swaps CSV columns: `old,new` plus optional `fit`, `surface`, `scale`
    (other columns are ignored, so mined CSVs load directly).
    - `fit=0` (default): name-only swap, the rest of the face line stays
      byte-identical. `fit=1`: rescale so the new texture covers the same
      world area as the old one.
    - `surface`: `floor|wall|ceiling`, optionally `-in`/`-out`, or just
      `in`/`out`. The most specific matching row wins.
    - `scale`: absolute scale (`2` or `0.5 0.5`), world anchor kept; wins
      over `fit`.
  - `-SkyName`, `-Wad`: worldspawn keys.
  - Worldspawn always gets `"message" "<m>"` (the `-Out` file name, or
    `-Message`) and `"MaxRange" "8192"` (`-MaxRange`): set when present,
    inserted after `classname` when missing (house rule since brr_dm round 2).
  - `-AddonWad <m>`: also load `wads/<m>.wad` after the base WADs, for
    recolours an add-on ships in its own WAD (§5).
  - `-OutFraction f` (use 0.25): an upward face (floor or slope, normal
    z ≥ 0.3) whose centre ray is blocked still counts as `out` when at
    least `f` of its visible area is open to the sky. The area is sampled
    every 16 units, and points buried in another brush (ground continuing
    under a wall or step) are ignored. Also used by `-Check`, so
    `INDOOR-SNOW` agrees. Default 0 = centre ray only, which keeps the
    older rebuilds byte-identical.
  - `-FaceOverrides <csv>` (`plane,texture,align`): one face, matched by its
    three-point plane string; `align` optionally replaces the alignment.
  - `-EntityEdits <csv>` (`classname,key,match,newkey,newvalue`; `match` may
    be `*`): change entity values or rename keys.
  - `-AddEntities <file>`: appends raw entity blocks (snow, music).
  - `-WaterEntities`: moves every worldspawn brush whose faces are all
    `!<liquid>` into `func_water` entities, one per surface height (keys
    `skin -3`, `WaveHeight 0`, `rendermode 0`, `renderamt 255`; override with
    `-WaterKeys "k=v,..."`). Use it whenever `-Check` reports `WORLD-WATER` (§5).
  - `info_texlights` keys and `light` `_tex` values (VHLT texture
    emitters, §5) of swapped textures are renamed automatically
    (`-NoTexlightsRename` to disable; explicit `-EntityEdits` win, e.g.
    frost_party pins its `_tex ~LIGHT5F`).
  - Reports hit counts per rule and warns on rules/overrides/edits that
    matched nothing, unknown target textures (error) and duplicate WAD names.
  - `-Check` lints the output (or `-In` alone): `MISSING`/`DUPLICATE`
    textures, `HOT` textures (≥30% yellow/orange, annotated with how the
    reskins treated them), `INDOOR-SNOW` (after a swap: only snow the swap
    introduced; check-only mode is advisory because humans put snow under
    roofs on purpose), `LIGHT-TEXTURE` without emission data, stale
    `TEXLIGHTS` keys, `WARM` light/sprite/beam colours (`light*`,
    `env_sprite`, `env_glow`, `env_beam`, `env_laser`), non-Cold-Ice `SKY`,
    `NO-WEATHER`, `NO-MUSIC`, `NO-ICICLES`, `WORLD-WATER` (all-liquid brushes
    left in worldspawn; `-WaterEntities` moves exactly these, same test),
    `WORLD-WATER-MIXED` (brushes mixing liquid and solid faces: skipped by
    `-WaterEntities` with a warning, fix with `-FaceOverrides`), `WORLDSPAWN` (no `message`, or `MaxRange` not 8192). On
    frost_party v1 it found all three spots
    reported in review rounds 1-2, plus the third sphincter site.
- **`New-Spawns.ps1 -In <orig> -Out <map>_spawns.ent [-Target 24 | -Add n] [-NearContent 256] [-AvoidMargin 32] [-MinFloorArea 9000] [-MinOpen 384]`**
  reviews the existing spawns and writes the new ones (§7.1); takes about 10 s.
  Candidates must be reached by the `Reachable` flood fill from the items and
  spawns. Before rimewaste the script only checked "near content", and a
  pick on a roof next to a ledge with pickups lay outside the sealed world,
  so hlbsp reported a LEAK naming that `info_player_deathmatch`. A leak that
  names an added entity means a bad pick, not a map hole. (cryotamination's
  picks are byte-identical with the filter.)
- **`Recolor-Texture.ps1 -In <bmp> -Out <bmp> -FromHue lo..hi -ToHue h [-MinSat 0.15] [-SatScale 1] [-SatFloor 0] [-ValScale 1]`**
  palette-only recolour of an add-on BMP (§5): entries in the hue range
  (wraps, e.g. `330..20` for red) with saturation above `-MinSat` get the new
  hue; pixels and layout are untouched and `{` mask index 255 is kept.
  `-Measure` prints a texture's mean hue/sat/value instead, to match a stock
  twin's colour. `-DecalColor 'r g b'` sets only a decal's tint (palette
  index 255; Cold Ice only, see §5: bake decals with `New-DecalOverlay.ps1`
  instead).
- **`Expand-Wad.ps1 -Wad <wad> [-OutDir <dir>] [-UsedBy <map>] [-SkipBase] [-Name a,b] [-List]`**
  unpacks a WAD3 into 8-bit palettised BMPs (mip 0 and its own palette,
  so `{` masks keep index 255), the format `Compile-Wad` (makels +
  qlumpy) packs back. `-UsedBy` keeps the textures a `.map` uses, plus
  the `+N`/`+a`/`-N` frames of those families; `-SkipBase` drops tool
  textures and names any compile-list WAD already has; `-List` prints
  name, size and which base WAD also has it. Also handy for contact
  sheets: unpack a base WAD to a temp folder and open the BMPs.
- **`New-DecalOverlay.ps1 -In <orig> -Decal <name> -DecalBmp <bmp> -Texture '{cir_x' -TextureOut <bmp> -Out <m>_decals.ent [-Color 'r g b'] [-Threshold 96]`**
  bakes an `infodecal` into a masked texture plus `func_illusionary`
  plates on the faces it covers (§5). It prints the `!remove` row for
  `<m>_entities.csv`. Lessons from rimewaste:
  - A painted band's palette usually shares hues with neighbouring paint
    (`c1a3_w2a`: orange band and red pipe both sit at hue 0-20). Recolour
    the whole warm range and recolour the matching pipe texture too
    (`c1a3_w1a` → `cir_c1a3_w1a`), rather than leaving half the entries.
  - Low-saturation band entries turn grey and the band breaks up into
    speckles: use `-MinSat 0.08 -SatFloor 0.3` so every band entry keeps
    some colour (the concrete in these textures is blue-grey, so a low
    `-MinSat` does not catch it).
  - Settings used: slate to match `tnnl_w5f` (hue 196, sat ×0.6, floor 0.3,
    value ×0.85); indigo (hue 252, sat ×0.75, floor 0.35, value ×1.15).
  - Check the result on a before/after contact sheet next to the stock twin
    it must sit beside.
- **`New-Overview.ps1 -In <reskinned map> -OutDir add-ons\<m>\redist\overviews [-Step 32]`**
  (`Retexture/Overview.cs`) writes `<m>.bmp` + `<m>.txt` in about 5 s: the
  floors reachable from spawns/items (the `New-Spawns` flood fill, so roofs
  drop out) and `func_water` surfaces, drawn top-down with their own texture
  alignment, height-shaded, dark wall outlines, green background, 8-bit
  palette. `ZOOM`/`ORIGIN` fit those floors to the image for `ROTATED 1`
  using `hud_spectator.cpp`'s projection (pixel → world: `x = ox +
  (px-512)·8/zoom`, `y = oy + (384-py)·8/zoom`); `HEIGHT` = lowest floor − 32.
  The game manual shows the same `workspace/redist/overviews/<m>.bmp` (an
  add-on's falls back to `add-ons/<m>/redist/overviews/<m>.bmp`, since the
  redist copy is gitignored and absent in CI) on the map's page (`"overview": "<m>"` in `maps.json`; the build re-encodes it as
  an indexed PNG with the green background transparent), so keep the format
  (8-bit, uncompressed) and rebuild the manual after regenerating it.
- **`New-Icicles.ps1 -In <orig> -Out <map>_icicles.ent [-Max 8] [-MinSpacing 512]
  [-MaxLength 320] [-MinDrop 160] [-MaxDrop 1024] [-Pick ids] [-Exclude ids]`**
  places icicle strips (§7.2) and writes `<map>_icicles.csv` with every
  candidate ledge (id, chosen, eligible, score, position, length, drop to the
  ground, roof flag, wall/underside/ground textures, brush line). Re-run with
  `-Exclude` to drop a strip or `-Pick` to choose ids by hand.
- **`Find-RetexturePairs.ps1 [-Only <maps>]`** re-mines §3 (about 1 minute;
  defroster alone takes 20 s). Re-run it after adding an original/final pair
  to `workspace/maps/<final>/`. Maps whose original is already mostly Cold
  Ice textures are reported as revisions and excluded.
- Regression: rebuilding frost_party from its original with the current
  CSVs must give a byte-identical map (it does as of round 2).
- Compile test: `Select-Wad-List` from `Compile-Map.psm1` → `wads.cfg`, then
  `hlcsg -high -wadcfgfile wads.cfg -wadconfig all <map>.map` and `hlbsp`;
  check the `.log` for missing textures.
- Contact sheets: decode WAD3 miptex (lump type 0x43: name at +0, w/h at
  +16, offsets at +24, palette after the 4 mips + 2 bytes) and draw with
  System.Drawing. Under pwsh 7, `Add-Type` needs
  `-ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives`
  (plain `System.Drawing` fails); Windows PowerShell 5.1 works as is (run
  scripts with `powershell.exe -ExecutionPolicy Bypass -File`, the default
  policy blocks `.ps1` files).
  Add-on source textures are plain BMPs (`add-ons/<m>/wads/<m>/`), which
  `[System.Drawing.Bitmap]::FromFile` opens directly. Python is not
  installed. Every pwsh tool call is a fresh process, so keep the C# source
  in a temp file and re-`Add-Type` it each time.
- PowerShell pitfalls in these tools: `[Math]::Min(1, $double)` binds the
  integer overload and rounds to 0 or 1 (write `1.0`); names starting with
  `{` need `-LiteralPath` in `Copy-Item`/`Get-ChildItem`; .NET file calls
  (`[IO.File]::WriteAllBytes`) resolve relative paths against the process
  directory, not `$PWD`. Never pipe a build function into
  `Select-Object -First n`: it stops the pipeline and ends the function
  early (a `Compile-Wad` run never reached qlumpy).
- Zone/colour plots: drawing the wall faces of chosen textures top-down in
  colour (with floors in grey) shows which area each paint colour marks;
  that is how rimewaste's three zones were found (§12).
- Finding a reported spot from a screenshot: match visible entities
  (weapons, items, `barrel3` brushes, ladders) by origin, then list faces
  nearby with the library (`[Retex.MapFile]::Load`, face `Center`,
  `Surface`, `SkyAbove`).

## 7. Map features every Cold Ice map gets

- **Snow:** one point entity
  `{ "classname" "env_snow" "origin" "<inside the map>" }`.
  `CBasePlayer` (`player.cpp`, the `gmsgReceiveW` weather message) checks
  for `env_snow`/`func_snow` and the client draws the snow, so origin and
  keys don't matter beyond being in the map. `env_rain` gives rain instead.
- **Music:** `trigger_mp3audio` with `"message" "media/<track>.mp3"` and
  `"spawnflags" "1"` (loop). The gamerules fire it on each player's welcome
  (`multiplay_gamerules.cpp`), and `cl_` music settings decide whether it
  plays. `"health"` isn't read by the code; existing maps put a loose track
  number there.
- Tracks (`redist/media/`) and the maps that use them: 01-snowflakes
  (frostmill, rimewaste), 02-snowfall (training2, frozen_bunker), 03-frostfight
  (bounce2, frozenwarehouse), 04-gifts (canyon), 05-jubilee (chillworks,
  frosty, ice_pit), 06-serenity (coldice, frost_party), 07-catching-santa
  (catacombs, comet, furrow, suspension), 08-lamenting (doublefrost, cryotamination),
  09-whispers (depot, overflow, thechill), 10-another-one (cold_base,
  glacialcore, snow_camp, storm), 12-last-rites (drift, quadfrost),
  13-topsy-turvy (datafloe, fences, snowtransit), 14-honor-guard
  (defroster, focus, stalkyard2), 15-that-time-again (snowcross, themill),
  16-the-snowman (glupshitto, latenightxmas), gamestartup (frostfire,
  snowyard, training). Pick a track that suits the map's mood and is little
  used.

### 7.1 Spawn points (at least 24)

Every Cold Ice map has 24-36 `info_player_deathmatch` (commit `406a4e2e`
raised them all to 24+). Originals have 16-20, so new ones are added.
Rules, as `New-Spawns.ps1` applies them (library: `Retex.SpawnSpace`):
- **Not stuck:** origin 40 units above the floor (as the stock spawns are).
  A 32×32×72 player hull must clear every solid brush, including `CLIP` and
  `NULL` brushes; triggers, `func_illusionary`, `func_water` and ladders
  don't count. It must also be clear 24 units to each side, so the player
  isn't wedged. Original spawns can be reported `STUCK` by a 1-unit overlap
  with a floor brush whose top is not on the grid (rimewaste: floor top
  -319, spawn hull bottom -320). Raise them a few units with an
  `-EntityEdits` row on `origin`.
- **Safe:** at least 32 units from `trigger_hurt` (void kill zones, healing
  pools), `trigger_push` (jump pads), `trigger_teleport` and `func_water`.
  Not on a pad texture, and not on a tool-textured floor (a `CLIP` top is an
  invisible ledge).
- **Reachable:** a flood fill from every item, weapon and spawn over
  hull-clear floor (steps up to 18, drops allowed) must reach it. It must
  also be within 256 units (and 96 vertically) of a pickup or spawn. Large
  outer floors (frost_party's 631k unit² deck at the world edge) are
  reachable, but nobody plays there.
- **Real floor:** the floor face is at least 9000 unit² (no crate tops),
  and at least 48 units from any pickup.
- **Spread:** picked farthest-first from all existing and already-picked
  spawns. Height differences count double, so different levels count as far
  apart.
- **Facing open space:** yaw = the direction with the most free distance at
  eye height (rays every 15°, worst of ±15° neighbours). The existing
  spawns are reviewed too; anything facing an obstruction closer than
  128 units is reported, and fixing it is the maintainer's call.

Reviewing existing spawns (all-map audit, 2026-12-27; 105 spawns in 27 maps:
4 unstuck, 72 lowered, 29 re-aimed). Read the `New-Spawns.ps1` report with
these in mind:
- The game spawns the player at the spot's origin + 1 z
  (`CBasePlayer::Spawn`), so a `STUCK` from a 1-unit floor overlap is
  harmless. Only spawns still blocked at origin + 1 are real. Fix them with
  the smallest move that clears the hull.
- The report counts water brushes (`!` textures in worldspawn) as solid, and
  hurt volumes that start off (`spawnflags` 2, the `strike_pain` kill
  volumes) as hazards. Both are false positives.
- High spawns: drop the 32x32x72 box until it rests, then set origin = rest
  + 4. Only lower drops over 28 units (the spot more than 64 above the floor):
  shorter drops are under a step. Skip a drop that lands in water or on a
  mover/breakable (`func_door`, `func_train`, `func_breakable`, ...).
- Re-aim to the open direction nearest the old yaw. Keep a yaw that faces
  the room's only exit door (comet's bathroom stall, a catacombs side room).
  15-degree smoothing misses narrow doorways, so check a 5-degree sweep when
  the best opening stays under 128.
- `RetextureLib` reads only Valve220 faces. `training.map` is Quake format:
  rewrite each face's texture fields to `[ 1 0 0 0 ] [ 0 -1 0 0 ] 0 1 1` in a
  temporary copy before running geometry tools on it.
- Reskinned maps: change spawns through the CSVs. Move with an `origin` row.
  `-EntityEdits` can't target one entity's `angles`, so re-aim with an
  `!remove` row on its unique origin plus a re-aimed copy in
  `<m>_spawns.ent`.

### 7.2 Icicles under outdoor roof edges

A small, cheap winter touch the maintainer wants on every reskin: a few
`{ICICLE1` strips hanging from outdoor roof edges and ledges next to the
sky. **Sparingly**: a handful of strips on the most visible roof edges, not
every edge. 18 Cold Ice maps have them (snow_camp 290 icicle faces,
defroster 272, frozenwarehouse 125, frostmill/chillworks/cold_base/ice_pit
about 80). None of the originals did, so they are always added by hand.

Anatomy, from the 26 strips in ice_pit (best example):
- A brush entity per strip: `func_illusionary` (or `func_wall`) with
  `rendermode 4`, `renderamt 200`, `rendercolor 0 0 0`, `renderfx 0`,
  `skin -1`, `zhlt_lightflags 0`. Not solid, no shadows, alpha-tested.
- A thin box **4 units deep and 30 tall** (`{icicle1` is 96x32 in
  halflife.wad, icicles hang down from its top row), running along the
  edge, typically 128-512 units long.
- It hangs **directly under the underside face of an overhang** (roof
  edge, eave, ledge), **flush with the overhang's outer wall face**, whose
  top is open to the sky. Top of the strip = underside height.
- `{ICICLE1` on both broad faces, U along the edge, V = `[ 0 0 -1 ]` with the
  offset chosen so the texture's top row starts at the strip top
  (`voff = ztop mod 32`), scale 1. `{INVISIBLE` (halflife.wad) on the top,
  bottom and ends.
- Humans used roof edges with 160-340 units of air below them. They skipped
  lintels just above head height and anything over the void.

Detection (`MapFile.FindLedgeEdges` in the library): a horizontal underside
face meets a vertical face of the same solid brush (worldspawn, func_detail,
func_wall) whose top is open to the sky. Each edge is sampled every 8 units
and kept where the strip volume, the air 24 units below it and the air in
front are all empty. A ray down gives the drop to the ground; a sky hit
counts as the void (floating-island rims). On snark_pit's geometry this
finds 23 of the 25 places the ice_pit author used.

Selection (`New-Icicles.ps1`): drop between 160 and 1024, duplicates on a
shared edge merged, score = run length (capped) + 200 for roof brushes
(their top face is open to the sky) − 0.25 × |drop − 256|, greedy picks at
least 512 units apart, at most 8 strips of at most 320 units, centred on the
run. Check the candidates CSV: on maps with many buildings, raise `-Max` a
little or pick by hand. Icicles are point-placed brush entities, so they
can't break the build. hlcsg/hlbsp must still pass, and in-game review
decides.

Gotchas: run it on the original map (same geometry, reproducible). Strips
can be diagonal; the generator writes exact planes for any edge direction.
`pwsh -File` can't pass arrays, so give `-AddEntities a.ent,b.ent` as one
comma-separated string (the script splits it).
## 8. frost_party reskin (v1, 2026-11-19)

Source: Xen outpost / floating islands with healing pools. Mostly Xen
organics, yellow c3a2b reactor panels, orange trrm panels and teal c1a0 lab
walls. Swaps: [`retexture/frost_party_swaps.csv`](retexture/frost_party_swaps.csv),
5918 of about 26k faces. Skybox `xen8` → `cirnightmont1`. `"wad"` key
rewritten from `pool_party.wad` to the workspace WADs.

| Group | Swaps | Rationale |
|---|---|---|
| Xen organics | `c4a1a_swmpwl`→`cir_rock11` (2126), `c4a1a_sphinc1/1b`→`snowsphinc` (fit), `c2a5mound`→`cir_snow02`, `c2a5mound2`→`cir_snow03`, `xeno_6b`→`cir_rock16` | bounce2 precedent (`snowsphinc`, `cir_rock11/15/16`, `cir_snow*`) |
| Liquid | `!fluid3`→`!cir_water01` | green slime → Cold Ice blue water (still `!` water) |
| Hot → blue | `c3a2b_reac5/reac1c/reac2e4/reac2c`, `trrm_pan5/pan2`→`cir_metal07`; `c3a2b_reac1`, `trrm_pan1`→`cir_wall19` (48-wide strips); `c3a2b_reac`→`cir_metal06`; `trrm_pan6`→`cir_pipe01`; `trrm_pan8`, `babtech_sildr2`→`cir_metal11` (fit); `trrm_pan4`→`cir_pan1` (fit) | yellow/orange panels → blue metals |
| Crates | `xcrate11b/d/e`→`cir_crate33/31/32` (fit), `xcrate12b`→`cir_crate17` (fit) | red crates → olive / wood crate sets |
| Lab re-tint | `c1a0_labw5/6/7b/7c`, `c1a1_flr1`, `c1a1_flr2c`, `c1a4_c1c`, `generic95c`, `lab1_c4d2`, `generic015n`, `crete4_flr02`, `c1a4_silo2b` → glacialcore/datafloe `cir_*` twins | same art re-tinted blue (§4) |
| Lights | `~light5f`→`~light5a`, `+0~tnnl_lgt4`→`+0~tnnl_lgt3`, `+0~generic86`→`+0~generic86b` | yellow/orange emitters → cold white-blue; `info_texlights` keys renamed in v2 so they still emit white |
| Hazard strips (v2) | `c2a3_gar3`, `c2a3_gar4` → `stripes4` | yellow/black → red/white |

Kept on purpose (conservative): neutral concretes and metals (`generic029`,
`c3a1_w5d`, `-0tnnl_w13a`, `c1a4tnnl1`, `crete4b1`, `tnnl_*`, `silo2_*`,
`c3a1_w2a/w5a`, `c3a2a_w1*`, `crete2_flr03a`), brown/beige earth tones
(`generic031`, `c1a1w1m`, `c1a1_trim2`, `c1a4i_w1a`, `con1_wall01p`,
`tnnl_w4a`, `c1a2_c1`), signs `c3a2sign*`,
chargers, the soda machine `generic88a/b`, `barrel3`, `c2a3_door`,
`~light3e` (already teal), `subway_lights`, `c1a0_labw2`, `c1a0_labw8`
(name collision), fifties consoles, grates, ladders and tool textures.
**Outstanding against the current rules:** the 20 `{ladder1` faces predate
the gray-ladder rule (§1). Add `{ladder1,{ladder2,0,ladders` to the CSV
on the next rebuild.

Validated: hlcsg/hlbsp compile, no missing textures. The brush/leaf warnings
were already in the source map. Not yet checked in game.

### Open questions (v1; see §9 for answers)

- ~~`cir_rock11` for the island undersides~~ approved.
- ~~`cir_metal07` too uniform?~~ approved.
- ~~Sky: `cirnightmont1` vs `space`~~ `cirnightmont1` approved.
- Do the pools still read as healing with blue water?
- Light colour shift: the `~light5f` areas went from teal to 200 200 255.
- Second pass: `generic031` (brown trim, 978 faces), `generic029`, `c3a1_w5d`
  and the `c3a2sign45/46` PORT signs.

## 9. Feedback log

Add one entry per test round: what looked wrong, what changed in the CSV.

Full rebuild command for frost_party (run from `workspace/`):

```powershell
git -C add-ons show 3b519bc:frost_party/maps/frost_party/frost_party.map > $env:TEMP\fp.map
pwsh .\powershell\Retexture-Map.ps1 -In $env:TEMP\fp.map -Out add-ons\frost_party\maps\frost_party\frost_party.map `
  -Swaps .\ai\retexture\frost_party_swaps.csv -SkyName cirnightmont1 `
  -Wad '\workspace\wads\coldice.wad;\workspace\wads\halflife.wad;\workspace\wads\xeno.wad;\workspace\wads\liquids.wad;\workspace\wads\decals.wad;\workspace\wads\glacialcore.wad;\workspace\wads\datafloe.wad;\workspace\wads\spacepirate.wad' `
  -FaceOverrides .\ai\retexture\frost_party_faces.csv -EntityEdits .\ai\retexture\frost_party_entities.csv `
  -AddEntities .\ai\retexture\frost_party_add.ent,.\ai\retexture\frost_party_icicles.ent,.\ai\retexture\frost_party_spawns.ent
Copy-Item add-ons\frost_party\maps\frost_party\frost_party.map maps\frost_party\ -Force
```

To regenerate the icicles (writes the `.ent` and `frost_party_icicles.csv`):

```powershell
pwsh .\powershell\New-Icicles.ps1 -In $env:TEMP\fp.map -Out .\ai\retexture\frost_party_icicles.ent
```

### Round 1 (2026-11-19)

Approved: `cir_rock11` (island rock), `cir_metal07` (reactor shell),
`cirnightmont1` sky.

Fixed in v2:
- **Yellow outdoor lamps → white.** 19 `env_sprite` glows
  (`241 165 11`/`241 176 72` → `241 241 241`), 7 `light` entities
  (`243 142 40`, `255 173 8` → `255 255 255`, brightness kept), and
  `info_texlights` keys renamed to the swapped light textures (white values
  kept). The lamp face texture `+0~tnnl_lgt3` was already white.
- **Yellow/black hazard strips → red/white:** `c2a3_gar3`, `c2a3_gar4` →
  `stripes4` (halflife.wad, 32x32). A 1:1 swap keeps about the same stripe
  density.
- **Snow pad in the room at (524,-784,-800)** (brush top that was
  `c2a5mound`) → `out_pav3` with the adjacent floor's alignment
  (`frost_party_faces.csv`).
- **Added** `env_snow` and `trigger_mp3audio` `06-serenity` (calm track for
  the "relaxing healing pools" theme, only otherwise used by coldice)
  (`frost_party_add.ent`).

Still open:
- The lamp housings are `cir_crate17` (wood), swapped from `xcrate12b`.
  A grey metal such as `cir_metal05` might suit them better.

### Round 2 (2026-11-30)

Two more indoor snow pads reported, located from screenshot entities:
- The sphincter room at (524,-784,-800): the small `c2a5mound2` mound
  (ent 535, 4 faces) → `out_pav3` with the room floor's alignment.
- The snark/barrel room (`weapon_snark` at 584,972,-824; `barrel3`
  brushes at 576-640, 896-960): 5 `c2a5mound2` func_detail bump brushes
  (17 faces) → `out_pav3` with the room floor's alignment
  (`[ 1 0 0 -19 ] [ 0 -1 0 37 ] 0 1.3 1.3`).

**Lesson:** `c2a5mound`/`c2a5mound2` are Xen flesh pads. Outdoors they
are fine as snow, but this map also places them as small floor bumps
inside rooms (func_detail brushes 1-12 units high, often next to
sphincters or items). Before shipping a Xen reskin, list every
`c2a5mound*` brush that touches an indoor floor (same Z as an
`out_pav3`/concrete floor face within ~300 units) and override it to that
floor. Finding a reported spot: match screenshot entities (weapons,
`barrel3` brushes, ladders) by origin, then list the snow faces nearby.

Possibly the same defect, not yet reported: the 15 remaining
`CIR_SNOW03` faces are at the third sphincter site (-1000..-650,
700..1000, z -832; lines ~20703, ~42114, ~43686). Check them in game.
- The yellow `c3a2sign45/46` PORT signs and the yellow block in screen 2
  are unchanged.

### Round 3 (2026-11-30): icicles

Maintainer request: a few `{ICICLE1` strips on outdoor roof edges, like
ice_pit. `New-Icicles.ps1` found 44 ledge candidates in the original
geometry. 13 were eligible: the others were over the void, below a floating
island rim (the ray down hits the skybox), or lintels with under 160 units
of air below. It placed 5 strips, 908 units in all, all under building roofs
(`frost_party_icicles.ent`, candidates in `frost_party_icicles.csv`):

| id | centre | length | drop | roof edge (orig. texture) |
|---|---|---|---|---|
| 7 | (-653,-451,-624) | 204 | 208 | `c3a2b_reac5` (now `cir_metal07`) |
| 11 | (4,-928,-384) | 180 | 224 | `crete3_ceil03c` |
| 26 | (502,1166,-466) | 132 | 174 | `crete4b1` |
| 19 | (-600,440,-464) | 148 | 503 | `c3a2b_reac5` |
| 3 | (14,618,-272) | 244 | 560 | `c3a2b_reac5` (diagonal wall) |

Compiles cleanly (icicle entities 698-702; the illegal-brush warnings are
pre-existing func_detail brushes 657, 666, 673). Not yet seen in game. Tune
with `-Exclude`/`-Pick`/`-Max`.

### Round 4 (2026-12-01): detail textures

`detailed-textures/maps/frost_party_detail.txt` follows the reskin: 43
swapped-out originals retired, 37 new textures plus `+a` frames mapped
(139 entries; `scan-gaps.ps1` → 0 gaps; every TGA verified with exact case).
Twins reuse their original's relief (`cir_c1c` → `c1a4_c1c`, `cir_pan1` →
`-0c2a4_pan1`, ...), coldice textures use their exact TGA or a checked
material. Base/detail pairs were compared side by side before reusing any
named TGA.

### Round 5 (2026-12-01): jump-pad room

Reported: the indoor room around the third sphincter / jump pad
(-800,848,-832; barrels, 9mmAR ammo, blue `cir_pipe01` border ring) was
snow inside the ring, and the snow pieces were drawn at different scales
(1.3, 1, 0.735 x 0.719, 0.531 x 0.5).
- All 17 snow faces inside the ring (`CIR_SNOW02` floor + 3 `CIR_SNOW03`
  bump brushes) → `out_pav3` with one world-projected alignment
  `[ 1 0 0 -19 ] [ 0 -1 0 37 ] 0 1.3 1.3`. The surrounding floor is
  `tnnl_flr4c`, so the pad area still reads as a distinct pavement. The same
  alignment is used by the map's original `out_pav3` floors and the other
  fixed pads, so all pads tile seamlessly.
- **Normalising mixed scales:** when one area is made of several brushes
  (bumps from different editor sessions), override every face with the same
  absolute alignment. World-projected axes (`[1 0 0] [0 -1 0]`) work on
  gently sloped bump faces too.

**Lesson: hand edits to the output map get lost on rebuild.** The
maintainer had raised the void `trigger_hurt` from `dmg 200` to `2000`
directly in the map, and the rebuild reverted it. It is now an
`-EntityEdits` row. Before overwriting a reskinned map, diff the rebuild
against the current file. Every difference that isn't the requested change
is a manual edit to move into the CSVs.

`-Check` now reports one `INDOOR-SNOW` face left (711,-272,-816, under
`silo2_w2b`); not reported in game, left as is.

### Round 6 (2026-12-01): spawns 16 → 24

Review of the 16 original spawns: none stuck, all with a floor 36-48 below,
none inside hurt/push/water volumes. Two face something fairly close
((0,1056,-792) yaw 225 at 113 units; (-685,-786,-568) yaw 15 at 175 units),
left as authored. `New-Spawns.ps1 -Target 24` added 8
(`frost_party_spawns.ent`):

| origin | yaw | open ahead | floor (orig.) | nearest pickup |
|---|---|---|---|---|
| (-480,544,-408) | 330 | 1504 | `c2a3_gar3` walkway | egon level |
| (224,384,-408) | 210 | 1700 | `c2a3_gar3` walkway | 357 / ammo |
| (-576,1120,-600) | 225 | 760 | `trrm_pan6` | batteries |
| (-704,-32,-408) | 0 | 1918 | `crete4_flr02` | satchel |
| (-1120,288,-600) | 285 | 1113 | `crete4_flr02` | satchels |
| (-96,512,-792) | 255 | 1077 | `crete4_flr02` | rpg ammo |
| (736,224,-600) | 210 | 1697 | `crete4_flr02` | crossbow ammo |
| (704,-384,-568) | 75 | 1391 | `crete2_flr03a` | tripmine |

Tuning that came out of this: candidates standing on a `CLIP` top were
rejected, and the content radius went from 384 to 256, because one pick
landed on the outer deck at the world edge. Existing map content is
byte-identical; compiles. Not yet play-tested.
## 10. Reskin queue

One entry per map: source, git ref of the original, and the checklist (§0)
items still open. Start a `## N. <map> reskin` section like §8 and a
feedback log like §9 once work begins.

### cryotamination (v1 done 2026-12-04, see §11)

Open: in-game review (§0 step 14) and the `.gbw` bot waypoints the manifest
lists (`maps\cryotamination.gbw`; recorded in game like frost_party's).

### rimewaste (v1 done 2026-12-13, see §12)

Original: disposal, pinned as add-ons `dc20233`. Open: in-game review and
the `maps\rimewaste.gbw` waypoints the manifest lists.

### brr_dm (v1 done 2026-12-31, see §13)

Original: HL25's xen_dm, a core map, pinned in hl-mods as
`c1adc79c:workspace/maps/brr_dm/xen_dm.map`. Reviewed in game (rounds
1-3); waypoints `maps/brr_dm/brr_dm.gbw` recorded by the maintainer and in
the manifest.

## 11. cryotamination reskin (v1, 2026-12-04)

Source: contamination (HL25 Anniversary DM map), committed unchanged in
the add-ons submodule as `77f5069`. Black Mesa coolant/waste plant: yellow
`trrm_pan*`/`silo2_wall2` panels, orange tunnel lamps, green radioactive
pools (`!radio`, `!watergreen` + `trigger_hurt` with radiation damage) lit
by 51 green `110 255 0` lights, dirt/asphalt yard. Every texture resolves
from the base WADs (the add-on's `contamination_dc.wad` BMPs are copies),
so no `MISSING`. Swaps:
[`retexture/cryotamination_swaps.csv`](retexture/cryotamination_swaps.csv),
6196 faces (v3). Sky `dusk` → `cirduskmont1` (the Cold Ice dusk, also used by
canyon, catacombs, frostfire). `"wad"` key keeps `cryotamination.wad` last
(v2 recolours live there).

| Group | Swaps | Rationale |
|---|---|---|
| Hot → blue | `trrm_pan6`→`cir_pipe01`, `trrm_pan5`→`cir_metal07`, `trrm_pan4`→`cir_pan1` (fit), `trrm_pan8`→`cir_metal11` (fit) | frost_party precedent (approved) |
| | `-0/-2silo2_wall2`→`babtech_wall01a` (fit), `tnnl_w12c2b`→`babtech_wall03`, `-3silo2_p2b`→`cir_metal06`, `tnnl_w14e`→`bir_bordl9`, `c3a2_tnk4c`→`c3a2a_tnk1` (fit) | chillworks / snow_camp precedents; yellow trim → the blue bordl9 trim |
| Ladders | `{ladder1`, `{ladder3a` → `{ladder2` | gray (§1) |
| Rails (v2) | `{rail1b`→`{rail1c`, `{rail1`→`{rail2`; `{rustyrail`, `{rustyrungs` → `{cir_rustyrail`, `{cir_rustyrungs` | red → the stock gray twins (same 48x32 layout, `fit=0` keeps scale and orientation); rust → gray recolours in `cryotamination.wad` |
| Yellow band (v2) | `c1a4i_w1a` → `cir_c1a4i_w1a` (820 faces) | the yellow band recoloured blue (palette edit, same 192x112 art) in `cryotamination.wad` |
| Lights | `+0~tnnl_lgt4`→`+0~tnnl_lgt3`, `+0~generic86`→`+0~light5a` | `+0~generic86b` already has a teal texlight in this map, so not that one |
| Cryo pools | `!radio`→`!cir_water01`, `!watergreen`→`!waterblue` (both same size) | green radioactive → icy blue; damage unchanged |
| Twins (§4) | `generic95c`, `c1a4_silo2b`, `c1a1dooredge`, `babtech_bordl9` → `cir_gen95c`, `cir_silo2b`, `cir_dedge`, `bir_bordl9` | same art re-tinted |
| Rock | `-0out_rk5` → `cir_rock07` (in), `cir_mount01` (wall-out), `cir_snow01` (floor-out); `c4a1a_swmpwl`→`cir_rock11` | grey rock inside, snowy rock outside |
| Snow | `out_grnd2` (out) → `cir_snow01`; `out_pave1/2`, `crete1_wall01`, `c1a3floor02` (floor-out) → `cir_snow02` | outdoor ground, with `-OutFraction 0.25` (v3) so partly overhung yard faces count; indoor floors untouched, no `INDOOR-SNOW` |

Entities ([`cryotamination_entities.csv`](retexture/cryotamination_entities.csv)):
47 orange `env_glow` `255 128 64` → `221 248 255` (the map's own cool
glow); the 51 green pool lights → `0 170 255`; sun `205 174 211 93` →
`170 255 255 110`, diffuse → `170 220 255 93`; `info_texlights` keys
renamed to the new light/water textures with white/cyan values instead of
orange/yellow-green. Added `env_snow` and `trigger_mp3audio`
`08-lamenting` (a darker track for the hazard plant, otherwise only
doublefrost). 8 icicle strips (1448 units, all under roofs) and 10 spawns
(14 → 24) from `New-Icicles.ps1`/`New-Spawns.ps1` on the original.

Kept on purpose: chargers (`+0recharge`, `rechargeedge1`), the
`c3a2sign04`/`c3a2sign29`/`c3a2sign42` hazard/LAMBDA signs (no blue
equivalent), neutral concretes and greys (`c3a1_w*`, `c1a4_silo3`,
`c1a4b_w*`, `crete4*`, `tnnl_*`), `generic031`, `con1_wall01p` (3 faces
with hazard edges), the gray rails `{rail1c`/`{rail2`, grass, grates. The
radiation `trigger_hurt` damage type (Geiger clicks) is unchanged.

Validated (v2): `-Check -AddonWad cryotamination` leaves only the kept
chargers/signs; hlcsg (`-NoWad` list, `-nowadtextures`)/hlbsp compile with
no missing textures, the three recolours embedded in the BSP, and the same
8 illegal-brush / 63 ambiguous-leaf warnings as the original. Detail file
updated (160 entries, `scan-gaps` 0). Overview from `New-Overview.ps1`
(ZOOM 1.93). The map's description `.txt` is the original text.

Rebuild (run from `workspace/`):

```powershell
git -C add-ons show 77f5069:cryotamination/maps/cryotamination/cryotamination.map > $env:TEMP\cryo.map
pwsh .\powershell\Retexture-Map.ps1 -In $env:TEMP\cryo.map -Out add-ons\cryotamination\maps\cryotamination\cryotamination.map `
  -Swaps .\ai\retexture\cryotamination_swaps.csv -SkyName cirduskmont1 -AddonWad cryotamination -OutFraction 0.25 `
  -Wad '\workspace\wads\coldice.wad;\workspace\wads\halflife.wad;\workspace\wads\xeno.wad;\workspace\wads\liquids.wad;\workspace\wads\decals.wad;\workspace\wads\glacialcore.wad;\workspace\wads\datafloe.wad;\workspace\wads\spacepirate.wad;\workspace\wads\cryotamination.wad' `
  -FaceOverrides .\ai\retexture\cryotamination_faces.csv -EntityEdits .\ai\retexture\cryotamination_entities.csv `
  -AddEntities .\ai\retexture\cryotamination_add.ent,.\ai\retexture\cryotamination_icicles.ent,.\ai\retexture\cryotamination_spawns.ent -Check
Copy-Item add-ons\cryotamination\maps\cryotamination\cryotamination.map maps\cryotamination\ -Force
pwsh .\powershell\New-Overview.ps1 -In add-ons\cryotamination\maps\cryotamination\cryotamination.map -OutDir add-ons\cryotamination\redist\overviews -AddonWad cryotamination
```

`wads\cryotamination.wad` must hold the v2 recolours first: copy
`add-ons\cryotamination\wads\cryotamination\*.bmp` to `wads\cryotamination\`
and run `Compile-Wad` (or `Build-Wads.ps1`).

### Open questions (v1)

- Pool colour: `!cir_water01`/`!waterblue` with `0 170 255` lights reads as
  "cryo coolant". The radiation damage stays; switch the hurt type to
  freeze if the theme should change gameplay too.
- `babtech_wall01a` on the silo walls (fit=1 stretches its 128x128 art to the
  old 128x208 panels).
- Signs `c3a2sign04/29/42` stay warm (maintainer, round 2).

### Feedback log

#### Round 1 (2026-12-05)

Approved: about 95% of v1. Fixed in v2:
- **Red guardrails** (reported as "red ladder types"). `{rail1b` (297
  faces) and `{rail1` (32) are bright red and `{rustyrail`/`{rustyrungs` are
  dark rust. The red pair have exact gray twins in halflife.wad: `{rail1c`
  and `{rail2` have the same 48x32 rail/post layout, and the map already
  uses both. A name-only swap keeps each face's scale and horizontal
  orientation. The rust pair have no twin, so they were recoloured gray by
  palette (neutral, lifted ×2.5 to match `{rail1c`) as `{cir_rustyrail` and
  `{cir_rustyrungs` in the add-on WAD.
- **Yellow wall band:** `c1a4i_w1a` (820 faces: horizontal strips, the
  vertical pillar notches and some floor strips; 26% warm, kept in v1).
  `c1a4i_w1b` is its red twin; blue was wanted, so the band's palette entries
  were rotated to hue 210 (warm hues ≤ 90°, saturation > 0.15) as
  `cir_c1a4i_w1a`. The concrete is untouched.
- Pipeline: `cryotamination.wad` added to the `-NoWad` compile list (§5),
  plus `-AddonWad` for `Retexture-Map.ps1` and `New-Overview.ps1`.
  Duplicates between the base WADs and the add-on WAD are no longer
  reported.

**Lesson:** read the screenshot colour, not the `HOT` threshold. A 26%
warm texture is under the 30% cut-off, but its warm part is one saturated
band that dominates the wall.

#### Round 2 (2026-12-05)

Approved: the v2 rails. The yellow LAMBDA/hazard signs stay as they are
(maintainer).

Reported: dirt (`out_grnd2`) and other ground still showed under open sky
next to snow, in the yard, between the pipes and around the central pit.
The cause was the centre-ray test. One ray from the face centre decided
the whole face, so a large ground face whose centre is under a ledge, rock
lip, roof edge or pipe stayed dirt even though most of it is open. Fixed
in v3 with `-OutFraction 0.25` (§6): 37 more faces became snow. Most are
`out_grnd2` (the 590k-unit² north-west yard, the 155k south yard,
the 95k east yard, the rock-top ledges at the map edge), plus some
`crete1_wall01`/`c1a3floor02`/`out_pave2` floors, one rock top and one
dirt slope. `-Check` still reports no `INDOOR-SNOW`.

How the threshold was chosen:
- Samples inside another brush must be ignored. Ground faces here often
  continue under walls, steps and rock masses. A ray that starts inside a
  brush passes straight through it and "sees" sky, which made hidden
  faces look 70% open.
- Passing rays through low props (anything within 72 units) was tried and
  dropped: it flipped roof-top floors under thin slabs from 0 to 100% open.
- With buried points ignored, ground under open sky measures 0.25-1.0 and
  roofed ground 0-0.2. The leftovers measure under 0.25: a few big faces
  under the north rock overhang and the indoor pavements under grates and
  silos (0.09-0.23). They stay as they are, along with the rest of the
  overhang. Splitting brushes to snow only the open part was ruled out by
  the maintainer.

#### Round 3 (2026-12-05)

Two more spots, fixed by plane in
[`cryotamination_faces.csv`](retexture/cryotamination_faces.csv) (no
`align`, so each face keeps its alignment):
- **Two dirt triangles next to the blue-edged walkway and stairs.** These
  are one `out_grnd2` triangle, (-856,-616)/(-304,-616)/(-580,-892) at
  z -64. The walkway crosses its middle, so it shows as two triangles. Only
  15% of it is open, under the 0.25 threshold, but the visible corners are
  plainly under sky → `cir_snow01`.
- **Doorway pads at x ≈ -870 (maintainer exception).** The two mirrored dirt
  pads either side of the door are mostly under the `generic015h`
  structure 184 units up (0% sky), plus a small visible corner at
  (-981,-243). They were changed to `cir_snow01` so the area matches the
  snow around it.

Locating them: the remaining dirt faces were listed with their visible
samples (points not buried in other brushes), then matched to the
screenshots by shape and neighbouring textures (`babtech_wall03` blue
edging, the stairs, the doorway rubble).

#### Round 4 (2026-12-05)

More single-face fixes in `cryotamination_faces.csv`:
- **Dirt triangle beside the blue-edged stairs:** `out_grnd2` at
  (-192..32, -592..-240, z -64). Only the corner the stairs don't cover is
  visible, and 21% of it is open → `cir_snow01`.
- **Grey tile square by the pillar:** `c1a3floor02` (-256..-192, -64..48,
  z -32), under the pipe 111 units up. It was the only non-snow floor in
  that yard → `cir_snow02`.
- **Dirt strip in the doorway room:** `out_grnd2` along the far wall (x
  -1056..-1008, z -64), under the same structure as the round 3 pads →
  `cir_snow01`.
- **East raised platform (z 32), blue border (maintainer exception):**
  inside the border, 10 `out_pave1` faces had become snow through the
  `floor-out` rule and 16 had stayed asphalt. The 10 are pinned back to
  `out_pave1` so the platform is uniform dark asphalt.

**Tooling lesson:** do the per-sample visibility count in C#. The
PowerShell version silently reported zero visible samples (fully buried)
for faces that are plainly visible. To find mixed areas, group touching
coplanar faces of one original texture and look for groups that are part
snow, part not.

#### Round 5 (2026-12-05)

Round 4 approved. Last spot: the dirt threshold under the east
"MAINTENANCE ACCESS" doorway (`c3a2sign22` at x 580). It's an
`out_grnd2` strip (520..576, -64..48, z -32) between the snow yard and the
grate floor inside → `cir_snow01` (`cryotamination_faces.csv`). The other
two maintenance doors (x -28, y ±428) have no dirt. Located by finding
the sign faces and listing the visible non-snow floors within 200 units.

## 12. rimewaste reskin (v1, 2026-12-13)

Source: disposal (HL25 Anniversary DM map), committed unchanged in the
add-ons submodule as `dc20233`. "Processing Area 3": a waste plant with a
central open-air yard (`c3a1_w3b` ground, `c1a3floor02` walkways, dry
`tnnl_swr*` trenches), four rust tanks, 23 `func_pendulum` machines, two
toxic pools (west pit, east basin: stacked green `func_water` with
`!toxicgrn`, 71 green `75 255 20` lights, 134 green glow sprites and green
purge steam) and three colour-coded wall zones. Sky `night`. Every texture
resolves from halflife.wad (plus 2 liquids.wad); the add-on's
`disposal_dc.wad` BMPs are copies. Swaps:
[`retexture/rimewaste_swaps.csv`](retexture/rimewaste_swaps.csv), 2198
faces. Sky → `cirnightmont1`.

**Zones** (found by plotting the painted textures top-down, §6), each in its
own cool colour (§1):

| Zone | Original paint | Now | How |
|---|---|---|---|
| South corridor | tan/orange lower half `c3a2a_w2a/b/c/d/e` | bright sky blue | stock twins `c3a2a_w1a/c/b/d/e` (§4) |
| Centre + west (tnnl walls) and east hall (c1a3 walls) | orange/yellow band `tnnl_w5e2/e3/f2/f3`, `c1a3_w2a/w2d` (+ red pipe `c1a3_w1a`), yellow band `c1a4i_w1a` | slate/steel blue | stock `tnnl_w5e`/`tnnl_w5f`; recolours `cir_c1a3_w2a`, `cir_c1a3_w2d`, `cir_c1a3_w1a`, `cir_c1a4i_w1s` matched to `tnnl_w5f` |
| North corridor | red band `c1a4i_w1b` | muted indigo | recolour `cir_c1a4i_w1v` |

| Group | Swaps | Rationale |
|---|---|---|
| Rust tanks | `-0/-1silo2_p2b` → `-0/-1silo2_p2` (910 faces) | stock blue-grey twin, same layout |
| Hot → blue | `tnnl_gad3` (pendulum machines, 275) and `trrm_pan6` → `cir_pipe01`; `-0out_w4`, `trrm_pan1` → `cir_wall19` (both 48x96 ribs); `c3a2b_reac5`, `trrm_pan5/3` → `cir_metal07`; `trrm_pan4` → `cir_pan1` (fit); `trrm_pan8` → `cir_metal11` (fit); `tnnl_w14g` → `bir_bordl9`; `tnnl_w12c2b` → `babtech_wall03` | frost_party/cryotamination precedents; same sizes where possible |
| Hot → white/grey | `c1a1_dr3b` → `c1a1_dr3`, `lab1_trim4` → `lab1_trim3` | stock twins |
| Beacons | `c1a3yellow` (2 `func_rotating`) → `cir_c1a3blue` | recoloured gradient; their `255 255 0` glows → `80 200 255` |
| Crates, barrels | `crate20/23` → `cir_crate17` (fit); tarp crates `crate09`/`crate09c` → `cir_crate11` (fit), `crate09b` lids → `cir_crate15` (scale 0.8) (round 3); `nwbarrel` → `cir_barrel01`, `barreltop` → `cir_barrel02` (fit) | pale wood / snowyard steel crates / precedent |
| Ladders, rails | `{ladder3b` → `{ladder2`; `{rustyrail` → `{cir_rustyrail` (copy of cryotamination's) | gray (§1) |
| Lights | `+0~generic86`, `+0~light4a` → `+0~light5a` | precedent |
| Liquids | `!toxicgrn` → `!waterblue`, `!radio` → `!cir_water01` | toxic → coolant blue; `!waterblue` glow via a second `info_texlights` (§5) |
| Twins (§4) | `c1a4_silo2b`, `ca1x2b`, `generic015n`, `c2a4x_h2e` | re-tinted |
| Snow | `c3a1_w3b` → `cir_snow01`; `c1a3floor02`, `tnnl_swr1/2` → `cir_snow02` (all `floor-out`, `-OutFraction 0.25`) | yard ground, walkways and dry trenches under the sky; no `INDOOR-SNOW` |
| Vegetation (round 7) | `{vine1`, `{grass1`, `{grass2` → `{cir_vine1`, `{cir_grass1`, `{cir_grass2` | rimed recolours: green/straw → pale icy blue-white, dark stems kept |

Entities ([`rimewaste_entities.csv`](retexture/rimewaste_entities.csv),
generated from one colour map, brightness kept): green `75 255 20` lights →
`0 170 255`, other green lights → cyan, warm/yellow lights and spots →
white or `225 240 255`; glows `251 251 90` → `221 248 255`, `251 251 193` →
`241 251 255`; green glow sprites → `0 170 255`, green steam → `170 220
255`; pool `func_water` tints → blue; orange/yellow `env_beam` arcs →
blue-white. The night sun (`135 146 239`) is already cool and was kept.
One original spawn overlapped the floor by a unit and is raised 4 units.
[`rimewaste_add.ent`](retexture/rimewaste_add.ent): `env_snow`,
`trigger_mp3audio` `01-snowflakes` (only frostmill, another plant), the
`!waterblue` texlight. 8 icicle strips (2080 units, 7 under roofs) and 12
spawns (12 → 24) from `New-Icicles.ps1`/`New-Spawns.ps1` on the original.

Kept on purpose: hazard/info signs (`c3a2sign05/24/42`, `sign3/11/37/58/65/68/79`,
`c2a5w_sign`, `c2a5g_sign1`), the 1-face gadgets `tnnl_gad4`,
`+0tnnl_gad1`, `freezer_bx7`; red/white `barrel4`, red pipes
`c1a4_fuel3`/`-Nc1a4_fuel`, colour-coded pipes `generic029/030/031`;
dark `!gwater4a` water; the rust-brown tank pads
`generic039`; roofs (not snowed, out of reach). The
pool `trigger_hurt` radiation damage is unchanged.

Validated: `-Check -AddonWad rimewaste` leaves only the kept signs/gadgets
and 4 `LIGHT-TEXTURE` findings the original has too (no emission data at
all; before round 6 `-Check` also listed the `_tex`-lit lamps here by
mistake). hlcsg (`-NoWad` list, `-nowadtextures`)/hlbsp: no missing
textures, no leak, the same 48 illegal-brush / 11 ambiguous-leaf warnings
as the original. Detail file 324 entries (after round 3), `scan-gaps` 0. Overview from
`New-Overview.ps1` (ZOOM 1.61; the west pit has no walkable floor, so it
drops out). Description `.txt` unchanged.

Rebuild (run from `workspace/`):

```powershell
git -C add-ons show dc20233:rimewaste/maps/rimewaste/rimewaste.map > $env:TEMP\rw.map
pwsh .\powershell\Retexture-Map.ps1 -In $env:TEMP\rw.map -Out add-ons\rimewaste\maps\rimewaste\rimewaste.map `
  -Swaps .\ai\retexture\rimewaste_swaps.csv -SkyName cirnightmont1 -AddonWad rimewaste -OutFraction 0.25 `
  -Wad '\workspace\wads\coldice.wad;\workspace\wads\halflife.wad;\workspace\wads\liquids.wad;\workspace\wads\decals.wad;\workspace\wads\glacialcore.wad;\workspace\wads\datafloe.wad;\workspace\wads\rimewaste.wad' `
  -EntityEdits .\ai\retexture\rimewaste_entities.csv `
  -AddEntities .\ai\retexture\rimewaste_add.ent,.\ai\retexture\rimewaste_icicles.ent,.\ai\retexture\rimewaste_spawns.ent,.\ai\retexture\rimewaste_decals.ent -Check
Copy-Item add-ons\rimewaste\maps\rimewaste\rimewaste.map maps\rimewaste\ -Force
pwsh .\powershell\New-Overview.ps1 -In add-ons\rimewaste\maps\rimewaste\rimewaste.map -OutDir add-ons\rimewaste\redist\overviews -AddonWad rimewaste
```

The committed map also has a worldspawn hand edit that `-EntityEdits` cannot
express (it can't add or drop keys): `"message" "Rimewaste"` added after
`_tb_def`, and `ammo_9mmclip`, `weapon_crowbar`, `defaultteam`, `newunit`
dropped. Re-apply it after a rebuild (the 2026-12-27 spawn audit did).

`wads\rimewaste.wad` must hold the recolours first: copy
`add-ons\rimewaste\wads\rimewaste\*cir_*.bmp` to `wads\rimewaste\` and run
`Compile-Wad` (or `Build-Wads.ps1`). Recolour commands (from `workspace/`,
`$d = 'add-ons\rimewaste\wads\rimewaste'`):

```powershell
$r = '.\powershell\Recolor-Texture.ps1'
pwsh $r -In "$d\c1a3_w2a.bmp"  -Out "$d\cir_c1a3_w2a.bmp"  -FromHue 335..50 -ToHue 196 -MinSat 0.08 -SatScale 0.6 -SatFloor 0.3 -ValScale 0.85
pwsh $r -In "$d\c1a3_w2d.bmp"  -Out "$d\cir_c1a3_w2d.bmp"  -FromHue 335..50 -ToHue 196 -MinSat 0.08 -SatScale 0.6 -SatFloor 0.3 -ValScale 0.85
pwsh $r -In "$d\c1a3_w1a.bmp"  -Out "$d\cir_c1a3_w1a.bmp"  -FromHue 335..50 -ToHue 196 -MinSat 0.08 -SatScale 0.6 -SatFloor 0.3 -ValScale 0.85
pwsh $r -In "$d\c1a4i_w1a.bmp" -Out "$d\cir_c1a4i_w1s.bmp" -FromHue 15..60  -ToHue 196 -MinSat 0.08 -SatScale 0.6 -SatFloor 0.3 -ValScale 0.85
pwsh $r -In "$d\c1a4i_w1b.bmp" -Out "$d\cir_c1a4i_w1v.bmp" -FromHue 330..20 -ToHue 252 -MinSat 0.08 -SatScale 0.75 -SatFloor 0.35 -ValScale 1.15
pwsh $r -In "$d\c1a3yellow.bmp" -Out "$d\cir_c1a3blue.bmp" -FromHue 20..70 -ToHue 200
pwsh $r -In "$d\+abuttonlite.bmp" -Out "$d\+acir_btnlite.bmp" -FromHue 80..200 -ToHue 205 -MinSat 0.05 -SatScale 0.18 -ValScale 1.15
Copy-Item -LiteralPath "$d\+0buttonlite.bmp" -Destination "$d\+0cir_btnlite.bmp"
```

### Open questions (v1)

- Zone colours: south sky blue, centre/east slate, north indigo. Is the
  slate distinct enough from the sky blue in game (same hue, less
  saturated and darker)? A teal (hue ~170) is the alternative for the
  centre.
- Toxic pools as blue coolant, radiation damage kept (as cryotamination).
- ~~`+abuttonlite` green indicators and the teal glows kept~~ cool white
  (round 2).
- Roofs (`-2silo2_cor2`, `c2a4e_w1b`, `crete3_flr04`) not snowed.
- Icicle #28 hangs under a `+0~light2a` lamp underside; #66 is short (68).

### Feedback log

#### Round 1 (2026-12-13): build

The full compile looped forever in `Compile-WPT`: `BSP_tool` stopped with
"num_entities == MAX_MAP_ENTITIES" (1031 entities, limit 1024; the original
has about 1008, and the reskin's spawns, icicles, snow, music and texlights
pushed it over). Fixed in the tool, not the map: limit raised to 4096,
`BSP_tool` rebuilt, and `Compile-WPT` bounded to 3 attempts (§5). rimewaste.wpt
now generates on the first attempt.

#### Round 2 (2026-12-13): stair lights

Approved overall at first look; improvements requested one at a time.
Reported: the small green lights on the stairs (and on panels across the
map) still read as toxic next to the blue lamps. They are `+abuttonlite`
(607 faces, the green "on" frame of the red/green button toggle; no
`lights.rad` entry, so they don't emit) plus one teal `env_glow` each
(`21 251 163`, 120 of them). Fixed:
- `+abuttonlite` → `+acir_btnlite` (`rimewaste_swaps.csv`): palette recolour
  to a faint blue-white (hue 205, saturation ×0.18, value ×1.15);
  `+0cir_btnlite` is a plain copy of the red off frame so the family is
  complete.
- The glows `21 251 163` → `225 240 255` (`rimewaste_entities.csv`).
- Detail entries renamed to the new pair (`crystallized1`); overview
  regenerated. Compile: no leak, no missing textures, warnings unchanged.

Rule added to §5 (toggle-family recolours, small indicator lights).

#### Round 3 (2026-12-13): tarp crates

Reported: the wooden crates with green tarp tops (yard and corridors)
should be snowyard's steel crates with the blue stripe. They are 29
worldspawn boxes, mostly 64x64x48 (half the height of a 64 cube), a few
128 long or 96 tall. Sides are `crate09`/`crate09c` (64x48 art, one tile
per side at scale 1, offsets on the box edges), tops `crate09b` (32x32
green tarp), some bottoms `crate09`.
- `crate09`, `crate09c` → `cir_crate11` with `fit=1`: the 80x80 steel crate
  is scaled 0.8 x 0.6 so one whole crate image (frame, panels, stripe)
  fills each 64x48 side; 96-tall boxes show two stacked, 128-long ones two
  side by side, like the original. All four sides use the striped crate
  so the band runs around the box (snowyard mixes in the plain
  `cir_crate10`).
- `crate09b` → `cir_crate15` (snowyard's plain steel lid) at scale 0.8,
  one 80x80 lid per 64x64 top.
- Verified on the output: every visible side spans exactly 80x80 texels
  starting on a tile edge; the only other spans are unseen bottoms.
- Detail: `crate09/b/c` retired, `cir_crate11` → `cir_crate16` (same panel
  layout, unanimous in 9 maps), `cir_crate15` → its own TGA.

Rule added to §3.5 (half-height crates).

#### Round 4 (2026-12-13): stencil sign

Reported: the orange "PROCESSING AREA 3" lettering on the yard building
should be white. It's not a brush texture but two `infodecal`s
(`{C2A5G`, origins (1262,856,-24) and (1278,856,-24)). A decal's tint is
its palette index 255 (`255 127 0`). Fixed in v1 (superseded by round 8,
which bakes the sign because the HLDM build has no `{CIR_C2A5G`):
- `wads/decals/{CIR_C2A5G.bmp`: copy with palette 255 → `255 255 255`
  (`Recolor-Texture.ps1 -DecalColor`), `decals.wad` rebuilt.
- `rimewaste_entities.csv`: `infodecal` `texture` `{C2A5G` → `{CIR_C2A5G`.
- The stock `{C2A5G` is unchanged (no other workspace map uses it, but
  `decals.wad` is shared by every map).

Tints of the other decals in the map (palette 255): `{RUST001-004`,
`{DING10/11` brown `116 65 34`/`110 54 26`, `{PSTRIPE4` dark red
`126 0 0`, `{MOSS001` olive, `{BLOOD6`/`{BLOODHAND2` dark red, the rest
black. Left as they are, though still warm: `{YBLOOD1-6` yellow
(`204 184 97` … `255 238 164`, 23 decals) and `{SPIT1/2` yellow-green
(`204 228 40`, 8 decals).

Lesson (§6 pitfalls): `Compile-Wad ... | select -first 1` silently skipped
the WAD build. `Select-Object -First` stops the pipeline, which ends the
function after its first output line.

#### Round 5 (2026-12-13): yellow north tunnel

Reported: a tunnel with a yellow stripe and yellow light and textures (the
north corridor, y 1232-1850, around the tarp crates and red/white
barrels). None of its textures were `HOT`: the yellow came from beige
`c2a4_h2e`/`c2a4_h2e3`/`c2a4_h2c` panels (hue 53, saturation 0.15) with a
red pipe band, the `c3a1b_w1a` yellow stripe and lit grates (saturation
0.48 on a few pixels), and pale yellow lamp art `+0~light2a` (ceiling) and
`~light3f` (floor strips), bounced around by hlrad. The point lights here
were already `225 240 255`. (v1 of this round wrongly concluded the lamps
never emitted: `-Check` didn't know about `light` + `_tex` emitters. See
round 6.)

Fixed with recolours in `rimewaste.wad` (every texture is used only in
this corridor):
- `c2a4_h2e`, `c2a4_h2e3` → `cir_c2a4_h2e`, `cir_c2a4_h2e3`: beige → cool
  grey (hue 215, saturation ×0.7), red pipe → blue (hue 212), two passes.
  The coldice twins `cir_wall12/13` were not used because they keep the
  beige.
- `c2a4_h2c` → `cir_c2a4_h2c`: beige → cool grey.
- `c3a1b_w1a` → `cir_c3a1b_w1a`: stripe and lit grates → indigo (hue 252),
  the north zone colour of `cir_c1a4i_w1v`.
- `+0~light2a`/`+a~light2a`, `~light3f` → `+0~cir_light2a`/`+a~cir_light2a`,
  `~cir_light3f`: cool white (hue 205, saturation ×0.25). Recoloured, not
  swapped to the stock blue lamps `+0~light1`/`~light3b`, whose rad
  entries would have replaced the map's own lamp values (§5).
- Detail entries renamed (same layouts); overview regenerated. Compile:
  no leak, no missing textures, warnings unchanged.

Rules added to §1 (desaturated warm, partial twins) and §5 (lamp
emission when swapping).

Recolour commands (from `workspace/`, `$d`, `$r` as above):

```powershell
foreach ($t in 'c2a4_h2e','c2a4_h2e3') {
  pwsh $r -In "$d\$t.bmp" -Out $env:TEMP\rc.bmp -FromHue 25..80 -ToHue 215 -MinSat 0.04 -SatScale 0.7 -ValScale 0.97
  pwsh $r -In $env:TEMP\rc.bmp -Out "$d\cir_$t.bmp" -FromHue 320..24 -ToHue 212 -MinSat 0.15 -SatScale 0.8 -ValScale 1.1 }
pwsh $r -In "$d\c2a4_h2c.bmp"  -Out "$d\cir_c2a4_h2c.bmp"  -FromHue 25..80 -ToHue 215 -MinSat 0.04 -SatScale 0.7 -ValScale 0.97
pwsh $r -In "$d\c3a1b_w1a.bmp" -Out "$d\cir_c3a1b_w1a.bmp" -FromHue 25..80 -ToHue 252 -MinSat 0.08 -SatScale 0.75 -SatFloor 0.35 -ValScale 1.1
foreach ($t in '+0~light2a','+a~light2a','~light3f') {
  pwsh $r -In "$d\$t.bmp" -Out "$d\$($t -replace '~','~cir_').bmp" -FromHue 30..90 -ToHue 205 -MinSat 0.05 -SatScale 0.25 -ValScale 1.05 }
```

#### Round 6 (2026-12-13): dark tunnels, lost lamp light

Reported: after round 5 the north tunnels were pitch dark, and the round 2
stair lights had lost their glow. The cause was not `lights.rad`. disposal
lights its lamp textures with 17 `light` entities carrying `"_tex"` (VHLT
converts them to `light_surface`, §5), boxed at (3000..3016, 536..664,
-280). The swaps renamed `+ABUTTONLITE`, `+0~LIGHT2A`, `~LIGHT3F`,
`+0~GENERIC86`, `+0~LIGHT4A` and `!RADIO` on the faces but not in `_tex`,
so those emitters lit nothing. An hlrad run counts 361 direct lights
without the fix and 1309 with it. `-Check` listed the lamps as
`LIGHT-TEXTURE ... will not emit`, which hid the problem (round 5
trusted it).

Fixed in the tool, not in `lights.rad` (map-local emitters keep the
original author's values and touch no other map):
- `Retexture-Map.ps1` renames `_tex` values with the swap (like
  `info_texlights` keys) and warns when two emitters end up on one name.
  `-Check` counts `_tex` emitters as emission data and reports stale ones.
- `rimewaste_entities.csv`: the stair-light emitter (`+ACIR_BTNLITE`,
  2460, the original intensity) → `225 240 255` (it had gone cyan with the
  green → cyan row). The `~CIR_LIGHT3F` emitter → `225 240 255 984`, and
  its `_texcolor 230 180 20` (yellow bounce) → `200 215 235`.
  `+0~GENERIC86` (19680) and `+0~LIGHT4A` (11808) now both name
  `+0~LIGHT5A`, so the 4A emitter gets the same `240 250 255 19680`.
  `+0~CIR_LIGHT2A` keeps `240 250 255 2164.8`.
- Remaining findings: 4 `LIGHT-TEXTURE` with no emission data at all
  (as in the original), and 4 stale `_tex` emitters for textures the
  original map never used (`+A~GENERIC86B`, `+0~C2A4_LGT1`, `+0LAB1_W7`,
  `+A~ELEV1_PAN`).
- frost_party had one such emitter (`_tex ~LIGHT5F`, swapped to `~light5a`
  in v1). Its approved lighting comes from `info_texlights`, so
  `frost_party_entities.csv` pins the `_tex` unchanged. frost_party and
  cryotamination still rebuild byte-identical.

#### Round 7 (2026-12-13): rimed vegetation

Reported: green vines and grass tufts around the yard should be frozen,
rimed plants, after the map's name. They are masked `func_illusionary`
sprites-on-brushes: `{vine1` (24 faces, hanging vines), `{grass2` (96)
and `{grass1` (9) (tufts). No Cold Ice WAD has frozen grass or vines
(`{cir_tree*` are whole trees), so they are recolours in `rimewaste.wad`:
- `{cir_vine1`, `{cir_grass1`, `{cir_grass2`: every coloured palette entry
  (hue 300..190, wrapping through red so `{grass1`'s brown blades turn too,
  but leaving out the blue mask hues) → hue 200, saturation ×0.3, value
  ×1.6. Dark stems stay blue-grey, leaf and blade edges go near white, so
  the plant keeps its depth and looks frosted rather than painted white
  (a ×2.1 trial washed out). Palette index 255 (the `0 0 255` mask) is
  untouched.
- Detail entries renamed (same layouts: `{cir_grass2` keeps `{GRASS2`, the
  others `rockout`). Compile: no leak, no missing textures, warnings
  unchanged.

Rule added to §1 (vegetation).

```powershell
foreach ($t in 'vine1','grass1','grass2') {
  pwsh $r -In "$d\{$t.bmp" -Out "$d\{cir_$t.bmp" -FromHue 300..190 -ToHue 200 -MinSat 0.05 -SatScale 0.3 -ValScale 1.6 }
```

#### Round 8 (2026-12-14): decal missing in HLDM

Reported: the `-NoWad` CI build (`maps.yml`, packaged for HLDM in
`valve/`) gives a missing decal `{CIR_C2A5G`. Decals are not BSP
textures: the engine looks `infodecal` names up in the game folder's
`decals.wad` at load, so `-nowadtextures` can't embed them. Cold Ice
ships its own `decals.wad`; HLDM's stock one doesn't have the recoloured
copy. Fixed by baking the sign (maintainer's choice over reverting to the
orange stock decal):
- `powershell/New-DecalOverlay.ps1` (new): `{C2A5G` (240x48; pixel =
  opacity) → masked `{cir_procarea3` in `rimewaste.wad`, solid where
  opacity ≥ 96, colour `235 240 245` (×0.8-1.0 shading), mask index 255.
  It writes `rimewaste_decals.ent` with 3 `func_illusionary` plates
  (rendermode 4, `NULL` on the back and sides, 0.5-1 unit off the wall):
  one on the flat x = 1264 wall (texture s 144-240, "AREA 3") and two
  on the diagonal wall's two faces (s 0-144, "PROCESSING"), each with the
  wall face's own axes, so the text runs on round the corner as the
  decal did.
- `Retexture-Map.ps1` `-EntityEdits` gained `newkey` `!remove` (deletes the
  matching entity). `rimewaste_entities.csv` removes both `{C2A5G`
  infodecals.
- `wads/decals/{CIR_C2A5G.bmp` deleted, `decals.wad` back to stock content.
  The BSP's remaining infodecals are all stock Valve names; the overlay
  texture is embedded in the BSP. Detail: `{cir_procarea3` →
  `wall_generic`. Compile: no leak, no missing textures, warnings
  unchanged.

Rule replaced in §5 (decals can't be baked; never ship a custom decal).

```powershell
pwsh .\powershell\New-DecalOverlay.ps1 -In $env:TEMP\rw.map -Decal '{C2A5G' -DecalBmp 'wads\decals\{C2A5G.bmp' `
  -Texture '{cir_procarea3' -TextureOut 'add-ons\rimewaste\wads\rimewaste\{cir_procarea3.bmp' -Color '235 240 245' `
  -Out .\ai\retexture\rimewaste_decals.ent
```

## 13. brr_dm reskin (v1, 2026-12-31)

Source: xen_dm, the Xen deathmatch map of HL25 (Half-Life 25th Anniversary),
renamed to brr_dm. The first **core** map done with this procedure: it lives
in `workspace/maps/brr_dm/` (committed in hl-mods, not the `add-ons`
submodule), because the maintainer judged the very old, already released map
not sensitive. Pinned unchanged as `c1adc79c:workspace/maps/brr_dm/xen_dm.map`;
a rename-only commit moved it to `brr_dm.map` and the reskin commit rewrote
it (`git log --follow` reaches the
original). The loose `xen_dm.map` and `xen_dm.wad` stay in the folder
untracked, for reference only.

Rebuild (from `workspace/`):

```powershell
git show c1adc79c:workspace/maps/brr_dm/xen_dm.map > $env:TEMP\brr_dm_orig.map
pwsh .\powershell\Retexture-Map.ps1 -In $env:TEMP\brr_dm_orig.map -Out maps\brr_dm\brr_dm.map `
  -Swaps .\ai\retexture\brr_dm_swaps.csv -SkyName cirnightmont1 `
  -Wad 'coldice.wad;spacepirate.wad;halflife.wad;xeno.wad;brr_dm.wad' -OutFraction 0.25 `
  -FaceOverrides .\ai\retexture\brr_dm_faces.csv -EntityEdits .\ai\retexture\brr_dm_entities.csv `
  -AddEntities .\ai\retexture\brr_dm_add.ent,.\ai\retexture\brr_dm_icicles.ent,.\ai\retexture\brr_dm_spawns.ent -WaterEntities -Check
```

- **Map WAD.** The map's `"wad"` key named `xen_dm_dc.wad`; the folder held
  `xen_dm.wad` (19 textures). `Expand-Wad.ps1 -List` showed every one already
  in `xeno.wad`/`halflife.wad` (pixels byte-identical) except tool textures,
  so nothing was unpacked from it. `wads/brr_dm/` holds only the reskin's
  four palette recolours, built into `brr_dm.wad` (`Build-Wads.ps1`) and
  wired like `storm.wad` (§5):
  `cir_tech_sup1` (orange-ringed strut → steel blue, hue 330..45 → 205,
  sat ×0.6), `cir_tech_lite1` (yellow lamp, 69% hot → cool white, 15..75
  → 200, sat ×0.25), `cir_water3` (green heal pool → icy cyan, 110..200 →
  200, sat ×0.75), `{cir_xeno_6` (tan root mesh → rimed, vegetation rule
  §1: 0..100 → 200, sat ×0.3, value ×1.35; mask kept).
- **Look: bounce2** (maintainer's pick: outdoors, mountains). Xen root walls
  `xeno_6b` → `cir_mount01` on every wall (scale 2; round 1) and
  `cir_rock11` on ceilings/undersides (1.3); `xeno_6aw1` → `cir_mount01`;
  flesh ground `xeno_6flr2`/`xeno_6flr` → `cir_snow02` open to the sky,
  `cir_rocks12` under cover, `cir_mount01` on `xeno_6flr2` walls,
  `cir_rock11` on its ceilings; sphincters
  `c4a1a_sphinc1c` → `snowsphinc` (`fit=1`, 232 faces: pads, pod doors and
  wall irises); the brown fluid sea `!fluid1a` → `!waterblue`, moved into a `func_water`
  (`-WaterEntities`, round 1). Kept:
  `-0xeno_4wa` (small dark-blue random tiles), `sky`. The originals were
  mostly at scale 2; the targets use their `target_scales.csv` values.
- **Entities:** sun `162 240 208 190` → `170 255 255 200`; the jump pods'
  4 `env_sprite` flares (`255 248 108`) → `225 240 255` and 8 `env_beam`s
  (`244 157 70` → `120 200 255`, `245 250 61` → `225 240 255`). The blue
  heal-pool lights (`32 66 181`) stay. `tech_lite1`'s `info_texlights` key
  is renamed by the script. Music `04-gifts` (only canyon used it).
- **-Check gap fixed:** `WARM` did not look at `env_beam`/`env_laser`
  `rendercolor`, so the orange pod beams were missed; it does now.
- **Spawns:** 6 → 24 (`New-Spawns.ps1 -Target 24`, 18 added). The original
  spawn at `176 -2624 -1124` floats 92 units above the floor (it sits over
  the `info_player_start`); left as is.
- **Icicles:** 7 strips under the cave-mouth roofs (`New-Icicles.ps1`
  defaults).
- **Compile:** hlcsg/hlbsp with both wad lists: no missing textures, no
  leak, only the original's `Illegal Brush ... Entity 0, Brush 93`. Full
  compile: 793 KB with external WADs, 1.2 MB with `-NoWad`.
- **Detail:** `brr_dm_detail.txt` (16 entries): exact `cir_rock11`,
  `cir_snow02`, `snowsphinc`, `SKY`; `!WATERBLUE` on both liquids;
  `crystallized1` on the lamp; `rockout` on mountain rock, rock floor,
  root mesh and the `-Nxeno_4wa` tiles; `dt_metal1` on the strut and
  `{invisible`; `snow2` on `{icicle1`.
- **Overview:** `New-Overview.ps1` → `redist/overviews/brr_dm.*` (core maps
  keep overviews in `redist/`, tracked): ZOOM 1.5, ORIGIN -184 -960 -800,
  HEIGHT -1824.

### Open questions (v1)

- In-game review of the whole look, especially `snowsphinc` on the wall
  irises and pod doors, and `cir_rocks12` on covered floors.
- The 10,000-damage `trigger_hurt` and the lake depth were not changed;
  check that falling into the lake still plays as in xen_dm.
- ~~`maps\brr_dm.gbw` (bot waypoints)~~ done: recorded in game by the
  maintainer (158 waypoints), committed as `maps/brr_dm/brr_dm.gbw` and
  listed in `workspace/manifest`.

### Feedback log

#### Round 1 (2026-12-31)

1. **Console spam "Rain error: water is not func_water entity".** The lake
   (`!fluid1a` → `!waterblue`) was 45 worldspawn brushes, top z -1792, so the
   weather code found no water entity. `Retexture-Map.ps1` gained
   `-WaterEntities` (moves them into one `func_water`, `skin -3`, opaque, no
   waves) and the `-Check` finding `WORLD-WATER`; the heal pool already was a
   `func_water`. Skill and §5 now require liquids as `func_water`.
2. **Central shaft partly brown.** Its sides were `xeno_6b` walls under the
   rock overhangs, so the vertical sky ray classed them `in` and they took
   `cir_rock11`. The `xeno_6b` rule is now `wall` (any exposure) →
   `cir_mount01`, plus a new `xeno_6flr2` `wall` row; `cir_rock11` stays on
   ceilings/undersides only (`xeno_6b` 355 mount / 48 rock, `xeno_6flr2` 29
   mount / 106 rock). `-Check` clean; both compiles clean (793 KB / 1.2 MB).

#### Round 2 (2026-12-31)

1. **Worldspawn header.** House rule: every reskin's worldspawn carries
   `"message" "<m>"` and `"MaxRange" "8192"`. `Retexture-Map.ps1` now writes
   both on every `-Out` (`-Message`/`-MaxRange` override) and `-Check`
   reports `WORLDSPAWN`; brr_dm gained `"message" "brr_dm"` and `"MaxRange" "8192"`.

#### Round 3 (2026-12-31)

Two style calls from screenshots (taken in noclip, issue under the
crosshair), both snow/rock seams on one platform (§5 "A platform reads as
one surface"). `ai/retexture/brr_dm_faces.csv` (new) turns these
`cir_rocks12` floors into `cir_snow02`:

1. **-1504 ledge round the shaft's foot:** grey from the seam with the south
   snow to the ledge's end at the level border: faces at map lines 976, 590,
   823, 816, 1674, 1916, 1866, 805 and the floor under the -832 platform
   (215).
2. **-832 platform:** the grey wedge between the snow ring pieces is the
   visible tip of one face (583) that also floors the small room around
   the central pod; the whole face is snow now. `-Check` reports it as
   `INDOOR-SNOW` (kept on purpose).

Locating the faces: the HUD compass and the "Found:" entity line did not
match the view; a z-buffered render of the map from candidate cameras
(texture classes as flat colours), scored against the screenshot's snow,
water and pod pixels, found both cameras.
