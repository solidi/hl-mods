# HUD Effects (client) — scale, bend, sway and friends

> Parent: [client.md](client.md) (root: [cir.md](cir.md)). Read this before changing how HUD elements are **placed or warped as a whole**: the sprite/fill/text wrappers in `cl_util.h` + `triapihud.cpp`, `cl_hudscale`, `cl_hudbend`, `cl_glasshud`, and the per-element rules every HUD widget must follow to work with them. Per-widget docs (radar, banners, lifebars, mutator overlays) live in their own spokes.
>
> **Manual lockstep:** these cvars are player-visible. The manual page is `hud-scale-bend` in `workspace/manual/source/parts/hud.json` (plus the `client-cvars` rows and the `modding-b.json` "TriAPI drawing and cl_hudscale" section). Update them in the same change (see [manual.md](manual.md)).

This doc is new and grows by section. Sections 1-3 are complete; §5 lists the other HUD effects in the mod that still need their own write-up.

---

## 1. The draw layer everything goes through

Every HUD element draws through four macros in `cl_dll/cl_util.h` that point at TriAPI wrappers in `cl_dll/triapihud.cpp`:

| Macro | Wrapper | Engine original (still callable) |
|-------|---------|----------------------------------|
| `SPR_Set` | `TRI_SprSet` | `SPR_Set_OLD` |
| `SPR_Draw` | `TRI_SprDrawGeneric` | `SPR_Draw_OLD` |
| `SPR_DrawAdditive` | `TRI_SprDrawAdditive` | `SPR_DrawAdditive_OLD` |
| `FillRGBA` | `TRI_FillRGBA` | `FillRGBA_OLD` |

Plus the inline text helpers in `cl_util.h`: `GetConsoleStringSize`, `DrawConsoleString`, `ConsoleStringLen`.

**Path selection.** `TRI_HudTriEnabled()` (true when `cl_hudscale > 0` or `cl_hudbend != 0`) decides per call whether sprites go through the engine (`pfnSPR_*`, exact stock behaviour) or through the triangle API (`SpriteTexture` + textured quads in `TRI_SprDrawStretchPic`). `TRI_SprSet` and the draw call test the same function, so a `Set`/`Draw` pair always takes the same path. Fills always use the engine `pfnFillRGBA`, and console text always uses the engine font, because neither can be resized or warped. They are only moved.

Consequences:
- Code that calls `SPR_*_OLD` / `FillRGBA_OLD` / `gEngfuncs.pfnDrawString` directly skips scale and bend. That is how intentional exemptions are written (e.g. `message.cpp` title sprites use `SPR_DrawAdditive_OLD`).
- `SPR_DrawHoles` is not wrapped.
- The sprite dimensions for the TriAPI path come from the model cache (`TRI_GetSpriteParms`). A missing sprite model draws nothing.

## 2. `cl_hudscale` — size multiplier with anchors

Registered in `hud.cpp` (`"0"`, archived). Reworked in `coldice-remastered` PR #527 (merge `754c947c`, "Fix adaptive scaling"); this section documents that result.

| Fact | Value |
|------|-------|
| Off | `0`: engine drawing, nothing scaled |
| On | `0.25`-`4` (clamped by `HUDSCALE_MIN`/`HUDSCALE_MAX` in `TRI_HudScale`) |
| Meaning | plain multiplier of the stock HUD: `1` is pixel-identical to `0` (but via TriAPI), `2` doubles |
| Menus | command menu *Experimental > HUD Scale* (1.5 / 2 / off); `user.scr` 1x-2x list |

### 2.1 Anchors (`hud_anchor_e`, `CHudAnchor`)

Coordinates passed to the wrappers are **HUD units**; `TRI_HudMapRect` maps them to screen pixels by scaling about an anchor per axis:

| Anchor | Maps `v` to |
|--------|-------------|
| `HUD_ANCHOR_START` | `v * scale` (left / top edge fixed) |
| `HUD_ANCHOR_CENTER` | `screen/2 + (v - screen/2) * scale` |
| `HUD_ANCHOR_END` | `screen - (screen - v) * scale` (right / bottom edge fixed) |
| `HUD_ANCHOR_AUTO` (default) | picked **per draw** from the screen third the element's centre falls in (`TRI_ResolveAnchor`) |
| `HUD_ANCHOR_NONE` | raw screen pixels, scale 1 |

