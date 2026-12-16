<#
.SYNOPSIS
  Bake an infodecal into the map as a masked brush overlay, so it survives -nowad builds and ships to any game folder.
.DESCRIPTION
  infodecal entities are looked up by name in decals.wad of the game folder at load time; -nowadtextures cannot
  embed them in the BSP. A Cold Ice-only decal (e.g. a recoloured {CIR_* copy) is therefore missing when the map
  is played from valve/ (HLDM). This script replaces each infodecal of -Decal with:
    1. a masked texture (-TextureOut, "{" name) made from the decal BMP: the decal's pixel index is its opacity
       (0 clear ... 254 solid); pixels at or above -Threshold become opaque in -Color (shaded a little by
       opacity), the rest become the transparent mask colour (index 255 = 0 0 255);
    2. one thin func_illusionary plate (rendermode 4, alpha test) per surface the engine would paint: solid
       world/func_detail/func_wall faces within 4 units of the decal origin (the engine's static-decal reach).
       The plate is the face polygon clipped to the decal rectangle, 0.5..1 unit in front of the wall, with the
       face's own (normalised) texture axes, so the image lands exactly where the decal was, including on
       corners and slanted faces.
  Remove the original infodecals with an -EntityEdits row "infodecal,texture,<decal>,!remove,," (Retexture-Map).
  Put the BMP in the add-on WAD folder (embedded by -NoWad builds) and append the .ent with -AddEntities.
.EXAMPLE
  pwsh .\powershell\New-DecalOverlay.ps1 -In $env:TEMP\rw.map -Decal '{C2A5G' -DecalBmp 'wads\decals\{C2A5G.bmp' `
    -Texture '{cir_procarea3' -TextureOut 'add-ons\rimewaste\wads\rimewaste\{cir_procarea3.bmp' -Color '235 240 245' `
    -Out .\ai\retexture\rimewaste_decals.ent
#>
param(
  [Parameter(Mandatory)][string]$In,
  [Parameter(Mandatory)][string]$Decal,
  [Parameter(Mandatory)][string]$DecalBmp,
  [Parameter(Mandatory)][string]$Texture,
  [Parameter(Mandatory)][string]$TextureOut,
  [Parameter(Mandatory)][string]$Out,
  [string]$Color = '255 255 255',
  [int]$Threshold = 96,
  [double]$Reach = 4
)
$ErrorActionPreference = 'Stop'
if (-not $Texture.StartsWith('{') -or $Texture.Length -gt 15) { throw "-Texture must be a masked name ('{...', at most 15 characters)" }
Add-Type -Path "$PSScriptRoot\Retexture\RetextureLib.cs"
$inv = [Globalization.CultureInfo]::InvariantCulture
function F([double]$x) { [Math]::Round($x, 3).ToString('0.###', $inv) }
function Full([string]$p) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p) }

# ---- 1. masked texture from the decal BMP
$b = [IO.File]::ReadAllBytes((Full $DecalBmp))
if ([BitConverter]::ToInt16($b, 28) -ne 8) { throw "$DecalBmp is not 8-bit palettised" }
$off = [BitConverter]::ToInt32($b, 10); $DW = [BitConverter]::ToInt32($b, 18); $DH = [Math]::Abs([BitConverter]::ToInt32($b, 22))
$pal = 14 + [BitConverter]::ToInt32($b, 14); $stride = [int]([Math]::Ceiling($DW / 4.0) * 4)
$col = @($Color -split '[ ,]+' | Where-Object { $_ } | ForEach-Object { [double]$_ })
for ($i = 0; $i -lt 255; $i++) {
  $k = 0.8 + 0.2 * $i / 254
  $b[$pal + 4 * $i + 2] = [byte][Math]::Min(255.0, $col[0] * $k); $b[$pal + 4 * $i + 1] = [byte][Math]::Min(255.0, $col[1] * $k); $b[$pal + 4 * $i] = [byte][Math]::Min(255.0, $col[2] * $k)
}
$b[$pal + 4 * 255 + 2] = 0; $b[$pal + 4 * 255 + 1] = 0; $b[$pal + 4 * 255] = 255
$solid = 0
for ($y = 0; $y -lt $DH; $y++) { for ($x = 0; $x -lt $DW; $x++) { $p = $off + $y * $stride + $x; if ($b[$p] -ge $Threshold -and $b[$p] -lt 255) { $solid++ } else { $b[$p] = 255 } } }
[IO.File]::WriteAllBytes((Full $TextureOut), $b)
"$([IO.Path]::GetFileName($TextureOut)): ${DW}x$DH, $solid opaque pixels (opacity >= $Threshold), colour $Color"

