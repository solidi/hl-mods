<#
.SYNOPSIS
  Palette-only recolour of an 8-bit WAD source BMP (e.g. a yellow band -> blue) for a Cold Ice reskin.
.DESCRIPTION
  Rewrites only the palette: every entry whose hue lies in -FromHue (degrees, "lo..hi", may wrap such as
  "330..25") and whose saturation is above -MinSat gets hue -ToHue, its saturation multiplied by -SatScale
  (but at least -SatFloor, which keeps a speckled band from breaking up into grey) and its value
  (brightness) by -ValScale. Pixels, size and layout stay identical, so the result is a
  same-layout twin that a name-only (fit=0) swap can use. Palette index 255 is left alone for masked
  ("{"-prefixed) names so the transparent colour survives.
  -Measure prints the pixel-weighted mean hue / saturation / value of the pixels in -FromHue (no output
  file), e.g. to match a stock band colour such as tnnl_w5f's.
  -DecalColor "r g b" recolours a decals.wad decal instead: decals are greyscale (shape and shading) and the
  engine tints them with palette index 255, so only that entry is set (e.g. an orange stencil sign to white).
  Give the copy a new {CIR_* name in wads\decals\ rather than changing a stock decal other maps may use.
  Name the output cir_* (at most 15 characters, "{" first for masked textures) and put it in the add-on's
  wads/<m>/ folder (workspace/ai/map_retexture.md section 5).
.EXAMPLE
  pwsh .\powershell\Recolor-Texture.ps1 -In add-ons\rimewaste\wads\rimewaste\c1a3_w2a.bmp -Out add-ons\rimewaste\wads\rimewaste\cir_c1a3_w2a.bmp -FromHue 10..50 -ToHue 205
.EXAMPLE
  pwsh .\powershell\Recolor-Texture.ps1 -In add-ons\rimewaste\wads\rimewaste\tnnl_w5f.bmp -FromHue 180..240 -Measure
.EXAMPLE
  pwsh .\powershell\Recolor-Texture.ps1 -In 'wads\decals\{C2A5G.bmp' -Out 'wads\decals\{CIR_C2A5G.bmp' -DecalColor '255 255 255'
#>
param(
  [Parameter(Mandatory)][string]$In,
  [string]$Out,
  [string]$FromHue,
  [double]$ToHue = 210,
  [double]$MinSat = 0.15,
  [double]$SatScale = 1,
  [double]$SatFloor = 0,
  [double]$ValScale = 1,
  [string]$DecalColor,
  [switch]$Measure
)
$ErrorActionPreference = 'Stop'
if (-not $Measure -and -not $Out) { throw 'give -Out (or -Measure)' }
if (-not $DecalColor -and -not $FromHue) { throw 'give -FromHue (or -DecalColor)' }
$lo = 0; $hi = 0
if ($FromHue) {
  if ($FromHue -notmatch '^\s*(\d+(\.\d+)?)\s*\.\.\s*(\d+(\.\d+)?)\s*$') { throw "bad -FromHue '$FromHue' (use lo..hi in degrees)" }
  $lo = [double]$matches[1]; $hi = [double]$matches[3]
}
function InRange([double]$h) { if ($lo -le $hi) { $h -ge $lo -and $h -le $hi } else { $h -ge $lo -or $h -le $hi } }
function ToHsv([double]$r, [double]$g, [double]$b) {
  $mx = [Math]::Max($r, [Math]::Max($g, $b)); $mn = [Math]::Min($r, [Math]::Min($g, $b)); $d = $mx - $mn
  $h = 0.0
  if ($d -gt 0) {
    if ($mx -eq $r) { $h = 60 * ((($g - $b) / $d) % 6) } elseif ($mx -eq $g) { $h = 60 * (($b - $r) / $d + 2) } else { $h = 60 * (($r - $g) / $d + 4) }
    if ($h -lt 0) { $h += 360 }
  }
  $s = if ($mx -gt 0) { $d / $mx } else { 0 }
  , @($h, $s, $mx)
}
function FromHsv([double]$h, [double]$s, [double]$v) {
  $c = $v * $s; $x = $c * (1 - [Math]::Abs((($h / 60) % 2) - 1)); $m = $v - $c
  $rgb = switch ([int][Math]::Floor($h / 60) % 6) { 0 { $c, $x, 0 } 1 { $x, $c, 0 } 2 { 0, $c, $x } 3 { 0, $x, $c } 4 { $x, 0, $c } default { $c, 0, $x } }
  , @($rgb | ForEach-Object { [byte][Math]::Max(0, [Math]::Min(255, [Math]::Round(($_ + $m)))) })
}

$bytes = [IO.File]::ReadAllBytes((Resolve-Path $In))
if ($bytes[0] -ne 0x42 -or $bytes[1] -ne 0x4D) { throw "$In is not a BMP" }
$dataOff = [BitConverter]::ToInt32($bytes, 10); $hdr = [BitConverter]::ToInt32($bytes, 14)
$w = [BitConverter]::ToInt32($bytes, 18); $h = [BitConverter]::ToInt32($bytes, 22)
if ([BitConverter]::ToInt16($bytes, 28) -ne 8) { throw "$In is not 8-bit palettised" }
$nPal = [BitConverter]::ToInt32($bytes, 46); if ($nPal -eq 0) { $nPal = 256 }
$palOff = 14 + $hdr
$masked = [IO.Path]::GetFileName($In).StartsWith('{')

if ($DecalColor) {
  # decals.wad decals are greyscale shape + shading; the engine tints them with palette index 255
  $c = @($DecalColor -split '[ ,]+' | Where-Object { $_ } | ForEach-Object { [byte]$_ })
  if ($c.Count -ne 3) { throw "bad -DecalColor '$DecalColor' (use 'r g b')" }
  $o = $palOff + 4 * 255
  $old = "$($bytes[$o + 2]) $($bytes[$o + 1]) $($bytes[$o])"
  $bytes[$o + 2] = $c[0]; $bytes[$o + 1] = $c[1]; $bytes[$o] = $c[2]
  [IO.File]::WriteAllBytes($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out), $bytes)
  "$([IO.Path]::GetFileName($Out)): decal colour (palette 255) $old -> $($c -join ' ')"
  return
}

