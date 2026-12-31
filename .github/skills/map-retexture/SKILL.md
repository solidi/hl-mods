---
name: map-retexture
description: >-
  Give a Valve-style HLDM map its Cold Ice winter reskin (textures, ladders,
  sky, lights, snow, music, icicles, 24+ spawns, detail textures, overview,
  map rename, map WAD unpacking, core or add-on build registration),
  or apply in-game review feedback to an existing reskin.
---

# Map retexture ("Cold Ice reskin") skill

The step-by-step procedure for reskinning a map. The reasons, evidence, tool
switches and per-map history live in
[workspace/ai/map_retexture.md](../../../workspace/ai/map_retexture.md) (called
"the reference", sections given as §n). Read a section only when a step needs
a decision. frost_party (§8, §9) and cryotamination (§11) are the worked
examples: copy their `ai/retexture/<m>_*` file sets. rimewaste (§12) is the
example for colour-coded zones, stock colour twins and add-on recolours.
brr_dm (§13) is the example for a core map that is renamed and came with
its own loose WAD.

## When to use

- "Reskin / Cold Ice <map>", "make <map> wintery", a new add-on map.
- In-game review feedback on a reskinned map (Procedure B).
- Not for: building new geometry, or detail-texture-only work (use the
  `detail-textures` skill).

## Ground rules

- **Never hand-edit the output map.** Every change goes into a CSV or `.ent`
  under `workspace/ai/retexture/` and the map is regenerated from the pinned
  original with `Retexture-Map.ps1`. Before a rebuild, diff the current map
  against a fresh rebuild; any other difference is a hand edit to move into
  the CSVs first (§2 step 13).
- Paths are relative to `workspace/`. `add-ons/<m>` and `detailed-textures`
  are git submodules: commit there, then bump the pointer in `hl-mods`.
- **Two homes for a map; ask which one when it is not stated.** An
  *add-on* map lives in the private `add-ons` submodule
  (`add-ons/<m>/maps/<m>/<m>.map`, its WAD BMPs in `add-ons/<m>/wads/<m>/`,
  overview in `add-ons/<m>/redist/overviews/`); `maps/<m>/` and `wads/<m>/`
  are gitignored copies that `add-ons/Copy-Addons.ps1` makes. A *core* map
  (old or already-public maps such as HL25's, the maintainer's call) lives
  in hl-mods itself: `maps/<m>/<m>.map`, `wads/<m>/*.bmp`,
  `redist/overviews/<m>.*`, all committed (brr_dm, §13).
- **The new name is given by the maintainer.** The original usually keeps
  its own name (`xen_dm.map` in `maps/brr_dm/`); every output, script entry
  and file uses the new name `<m>`.
- Style (§1): natural earth tones (`coldice.wad`); yellow/orange becomes
  blue, white or red; yellow lights become white; hazard stripes become
  red/white (`stripes4`/`stripes5`). Keep neutral greys, trims, signage, tool
  textures and functional art unless they are hot. Check textures by their
  pixels (`-Check` `HOT`, contact sheets), not by their names.
- Colour-coded zones (painted bands or panels that tell players where they
  are) keep distinct cool colours, one target colour per source colour, in
  the original's light/dark order (§1; rimewaste: sky blue / slate /
  indigo). Plot the painted textures top-down to find the zones (§6).
- Every pwsh call is a fresh process; `pwsh -File` cannot pass arrays, so
  give `-AddEntities a.ent,b.ent` as one comma-separated string.

## Procedure A: new reskin (`<m>` = map name)

Each step has a "done when" taken from the §0 checklist.

