<#
.SYNOPSIS
  Mine original -> Cold Ice texture swap pairs from map folders that hold both versions.
.DESCRIPTION
  Every folder under -MapsDir with more than one .map is a pair: <folder>.map is the final Cold Ice
  reskin, every other .map is an original. Faces are paired geometrically (same plane + largest
  overlap of the rebuilt face polygons, see Retexture\RetextureLib.cs), so re-saved, split or merged
  brushes still pair; added/removed geometry simply does not pair.

  Writes (under -OutDir, default ai\retexture):
    mined\<final>.pairs.csv   per-map old,new,region,faces,area,aligned
    mined\summary.md          coverage, entity changes (sky, snow, music, light/sprite colours) and
                              the leave-one-map-out evaluation of the consensus table
    pairs_mined.csv           all pairs aggregated over the reskin maps
    default_swaps.csv         consensus swap table in Retexture-Map.ps1 format
                              (old,new,fit,group,surface,confidence,maps,share)
    review_pairs.csv          old textures with no clear consensus

  Regions: floor | wall | ceiling (face normal) + -in | -out (vertical ray from the face hits sky or
  nothing = out). Maps whose original is already mostly Cold Ice textures are treated as revisions:
  reported, but left out of the consensus.
.EXAMPLE
  pwsh .\powershell\Find-RetexturePairs.ps1
#>
param(
  [string]$MapsDir = "$PSScriptRoot\..\maps",
  [string]$WadsDir = "$PSScriptRoot\..\wads",
  [string]$OutDir = "$PSScriptRoot\..\ai\retexture",
  [double]$MinShare = 0.6,
  [double]$MinRegionShare = 0.7,
  [string[]]$Only
)
$ErrorActionPreference = 'Stop'
Add-Type -Path "$PSScriptRoot\Retexture\RetextureLib.cs"
$inv = [Globalization.CultureInfo]::InvariantCulture
$tex = [Retex.Wads]::Load((Resolve-Path $WadsDir), $true)
$tools = [Retex.MapFile]::ToolTex
$minedDir = Join-Path $OutDir 'mined'; New-Item -ItemType Directory $minedDir -Force | Out-Null

function Get-Origin($e, [double[]]$shift) {
  $o = $e.Origin; if (-not $o) { return $null }
  if ($shift) { return [double[]]@(($o[0] + $shift[0]), ($o[1] + $shift[1]), ($o[2] + $shift[2])) } else { return $o }
}
function Find-Near($list, [double[]]$p, [double]$tol) {
  $best = $null; $bd = $tol
  foreach ($x in $list) { $q = $x.P; $dd = [Math]::Sqrt(($q[0]-$p[0])*($q[0]-$p[0]) + ($q[1]-$p[1])*($q[1]-$p[1]) + ($q[2]-$p[2])*($q[2]-$p[2])); if ($dd -le $bd) { $bd = $dd; $best = $x } }
  return $best
}
function Is-CiTexture([string]$t) { $i = $tex[$t]; return ($t -match '^[{!+~-]?\d?~?(cir?_|ci_|bir_)' -or ($i -and $i.Wad -in 'coldice', 'glacialcore', 'datafloe', 'spacepirate', 'storm', 'icerink')) }

$pairs = foreach ($dir in Get-ChildItem $MapsDir -Directory) {
  $maps = @(Get-ChildItem $dir.FullName -Filter *.map)
  if ($maps.Count -lt 2) { continue }
  $final = $maps | Where-Object { $_.BaseName -eq $dir.Name }
  if (-not $final) { Write-Warning "$($dir.Name): no $($dir.Name).map, skipped"; continue }
  foreach ($o in $maps | Where-Object { $_.BaseName -ne $dir.Name }) { [pscustomobject]@{ Final = $final; Orig = $o } }
}
if ($Only) { $pairs = $pairs | Where-Object { $_.Final.BaseName -in $Only } }

$all = New-Object System.Collections.Generic.List[object]
$scaleVotes = @{}   # texture -> "su sv" -> faces, over every final map (how each target is usually drawn)
$report = New-Object System.Collections.Generic.List[object]
$entNotes = [ordered]@{}