if ($Measure) {
  $count = New-Object int[] 256; $stride = [int]([Math]::Ceiling($w / 4.0) * 4)
  for ($y = 0; $y -lt [Math]::Abs($h); $y++) { for ($x = 0; $x -lt $w; $x++) { $count[$bytes[$dataOff + $y * $stride + $x]]++ } }
  $sx = 0.0; $sy = 0.0; $ss = 0.0; $sv = 0.0; $n = 0
  for ($i = 0; $i -lt $nPal; $i++) {
    if ($count[$i] -eq 0) { continue }
    $o = $palOff + 4 * $i; $hsv = ToHsv $bytes[$o + 2] $bytes[$o + 1] $bytes[$o]
    if ($hsv[1] -le $MinSat -or -not (InRange $hsv[0])) { continue }
    $k = $count[$i]; $rad = $hsv[0] * [Math]::PI / 180
    $sx += $k * [Math]::Cos($rad); $sy += $k * [Math]::Sin($rad); $ss += $k * $hsv[1]; $sv += $k * $hsv[2]; $n += $k
  }
  if ($n -eq 0) { 'no pixels in range'; return }
  $mh = [Math]::Atan2($sy, $sx) * 180 / [Math]::PI; if ($mh -lt 0) { $mh += 360 }
  '{0}: {1} of {2} pixels in range; mean hue {3:0} sat {4:0.00} value {5:0}' -f [IO.Path]::GetFileName($In), $n, ($w * [Math]::Abs($h)), $mh, ($ss / $n), ($sv / $n)
  return
}

$changed = 0
for ($i = 0; $i -lt $nPal; $i++) {
  if ($masked -and $i -eq 255) { continue }
  $o = $palOff + 4 * $i
  $hsv = ToHsv $bytes[$o + 2] $bytes[$o + 1] $bytes[$o]
  if ($hsv[1] -le $MinSat -or -not (InRange $hsv[0])) { continue }
  $rgb = FromHsv $ToHue ([Math]::Min(1.0, [Math]::Max($SatFloor, $hsv[1] * $SatScale))) ([Math]::Min(255.0, $hsv[2] * $ValScale))
  $bytes[$o + 2] = $rgb[0]; $bytes[$o + 1] = $rgb[1]; $bytes[$o] = $rgb[2]
  $changed++
}
[IO.File]::WriteAllBytes($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out), $bytes)
"$([IO.Path]::GetFileName($Out)): $changed of $nPal palette entries recoloured (hue $FromHue -> $ToHue)"
