<#
.SYNOPSIS
  Review a map's deathmatch spawns and add more, spread out, unstuck and facing open space.
.DESCRIPTION
  Cold Ice maps carry at least 24 info_player_deathmatch for large games; stock HLDM maps usually have
  16-20. Existing spawns are reviewed (hull clear, floor below, not inside trigger_hurt / trigger_push /
  func_water, open distance ahead). New ones come from floor samples on walkable faces of solid brushes
  (Retex.SpawnSpace):
    - origin = floor + 40 (like the stock spawns), 32x32x72 hull clear, also clear 24 units to each side
      (not wedged), at least -AvoidMargin from hurt / push / water volumes (pools, jump pads, void kill)
    - walkable (flood fill from items/spawns over hull-clear floor: steps <= 18 up, drops allowed), and
    - near playable content: within -NearContent units (and 96 vertically) of an item, weapon, ammo or
      existing spawn, so roofs and unreachable ledges are skipped; at least 48 units from any pickup
    - on a floor face of at least -MinFloorArea (not crate tops / small bumps), not a pad texture
    - at least 384 units of open view in some direction
  Picks are farthest-first from every existing and already-picked spawn, so they spread across the map.
  Each faces the most open direction (eye-height rays every 15 degrees, smoothed over +-15 degrees).