foreach ($p in $pairs) {
  $name = $p.Final.BaseName; $sw = [Diagnostics.Stopwatch]::StartNew()
  $om = [Retex.MapFile]::Load($p.Orig.FullName); $fm = [Retex.MapFile]::Load($p.Final.FullName)
  $off = [Retex.Matcher]::DetectOffset($om, $fm)
  $matches = [Retex.Matcher]::Match($om, $fm, $off, 1.0)
  if (($off | Where-Object { $_ -ne 0 })) {
    # a detected shift must beat no shift at all
    $m0 = [Retex.Matcher]::Match($om, $fm, [double[]]@(0, 0, 0), 1.0)
    if ((($m0 | ForEach-Object { $_.F.Area * $_.Frac }) | Measure-Object -Sum).Sum -ge (($matches | ForEach-Object { $_.F.Area * $_.Frac }) | Measure-Object -Sum).Sum) { $matches = $m0; $off = [double[]]@(0, 0, 0) }
  }
  $fm.ClassifySky()
  foreach ($f in $fm.Faces) {
    if (-not $f.Poly -or $tools.Contains($f.TexLower) -or $f.TexLower -eq 'sky') { continue }
    if (-not $scaleVotes.ContainsKey($f.TexLower)) { $scaleVotes[$f.TexLower] = @{ maps = @{} } }
    $sk = '{0} {1}' -f [Math]::Round([Math]::Abs($f.SU), 2).ToString($inv), [Math]::Round([Math]::Abs($f.SV), 2).ToString($inv)
    $scaleVotes[$f.TexLower][$sk] = 1 + [int]$scaleVotes[$f.TexLower][$sk]; $scaleVotes[$f.TexLower].maps[$name] = 1
  }

  $agg = @{}; $finArea = 0.0; $matchArea = 0.0; $origCi = 0.0; $origAll = 0.0
  foreach ($f in $fm.Faces) { if ($f.Poly -and $f.Area -ge 1 -and -not $tools.Contains($f.TexLower)) { $finArea += $f.Area } }
  foreach ($f in $om.Faces) { if ($f.Poly -and -not $tools.Contains($f.TexLower) -and $f.TexLower -ne 'sky') { $origAll += $f.Area; if (Is-CiTexture $f.TexLower) { $origCi += $f.Area } } }
  foreach ($m in $matches) {
    $old = $m.O.TexLower; $new = $m.F.TexLower
    if ($tools.Contains($new) -and $tools.Contains($old)) { continue }
    $a = $m.F.Area * $m.Frac
    if (-not $tools.Contains($new)) { $matchArea += $a }
    $region = $fm.Region($m.F)
    $k = "$old|$new|$region"
    if (-not $agg.ContainsKey($k)) { $agg[$k] = [pscustomobject]@{ map = $name; old = $old; new = $new; region = $region; faces = 0; area = 0.0; aligned = 0 } }
    $r = $agg[$k]; $r.faces++; $r.area += $a
    if ([Retex.Matcher]::SameAlignment($m.O, $m.F)) { $r.aligned++ }
  }
  $rows = $agg.Values | Sort-Object area -Descending
  $rows | Select-Object old, new, region, faces, @{n = 'area'; e = { [Math]::Round($_.area) } }, aligned |
    Export-Csv (Join-Path $minedDir "$name.pairs.csv") -NoTypeInformation
  $revision = $origAll -gt 0 -and ($origCi / $origAll) -gt 0.25
  foreach ($r in $rows) { $r | Add-Member revision $revision; $all.Add($r) }

  # entity changes
  $ow = $om.Ents | Where-Object { $_.Class -eq 'worldspawn' } | Select-Object -First 1
  $fw = $fm.Ents | Where-Object { $_.Class -eq 'worldspawn' } | Select-Object -First 1
  $notes = New-Object System.Collections.Generic.List[string]
  $notes.Add("sky ``$($ow.Get('skyname'))`` -> ``$($fw.Get('skyname'))``")
  foreach ($cls in 'env_snow', 'env_rain', 'env_fog') {
    $nO = @($om.Ents | Where-Object { $_.Class -eq $cls }).Count; $nF = @($fm.Ents | Where-Object { $_.Class -eq $cls }).Count
    if ($nO -ne $nF) { $notes.Add("$cls $nO -> $nF") }
  }
  $mp3 = @($fm.Ents | Where-Object { $_.Class -eq 'trigger_mp3audio' } | ForEach-Object { $_.Get('message') })
  if ($mp3) { $notes.Add("music $($mp3 -join ', ')") }
  $tl = $fm.Ents | Where-Object { $_.Class -eq 'info_texlights' }
  if ($tl) { $notes.Add('info_texlights ' + (($tl.KV | Where-Object { $_.Key -notin 'classname', 'origin' } | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; ')) }
  foreach ($spec in @(@('light', '_light'), @('light_spot', '_light'), @('light_environment', '_light'), @('env_sprite', 'rendercolor'), @('env_glow', 'rendercolor'))) {
    $cls = $spec[0]; $key = $spec[1]
    $ol = @($om.Ents | Where-Object { $_.Class -eq $cls -and $_.Origin } | ForEach-Object { [pscustomobject]@{ P = (Get-Origin $_ $off); V = $_.Get($key) } })
    $changes = @{}
    foreach ($e in $fm.Ents | Where-Object { $_.Class -eq $cls -and $_.Origin }) {
      $n = Find-Near $ol $e.Origin 24; if (-not $n) { continue }
      $v = $e.Get($key); if ($n.V -ne $v) { $changes["$($n.V) -> $v"] = 1 + [int]$changes["$($n.V) -> $v"] }
    }
    foreach ($c in $changes.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 6) { $notes.Add("$cls $key $($c.Key) (x$($c.Value))") }
  }
  $entNotes[$name] = $notes

  $report.Add([pscustomobject]@{
      map = $name; orig = $p.Orig.BaseName; offset = ($off -join ' '); origFaces = $om.Faces.Count; finalFaces = $fm.Faces.Count
      matchedFaces = $matches.Count; ciShare = if ($origAll) { $origCi / $origAll } else { 0 }; coverage = if ($finArea) { $matchArea / $finArea } else { 0 }; revision = $revision; ms = $sw.ElapsedMilliseconds })
  Write-Host ("{0,-16} <- {1,-14} offset [{2}] coverage {3:P0} ci-orig {6:P0}{4} ({5} ms)" -f $name, $p.Orig.BaseName, ($off -join ' '), $report[-1].coverage,   $(if ($revision) { ' REVISION' } else { '' }), $sw.ElapsedMilliseconds, $report[-1].ciShare)
}

# ---- consensus ---------------------------------------------------------------------------------
# Human swaps are chosen per map (the same source texture goes to different cir_* textures in different
# maps), so there is no reliable 1:1 table. What generalises: whether a texture gets kept or changed,
# and the menu of targets humans picked. One vote per map (its majority by faces); faces, not area.
function Get-Family([string]$t) { ($t -replace '^[{!+~-]?[0-9a]?~?', '' -replace '[0-9]+[a-z]?$', '' -replace '[0-9]+$', '') }
function Get-Votes($rows) {
  $out = @{}
  foreach ($g in $rows | Where-Object { -not $tools.Contains($_.old) -and $_.old -ne 'sky' } | Group-Object old) {
    $perMap = foreach ($mg in $g.Group | Group-Object map) {
      $byNew = $mg.Group | Group-Object new | Sort-Object { ($_.Group | Measure-Object faces -Sum).Sum } -Descending
      $chg = $mg.Group | Where-Object { $_.new -ne $_.old -and -not $tools.Contains($_.new) } | Group-Object new | Sort-Object { ($_.Group | Measure-Object faces -Sum).Sum } -Descending | Select-Object -First 1
      [pscustomobject]@{ map = $mg.Name; top = $byNew[0].Name; kept = $byNew[0].Name -eq $g.Name; change = $(if ($chg) { $chg.Name } else { $null }); faces = ($mg.Group | Measure-Object faces -Sum).Sum
        regions = (($mg.Group | Group-Object region | Sort-Object { ($_.Group | Measure-Object faces -Sum).Sum } -Descending | Select-Object -First 2).Name -join ' ') }
    }
    $perMap = @($perMap); $n = $perMap.Count; $kept = @($perMap | Where-Object kept).Count
    $verdict = if ($n -ge 2) { if ($kept / $n -ge 0.75) { 'keep' } elseif ($kept / $n -le 0.25) { 'change' } else { 'mixed' } } else { if ($kept) { 'single-keep' } else { 'single-change' } }
    $targets = $perMap | Where-Object change | Group-Object change | Sort-Object Count, { ($_.Group | Measure-Object faces -Sum).Sum } -Descending
    $out[$g.Name] = [pscustomobject]@{ old = $g.Name; maps = $n; keptMaps = $kept; verdict = $verdict; faces = ($perMap | Measure-Object faces -Sum).Sum
      target = $(if ($targets) { $targets[0].Name } else { $null }); targetMaps = $(if ($targets) { $targets[0].Count } else { 0 })
      targets = $targets; perMap = $perMap }
  }
  return $out
}
function Get-Seed($votes) {
  foreach ($v in $votes.Values) {
    if (-not $v.target) { continue }
    $conf = switch ($v.verdict) { 'change' { if ($v.targetMaps -ge 2) { 'high' } else { 'medium' } } 'single-change' { if ($v.faces -ge 5) { 'low' } else { $null } } default { $null } }
    if ($conf) { [pscustomobject]@{ old = $v.old; new = $v.target; confidence = $conf; v = $v } }
  }
}

$reskin = @($all | Where-Object { -not $_.revision })
$votes = Get-Votes $reskin
$seed = @(Get-Seed $votes)

# leave-one-map-out: verdicts + seed from the other maps, scored on this map (face weighted)
$eval = foreach ($m in $reskin.map | Sort-Object -Unique) {
  $mine = @($reskin | Where-Object { $_.map -eq $m -and -not $tools.Contains($_.old) -and -not $tools.Contains($_.new) -and $_.old -ne 'sky' -and $_.new -ne 'sky' })
  $v2 = Get-Votes @($reskin | Where-Object { $_.map -ne $m }); $s2 = @{}; foreach ($x in Get-Seed $v2) { $s2[$x.old] = $x.new }
  $tot = 0; $known = 0; $dec = 0; $chg = 0; $chgCov = 0; $chgFam = 0; $chgExact = 0; $keepTot = 0; $keepOk = 0
  foreach ($x in $mine) {
    $w = $x.faces; $tot += $w; $v = $v2[$x.old]
    $human = $x.new -ne $x.old
    if ($v) {
      $known += $w
      $pred = $v.verdict -in 'change', 'single-change' -or ($v.verdict -eq 'mixed' -and $v.keptMaps / $v.maps -lt 0.5)
      if ($pred -eq $human) { $dec += $w }
    }
    if ($human) {
      $chg += $w
      if ($s2.ContainsKey($x.old)) { $chgCov += $w; if ($s2[$x.old] -eq $x.new) { $chgExact += $w }; if ((Get-Family $s2[$x.old]) -eq (Get-Family $x.new)) { $chgFam += $w } }
    } else { $keepTot += $w; if (-not $s2.ContainsKey($x.old)) { $keepOk += $w } }
  }
  [pscustomobject]@{ map = $m; known = $known / [Math]::Max(1, $tot); decision = $dec / [Math]::Max(1, $known); changedShare = $chg / [Math]::Max(1, $tot)
    seedCovers = $chgCov / [Math]::Max(1, $chg); seedExact = $chgExact / [Math]::Max(1, $chgCov); seedFamily = $chgFam / [Math]::Max(1, $chgCov); keepSafe = $keepOk / [Math]::Max(1, $keepTot) }
}

# what drives a change: region and how "hot" (yellow/orange) the source texture is
$drivers = New-Object System.Collections.Generic.List[string]
$base = @($reskin | Where-Object { -not $tools.Contains($_.old) -and -not $tools.Contains($_.new) -and $_.old -ne 'sky' -and $_.new -ne 'sky' })
foreach ($rg in $base | Group-Object region | Sort-Object Name) {
  $f = ($rg.Group | Measure-Object faces -Sum).Sum; $c = ($rg.Group | Where-Object { $_.old -ne $_.new } | Measure-Object faces -Sum).Sum
  $drivers.Add(("{0}: {1:P0} of {2} faces changed" -f $rg.Name, ($c / [Math]::Max(1, $f)), $f))
}
foreach ($band in @(@('hot >= 0.30', 0.3, 9.0), @('hot 0.10-0.30', 0.1, 0.3), @('hot < 0.10', -1.0, 0.1))) {
  $lo = $band[1]; $hi = $band[2]
  $sel = @($base | Where-Object { $ti = $tex[$_.old]; $ti -and $ti.Hot -ge $lo -and $ti.Hot -lt $hi })
  $f = ($sel | Measure-Object faces -Sum).Sum; $c = ($sel | Where-Object { $_.old -ne $_.new } | Measure-Object faces -Sum).Sum
  $drivers.Add(("source {0}: {1:P0} of {2} faces changed" -f $band[0], ($c / [Math]::Max(1, $f)), $f))
}$fam = $base | Where-Object { $_.old -ne $_.new } | Group-Object { "$(Get-Family $_.old) -> $(Get-Family $_.new)" } | Sort-Object { ($_.Group | Measure-Object faces -Sum).Sum } -Descending | Select-Object -First 40

# ---- outputs -------------------------------------------------------------------------------------
$reskin | Group-Object old, new | ForEach-Object {
  $g = $_.Group; $old = $g[0].old; $new = $g[0].new
  $ti = $tex[$new]; $to = $tex[$old]
  [pscustomobject]@{
    old = $old; new = $new; faces = ($g | Measure-Object faces -Sum).Sum; area = [Math]::Round(($g | Measure-Object area -Sum).Sum)
    mapCount = @($g.map | Sort-Object -Unique).Count; maps = (@($g.map | Sort-Object -Unique) -join ' ')
    regions = (($g | Group-Object region | Sort-Object { ($_.Group | Measure-Object faces -Sum).Sum } -Descending | ForEach-Object { $_.Name }) -join ' ')
    alignedShare = [Math]::Round(($g | Measure-Object aligned -Sum).Sum / [Math]::Max(1, ($g | Measure-Object faces -Sum).Sum), 2)
    newWad = if ($ti) { $ti.Wad } else { 'MISSING' }; oldHot = if ($to) { [Math]::Round($to.Hot, 2) } else { '' }; newHot = if ($ti) { [Math]::Round($ti.Hot, 2) } else { '' }
  } } | Sort-Object old, @{e = 'faces'; Descending = $true } | Export-Csv (Join-Path $OutDir 'pairs_mined.csv') -NoTypeInformation

$votes.Values | Sort-Object @{e = 'faces'; Descending = $true } | ForEach-Object {
  $to = $tex[$_.old]
  [pscustomobject]@{ old = $_.old; verdict = $_.verdict; maps = $_.maps; keptMaps = $_.keptMaps; faces = $_.faces
    oldHot = if ($to) { [Math]::Round($to.Hot, 2) } else { '' }
    candidates = (($_.targets | ForEach-Object { "{0} [{1}]" -f $_.Name, (@($_.Group.map) -join ' ') }) -join ' | ')
    keptIn = ((@($_.perMap | Where-Object kept).map) -join ' ')
    regions = ((@($_.perMap.regions) -join ' ' -split ' ' | Group-Object | Sort-Object Count -Descending | Select-Object -First 3).Name -join ' ') } } |
  Export-Csv (Join-Path $OutDir 'swap_candidates.csv') -NoTypeInformation

$seed | Sort-Object old | ForEach-Object {
  $ti = $tex[$_.new]
  [pscustomobject]@{ old = $_.old; new = $_.new; fit = 0; group = $(if (-not $ti) { 'mined-MISSING-TEXTURE' } elseif ($ti.AlsoIn.Count) { "mined-DUPLICATE-NAME($($ti.Wad) wins over $($ti.AlsoIn -join ','))" } else { 'mined' })
    surface = ''; confidence = $_.confidence; maps = ((@($_.v.targets[0].Group.map)) -join ' ')
    alternatives = ((@($_.v.targets | Select-Object -Skip 1 | ForEach-Object { $_.Name })) -join ' ') } } |
  Export-Csv (Join-Path $OutDir 'seed_swaps.csv') -NoTypeInformation
$scaleVotes.GetEnumerator() | Where-Object { $_.Key -match '^[{!+~-]?[0-9a]?~?(cir|ci_|bir_)' -or $tex[$_.Key].Wad -in 'coldice', 'glacialcore', 'datafloe', 'spacepirate', 'storm', 'icerink' } | ForEach-Object {
  $v = $_.Value; $ks = @($v.Keys | Where-Object { $_ -ne 'maps' }); $tot = ($ks | ForEach-Object { $v[$_] } | Measure-Object -Sum).Sum
  $top = @($ks | Sort-Object { $v[$_] } -Descending | Select-Object -First 3)
  [pscustomobject]@{ texture = $_.Key; typicalScale = $top[0]; share = [Math]::Round($v[$top[0]] / $tot, 2); faces = $tot; mapCount = $v.maps.Count
    others = (($top | Select-Object -Skip 1 | ForEach-Object { "$_ ($([Math]::Round($v[$_] / $tot, 2)))" }) -join ', ') }
} | Sort-Object texture | Export-Csv (Join-Path $OutDir 'target_scales.csv') -NoTypeInformation
Remove-Item (Join-Path $OutDir 'default_swaps.csv'), (Join-Path $OutDir 'review_pairs.csv') -ErrorAction Ignore
$md = New-Object Text.StringBuilder
[void]$md.AppendLine("# Mined retexture pairs`n`nGenerated by ``powershell/Find-RetexturePairs.ps1`` - do not edit by hand.`n")
[void]$md.AppendLine("## Coverage`n`nShare of the final map's (non-tool) face area that paired with an original face.`n")
[void]$md.AppendLine('| final | original | offset | faces orig/final | paired | coverage | note |'); [void]$md.AppendLine('|---|---|---|---|---|---|---|')
foreach ($r in $report) { [void]$md.AppendLine(("| {0} | {1} | {2} | {3}/{4} | {5} | {6:P0} | {7} |" -f $r.map, $r.orig, $r.offset, $r.origFaces, $r.finalFaces, $r.matchedFaces, $r.coverage, $(if ($r.revision) { 'revision (cir->cir), excluded' } elseif ($r.coverage -lt 0.3) { 'low coverage' } else { '' }))) }
[void]$md.AppendLine("`n## Leave-one-map-out evaluation`n`nVerdicts and seed table mined from the other maps, scored on this map's paired faces (face weighted). ``known``: faces whose source texture appears in another map. ``decision``: keep-vs-change verdict agrees with the human (on known faces). ``changed``: share of faces the human changed. ``seed covers``: of those, share with a seed rule; ``exact``/``family``: seed target equals the human texture / its family. ``keep safe``: faces the human kept that the seed leaves alone.`n")
[void]$md.AppendLine('| map | known | decision | changed | seed covers | exact | family | keep safe |'); [void]$md.AppendLine('|---|---|---|---|---|---|---|---|')
foreach ($e in $eval) { [void]$md.AppendLine(("| {0} | {1:P0} | {2:P0} | {3:P0} | {4:P0} | {5:P0} | {6:P0} | {7:P0} |" -f $e.map, $e.known, $e.decision, $e.changedShare, $e.seedCovers, $e.seedExact, $e.seedFamily, $e.keepSafe)) }
$mean = @{}; foreach ($k in 'known', 'decision', 'changedShare', 'seedCovers', 'seedExact', 'seedFamily', 'keepSafe') { $mean[$k] = ($eval | Measure-Object $k -Average).Average }
[void]$md.AppendLine(("| **mean** | {0:P0} | **{1:P0}** | {2:P0} | {3:P0} | **{4:P0}** | **{5:P0}** | **{6:P0}** |" -f $mean.known, $mean.decision, $mean.changedShare, $mean.seedCovers, $mean.seedExact, $mean.seedFamily, $mean.keepSafe))
[void]$md.AppendLine("`n## What drives a change`n")
foreach ($d in $drivers) { [void]$md.AppendLine("- $d") }
[void]$md.AppendLine("`n## Family translations (changed faces, all maps)`n")
[void]$md.AppendLine('| old family -> new family | faces | maps |'); [void]$md.AppendLine('|---|---|---|')
foreach ($f in $fam) { [void]$md.AppendLine(("| {0} | {1} | {2} |" -f $f.Name, ($f.Group | Measure-Object faces -Sum).Sum, (@($f.Group.map | Sort-Object -Unique) -join ' '))) }
$vc = $votes.Values | Group-Object verdict | ForEach-Object { "$($_.Name) $($_.Count)" }
[void]$md.AppendLine("`n## Verdicts`n`n$($vc -join ', ') source textures (``swap_candidates.csv``); $($seed.Count) seed rules (``seed_swaps.csv``).`n")
[void]$md.AppendLine("## Entity changes per map`n")
foreach ($k in $entNotes.Keys) { [void]$md.AppendLine("- **$k**: " + ($entNotes[$k] -join '; ')) }
[IO.File]::WriteAllText((Join-Path $minedDir 'summary.md'), $md.ToString())
"verdicts: $(($votes.Values | Group-Object verdict | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '); seed rules: $($seed.Count); LOMO decision {0:P1}, seed covers {1:P1} exact {2:P1} family {3:P1}, keep safe {4:P1}" -f $mean.decision, $mean.seedCovers, $mean.seedExact, $mean.seedFamily, $mean.keepSafe
