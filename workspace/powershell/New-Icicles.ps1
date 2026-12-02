<#
.SYNOPSIS
  Place a few {ICICLE1 strips under outdoor roof edges / ledges of a map (the Cold Ice winter touch).
.DESCRIPTION
  Finds outdoor overhang edges (Retex.MapFile.FindLedgeEdges): a horizontal underside face of a solid
  brush meeting a vertical face of the same brush whose top is open to the sky, with the strip volume,
  the air below and the air in front clear. This is how the human strips in ice_pit sit (on
  snark_pit's geometry it finds 23 of the 25 places a human used).

  Candidates are filtered (drop to the ground between -MinDrop and -MaxDrop, so lintels just above
  head height and edges over the void are skipped), de-duplicated, scored (longer runs, roof edges
  whose brush top is open to the sky, drops near 256) and picked greedily at least -MinSpacing apart,
  up to -Max strips of at most -MaxLength each: sparingly, as the maintainer asked.

  Each strip is its own func_illusionary (rendermode 4, renderamt 200, like ice_pit): a brush
  -Depth (4) deep and -Height (30) tall, flush with the wall face, its top at the underside, with
  {ICICLE1 on the two broad faces (texture top row aligned to the underside) and {INVISIBLE elsewhere.

  Output: an entity file for Retexture-Map.ps1 -AddEntities, and a candidates CSV (id, chosen,
  position, length, drop, wall texture) for review. Re-run with -Pick / -Exclude ids to adjust.
.EXAMPLE
  pwsh .\powershell\New-Icicles.ps1 -In add-ons\frost_party\maps\frost_party\frost_party.map `
    -Out .\ai\retexture\frost_party_icicles.ent
#>
param(
  [Parameter(Mandatory)][string]$In,
  [Parameter(Mandatory)][string]$Out,
  [string]$CandidatesCsv,
  [int]$Max = 8,
  [double]$MinSpacing = 512,
  [double]$MinLength = 64,
  [double]$MaxLength = 320,
  [double]$MinDrop = 160,
  [double]$MaxDrop = 1024,
  [double]$Height = 30,
  [double]$Depth = 4,
  [int[]]$Pick,
  [int[]]$Exclude
)
$ErrorActionPreference = 'Stop'
Add-Type -Path "$PSScriptRoot\Retexture\RetextureLib.cs"
$inv = [Globalization.CultureInfo]::InvariantCulture
function F([double]$x) { [Math]::Round($x, 3).ToString('0.###', $inv) }
if (-not $CandidatesCsv) { $CandidatesCsv = [IO.Path]::ChangeExtension($Out, '.csv') }

$m = [Retex.MapFile]::Load((Resolve-Path $In)); $m.ClassifySky()
$edges = @($m.FindLedgeEdges($MinLength, $Height, $Depth))

# de-duplicate runs on the same line (adjacent brushes, both faces of a shared edge)
$cands = New-Object System.Collections.Generic.List[object]
foreach ($e in $edges | Sort-Object Length -Descending) {
  $u = [Retex.V3]::Sub($e.P1, $e.P0); $u = [Retex.V3]::Mul($u, 1 / [Retex.V3]::Len($u))
  $dup = $false
  foreach ($c in $cands) {
    if ([Math]::Abs($c.E.Z - $e.Z) -gt 1 -or [Retex.V3]::Dot($c.E.N, $e.N) -lt 0.99) { continue }
    if ([Math]::Abs([Retex.V3]::Dot($c.E.N, [Retex.V3]::Sub($e.P0, $c.E.P0))) -gt 8) { continue }
    $a0 = [Retex.V3]::Dot($c.U, [Retex.V3]::Sub($e.P0, $c.E.P0)); $a1 = [Retex.V3]::Dot($c.U, [Retex.V3]::Sub($e.P1, $c.E.P0))
    if ([Math]::Max($a0, $a1) -gt 0 -and [Math]::Min($a0, $a1) -lt $c.E.Length) { $dup = $true; break }
  }
  if ($dup) { continue }
  $roof = @($e.Brush.Faces | Where-Object { $_.Surface -eq 'floor' -and $_.SkyAbove }).Count -gt 0
  $ok = $e.Drop -ge $MinDrop -and $e.Drop -le $MaxDrop
  $score = [Math]::Min($e.Length, $MaxLength) + $(if ($roof) { 200 } else { 0 }) - 0.25 * [Math]::Abs($e.Drop - 256)
  $mid = [Retex.V3]::Mul([Retex.V3]::Add($e.P0, $e.P1), 0.5)
  $cands.Add([pscustomobject]@{ Id = $cands.Count + 1; E = $e; U = $u; Mid = $mid; Roof = $roof; Eligible = $ok; Score = $score; Chosen = $false })
}

# pick: explicit ids, or greedy by score with spacing
$chosen = New-Object System.Collections.Generic.List[object]
if ($Pick) { foreach ($c in $cands) { if ($c.Id -in $Pick) { $chosen.Add($c) } } }
else {
  foreach ($c in $cands | Where-Object { $_.Eligible -and $_.Id -notin $Exclude } | Sort-Object Score -Descending) {
    if ($chosen.Count -ge $Max) { break }
    $far = $true
    foreach ($k in $chosen) { $d = [Retex.V3]::Sub($k.Mid, $c.Mid); if ([Math]::Sqrt($d[0] * $d[0] + $d[1] * $d[1]) -lt $MinSpacing) { $far = $false; break } }
    if ($far) { $chosen.Add($c) }
  }
}
foreach ($c in $chosen) { $c.Chosen = $true }

function Face-Line([double[][]]$pts, [double[]]$want, [string]$tex, [double[]]$U, [double]$uo, [double[]]$V, [double]$vo) {
  $n = [Retex.V3]::Cross([Retex.V3]::Sub($pts[0], $pts[1]), [Retex.V3]::Sub($pts[2], $pts[1]))
  if ([Retex.V3]::Dot($n, $want) -lt 0) { $pts = @($pts[2], $pts[1], $pts[0]) }
  $p = ($pts | ForEach-Object { "( $(F $_[0]) $(F $_[1]) $(F $_[2]) )" }) -join ' '
  "$p $tex [ $(F $U[0]) $(F $U[1]) $(F $U[2]) $(F $uo) ] [ $(F $V[0]) $(F $V[1]) $(F $V[2]) $(F $vo) ] 0 1 1"
}

$sb = New-Object Text.StringBuilder
foreach ($c in $chosen) {
  $e = $c.E; $u = $c.U; $n = $e.N; $L = [Math]::Min($e.Length, $MaxLength)
  # centre a capped strip on the run
  $s0 = ($e.Length - $L) / 2
  $a = [Retex.V3]::Add($e.P0, [Retex.V3]::Mul($u, $s0)); $b = [Retex.V3]::Add($a, [Retex.V3]::Mul($u, $L))
  $zt = $e.Z; $zb = $e.Z - $Height
  $inset = [Retex.V3]::Mul($n, -$Depth)
  $o0 = @($a[0], $a[1], $zt); $o1 = @($b[0], $b[1], $zt)
  $i0 = [Retex.V3]::Add($o0, $inset); $i1 = [Retex.V3]::Add($o1, $inset)
  $dn = @(0.0, 0.0, -$Height)
  $vo = (($zt % 32) + 32) % 32
  $uo = -(([Retex.V3]::Dot($a, $u)) % 96)
  $vDown = [double[]]@(0, 0, -1)
  $lines = @(
    (Face-Line @($o0, $o1, [Retex.V3]::Add($o1, $dn)) $n '{ICICLE1' $u $uo $vDown $vo),                              # outer
    (Face-Line @($i1, $i0, [Retex.V3]::Add($i0, $dn)) ([Retex.V3]::Mul($n, -1)) '{ICICLE1' $u $uo $vDown $vo),      # inner
    (Face-Line @($o0, $i0, $i1) @(0.0, 0.0, 1.0) '{INVISIBLE' $u 0 $n 0),                                            # top
    (Face-Line @([Retex.V3]::Add($o0, $dn), [Retex.V3]::Add($o1, $dn), [Retex.V3]::Add($i1, $dn)) @(0.0, 0.0, -1.0) '{INVISIBLE' $u 0 $n 0),  # bottom
    (Face-Line @($o0, [Retex.V3]::Add($o0, $dn), [Retex.V3]::Add($i0, $dn)) ([Retex.V3]::Mul($u, -1)) '{INVISIBLE' $n 0 $vDown 0),            # end a
    (Face-Line @($o1, $i1, [Retex.V3]::Add($i1, $dn)) $u '{INVISIBLE' $n 0 $vDown 0)                                                          # end b
  )
  [void]$sb.Append("{`r`n`"classname`" `"func_illusionary`"`r`n`"rendermode`" `"4`"`r`n`"renderamt`" `"200`"`r`n`"rendercolor`" `"0 0 0`"`r`n`"renderfx`" `"0`"`r`n`"skin`" `"-1`"`r`n`"zhlt_lightflags`" `"0`"`r`n{`r`n")
  foreach ($l in $lines) { [void]$sb.Append($l).Append("`r`n") }
  [void]$sb.Append("}`r`n}`r`n")
}
[IO.File]::WriteAllText($Out, $sb.ToString(), [Text.Encoding]::ASCII)

$cands | ForEach-Object {
  [pscustomobject]@{ id = $_.Id; chosen = $_.Chosen; eligible = $_.Eligible; score = [Math]::Round($_.Score)
    x = [Math]::Round($_.Mid[0]); y = [Math]::Round($_.Mid[1]); z = [Math]::Round($_.E.Z); length = [Math]::Round($_.E.Length); drop = [Math]::Round($_.E.Drop)
    roof = $_.Roof; wall = $_.E.Wall.TexLower; under = $_.E.Under.TexLower; ground = $_.E.FloorTex; brushLine = $_.E.Brush.Line + 1 } } |
  Export-Csv $CandidatesCsv -NoTypeInformation
"ledge candidates: $($cands.Count) ($(@($cands | Where-Object Eligible).Count) eligible); placed $($chosen.Count) strip(s), $([Math]::Round((($chosen | ForEach-Object { [Math]::Min($_.E.Length, $MaxLength) }) | Measure-Object -Sum).Sum)) units total"
foreach ($c in $chosen) { "  #{0} at ({1:0},{2:0},{3:0}) len {4:0} drop {5:0} under {6} / wall {7}{8}" -f $c.Id, $c.Mid[0], $c.Mid[1], $c.E.Z, [Math]::Min($c.E.Length, $MaxLength), $c.E.Drop, $c.E.Under.TexLower, $c.E.Wall.TexLower, $(if ($c.Roof) { ' (roof)' } else { '' }) }
