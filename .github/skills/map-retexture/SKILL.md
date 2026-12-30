---
name: map-retexture
description: >-
  Give a Valve-style HLDM map its Cold Ice winter reskin (textures, ladders,
  sky, lights, snow, music, icicles, 24+ spawns, detail textures, overview,
  build registration), or apply in-game review feedback to an existing reskin.
---

# Map retexture ("Cold Ice reskin") skill

The step-by-step procedure for reskinning a map. The reasons, evidence, tool
switches and per-map history live in
[workspace/ai/map_retexture.md](../../../workspace/ai/map_retexture.md) (called
"the reference", sections given as §n). Read a section only when a step needs
a decision. frost_party (§8, §9) and cryotamination (§11) are the worked
examples: copy their `ai/retexture/<m>_*` file sets. rimewaste (§12) is the
example for colour-coded zones, stock colour twins and add-on recolours.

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
  `maps/<m>/` is a gitignored copy of the add-on map.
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

1. **Pin the original.** Note its git ref (§10), its `"wad"` and `"skyname"`
   keys, and whether the add-on ships its own WAD
   (`add-ons/<m>/wads/<m>/*.bmp`). If the original is not committed yet,
   ask the maintainer to commit it unchanged first; that commit is the ref.
   Base-WAD swaps are preferred; a recolour
   that no base WAD has goes into the add-on WAD per §5 (and then
   `-AddonWad <m>`). Done when: the ref is recorded.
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
   - when nothing fits, a palette recolour into the add-on WAD with
     `powershell/Recolor-Texture.ps1` (§5, §6), matched to the stock twin
     it sits beside (`-Measure`),
   - `surface` rules when one texture must go two ways (outdoor ground →
     snow, indoor floor → pavement),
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
     recolours in the add-on WAD (§1),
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
   every exact value (`"75 255 20 88.56"`, ...) is covered.
   Done when: `-Check` shows no `SKY`, `WARM`,
   `NO-WEATHER`, `NO-MUSIC`, stale `TEXLIGHTS`, and no `LIGHT-TEXTURE` the
   swaps introduced (ones the original has too are listed in the doc).
5. **Single-face fixes** → `ai/retexture/<m>_faces.csv`
   (`plane,texture,align`) for `INDOOR-SNOW` and odd scales. Done when: no
   `INDOOR-SNOW` you did not decide to keep.
6. **Icicles** (§7.2): `pwsh .\powershell\New-Icicles.ps1 -In <orig> -Out
   .\ai\retexture\<m>_icicles.ent`, review `<m>_icicles.csv`, adjust with
   `-Pick`/`-Exclude`. Sparingly: 4-8 strips. Done when: no `NO-ICICLES`.
7. **Spawns** (after every geometry decision, §7.1):
   `pwsh .\powershell\New-Spawns.ps1 -In <orig> -Out
   .\ai\retexture\<m>_spawns.ent -Target 24`, review its report of existing
   spawns (stuck, no floor, hazards, facing a wall). An original spawn
   `STUCK` by a unit or two in a floor gets an `origin` row in
   `<m>_entities.csv`. Done when: no `SPAWNS`.
8. **Rebuild** (template from §2 step 1):
   ```powershell
   git -C add-ons show <ref>:<m>/maps/<m>/<m>.map > $env:TEMP\<m>.map
   pwsh .\powershell\Retexture-Map.ps1 -In $env:TEMP\<m>.map -Out add-ons\<m>\maps\<m>\<m>.map `
     -Swaps .\ai\retexture\<m>_swaps.csv -SkyName <sky> -Wad '<base WADs used>' -OutFraction 0.25 `
     -FaceOverrides .\ai\retexture\<m>_faces.csv -EntityEdits .\ai\retexture\<m>_entities.csv `
     -AddEntities .\ai\retexture\<m>_add.ent,.\ai\retexture\<m>_icicles.ent,.\ai\retexture\<m>_spawns.ent -Check
   Copy-Item add-ons\<m>\maps\<m>\<m>.map maps\<m>\ -Force
   ```
   Leave out switches whose files do not exist. Read the per-rule hit
   counts: a rule that matched nothing is a typo or a stale row.
9. **Compile test** (§6): `Select-Wad-List` (`Compile-Map.psm1`) →
   `wads.cfg`, then `hlcsg -high -wadcfgfile wads.cfg -wadconfig all` and
   `hlbsp` (add-on WAD: the `-NoWad` list and `-nowadtextures`). Compile
   the original the same way for its baseline warnings. A LEAK that names
   an added entity (spawn, snow, music) means that entity is outside the
   world: fix the pick, not the map. Done when: the logs show no missing
   textures, no leak, and no warnings the original does not have.
10. **Detail textures:** run the `detail-textures` skill, "after a reskin"
    path. Done when: every TGA exists (exact case) and `scan-gaps` reports 0.
11. **Overview:** `pwsh .\powershell\New-Overview.ps1 -In
    add-ons\<m>\maps\<m>\<m>.map -OutDir add-ons\<m>\redist\overviews`
    (after the last geometry/texture change; `-AddonWad <m>` if used).
    Done when: `<m>.bmp` (1024x768, 8-bit) and `<m>.txt` exist; check it in
    game.
12. **Description (optional):** `add-ons/<m>/maps/<m>/<m>.txt`; ask the
    maintainer before rewording.
13. **Build registration** (new add-on maps only, §2 step 12): the
    `Compile-Map` line in `Build-Maps.ps1`; `maps\<m>.bsp/.res/.gbw/.txt`,
    `maps\<m>_detail.txt` and `overviews\<m>.bmp/.txt` in `manifest`; the
    `addons` arrays, `map:` matrix and `Expand-Archive` line in
    `.github/workflows/add_ons_pack.yml`.
14. **Document** in the reference: a "<m> reskin (v1, <date>)" section (what
    was swapped and why, open questions), its row in the §10 queue, and any
    new rule or pitfall in §1/§5/§6. Then hand off for in-game review with a
    list of the decisions the maintainer should look at.

## Procedure B: review feedback on an existing reskin

1. Add the round to the map's feedback log (§9 for frost_party, the map's
   own section otherwise): date, what was reported, where.
2. Find the spot: match visible entities (weapons, items, ladders) by
   origin, then list nearby faces with the library (§6, "Finding a reported
   spot").
3. Fix it in the CSVs / `.ent` files, never in the output map. Turn a
   general lesson into a rule in §1/§2/§5 so the next map gets it.
4. Rebuild (A8), compile-test (A9), and redo the later steps the change
   touches: spawns after geometry, detail textures after texture swaps,
   overview after either.

## Done when

- [ ] Output map regenerates from the pinned original with the CSVs alone.
- [ ] `-Check` clean except findings deliberately kept (listed in the doc).
- [ ] hlcsg/hlbsp logs show no missing textures.
- [ ] 24+ spawns, 4-8 icicle strips, snow, music, Cold Ice sky.
- [ ] Detail file and overview updated; build registration present.
- [ ] Game manual: `map-<m>` page, `maps-list` row and History bullet in `workspace/manual/source/parts/maps.json`; HTML rebuilt (`Build-Manual`, see `workspace/ai/manual.md`).
- [ ] Reference updated (map section, §10 queue, new rules); submodules
      committed.