0. **Name and register the map** (before any texture work, so every build
   path already knows `<m>`). Find an existing map of the same kind in each
   file and add `<m>` next to it (storm/brr_dm for core, rimewaste for
   add-on).
   - **Core** (`maps/<m>/`):
     - `Build-Maps.ps1`: a `Compile-Map ... "<m>"` line with the core maps
       (before `# Add-ons`).
     - `.github/workflows/maps.yml`: `map:` matrix of `compile_maps`.
     - `.github/workflows/package.yml`: `map:` matrix of the core
       `compile_maps` job and an `Expand-Archive ...\<m>\<m>.zip` line in
       "Combine Maps".
     - `workspace/manifest`: `maps\<m>.bsp`, `.res`, `.txt` (with the
       core maps' `.bsp` block), `maps\<m>_detail.txt`,
       `overviews\<m>.bmp/.txt`; `maps\<m>.gbw` only once the waypoints
       exist. The `manifest_<xx>` overlays list no maps.
     - `redist/mapcycle.txt`: `<m> \size\<small|medium|large|mega>`,
       alphabetical.
     - `redist/readme.txt`: a "New Maps" bullet in the current features
       block (`"<m>" - a cool reskin of HL25's <orig> by <author>`).
     - With a map WAD (step 0a): a `Compile-Wad` line in `Build-Wads.ps1`,
       `wads\<m>.wad` in **both** `Select-Wad-List` lists of
       `powershell/Compile-Map.psm1` and `"<m>"` in
       `Retex.Wads.CompileOrder` (`powershell/Retexture/RetextureLib.cs`),
       each after `storm`; `<m>.wad` in `manifest` (after `storm.wad`);
       `*/redist/<m>.wad` and `*/wads/<m>.wad` in `.gitignore`.
     - Nothing else: `Copy-To-Redist.ps1` ships every `_detail.txt`, and
       `Package-Map` / `Get-MapBuildKey` work from the folder.
   - **Add-on** (`add-ons/<m>/`), everything above except the core
     matrices, plus:
     - the `addons` array in every `Config.ps1` line the workflows write
       (`maps.yml` x2, `package.yml` x3, `add_ons_pack.yml` x3), the
       "Restore Add-on Redist Assets" `if:` in `maps.yml`, the add-on
       `map:` matrices (`package.yml`, `add_ons_pack.yml`) and the
       `Expand-Archive` lines (`package.yml` "Combine Maps",
       `add_ons_pack.yml`);
     - `Build-Maps.ps1` under `# Add-ons`; the add-on WAD only in the
       `-NoWad` list of `Compile-Map.psm1` (not in `CompileOrder`; use
       `-AddonWad <m>`), and a `Remove-Item $redistDir\<m>.wad` line in
       `Build-Release.ps1` (add-on WADs are embedded, never shipped);
     - `.gitignore`: `*/maps/<m>/`, `*/wads/<m>/`,
       `*/redist/overviews/<m>.*`, `*/redist/<m>.wad`, `*/wads/<m>.wad`;
     - the **uncommitted** local configs `steam.ps1` and
       `steam_dedicated.ps1` (gitignored): add `<m>` to their `addons`
       array so `Copy-Addons.ps1` unpacks it locally. Tell the maintainer,
       since the change is not in git.
   Done when: every list above names `<m>` and the workflows still parse.
0a. **Map WAD.** A map that came with a loose WAD beside it
   (`maps/<m>/<orig>.wad`) has its textures unrolled into BMPs:
   `pwsh .\powershell\Expand-Wad.ps1 -Wad maps\<m>\<orig>.wad -UsedBy
   maps\<m>\<orig>.map -SkipBase -List` first, then with `-OutDir
   wads\<m>` (core) or `-OutDir add-ons\<m>\wads\<m>` (add-on; the
   add-on build copies those BMPs to `wads/<m>/`). `-SkipBase` keeps only
   textures no base WAD has: a stock name in the map WAD would shadow the
   stock texture for every map (§5). The reskin's recolours (step 3) go in
   the same folder, and the WAD is named `<m>.wad` after the new map name,
   never after the original. Build it with `Compile-Wad` (or
   `Build-Wads.ps1`). If nothing is left (all stock, no recolours), ship
   no WAD and drop the step 0 WAD lines. Never commit the original loose
   WAD. Done when: `Expand-Wad.ps1 -Wad wads\<m>.wad -List` shows only
   `cir_*` recolours and textures no base WAD has.
1. **Pin the original.** Note its git ref (§10), its `"wad"` and `"skyname"`
   keys. Core map: commit the original `.map` alone, unchanged, under its
   own name (`maps/<m>/<orig>.map`) as the first commit of the branch; that
   commit is the ref. A second commit only `git mv`s it, unchanged, to
   `maps/<m>/<m>.map`; the reskin commit then writes the output there. Keep
   the rename separate: a reskin changes too many bytes for git to see a
   rename (brr_dm: under 50% similar), and `git log --follow` would stop.
   Put an untracked copy of the original back in the folder for reference
   (it never goes back under git). Add-on: if the
   original is not committed in `add-ons` yet, ask the maintainer to commit
   it unchanged first. Base-WAD swaps are preferred; a recolour that no base
   WAD has goes into the map WAD (step 0a, §5). Done when: the ref is
   recorded.
2. **Inventory.** `pwsh .\powershell\Retexture-Map.ps1 -In <orig> -Check`
   and a texture list by face count; look at the hot ones (contact sheet,
   §6).
3. **Swaps** → `ai/retexture/<m>_swaps.csv` (`old,new,fit,group`, optional
   `surface`, `scale`), in this order of preference:
   - re-tinted twins (§4: same art, blue), including the stock halflife.wad
     colour twins: check the hot texture's own family first (`tnnl_w5e3` →
     `tnnl_w5e`, `c3a2a_w2a` → `c3a2a_w1a`, `-0silo2_p2b` → `-0silo2_p2`),
   - [`swap_candidates.csv`](../../../workspace/ai/retexture/swap_candidates.csv)
     / `seed_swaps.csv` as a menu, not an answer (§3.2), and the family
     moves of §3.3,
   - when nothing fits, a palette recolour into the map WAD (step 0a) with
     `powershell/Recolor-Texture.ps1` (§5, §6), matched to the stock twin
     it sits beside (`-Measure`),
   - `surface` rules when one texture must go two ways (outdoor ground →
     snow, indoor floor → pavement); on outdoor rock maps give mountain
     walls a plain `wall` row, not `wall-out`: a cliff side under an overhang
     classes "in" and turns patchy (brr_dm's shaft, §5). Keep the indoor
     rock for ceilings only,
   - ground with sky straight above becomes snow even when partly
     overhung; never split brushes for it, and always run with
     `-OutFraction 0.25`,
   - `scale` from `target_scales.csv` (`cir_wall06`, `cir_mount01` at 2),
   - ladders gray: `{ladder1,{ladder2,0,ladders`, same for `{ladder3a` and
     `{ladder3b`; `{ladder1b` → `{ladder2b`,
   - keep the `!`/`{`/`+`/`~` prefix class; swap `+0`/`+a` families only to
     families with the same frames (or recolour the shown frame and copy
     the other under the new family name, §5); avoid names duplicated across WADs
     (first WAD in `Compile-Map.psm1` order wins, §5),
   - small green/yellow indicator lights (`+abuttonlite`) are hot too:
     cool white, with their `env_glow` sprites (§5),
   - crates → snowyard steel crates (`cir_crate11` striped sides with
     `fit=1`, `cir_crate15` lids); `fit=1` fits a whole crate image to
     each original tile, including half-height ones (§3.5),
   - green vegetation (`{vine1`, `{grass1`, `{grass2`, ...) → rimed
     recolours in the map WAD (§1),
   - Xen maps: list every `c2a5mound*`/flesh brush on an indoor floor now.

   Done when: `-Check` shows no `MISSING` and no `HOT` you did not decide
   to keep, and screenshots or a warm-hue list show no large beige or
   pale-yellow areas (`HOT` misses desaturated warm paint and lamp art,
   which bounce light makes look yellow, §1). Lamps without a rad entry
   are recoloured, not swapped to emitting stock lamps (§5). List every
   `light` entity with `"_tex"`: those textures emit even without a rad
   entry.
4. **Entities** → `-SkyName cirdaymont1|cirnightmont1`,
   `ai/retexture/<m>_entities.csv` (warm `light`/`light_spot`/
   `light_environment` `_light` and `env_sprite`/`env_glow` `rendercolor` → white/cyan,
   §3.6; a glow follows the texture it sits on; a warm `infodecal`
   (stencil sign) is baked with `New-DecalOverlay.ps1` and removed with
   an `!remove` row, never replaced by a custom decal, because HLDM builds
   only have stock `decals.wad`, §5), `ai/retexture/<m>_add.ent` with one `env_snow` and one
   `trigger_mp3audio` (`"message" "media/NN-name.mp3"`, `"spawnflags" "1"`;
   pick a little-used track from §7). Light textures emit what
   `maps/lights.rad`, `info_texlights` or a `light` entity with `"_tex"`
   (VHLT texture emitter, §5) say; the script renames `info_texlights`
   keys and `_tex` values itself. Recolour each emitter's `_light` and
   `_texcolor` together with its texture. A glowing liquid (`!toxicgrn`) swapped to
   one without a rad entry needs a second `info_texlights` entity in
   `<m>_add.ent` (§5). Generate the colour rows from one colour map so
   every exact value (`"75 255 20 88.56"`, ...) is covered. **Liquids must
   be `func_water` entities:** water left as worldspawn brushes makes the
   client weather code spam "Rain error: water is not func_water entity"
   (§5). `-Check` reports them as `WORLD-WATER`; add `-WaterEntities` to the
   rebuild (step 8) to move them into `func_water`s. A brush mixing liquid
   and solid faces (`WORLD-WATER-MIXED`) is skipped: give its faces one
   kind with `-FaceOverrides` first. **Worldspawn always
   carries `"message" "<m>"` (the new map name) and `"MaxRange" "8192"`:**
   `Retexture-Map.ps1` sets both on every `-Out` (name from the output file,
   `-Message`/`-MaxRange` to override); never hand-edit them in.
   Done when: `-Check` shows no `WORLDSPAWN`, `WORLD-WATER`, `SKY`, `WARM`,
   `NO-WEATHER`, `NO-MUSIC`, stale `TEXLIGHTS`, and no `LIGHT-TEXTURE` the
   swaps introduced (ones the original has too are listed in the doc).
5. **Single-face fixes** → `ai/retexture/<m>_faces.csv`
   (`plane,texture,align`) for `INDOOR-SNOW`, odd scales and one-off style
   calls. One platform reads as one surface: a covered rock floor that is
   coplanar with snow and shares an edge with it gets the snow too, so no
   hard snow/rock seam runs across a ledge (§5; brr_dm round 3). Keep the
   rock where a wall or step separates it. Done when: no
   `INDOOR-SNOW` you did not decide to keep, and no seam like that left.
6. **Icicles** (§7.2): `pwsh .\powershell\New-Icicles.ps1 -In <orig> -Out
   .\ai\retexture\<m>_icicles.ent`, review `<m>_icicles.csv`, adjust with
   `-Pick`/`-Exclude`. Sparingly: 4-8 strips. Done when: no `NO-ICICLES`.
7. **Spawns** (after every geometry decision, §7.1):
   `pwsh .\powershell\New-Spawns.ps1 -In <orig> -Out
   .\ai\retexture\<m>_spawns.ent -Target 24`, review its report of existing
   spawns (stuck, no floor, hazards, facing a wall). An original spawn
   `STUCK` by a unit or two in a floor gets an `origin` row in
   `<m>_entities.csv`. Done when: no `SPAWNS`.
8. **Rebuild** (template from §2 step 1; append `-WaterEntities` when the
   original has world water, step 4). Add-on:
   ```powershell
   git -C add-ons show <ref>:<m>/maps/<m>/<m>.map > $env:TEMP\<m>.map
   pwsh .\powershell\Retexture-Map.ps1 -In $env:TEMP\<m>.map -Out add-ons\<m>\maps\<m>\<m>.map `
     -Swaps .\ai\retexture\<m>_swaps.csv -SkyName <sky> -Wad '<base WADs used>' -OutFraction 0.25 `
     -FaceOverrides .\ai\retexture\<m>_faces.csv -EntityEdits .\ai\retexture\<m>_entities.csv `
     -AddEntities .\ai\retexture\<m>_add.ent,.\ai\retexture\<m>_icicles.ent,.\ai\retexture\<m>_spawns.ent -Check
   Copy-Item add-ons\<m>\maps\<m>\<m>.map maps\<m>\ -Force
   ```
   Core: `git show <ref>:workspace/maps/<m>/<orig>.map > $env:TEMP\<m>.map`
   and `-Out maps\<m>\<m>.map` (no copy step; §13 has brr_dm's command).
   Leave out switches whose files do not exist. Read the per-rule hit
   counts: a rule that matched nothing is a typo or a stale row.
9. **Compile test** (§6): `Select-Wad-List` (`Compile-Map.psm1`) →
   `wads.cfg`, then `hlcsg -high -wadcfgfile wads.cfg -wadconfig all` and
   `hlbsp` (add-on WAD: the `-NoWad` list and `-nowadtextures`; core map
   WAD: both lists, since the core build uses the external WADs and the
   HLDM release embeds them). Compile
   the original the same way for its baseline warnings. A LEAK that names
   an added entity (spawn, snow, music) means that entity is outside the
   world: fix the pick, not the map. A full `Compile-Map` deletes every
   file in `maps/<m>/` except `.map/.wpt/.gbw/.txt`, the loose original WAD
   included: run it on a copy until that WAD is unpacked. Done when: the
   logs show no missing textures, no leak, and no warnings the original
   does not have.
10. **Detail textures:** run the `detail-textures` skill, "after a reskin"
    path. Done when: every TGA exists (exact case) and `scan-gaps` reports 0.
11. **Overview:** `pwsh .\powershell\New-Overview.ps1 -In
    add-ons\<m>\maps\<m>\<m>.map -OutDir add-ons\<m>\redist\overviews`
    (core: `-In maps\<m>\<m>.map -OutDir redist\overviews`), after the
    last geometry/texture change; `-AddonWad <m>` for an add-on WAD.
    The game manual shows this picture on the map's page: the build embeds
    `workspace/redist/overviews/<m>.bmp`, or for an add-on whose copy is not
    there (gitignored, so absent in CI) `add-ons/<m>/redist/overviews/<m>.bmp`
    straight from the submodule, so a regenerated overview
    reaches the manual at the next `Build-Manual`; keep it 8-bit and
    uncompressed (a build warning otherwise).
    Done when: `<m>.bmp` (1024x768, 8-bit) and `<m>.txt` exist; check it in
    game.
12. **Description:** `maps/<m>/<m>.txt` (core) or
    `add-ons/<m>/maps/<m>/<m>.txt`; the manifest needs it. A new map gets
    the short form (`<m>`, blank line, `<orig> reskin by <author>`); ask
    the maintainer before rewording an existing one.
13. **Build registration:** check that step 0's lists are complete now that
    every file exists (`Test-Manifest` fails on a mismatch in either
    direction).
14. **Document** in the reference: a "<m> reskin (v1, <date>)" section (what
    was swapped and why, open questions), its row in the §10 queue, and any
    new rule or pitfall in §1/§5/§6. Update the game manual (`maps.json`:
    `map-<m>` page with `"overview": "<m>"` (shows the step 11 picture above
    its facts table), `maps-list` row and its entry, History bullet, the
    per-map tables of `map-pickups`, `map-environment`, `map-files`; the
    `start-whats-new-vXY` page for the readme bullet; every quoted map count
    and mapcycle count across the parts and `manual/README.md`), then
    `Build-Manual`. Then commit (core: the reskin commit after the pin and
    rename commits of step 1; never push) and hand off for in-game review with a
    list of the decisions the maintainer should look at.

## Procedure B: review feedback on an existing reskin

1. Add the round to the map's feedback log (§9 for frost_party, the map's
   own section otherwise): date, what was reported, where.
2. Find the spot: match visible entities (weapons, items, ladders) by
   origin, then list nearby faces with the library (§6, "Finding a reported
   spot"). Screenshots are often taken in noclip with the issue under the
   crosshair; the HUD compass and "Found:" line are not reliable for
   position. Rendering the map from candidate cameras (flat texture
   colours, depth buffer) and comparing with the screenshot finds the face
   under the crosshair (brr_dm round 3).
3. Fix it in the CSVs / `.ent` files, never in the output map. Turn a
   general lesson into a rule in §1/§2/§5 so the next map gets it.
4. Rebuild (A8), compile-test (A9), and redo the later steps the change
   touches: spawns after geometry, detail textures after texture swaps,
   overview after either.

## Done when

- [ ] Step 0 registration (core or add-on list, including the uncommitted
      steam configs for an add-on) names `<m>` everywhere.
- [ ] Map WAD (if any) named `<m>.wad`, holds only non-stock textures and
      recolours; the loose original WAD is not committed.
- [ ] Core map: the original `.map` is pinned in its own commit and renamed
      to `<m>.map` in a rename-only commit before the reskin commit; the
      loose copy is untracked.
- [ ] Output map regenerates from the pinned original with the CSVs alone.
- [ ] `-Check` clean except findings deliberately kept (listed in the doc).
- [ ] hlcsg/hlbsp logs show no missing textures.
- [ ] 24+ spawns, 4-8 icicle strips, snow, music, Cold Ice sky.
- [ ] Worldspawn has `"message" "<m>"` and `"MaxRange" "8192"` (no `WORLDSPAWN`).
- [ ] Every liquid is a `func_water` (no `WORLD-WATER`; `-WaterEntities` in
      the rebuild command when the original had world water).
- [ ] Detail file and overview updated; build registration present.
- [ ] Game manual: `map-<m>` page (with `"overview": "<m>"`, so the overview shows on it), `maps-list` row and History bullet in `workspace/manual/source/parts/maps.json`; HTML rebuilt (`Build-Manual`, see `workspace/ai/manual.md`).
- [ ] Reference updated (map section, §10 queue, new rules); submodules
      committed.
