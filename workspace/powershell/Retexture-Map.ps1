<#
.SYNOPSIS
  Texture swap / reskin pass for a Valve220 .map, plus a -Check lint for Cold Ice reskins.
.DESCRIPTION
  Swaps CSV columns (extra columns are ignored, so mined tables such as ai\retexture\seed_swaps.csv
  load directly):
    old,new        texture names (case-insensitive; written back in UPPERCASE like the human reskins)
    fit            0 = keep the face's offsets/scales byte-identical (default; what humans did for ~half
                   of their swaps and never size-fitted). 1 = rescale so the new texture covers the
                   same world area as the old one (panels, crates, sphincters).
    surface        optional region filter: floor | wall | ceiling, optionally with -in / -out, or just
                   in / out. "out" = a vertical ray from the face reaches sky or the void. The most
                   specific matching row wins, so one old texture can go to snow outdoors and to
                   pavement indoors.
                   -OutFraction f (e.g. 0.25): an upward face (floor or slope) whose centre ray is blocked still
                   counts as "out" when at least f of its visible area (sampled every 16 units, points buried in
                   other brushes ignored) is open to the sky, so ground partly under an overhang turns to snow
                   too. 0 = centre ray only (default).
    scale          optional absolute texture scale for the new texture ("2" or "0.5 0.5"); offsets are
                   adjusted to keep the world anchor. See ai\retexture\target_scales.csv. Wins over fit.
  Texture sizes / duplicates come from the WADs in -WadsDir, first-wins in Compile-Map's wads.cfg
  order, so a name that exists in two WADs resolves to the copy hlcsg actually uses (warned).
  -AddonWad <name>  also load wads\<name>.wad after the base WADs (an add-on's own textures, e.g. recoloured
                    cir_* versions built from add-ons\<m>\wads\<m>\*.bmp). Only add-on maps built with
                    Compile-Map -NoWad see it, and only when that list in Compile-Map.psm1 names the WAD.
  info_texlights keys of swapped light textures, and the "_tex" value of light entities (VHLT converts a
  light* entity with "_tex" into a light_surface: that texture emits the entity's light), are renamed to
  the new names automatically (values kept) unless -EntityEdits already handled them or -NoTexlightsRename is given.
  Always run against the untouched original map so the swap stays reproducible.

  Optional fix-up inputs (applied in the same pass, also against the original):
  -FaceOverrides CSV  plane,texture,align   one face, matched by its three-point plane string
                      "( x y z ) ( x y z ) ( x y z )"; align (optional) replaces "[ u ] [ v ] rot su sv".
  -EntityEdits CSV    classname,key,match,newkey,newvalue   match is the current value or *;
                      empty newkey keeps the key, empty newvalue keeps the value (= key rename);
                      newkey "!remove" deletes the whole matching entity (e.g. an infodecal baked by
                      New-DecalOverlay.ps1).
  -AddEntities files  raw entity blocks appended to the end of the map (env_snow, trigger_mp3audio, the
                      icicles from New-Icicles.ps1...). Several files may be given.

  -WaterEntities      move every worldspawn brush whose faces are all liquid ('!' textures) into a func_water
                      entity, one per water surface height (skin -3, WaveHeight 0, rendermode 0; override
                      with -WaterKeys "WaveHeight=2,renderamt=200"). Cold Ice's rain/snow client code needs
                      water to be an entity (cl_dll/rain.cpp prints "Rain error: water is not func_water
                      entity" every frame otherwise). The entities are appended after the original entities.
  Worldspawn always gets "message" "<map name>" (the -Out file name, or -Message) and "MaxRange" "8192"
  (-MaxRange), set when present and inserted after "classname" when missing.
  -Check lints the output (or -In when no -Swaps/-Out is given) for the problems found in review:
  remaining yellow/orange textures, liquid brushes left in worldspawn (WORLD-WATER; WORLD-WATER-MIXED for brushes mixing liquid and solid faces, which -WaterEntities skips), snow-type textures on indoor floors, light textures without a
  lights.rad / info_texlights entry, stale info_texlights keys, warm light/sprite colours, duplicate
  WAD names, non-Cold-Ice sky, worldspawn without "message" / "MaxRange" "8192" (WORLDSPAWN), missing env_snow / trigger_mp3audio / icicles, fewer than 24 spawns.
.EXAMPLE
  pwsh .\powershell\Retexture-Map.ps1 -In orig.map -Out add-ons\frost_party\maps\frost_party\frost_party.map `
    -Swaps .\ai\retexture\frost_party_swaps.csv -SkyName cirnightmont1 -Check
.EXAMPLE
  pwsh .\powershell\Retexture-Map.ps1 -In .\maps\snowyard\snowyard.map -Check
#>
param(
  [Parameter(Mandatory)][string]$In,
  [string]$Out,
  [string]$Swaps,
  [string]$WadsDir = "$PSScriptRoot\..\wads",
  [string]$LightsRad = "$PSScriptRoot\..\maps\lights.rad",
  [string[]]$AddonWad = @(),
  [string]$SkyName,
  [string]$Wad,
  [string]$Message,
  [int]$MaxRange = 8192,
  [string]$FaceOverrides,
  [string]$EntityEdits,
  [string[]]$AddEntities,
  [switch]$NoTexlightsRename,
  [switch]$WaterEntities,
  [string[]]$WaterKeys = @(),
  [switch]$Check,
  [double]$OutFraction = 0,
  [double]$HotThreshold = 0.3
)
$ErrorActionPreference = 'Stop'
if (($Swaps -and -not $Out) -or ($Out -and -not $Swaps)) { throw '-Swaps and -Out go together (omit both to only -Check the input map)' }
if (-not $Swaps -and -not $Check) { throw 'nothing to do: give -Swaps/-Out and/or -Check' }
Add-Type -Path "$PSScriptRoot\Retexture\RetextureLib.cs"
# an add-on WAD mostly holds copies of stock textures; the base copy wins, so those duplicates are expected
$addonWads = [string[]]@($AddonWad | ForEach-Object { $_ -split ',' } | Where-Object { $_ } | ForEach-Object { $_.ToLower() })
$texInfo = [Retex.Wads]::Load((Resolve-Path $WadsDir), [bool]$Check, $addonWads)
$inv = [Globalization.CultureInfo]::InvariantCulture
function F([double]$x) { [Math]::Round($x, 4).ToString('0.####', $inv) }
# Liquid test shared by -WaterEntities and -Check: 'water' = a worldspawn brush whose every face is a liquid
# ('!' texture), which -WaterEntities moves into a func_water; 'mixed' = some liquid faces, some not, which it
# cannot move without turning solid faces into water; '' otherwise.
function Get-WorldLiquid($b) {
  if ($b.Ent.Class -ne 'worldspawn' -or $b.Faces.Count -eq 0) { return '' }
  $n = @($b.Faces | Where-Object { $_.TexLower.StartsWith('!') }).Count
  if ($n -eq 0) { return '' }
  if ($n -eq $b.Faces.Count) { return 'water' } else { return 'mixed' }
}

if ($Swaps) {
  $map = @{}
  foreach ($r in Import-Csv $Swaps) {
    $old = $r.old.ToLower(); if (-not $map.ContainsKey($old)) { $map[$old] = New-Object System.Collections.Generic.List[object] }
    $spec = if ($r.PSObject.Properties['surface'] -and $r.surface) { $r.surface.ToLower().Trim() } else { '' }
    if ($spec -and $spec -notmatch '^((floor|wall|ceiling)(-(in|out))?|in|out|any)$') { throw "bad surface '$spec' for $old" }
    if ($spec -eq 'any') { $spec = '' }
    $surf = if ($spec -match '^(floor|wall|ceiling)') { $matches[1] } else { '' }
    $io = if ($spec -match '(^|-)(in|out)$') { $matches[2] } else { '' }
    $scale = $null
    if ($r.PSObject.Properties['scale'] -and $r.scale) {
      $sp = $r.scale.Trim() -split '\s+'; $scale = @([double]::Parse($sp[0], $inv), [double]::Parse($sp[-1], $inv))
    }
    $map[$old].Add([pscustomobject]@{ new = $r.new.ToLower(); fit = $r.fit; surf = $surf; io = $io; spec = $spec; scale = $scale
        specificity = [int][bool]$surf + [int][bool]$io; row = $r })
  }
  foreach ($rows in $map.Values) {
    foreach ($s in $rows) {
      $ti = $texInfo[$s.new]
      if (-not $ti) { throw "texture $($s.new) is not in any compile WAD" }
      if (@($ti.AlsoIn | Where-Object { $_ -notin $addonWads }).Count) { Write-Warning "$($s.new) exists in $($ti.Wad) and $($ti.AlsoIn -join ', '); hlcsg uses the $($ti.Wad) copy" }
    }
  }
  $needRegion = @($map.Values | ForEach-Object { $_ } | Where-Object { $_.spec }).Count -gt 0
  $faceByLine = @{}
  if ($needRegion) {
    $geo = [Retex.MapFile]::Load((Resolve-Path $In))
    if (@($map.Values | ForEach-Object { $_ } | Where-Object { $_.io }).Count) { $geo.ClassifySky($OutFraction) }
    foreach ($f in $geo.Faces) { $faceByLine[$f.Line] = $f }
  }

  $rx = [regex]'^(\s*\(.*?\)\s*\(.*?\)\s*\(.*?\)\s*)(\S+)(\s*\[\s*)(\S+) (\S+) (\S+) (\S+)(\s*\]\s*\[\s*)(\S+) (\S+) (\S+) (\S+)(\s*\]\s*)(\S+) (\S+) (\S+)(.*)$'
  function PlaneKey([string]$t) { ($t.Trim() -replace '\s+', ' ') }
  $faceOv = @{}; if ($FaceOverrides) { Import-Csv $FaceOverrides | ForEach-Object { $faceOv[(PlaneKey $_.plane)] = $_ } }
  $entEd = @(); if ($EntityEdits) { $entEd = @(Import-Csv $EntityEdits) }
  foreach ($f in $faceOv.Values) { if (-not $texInfo.ContainsKey($f.texture.ToLower())) { throw "override texture $($f.texture) is not in any compile WAD" } }
  $faceHit = @{}; $entHit = @{}; $count = @{}; $ruleHit = @{}; $texlightRenames = New-Object System.Collections.Generic.List[string]
  # texture -> the single replacement used for it (only when unambiguous), for info_texlights renames
  $renameTo = @{}; foreach ($k in $map.Keys) { $news = @($map[$k].new | Sort-Object -Unique); if ($news.Count -eq 1) { $renameTo[$k] = $news[0] } }

  function Select-Rule([string]$old, [int]$lineNo) {
    $rows = $map[$old]
    if ($rows.Count -eq 1 -and -not $rows[0].spec) { return $rows[0] }
    $f = $faceByLine[$lineNo]
    $best = $null
    foreach ($s in $rows) {
      if ($s.surf -and (-not $f -or $f.Surface -ne $s.surf)) { continue }
      if ($s.io -and (-not $f -or ($s.io -eq 'out') -ne $f.SkyAbove)) { continue }
      if (-not $best -or $s.specificity -gt $best.specificity) { $best = $s }
    }
    return $best
  }

  function Convert-Face([string]$l, [int]$lineNo) {
    $m = $rx.Match($l)
    if (-not $m.Success) { return $l }
    $g = $m.Groups; $old = $g[2].Value.ToLower()
    if ($map.ContainsKey($old)) {
      $s = Select-Rule $old $lineNo
      if ($s) {
        $new = $s.new
        if ($s.fit -ne '1' -and -not $s.scale) {
          $l = $g[1].Value + $new.ToUpper() + $l.Substring($g[2].Index + $g[2].Length)
        } else {
          $uo = [double]::Parse($g[7].Value, $inv); $vo = [double]::Parse($g[12].Value, $inv)
          $su = [double]::Parse($g[15].Value, $inv); $sv = [double]::Parse($g[16].Value, $inv)
          if ($s.scale) {
            $nsu = if ($su -lt 0) { -$s.scale[0] } else { $s.scale[0] }; $nsv = if ($sv -lt 0) { -$s.scale[1] } else { $s.scale[1] }
            $uo = $uo * $su / $nsu; $vo = $vo * $sv / $nsv; $su = $nsu; $sv = $nsv
          } else {
            $to = $texInfo[$old]; if (-not $to -or $to.W -le 0) { throw "fit needs the size of $old" }
            $tn = $texInfo[$new]; $ku = $tn.W / $to.W; $kv = $tn.H / $to.H
            $uo = $uo * $ku; $vo = $vo * $kv; $su = $su / $ku; $sv = $sv / $kv
          }
          $l = $g[1].Value + $new.ToUpper() + $g[3].Value + "$($g[4].Value) $($g[5].Value) $($g[6].Value) $(F $uo)" + $g[8].Value +
               "$($g[9].Value) $($g[10].Value) $($g[11].Value) $(F $vo)" + $g[13].Value + "$($g[14].Value) $(F $su) $(F $sv)" + $g[17].Value
        }
        $script:count[$old] = 1 + [int]$script:count[$old]
        [void]$script:swappedLines.Add($lineNo)
        $rk = "$old|$($s.spec)"; $script:ruleHit[$rk] = 1 + [int]$script:ruleHit[$rk]
        $m = $rx.Match($l); $g = $m.Groups
      }
    }
    $key = PlaneKey $g[1].Value
    if ($faceOv.ContainsKey($key)) {
      $o = $faceOv[$key]; $rest = if ($o.align) { ' ' + $o.align.Trim() } else { $l.Substring($g[2].Index + $g[2].Length) }
      $l = $g[1].Value + $o.texture.ToUpper() + $rest
      $script:faceHit[$key] = 1 + [int]$script:faceHit[$key]
    }
    return $l
  }

  function Flush-Entity([Collections.Generic.List[string]]$kv) {
    $cls = ''; foreach ($k in $kv) { if ($k -match '^"classname" "([^"]*)"') { $cls = $matches[1] } }
    for ($i = 0; $i -lt $kv.Count; $i++) {
      if ($kv[$i] -notmatch '^"([^"]*)" "([^"]*)"$') { continue }
      $key = $matches[1]; $val = $matches[2]; $edited = $false
      if ($SkyName -and $cls -eq 'worldspawn' -and $key -eq 'skyname') { $val = $SkyName }
      if ($Wad -and $cls -eq 'worldspawn' -and $key -eq 'wad') { $val = $Wad }
      foreach ($e in $entEd) {
        if ($e.classname -ne $cls -or $e.key -ne $key -or ($e.match -ne '*' -and $e.match -ne $val)) { continue }
        $id = "$($e.classname)|$($e.key)|$($e.match)"; $script:entHit[$id] = 1 + [int]$script:entHit[$id]; $edited = $true
        if ($e.newkey -eq '!remove') { $script:dropEntity = $true; break }
        if ($e.newkey) { $key = $e.newkey }; if ($e.newvalue) { $val = $e.newvalue }
        break
      }
      if (-not $edited -and -not $NoTexlightsRename -and $cls -eq 'info_texlights' -and $renameTo.ContainsKey($key.ToLower())) {
        $nk = $renameTo[$key.ToLower()]; $script:texlightRenames.Add("$key -> $nk"); $key = $nk
      }
      # VHLT turns a light* entity with "_tex" into a light_surface: that texture emits this light. Follow the swap.
      if (-not $edited -and -not $NoTexlightsRename -and $cls -like 'light*' -and $key -eq '_tex' -and $renameTo.ContainsKey($val.ToLower())) {
        $nv = $renameTo[$val.ToLower()].ToUpper(); $script:texlightRenames.Add("$cls _tex $val -> $nv"); $val = $nv
      }
      if ($cls -eq 'worldspawn' -and $key -eq 'message') { $val = $wsMessage; $wsSeen['message'] = 1 }
      if ($cls -eq 'worldspawn' -and $key -eq 'MaxRange') { $val = "$MaxRange"; $wsSeen['MaxRange'] = 1 }
      $kv[$i] = "`"$key`" `"$val`""
    }
    if ($cls -eq 'worldspawn') {
      # every reskin names itself and draws to 8192 units (Cold Ice worldspawn convention)
      $at = 0; for ($i = 0; $i -lt $kv.Count; $i++) { if ($kv[$i] -match '^"classname" ') { $at = $i + 1 } }
      if (-not $wsSeen['MaxRange']) { $kv.Insert($at, "`"MaxRange`" `"$MaxRange`"") }
      if (-not $wsSeen['message']) { $kv.Insert($at, "`"message`" `"$wsMessage`"") }
    }
    foreach ($k in $kv) { [void]$script:sb.Append($k).Append("`r`n") }
    $script:sbLines += $kv.Count
    $kv.Clear()
  }

  $wsMessage = if ($Message) { $Message } else { [IO.Path]::GetFileNameWithoutExtension($Out) }
  $wsSeen = @{}
  $swappedLines = New-Object 'System.Collections.Generic.HashSet[int]'
  $outLineOf = @{}   # input line -> output line (moved water brushes and dropped entities have none)
  $sb = New-Object Text.StringBuilder; $depth = 0; $kv = New-Object 'Collections.Generic.List[string]'; $lineNo = -1
  $dropEntity = $false; $entStart = 0; $entStartLines = 0; $dropped = 0; $sbLines = 0; $entIndex = -1
  # -WaterEntities: worldspawn brushes whose every face is a liquid ('!' texture) move into func_water
  # entities, one per water surface height. The client's rain/snow code (cl_dll/rain.cpp) needs the water
  # to be an entity: it spams "Rain error: water is not func_water entity" for world-brush water.
  $waterAt = @{}; $waterOut = [ordered]@{}; $waterSb = $null
  if ($WaterEntities) {
    $wm = [Retex.MapFile]::Load((Resolve-Path $In))
    foreach ($b in $wm.Brushes) {
      $kind = Get-WorldLiquid $b
      if ($kind -eq 'water') { $waterAt[$b.Line] = [string][int][Math]::Round($b.Max[2]) }
      elseif ($kind -eq 'mixed') { Write-Warning "-WaterEntities skips the worldspawn brush at line $($b.Line + 1): it mixes liquid and solid faces (fix it with -FaceOverrides, then rebuild)" }
    }
  }
  foreach ($l in [IO.File]::ReadLines((Resolve-Path $In))) {
    $lineNo++
    $t = $l.Trim()
    if ($waterSb) {   # inside a world water brush being moved
      if ($t -eq '}') { [void]$waterSb.Append($l).Append("`r`n"); $waterSb = $null; $depth--; continue }
      [void]$waterSb.Append((Convert-Face $l $lineNo)).Append("`r`n"); continue
    }
    if ($t -eq '{') {
      if ($depth -eq 0) { $entStart = $sb.Length; $entStartLines = $sbLines; $dropEntity = $false; $entIndex++ }
      if ($depth -eq 1) { Flush-Entity $kv }
      $depth++
      if ($depth -eq 2 -and $entIndex -eq 0 -and $waterAt.ContainsKey($lineNo)) {
        $z = $waterAt[$lineNo]; if (-not $waterOut.Contains($z)) { $waterOut[$z] = New-Object Text.StringBuilder }
        $waterSb = $waterOut[$z]; [void]$waterSb.Append($l).Append("`r`n"); continue
      }
      [void]$sb.Append($l).Append("`r`n"); $sbLines++; continue
    }
    if ($t -eq '}') {
      if ($depth -eq 1) { Flush-Entity $kv }; $depth--
      if ($depth -eq 0 -and $dropEntity) { $sb.Length = $entStart; $sbLines = $entStartLines; $dropEntity = $false; $dropped++; continue }   # -EntityEdits "!remove"
      [void]$sb.Append($l).Append("`r`n"); $sbLines++; continue
    }
    if ($depth -eq 1 -and $t.StartsWith('"')) { $kv.Add($l); continue }
    $outLineOf[$lineNo] = $sbLines
    [void]$sb.Append((Convert-Face $l $lineNo)).Append("`r`n"); $sbLines++
  }
  $waterKv = [ordered]@{ skin = '-3'; WaveHeight = '0'; rendermode = '0'; renderamt = '255' }
  foreach ($p in @($WaterKeys | ForEach-Object { $_ -split ',' } | Where-Object { $_ })) { $kvp = $p -split '=', 2; $waterKv[$kvp[0].Trim()] = $kvp[1].Trim() }
  foreach ($z in $waterOut.Keys) {
    [void]$sb.Append("{`r`n`"classname`" `"func_water`"`r`n")
    foreach ($k in $waterKv.Keys) { [void]$sb.Append("`"$k`" `"$($waterKv[$k])`"`r`n") }
    [void]$sb.Append($waterOut[$z].ToString()).Append("}`r`n")
    $nb = ([regex]::Matches($waterOut[$z].ToString(), '(?m)^\s*\{\s*$')).Count
    "world water -> func_water: $nb brush(es), surface z $z"
  }
  # pwsh -File passes "a,b" as one string, so split on commas too
  foreach ($ae in @($AddEntities | ForEach-Object { $_ -split ',' } | Where-Object { $_ })) { $extra = (Get-Content $ae -Raw).Trim() -replace "`r?`n", "`r`n"; [void]$sb.Append($extra).Append("`r`n") }
  [IO.File]::WriteAllText($Out, $sb.ToString(), [Text.Encoding]::ASCII)
  $count.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object {
    $old = $_.Key
    $detail = ($ruleHit.Keys | Where-Object { $_.StartsWith("$old|") } | ForEach-Object { $sp = $_.Substring($old.Length + 1); $nw = ($map[$old] | Where-Object { $_.spec -eq $sp } | Select-Object -First 1).new; "$nw$(if ($sp) { " [$sp]" }) x$($ruleHit[$_])" }) -join ', '
    '{0,5} {1} -> {2}' -f $_.Value, $old, $detail
  }
  foreach ($k in $map.Keys) { if (-not $count.ContainsKey($k)) { Write-Warning "swap $k matched no faces" } }
  foreach ($k in $faceOv.Keys) { if ($faceHit.ContainsKey($k)) { "face override: $($faceOv[$k].texture) x$($faceHit[$k])" } else { Write-Warning "face override matched nothing: $k" } }
  foreach ($e in $entEd) { $id = "$($e.classname)|$($e.key)|$($e.match)"; if ($entHit.ContainsKey($id)) { "entity edit: $id x$($entHit[$id])" } else { Write-Warning "entity edit matched nothing: $id" } }
  foreach ($r in $texlightRenames) { "texlight renamed: $r" }
  if ($dropped) { "entities removed (!remove): $dropped" }
  $dupTex = $texlightRenames | Where-Object { $_ -match ' _tex .* -> (\S+)$' } | ForEach-Object { ($_ -split ' -> ')[-1] } | Group-Object | Where-Object Count -gt 1
  foreach ($d in $dupTex) { Write-Warning "$($d.Count) light _tex entities now name $($d.Name); hlrad uses the nearest one per face - keep one (EntityEdits) if their light differs" }
  'total faces swapped: ' + ($count.Values | Measure-Object -Sum).Sum
}

if ($Check) {
  $target = if ($Out) { $Out } else { $In }
  $cm = [Retex.MapFile]::Load((Resolve-Path $target)); $cm.ClassifySky($OutFraction)
  $tools = [Retex.MapFile]::ToolTex
  $issues = New-Object System.Collections.Generic.List[string]
  "`n== check: $target"
  $used = @{}; foreach ($f in $cm.Faces) { $used[$f.TexLower] = 1 + [int]$used[$f.TexLower] }

  # 1. textures that are not in any compile WAD / duplicated names
  foreach ($t in $used.Keys | Sort-Object) {
    if ($tools.Contains($t) -or $t -in 'sky', 'black') { continue }
    $ti = $texInfo[$t]
    if (-not $ti) { $issues.Add("MISSING texture $t ($($used[$t]) faces) is not in any compile WAD") }
    elseif (@($ti.AlsoIn | Where-Object { $_ -notin $addonWads }).Count) { $issues.Add("DUPLICATE $t exists in $($ti.Wad) and $($ti.AlsoIn -join ', '); the $($ti.Wad) copy is used ($($used[$t]) faces)") }
  }
  # 2. hot (yellow/orange) textures still in the map (annotated with what humans did, when mined data exists)
  $cand = @{}; $candFile = Join-Path $PSScriptRoot '..\ai\retexture\swap_candidates.csv'
  if (Test-Path $candFile) { Import-Csv $candFile | ForEach-Object { $cand[$_.old] = $_ } }
  $hot = $used.Keys | Where-Object { $ti = $texInfo[$_]; $ti -and $ti.Hot -ge $HotThreshold -and -not $tools.Contains($_) } | Sort-Object { -$used[$_] }
  foreach ($t in $hot) {
    $hist = if ($cand.ContainsKey($t)) { $c = $cand[$t]; "; reskins: kept in $($c.keptMaps)/$($c.maps) maps$(if ($c.candidates) { ", targets: $($c.candidates)" })" } else { '' }
    $issues.Add(("HOT {0} ({1} faces, {2:P0} yellow/orange) - swap to blue/white/red unless intentional{3}" -f $t, $used[$t], $texInfo[$t].Hot, $hist))
  }
  # 3. snow-type patches on roofed floors surrounded by non-snow floor (Xen mound / ground swaps leak snow into rooms)
  $snowRx = New-Object Text.RegularExpressions.Regex '^(cir_snow|cir_ice|cir_path0[45]|crete_flr_snow|gnd_snow|helpad_snow|cir_floorsnw)'
  $indoor = $cm.FloorIslands($snowRx, 256, 24)
  # after a swap, only snow introduced by the swap is suspect (line numbers are preserved; -AddEntities only appends)
  if ($Swaps) {
    $swappedOut = New-Object 'System.Collections.Generic.HashSet[int]'
    foreach ($ln in $swappedLines) { if ($outLineOf.ContainsKey($ln)) { [void]$swappedOut.Add([int]$outLineOf[$ln]) } }
    $indoor = @($indoor | Where-Object { $swappedOut.Contains($_.Line) })
  } elseif (@($indoor).Count) { $issues.Add('NOTE INDOOR-SNOW below is advisory in check-only mode: it cannot tell swapped snow from human-authored snow') }
  foreach ($g in $indoor | Group-Object { $_.Brush.Line }) {
    $f = $g.Group[0]
    $issues.Add(("INDOOR-SNOW {0} on {1} floor face(s), brush at line {2}, centre ({3:0},{4:0},{5:0}), roof: {6}" -f $f.Tex, $g.Count, ([int]$g.Name + 1), $f.Center[0], $f.Center[1], $f.Center[2], $f.AboveTex))
  }
  # 4. light textures without emission data, stale info_texlights keys
  $rad = @{}
  if (Test-Path $LightsRad) { foreach ($l in Get-Content $LightsRad) { if ($l -match '^\s*([^\s/]+)\s+\d') { $rad[$matches[1].ToLower()] = 1 } } }
  $tl = @{}; foreach ($e in $cm.Ents | Where-Object { $_.Class -eq 'info_texlights' }) { foreach ($kv in $e.KV) { if ($kv.Key -notin 'classname', 'origin') { $tl[$kv.Key.ToLower()] = $kv.Value } } }
  # light* entities with "_tex" (VHLT light_surface): the named texture emits that entity's light
  $texEnt = @{}; foreach ($e in $cm.Ents | Where-Object { $_.Class -like 'light*' -and $_.Get('_tex') }) { $texEnt[$e.Get('_tex').ToLower()] = $e.Get('_light') }
  foreach ($t in $used.Keys | Where-Object { $_ -match '^(\+[0-9a-j])?~' }) {
    if (-not $rad.ContainsKey($t) -and -not $tl.ContainsKey($t) -and -not $texEnt.ContainsKey($t)) { $issues.Add("LIGHT-TEXTURE $t ($($used[$t]) faces) has no lights.rad, info_texlights or light _tex entry - it will not emit") }
  }
  foreach ($k in $tl.Keys) { if (-not $used.ContainsKey($k)) { $issues.Add("TEXLIGHTS key $k is not used by any face (renamed by a swap?)") } }
  foreach ($k in $texEnt.Keys) { if (-not $used.ContainsKey($k)) { $issues.Add("TEXLIGHTS light _tex $k is not used by any face (renamed by a swap?) - that light no longer emits") } }
  # 5. warm light / sprite colours
  function Test-Warm([string]$v) {
    $p = $v -split '\s+'; if ($p.Count -lt 3) { return $false }
    $r = [double]$p[0] / 255; $g = [double]$p[1] / 255; $b = [double]$p[2] / 255
    $mx = [Math]::Max($r, [Math]::Max($g, $b)); $mn = [Math]::Min($r, [Math]::Min($g, $b)); if ($mx -le 0 -or ($mx - $mn) / $mx -lt 0.3) { return $false }
    $h = if ($mx -eq $r) { 60 * ((($g - $b) / ($mx - $mn)) % 6) } elseif ($mx -eq $g) { 60 * (($b - $r) / ($mx - $mn) + 2) } else { 60 * (($r - $g) / ($mx - $mn) + 4) }
    if ($h -lt 0) { $h += 360 }; return ($h -ge 15 -and $h -le 65)
  }
  foreach ($spec in @(@('light', '_light'), @('light_spot', '_light'), @('light_environment', '_light'), @('env_sprite', 'rendercolor'), @('env_glow', 'rendercolor'), @('env_beam', 'rendercolor'), @('env_laser', 'rendercolor'))) {
    $warm = @($cm.Ents | Where-Object { $_.Class -eq $spec[0] -and $_.Get($spec[1]) -and (Test-Warm $_.Get($spec[1])) })
    foreach ($g in $warm | Group-Object { $_.Get($spec[1]) }) { $issues.Add("WARM $($spec[0]) $($spec[1]) `"$($g.Name)`" x$($g.Count) - Cold Ice uses white/blue (light_environment usually 170 255 255)") }
  }
  # 5b. world-brush water: Cold Ice's rain/snow client code needs liquids to be func_water entities
  #     Same predicate as -WaterEntities (Get-WorldLiquid), so its advice clears the finding; mixed brushes need a hand fix.
  $liquidOf = { param($set) ($set | ForEach-Object { $_.Faces } | Where-Object { $_.TexLower.StartsWith('!') } | ForEach-Object { $_.TexLower } | Sort-Object -Unique) -join ', ' }
  $worldWater = @($cm.Brushes | Where-Object { (Get-WorldLiquid $_) -eq 'water' })
  if ($worldWater.Count) {
    $issues.Add("WORLD-WATER $($worldWater.Count) worldspawn brush(es) of liquid ($(& $liquidOf $worldWater)) - snow/rain spams 'Rain error: water is not func_water entity'; use -WaterEntities")
  }
  $mixedWater = @($cm.Brushes | Where-Object { (Get-WorldLiquid $_) -eq 'mixed' })
  if ($mixedWater.Count) {
    $lines = ($mixedWater | Select-Object -First 5 | ForEach-Object { $_.Line + 1 }) -join ', '
    $issues.Add("WORLD-WATER-MIXED $($mixedWater.Count) worldspawn brush(es) mixing liquid ($(& $liquidOf $mixedWater)) and solid faces (brush lines $lines$(if ($mixedWater.Count -gt 5) { ', ...' })) - -WaterEntities cannot move them; give every face the liquid or none with -FaceOverrides")
  }
  # 6. world conventions
  $ws = $cm.Ents | Where-Object { $_.Class -eq 'worldspawn' } | Select-Object -First 1
  if ($ws -and (-not $ws.Get('message') -or $ws.Get('MaxRange') -ne '8192')) { $issues.Add("WORLDSPAWN message `"$($ws.Get('message'))`", MaxRange `"$($ws.Get('MaxRange'))`" - want the map name and 8192 (set by -Out)") }
  if ($ws -and $ws.Get('skyname') -notmatch '^cir') { $issues.Add("SKY `"$($ws.Get('skyname'))`" is not a Cold Ice sky (cirdaymont1, cirnightmont1, cirduskmont1, cirsnowlake1)") }
  if (-not ($cm.Ents | Where-Object { $_.Class -in 'env_snow', 'func_snow', 'env_rain' })) { $issues.Add('NO-WEATHER no env_snow (most Cold Ice maps have one)') }
  if (-not ($cm.Ents | Where-Object { $_.Class -eq 'trigger_mp3audio' })) { $issues.Add('NO-MUSIC no trigger_mp3audio') }
  $nSpawn = @($cm.Ents | Where-Object { $_.Class -eq 'info_player_deathmatch' }).Count
  if ($nSpawn -lt 24) { $issues.Add("SPAWNS only $nSpawn info_player_deathmatch; Cold Ice maps carry at least 24 (New-Spawns.ps1 adds them)") }
  if (-not $used.ContainsKey('{icicle1')) { $issues.Add('NO-ICICLES no {ICICLE1 strips under outdoor roof edges (New-Icicles.ps1 places a few)') }

  if ($issues.Count) { $issues | ForEach-Object { "  $_" } } else { '  no issues' }
  "== $($issues.Count) finding(s)"
}