`CHudAnchor anchor(x, y);` sets both axes for the enclosing scope and restores the previous pair in its destructor (anchors nest). **Rule:** a widget built from several draws must set an explicit anchor, otherwise AUTO can resolve its pieces to different anchors and tear it apart. The `swap` argument (default `true`) lets AUTO resolve the Y axis; `swap=false` forces Y to `START` when Y is AUTO (the weapon-menu pictures use it).

`TRI_MapSpan` maps both edges of a span and rounds each, so adjacent pieces (digits, triangle rows, crosshair bars) stay seamless instead of accumulating rounding gaps. A non-zero span never collapses below 1 px.

### 2.2 Current anchor scopes (grep `CHudAnchor` to refresh)

| Widget | File | Anchor (X, Y) |
|--------|------|---------------|
| Crosshair ammo brackets, RELOAD / LOW AMMO labels | `ammo.cpp` | CENTER, CENTER |
| Weapon menu (buckets) | `ammo.cpp` (`DrawWList`) | START, START |
| Kill feed | `death.cpp` | END, START |
| Spree circle + "Double Kill!" text | `death.cpp` | CENTER, CENTER |
| Compass | `radar.cpp` (`DrawCompass`) | CENTER, START |
| Radar box | `radar.cpp` | START, START |
| Status icon column | `status_icons.cpp` | START, START |
| Bottom-centre icon row | `status_icons.cpp` (`DrawCenterIcons`) | CENTER, END |
| Player ID / status bar | `statusbar.cpp` | CENTER, START |
| Unscaled: world markers, compass edge arrows, chaos bar, banners, pro tips, chat, scoreboard, spectator overlay, nuke crosshair, overview | `radar.cpp`, `status_icons.cpp`, `banner.cpp`, `protip.cpp`, `saytext.cpp`, `scoreboard.cpp`, `hud_spectator.cpp`, `nukecrosshair.cpp`, `overview.cpp` | NONE, NONE |

Everything else (health, battery, ammo numbers, pickup history, flashlight, objectives) uses AUTO and lives inside one screen third, so AUTO resolves consistently.

### 2.3 Text under scale

Engine text cannot be resized. `GetConsoleStringSize` divides the pixel size by the scale, so layouts measured in HUD units line up with scaled sprites; `DrawConsoleString` maps the start point like a sprite and returns the end position in HUD units. `DrawHudString` (in `hud_redraw.cpp`) is **not** scale-aware: callers that want it aligned map the point themselves with `TRI_HudMapRect(&x, &y, NULL, NULL)` (compass letters and distance labels do).

### 2.4 Special cases

- **Compass width** grows gently instead of fully: `COMPASS_BAR_WIDTH_FRAC` 0.5 of the screen at scale 1, +`COMPASS_BAR_WIDTH_GROWTH` 0.1 per unit, clamped 0.4-0.7 (`radar.cpp`).
- **Status icon column** grows up from a fixed base at 2/3 screen height; with a top anchor the base is `(ScreenHeight / 1.5) / scale` in HUD units, and labels keep at least 18 screen px (`status_icons.cpp`).
- Screen-centred sprites (`changepos = false`, e.g. `DrawCrosshair` in `tri.cpp`) only scale in size and are re-centred.

## 3. `cl_hudbend` — curved glass visor (experimental)

Registered in `hud.cpp` (`"0.0"`, archived). Mimics older (Halo-style) FPS HUDs where the HUD looks printed on a glass bubble: corner elements bend toward the screen centre, upward at the bottom, downward at the top. Values: `0` off, `1` the intended bend, larger values bend harder, negative values bend the mirror way (`-1` mirrors `1`); clamped to +/-`HUDBEND_MAX` 10. Menus: command menu *Experimental > HUD Bend* (On 1 / Reverse -1 / Off 0, in all four `commandmenu.txt` files); `user.scr` Off 0 / Reversed -1 / On 1 / More 2 / Too much 4.

### 3.1 History