# ---- 2. plates
$m = [Retex.MapFile]::Load((Resolve-Path $In))
$decals = @($m.Ents | Where-Object { $_.Class -eq 'infodecal' -and $_.Get('texture') -ieq $Decal })
if (-not $decals.Count) { throw "no infodecal with texture $Decal" }
$solidCls = 'worldspawn', 'func_detail', 'func_wall'
function Unit([double[]]$v) { [Retex.V3]::Mul($v, 1.0 / [Retex.V3]::Len($v)) }
function Face-Line([double[][]]$pts, [double[]]$want, [string]$tex, [double[]]$U, [double]$uo, [double[]]$V, [double]$vo) {
  $n = [Retex.V3]::Cross([Retex.V3]::Sub($pts[0], $pts[1]), [Retex.V3]::Sub($pts[2], $pts[1]))
  if ([Retex.V3]::Dot($n, $want) -lt 0) { $pts = @($pts[2], $pts[1], $pts[0]) }
  $p = ($pts | ForEach-Object { "( $(F $_[0]) $(F $_[1]) $(F $_[2]) )" }) -join ' '
  "$p $tex [ $(F $U[0]) $(F $U[1]) $(F $U[2]) $(F $uo) ] [ $(F $V[0]) $(F $V[1]) $(F $V[2]) $(F $vo) ] 0 1 1"
}
$sb = New-Object Text.StringBuilder; $plates = 0
foreach ($e in $decals) {
  $o = $e.Origin
  foreach ($f in $m.Faces) {
    if (-not $f.Poly -or $f.Poly.Count -lt 3 -or $solidCls -notcontains $f.Brush.Ent.Class) { continue }
    if ($f.TexLower.StartsWith('{') -or [Retex.MapFile]::ToolTex.Contains($f.TexLower) -or $f.TexLower -eq 'sky') { continue }
    $dist = [Retex.V3]::Dot($f.N, $o) - $f.D
    if ($dist -lt -0.5 -or $dist -gt $Reach) { continue }
    $U = Unit $f.U; $V = Unit $f.V
    $ctr = [Retex.V3]::Sub($o, [Retex.V3]::Mul($f.N, $dist))           # decal centre on the face plane
    $cu = [Retex.V3]::Dot($ctr, $U); $cv = [Retex.V3]::Dot($ctr, $V)
    $win = New-Object 'System.Collections.Generic.List[double[]]'; foreach ($q in $f.Poly) { $win.Add($q) }
    $win = [Retex.MapFile]::ClipBack($win, [Retex.V3]::Mul($U, -1), - ($cu - $DW / 2))
    $win = [Retex.MapFile]::ClipBack($win, $U, $cu + $DW / 2)
    $win = [Retex.MapFile]::ClipBack($win, [Retex.V3]::Mul($V, -1), - ($cv - $DH / 2))
    $win = [Retex.MapFile]::ClipBack($win, $V, $cv + $DH / 2)
    if ($win.Count -lt 3 -or [Retex.MapFile]::PolyArea($win) -lt 4) { continue }
    $front = @($win | ForEach-Object { , [Retex.V3]::Add($_, [Retex.V3]::Mul($f.N, 1.0)) })
    $back = @($win | ForEach-Object { , [Retex.V3]::Add($_, [Retex.V3]::Mul($f.N, 0.5)) })
    $uo = $DW / 2 - $cu; $vo = $DH / 2 - $cv
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add((Face-Line @($front[0], $front[1], $front[2]) $f.N $Texture.ToUpper() $U $uo $V $vo))
    $lines.Add((Face-Line @($back[2], $back[1], $back[0]) ([Retex.V3]::Mul($f.N, -1)) 'NULL' $U 0 $V 0))
    $cen = [double[]]@(0, 0, 0); foreach ($q in $front) { $cen = [Retex.V3]::Add($cen, $q) }; $cen = [Retex.V3]::Mul($cen, 1.0 / $front.Count)
    for ($i = 0; $i -lt $front.Count; $i++) {
      $a = $front[$i]; $bb = $front[($i + 1) % $front.Count]; $a2 = $back[$i]
      $sn = [Retex.V3]::Cross([Retex.V3]::Sub($bb, $a), $f.N); if ([Retex.V3]::Dot($sn, [Retex.V3]::Sub($a, $cen)) -lt 0) { $sn = [Retex.V3]::Mul($sn, -1) }
      $lines.Add((Face-Line @($a, $bb, $a2) $sn 'NULL' $U 0 $V 0))
    }
    [void]$sb.Append("{`r`n`"classname`" `"func_illusionary`"`r`n`"rendermode`" `"4`"`r`n`"renderamt`" `"255`"`r`n`"rendercolor`" `"0 0 0`"`r`n`"renderfx`" `"0`"`r`n`"skin`" `"-1`"`r`n{`r`n")
    foreach ($l in $lines) { [void]$sb.Append($l).Append("`r`n") }
    [void]$sb.Append("}`r`n}`r`n"); $plates++
    "  plate on {0} (line {1}) {2:0.0} in front of the decal origin ({3}), {4} corners, {5:0} unit2" -f $f.TexLower, ($f.Line + 1), $dist, (($o | ForEach-Object { F $_ }) -join ' '), $win.Count, [Retex.MapFile]::PolyArea($win)
  }
}
[IO.File]::WriteAllText((Full $Out), $sb.ToString(), [Text.Encoding]::ASCII)
"wrote $plates plate(s) for $($decals.Count) $Decal infodecal(s) to $Out"
"remove the decals with this -EntityEdits row:  infodecal,texture,$Decal,!remove,,baked into $Texture plates ($([IO.Path]::GetFileName($Out)))"