.EXAMPLE
  pwsh .\powershell\New-Spawns.ps1 -In add-ons\frost_party\maps\frost_party\frost_party.map `
    -Out .\ai\retexture\frost_party_spawns.ent -Target 24
#>
param(
  [Parameter(Mandatory)][string]$In,
  [Parameter(Mandatory)][string]$Out,
  [int]$Target = 24,
  [int]$Add = 0,
  [double]$Step = 32,
  [double]$NearContent = 256,
  [double]$AvoidMargin = 32,
  [double]$MinFloorArea = 9000,
  [double]$MinOpen = 384
)
$ErrorActionPreference = 'Stop'
Add-Type -Path "$PSScriptRoot\Retexture\RetextureLib.cs"
$inv = [Globalization.CultureInfo]::InvariantCulture
$m = [Retex.MapFile]::Load((Resolve-Path $In)); $sp = New-Object Retex.SpawnSpace $m

function Get-BestYaw([double[]]$o) {
  $d = 0..23 | ForEach-Object { $sp.OpenDistance($o, $_ * 15, 2048) }
  $best = 0; $bestV = -1
  for ($i = 0; $i -lt 24; $i++) { $v = [Math]::Min($d[$i], [Math]::Min($d[($i + 23) % 24], $d[($i + 1) % 24])); if ($v -gt $bestV) { $bestV = $v; $best = $i * 15 } }
  return @($best, $bestV, ($d | Measure-Object -Maximum).Maximum)
}

# ---- review existing spawns
$spawns = @($m.Ents | Where-Object { $_.Class -eq 'info_player_deathmatch' })
"== existing info_player_deathmatch: $($spawns.Count)"
foreach ($e in $spawns) {
  $o = $e.Origin; $f = $null; $dn = $sp.FloorBelow($o, [ref]$f)
  $yaw = [double]((($e.Get('angles') ?? '0 0 0') -split ' ')[1]); $ahead = $sp.OpenDistance($o, $yaw, 2048)
  $issues = @()
  if ($sp.HullBlocked($o)) { $issues += 'STUCK' }
  if ($dn -gt 64) { $issues += "floor $([Math]::Round($dn)) below" }
  $av = $sp.AvoidAt($o, 0); if ($av) { $issues += "inside $av" }
  if ($ahead -lt 128) { $issues += "faces obstruction at $([Math]::Round($ahead))" }
  "  ({0,6:0},{1,6:0},{2,6:0}) yaw {3,3:0} ahead {4,5:0} {5}" -f $o[0], $o[1], $o[2], $yaw, $ahead, $(if ($issues) { $issues -join '; ' } else { 'ok' })
}
$need = if ($Add -gt 0) { $Add } else { [Math]::Max(0, $Target - $spawns.Count) }
"== adding $need"
if ($need -eq 0) { [IO.File]::WriteAllText($Out, ''); return }

# ---- candidates
$content = @($m.Ents | Where-Object { $_.Origin -and $_.Class -match '^(weapon_|ammo_|item_|info_player_deathmatch|info_player_start)' } | ForEach-Object { , $_.Origin })
$pickups = @($m.Ents | Where-Object { $_.Origin -and $_.Class -match '^(weapon_|ammo_|item_)' } | ForEach-Object { , $_.Origin })
$bigFloors = @{}; foreach ($f in $m.Faces) { if ($f.Poly -and $f.N[2] -ge 0.7 -and $f.Area -ge $MinFloorArea) { $bigFloors[$f] = 1 } }
# walkable from the items/spawns (steps <= 18 up, drops allowed): a roof next to a pickup is "near content"
# but unreachable, and may even lie outside the sealed world (rimewaste: a spawn there made the map leak)
$samples = $sp.FloorSamples($Step)
$seeds = New-Object 'System.Collections.Generic.List[double[]]'; foreach ($c in $content) { $seeds.Add([double[]]$c) }
$reach = $sp.Reachable($samples, $seeds, $Step)
$cands = New-Object System.Collections.Generic.List[object]
for ($si = 0; $si -lt $samples.Count; $si++) {
  if (-not $reach[$si]) { continue }
  $s = $samples[$si]
  $o = [double[]]@($s[0], $s[1], ($s[2] + 40))
  $near = $false; foreach ($c in $content) { if ([Math]::Abs($c[2] - $o[2]) -le 96 -and (($c[0] - $o[0]) * ($c[0] - $o[0]) + ($c[1] - $o[1]) * ($c[1] - $o[1])) -le $NearContent * $NearContent) { $near = $true; break } }
  if (-not $near) { continue }
  $tooClose = $false; foreach ($c in $pickups) { if ([Math]::Sqrt(($c[0] - $o[0]) * ($c[0] - $o[0]) + ($c[1] - $o[1]) * ($c[1] - $o[1]) + ($c[2] - $o[2]) * ($c[2] - $o[2])) -lt 48) { $tooClose = $true; break } }
  if ($tooClose) { continue }
  $f = $null; $dn = $sp.FloorBelow($o, [ref]$f)
  if (-not $f -or $dn -gt 41 -or -not $bigFloors.ContainsKey($f) -or $f.TexLower -match 'sphinc|water|^!' -or [Retex.MapFile]::ToolTex.Contains($f.TexLower)) { continue }  # tool floor = standing on clip
  if ($sp.HullBlocked($o) -or $sp.AvoidAt($o, $AvoidMargin)) { continue }
  $wedged = $false; foreach ($dxy in @(@(24, 0), @(-24, 0), @(0, 24), @(0, -24))) { if ($sp.HullBlocked([double[]]@(($o[0] + $dxy[0]), ($o[1] + $dxy[1]), $o[2]))) { $wedged = $true; break } }
  if ($wedged) { continue }
  $cands.Add([pscustomobject]@{ O = $o; Floor = $f.TexLower })
}
"candidates after filters: $($cands.Count)"

# ---- farthest-first selection (vertical distance counts double: floors on different levels are far apart)
$taken = New-Object System.Collections.Generic.List[double[]]; foreach ($e in $spawns) { $taken.Add($e.Origin) }
function Dist([double[]]$a, [double[]]$b) { [Math]::Sqrt(($a[0] - $b[0]) * ($a[0] - $b[0]) + ($a[1] - $b[1]) * ($a[1] - $b[1]) + 4 * ($a[2] - $b[2]) * ($a[2] - $b[2])) }
$picked = New-Object System.Collections.Generic.List[object]
while ($picked.Count -lt $need) {
  $best = $null; $bestD = -1
  foreach ($c in $cands) {
    $d = [double]::MaxValue; foreach ($t in $taken) { $x = Dist $c.O $t; if ($x -lt $d) { $d = $x } }
    if ($d -gt $bestD) { $bestD = $d; $best = $c }
  }
  if (-not $best -or $bestD -lt 160) { Write-Warning "only $($picked.Count) spawn(s) fit"; break }
  $yaw = Get-BestYaw $best.O
  if ($yaw[2] -lt $MinOpen) { [void]$cands.Remove($best); continue }
  $best | Add-Member Yaw $yaw[0]; $best | Add-Member Open $yaw[1]; $best | Add-Member Gap $bestD
  $picked.Add($best); $taken.Add($best.O); [void]$cands.Remove($best)
}

$sb = New-Object Text.StringBuilder
foreach ($p in $picked) {
  $o = $p.O
  [void]$sb.Append("{`r`n`"classname`" `"info_player_deathmatch`"`r`n`"origin`" `"$([Math]::Round($o[0]).ToString($inv)) $([Math]::Round($o[1]).ToString($inv)) $([Math]::Round($o[2]).ToString($inv))`"`r`n`"angles`" `"0 $($p.Yaw) 0`"`r`n}`r`n")
  "  + ({0,6:0},{1,6:0},{2,6:0}) yaw {3,3} open {4,5:0} nearest spawn {5,5:0} floor {6}" -f $o[0], $o[1], $o[2], $p.Yaw, $p.Open, $p.Gap, $p.Floor
}
[IO.File]::WriteAllText($Out, $sb.ToString(), [Text.Encoding]::ASCII)
"wrote $($picked.Count) spawn(s) to $Out; total will be $($spawns.Count + $picked.Count)"
