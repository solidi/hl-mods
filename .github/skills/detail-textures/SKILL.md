---
name: detail-textures
description: >-
  Author, update or audit a Cold Ice Remastered map's detail-texture file
  (workspace/detailed-textures/maps/<map>_detail.txt): new core or add-on
  maps, maps after a Cold Ice reskin, and project-wide TGA integrity sweeps.
---

# Detail textures skill

The step-by-step procedure for `_detail.txt` work. The format, mapping
patterns, tools and gotchas live in
[workspace/detailed-textures/ai/detail_textures.md](../../../workspace/detailed-textures/ai/detail_textures.md)
(called "the reference"; it sits in the `detailed-textures` submodule and
keeps its own copy of this procedure for standalone use, so update both when
the procedure changes).

## When to use

- A new map (core or add-on) needs `maps/<m>_detail.txt`.
- A map was reskinned (the `map-retexture` skill, step 10) and its detail
  file must follow the new texture set (Procedure B).
- A detail file references missing TGAs, has gaps, or a project-wide audit
  is due (Procedure C).
- Not for: creating or editing the TGA images, or changing map textures.

## Inputs and output (relative to `workspace/`)

| | Path |
| --- | --- |
| Map source | core `maps/<m>/<m>.map`; add-on `add-ons/<m>/maps/<m>/<m>.map` |
| Add-on WAD | `add-ons/<m>/wads/<m>/*.bmp` (one BMP per texture) |
| Detail images | `detailed-textures/gfx/detail/*.tga` |
| Precedent | `detailed-textures/maps/*_detail.txt` (copy the layout of `frost_party_detail.txt` or `cryotamination_detail.txt`) |
| **Output** | `detailed-textures/maps/<m>_detail.txt` |

`detailed-textures` is a git submodule: commit the output there, then bump
the pointer in `hl-mods`.

## Procedure A: new map

1. **Inventory.** Every brush-face texture in the `.map` (4th token after the
   three `( x y z )` triples), plus every WAD-only animation frame (`+a…`,
   `+1…+9`) and tiling variant (`-1…-9`) of the families used (reference,
   "Textures the `.map` does not list"). For add-ons the WAD BMP folder is
   the complete set. Drop tool textures (`null`, `clip`, `origin`,
   `aaatrigger`, `hint`, `skip`, `bevel`); keep `sky`. Cold Ice `cir_*`
   textures mean the map was reskinned: use Procedure B (for a reskinned
   map with no detail file yet, also take frame/tile variants of swapped-in
   families from the base WADs, as for `rimewaste_detail.txt`).
2. **Evidence.** Grep `maps/*_detail.txt` for existing mappings and
   `gfx/detail/` for an exact-name TGA (watch case, `+0`/`+a`, `-0`).
3. **Decide per texture**, in this order:
   1. exact-name TGA;
   2. a verified **same-layout** sibling (tiling variant → `-0`/base,
      animation frame → `+0`, colour-only variant, re-tinted `cir_*` twin);
   3. a tileable material from the reference's "Vetted tileable materials"
      list (`dt_metal1`, `wall_generic`, `rockout`, `snow2`, ...).

   Named TGAs are layout-specific reliefs: a family-name match is not a
   layout match, and precedent frequency is habit, not proof. When unsure,
   preview base and detail side by side (reference, "Previewing textures");
   if you cannot, pick the material and list the texture as unverified.
4. **Write the file** in the reference's `_detail.txt` format, grouped as
   `// Exact-name detail textures`, `// Same-layout siblings`,
   `// Lights and liquids`, `// Generic materials`, with a header naming the
   sources and the standard footer. Use the TGA's on-disk casing.
5. **Validate** (below). Never run `apply-gaps.ps1` on a hand-authored file.
6. **Report**: entry count, departures from precedent, and the textures
   whose layout match was not visually verified.

## Procedure B: after a Cold Ice reskin

1. List the reskinned map's face textures. Drop entries whose texture and
   every frame/tile variant of its family no longer appear. Keep `sky`.
2. Re-tinted twins inherit their Half-Life original's named detail
   (`cir_c1c` → `c1a4_c1c`, `cir_pan1` → `-0c2a4_pan1`, ...; twin list in
   `workspace/ai/map_retexture.md` §4). So do halflife.wad's stock colour
   twins (`tnnl_w5e` → `tnnl_w5e3`, `c1a1_dr3` → `c1a1_dr3b`) and add-on
   palette recolours (`cir_c1a4i_w1v` → `c1a4i_w1b`), when the original has
   a named TGA; otherwise use a material.
3. A texture swapped in with `fit=1` keeps its own layout: map it by the new
   texture, not the one it replaced.
4. New light textures need their WAD frames too (`+a~tnnl_lgt3`,
   `+a~generic86b` come from halflife.wad).
5. Coldice-only textures with no twin: exact TGA when one exists, otherwise
   a material checked against the base image (step 5 of the reference's
   "After a Cold Ice reskin" lists the settled picks, e.g. `{icicle1` →
   `snow2`).
6. Icicle strips bring `{icicle1` and `{invisible`: map both.
7. Validate as for a new map.

## Procedure C: audit

Run the full-project TGA existence audit from the reference
("Validating that detail TGAs exist"), fix each `MISSING` with an exact
TGA, a same-layout sibling or a material, and record the sweep in the
reference (as the 2026-10-01 sweep is).

## Validate

From `workspace/detailed-textures/` (the scripts' default paths are wrong,
so always pass both):

```powershell
.\scripts\scan-gaps.ps1 -DetailDir .\maps -MapsDir ..\add-ons\<m>\maps   # add-on
.\scripts\scan-gaps.ps1 -DetailDir .\maps -MapsDir ..\maps               # core
```

Then run the reference's "Validating a detail file" snippet with
`$m = '<m>'`: it checks exact-case TGA existence (`-ccontains`, because
`Test-Path` is case-insensitive on Windows but Linux is not), duplicate keys
and add-on WAD coverage. Pass = only `entries: N` and `Total gaps: 0` (after
a reskin, `UNCOVERED` lines for swapped-out originals still in the add-on
WAD are expected). For
core maps, also compare the keys against the `.map` face list and the
active frame/tile families of every referenced WAD (including
`halflife.wad`).

## Done when

- [ ] Every target TGA exists with exact case; no duplicate keys.
- [ ] Map faces plus WAD frame/tile variants covered; `scan-gaps` reports
      `Total gaps: 0`.
- [ ] Unverified layout picks listed in the hand-off.
- [ ] Committed in the `detailed-textures` submodule; pointer bumped.