The first version (`1886dffe`, "Add initial version of cl_hudscale and cl_hudbend") was a set of per-element offsets: `DrawHudNumber` stepped each digit (hundreds by 1 px, tens by `24*bend`, ones by `48*bend`), health / battery / ammo / status icons each added their own `up = 1.5` baseline lift, 15 px inward shift and `numScale` step count, the weapon menu staggered slots and rows by `48*bend*(i+1)`, and `TRI_SprDrawStretchPic` sheared **every** TriAPI sprite (crosshair included) by `(w+h)/2*bend`, flipped for anything above 75% of the screen height. The shear only ran with `cl_hudscale > 0`. The pieces did not agree: reserve ammo, ammo icons, secondary ammo, fills, kill feed, history and text did not bend, and digit steps did not line up with their icons. It was rewritten in v1.3 (this section). In the same release the scale was changed so `1` is the intended bend (the rewrite's first draft used raw screen fractions, where 0.05 was intended and 1 was unusable), the curve was smoothed and negative values were added.

### 3.2 Model: one displacement field

`TRI_HudBendOffset(x, y, &dx, &dy)` (`triapihud.cpp`) returns a screen-pixel displacement for any screen point. Because it is a single continuous field, every piece of every widget lands on the same curve and adjacent pieces stay joined. With `nx`, `ny` the position normalized to -1..1 about the screen centre:

- **Vertical weight** `fy` = smoothstep of `|ny|` from `HUDBEND_BAND_START` 0.2 to `HUDBEND_BAND_FULL` 0.6: 0 around crosshair height, 1 in the top and bottom fifths where the HUD lives.
- **Horizontal shape** `t` = `(1 - |nx|) / (1 - HUDBEND_INNER)` clamped to 0..1 (0 at the side edge, 1 at the inner third), `fx = smoothstep(t) = t * t * (3 - 2 * t)`: zero slope at the edge and at the inner third, so the curve has no kink at either end, and flat across the middle third.
- `lift = TRI_HudBend() * HUDBEND_UNIT (0.02) * ScreenHeight`; `TRI_HudBend()` returns the cvar clamped to -`HUDBEND_MAX`..`HUDBEND_MAX` (10), so `lift` is signed.
- `dy = -sign(ny) * lift * fx * fy`: for a positive bend the bottom rises and the top drops; a negative bend flips both (the mirror).
- `dx = -sign(nx) * |lift| * HUDBEND_INWARD (0.4) * (1 - t)^2 * fy`: edges are pulled in, most at the very edge, **for either sign**. Mirroring `dx` too would push corner elements off the sides of the screen.

At `1` on 1024x768 the peak lift is 15 px: the health row stays level at the cross icon and rises to about 10 px at the battery's inner end, and the very edge is pulled in about 6 px. Everything scales linearly with the value.

### 3.3 Where it is applied

| Draw | How it bends |
|------|--------------|
| Sprites (`TRI_SprDrawGeneric` -> `TRI_SprDrawStretchPic(..., bend)`) | the quad is split into a grid (columns every 16 px up to 12, rows every 32 px up to 4) and every vertex is displaced, so wide pictures curve instead of shearing |
| Fills (`TRI_FillRGBA`) | translated by the field at the rect centre (engine fills cannot warp) |
| `DrawConsoleString` | translated by the field at the string start; the returned end position stays unbent, so callers' layouts are unaffected |
| Any screen point | `TRI_HudBendPoint(&x, &y)`: used for the compass letters and distance labels drawn with `DrawHudString` |

Not bent, by rule (`TRI_HudBendActive`, `TRI_HudBendRect`):
- scopes with either anchor `HUD_ANCHOR_NONE` (world markers, overlays, chat, scoreboard...);
- scopes with Y anchor `HUD_ANCHOR_CENTER` (crosshair ammo brackets and labels, spree circle), so nothing drifts off the engine crosshair;
- screen-centred sprites (`changepos = false`);
- rects at least half the screen wide **and** half the screen high (full-screen overlays drawn through the wrappers);
- anything drawn inside a `CHudNoBend` scope (`cl_util.h`; a nesting counter, `TRI_PushHudNoBend` / `TRI_PopHudNoBend`). `cl_hudscale` still applies there. Used by the upper-left objective lines in `CHudObjective::Draw` (`objective.cpp`): goal, info and wins are engine text, which cannot warp, so their icons and box fills would otherwise skew away from the text. The position counter (`cl_showposition`, bottom left, sprites only) is outside the scope and bends. Also used by `HistoryResource::DrawAmmoHistory` (`ammohistory.cpp`): the ammo counts are drawn with `DrawHudNumberString` (engine text), so the whole pickup column (ammo, weapon and item rows) stays flat and lined up.

Scopes with X anchor `HUD_ANCHOR_CENTER` (compass, bottom-centre icon row, status bar) use `t = 1`: they move **rigidly** by the middle-band amount, so a wide centred widget is not warped internally and lines up with the inner ends of the corners. This is what keeps the bottom-centre icon row on the health / ammo baseline.

Also not bent, because they bypass the wrappers: `DrawHudString` / `DrawHudStringReverse` callers (numbered menu, centre prints, MOTD, benchmark), `TextMessageDrawChar` title messages, `SPR_*_OLD` draws, the GoldenEye bars (raw GL, already curved; `mutator_goldeneye.cpp`). The respawn bar does go through `FillRGBA` / `DrawConsoleString`; it sits in the middle third of the bottom band, where the field is flat, so it moves up as one piece.

### 3.4 Rules for HUD code

- **Do not add per-element bend offsets.** Lay the widget out flat in HUD units; the wrappers bend it. `cl_hudbend` is read only in `triapihud.cpp` (`TRI_HudBend`).
- Pick anchors with the bend in mind: `Y = CENTER` opts out of the bend, `X = CENTER` makes it rigid, `NONE` opts out of both scale and bend. To opt out of the bend only, put a `CHudNoBend noBend;` in the draw scope; do this for widgets that are mostly engine text with sprites or boxes behind it.
- Text drawn with `DrawHudString` next to bent sprites must call `TRI_HudBendPoint` after `TRI_HudMapRect`, as the compass does.
- `cl_hudbend 0` must stay identical to the stock HUD: every bend path returns zero offsets and the sprite grid is 1x1 when the bend is off.

### 3.5 Known limits

- Fills and text translate instead of warping, so a long fill or string that spans a steep part of the curve (kill-feed backgrounds near the right edge) sits slightly off the curve of the sprites next to it.
- Vertical lists in the side bands (status icon column, weapon-menu rows going down the screen) get slightly less bend lower down, so their spacing compresses a little at high values.
- `1` is the intended strength; values above about 4 are already extreme, and the cvar is clamped at +/-10.
- A negative bend moves the bottom-centre row (rigid, centre-anchored) down by the full lift, so large negative values can push it below the screen edge.

## 4. `cl_glasshud` — HUD sway

Registered in `hud.cpp` (`"1"`, archived). Adds a per-frame offset `g_xP`, `g_yP` (globals in `view.cpp`) that HUD elements add to their own positions (health, battery, ammo, secondary ammo, pickup history, flashlight, weapon menu, status icons, kill feed, messages, objectives, GoldenEye bars). The offset is built in `view.cpp`:

- `V_GlassHud(bob, ...)` from `V_CalcRefdef`: vertical bob, a side flip on big bounces and decay back to 0 when still; `cl_glasshud 0` zeroes both every frame.
- `V_WeaponSway`, `V_WeaponFloat`, `V_WeaponDrop`, `V_WeaponPull` add their view-model motion to the HUD when `cl_glasshud` is on (so with `cl_weaponsway` / `cl_weaponfidget` off, only the bob moves it).
- `V_PunchAxis` adds weapon punch (`*10`).

`g_xP`/`g_yP` are HUD units added before scale and bend, so a swaying element follows the scale anchor and the bend field naturally. Elements that ignore them simply do not sway.

## 5. Other HUD effects (to document)

Inventory for future sections. Each needs a short write-up like the ones above (cvar, file, function, rules):

| Effect | Cvar / trigger | Where |
|--------|----------------|-------|
| Pickup screen flash | `cl_flashonpickup` | `hud.cpp` |
| Fade-to-black overlay, respawn countdown bar | death / `cl_respawnbar` | `hud_redraw.cpp` (`GetFadeToBlackOverlayAlpha`, `Redraw`) |
| Screen effects toggle | `cl_screeneffects` | `hud.cpp` and its users |
| Low-health panic flash of the health number | health <= 25 | `health.cpp` |
| GoldenEye curved bars | `goldeneye` mutator | `mutator_goldeneye.cpp`, [mutator_system.md](mutator_system.md) |
| Red LED HUD pass | `virtualboy` mutator | `mutator_virtualboy.cpp`, [mutator_system.md](mutator_system.md) |
| Radar, compass and edge arrows | `cl_radar`, `cl_compass` | [radar_system.md](radar_system.md) |
| Banners | — | [banner_system.md](banner_system.md) |
| Life bars and floating damage numbers | `cl_lifemeters` | [lifebar.md](lifebar.md) |
