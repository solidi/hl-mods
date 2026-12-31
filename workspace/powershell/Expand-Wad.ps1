<#
.SYNOPSIS
  Unpack a WAD3 (GoldSrc) texture WAD into 8-bit palettised BMPs, the source format Build-Wads.ps1
  (Compile-Wad: makels + qlumpy) packs back into wads\<m>.wad.
.DESCRIPTION
  Writes one <texture name>.bmp per miptex entry (mip level 0 and its own 256-colour palette, so a
  '{' texture keeps its mask colour at index 255). Names keep their WAD spelling, prefixes included
  ('+0', '{', '~', '!').
  -List            print name, size and whether a base WAD already has the name; write nothing.
  -Name a,b        only these textures (case-insensitive; comma-separated string or array).
  -UsedBy <map>    only textures that the .map file uses.
  -SkipBase        skip compile tool textures (NULL, HINT, CLIP, ...) and names that any WAD in -WadsDir
                   (the Compile-Map list, RetextureLib CompileOrder) already holds: the copy in the base WAD
                   wins anyway, and a duplicate in a map WAD that loads before halflife.wad would shadow
                   the stock texture for every map.
  Used for maps that come with their own loose WAD (maps\<m>\<orig>.wad); see the map-retexture skill,
  step "Map WAD" (.github/skills/map-retexture/SKILL.md).
.EXAMPLE
  pwsh .\powershell\Expand-Wad.ps1 -Wad .\maps\brr_dm\xen_dm.wad -UsedBy .\maps\brr_dm\xen_dm.map -SkipBase -List
.EXAMPLE
  pwsh .\powershell\Expand-Wad.ps1 -Wad .\maps\brr_dm\xen_dm.wad -OutDir .\wads\brr_dm -UsedBy .\maps\brr_dm\xen_dm.map -SkipBase
#>
param(
  [Parameter(Mandatory)][string]$Wad,
  [string]$OutDir,
  [string[]]$Name = @(),
  [string]$UsedBy,
  [switch]$SkipBase,
  [string]$WadsDir = "$PSScriptRoot\..\wads",
  [switch]$List
)
$ErrorActionPreference = 'Stop'
if (-not $List -and -not $OutDir) { throw 'give -OutDir (or -List)' }

$data = [IO.File]::ReadAllBytes((Resolve-Path $Wad))
$magic = [Text.Encoding]::ASCII.GetString($data, 0, 4)
if ($magic -ne 'WAD3') { throw "$Wad is not a WAD3 file ($magic)" }
$count = [BitConverter]::ToInt32($data, 4); $dirOff = [BitConverter]::ToInt32($data, 8)

$want = @{}
foreach ($n in @($Name | ForEach-Object { $_ -split ',' } | Where-Object { $_ })) { $want[$n.Trim().ToLower()] = 1 }
$used = $null
if ($UsedBy) {
  $used = @{}
  foreach ($l in [IO.File]::ReadLines((Resolve-Path $UsedBy))) {
    if ($l -match '^\s*\(.*?\)\s*\(.*?\)\s*\(.*?\)\s*(\S+)\s') {
      $t = $matches[1].ToLower(); $used[$t] = 1
      if ($t -match '^([+-])[0-9a-j](.+)$') { $used["fam:$($matches[1])$($matches[2])"] = 1 }
    }
  }
}
# compile tool textures (zhlt.wad / halflife.wad) never belong in a map WAD
$toolTex = [Collections.Generic.HashSet[string]]@('aaatrigger', 'bevel', 'bevelbrush', 'clip', 'cliphull1', 'cliphull2', 'cliphull3', 'hint', 'null', 'origin', 'skip', 'sky', 'solidhint', 'splitface', 'contentwater', 'translucent')
$base = @{}
if ($SkipBase -or $List) {
  Add-Type -Path "$PSScriptRoot\Retexture\RetextureLib.cs"
  $self = [IO.Path]::GetFileNameWithoutExtension($Wad).ToLower()
  $all = [Retex.Wads]::Load((Resolve-Path $WadsDir), $false)
  foreach ($k in $all.Keys) { if ($all[$k].Wad -ne $self) { $base[$k] = $all[$k].Wad } }
}
if ($OutDir -and -not $List) { [void](New-Item -ItemType Directory -Force $OutDir) }

function Write-Bmp([string]$path, [int]$w, [int]$h, [byte[]]$src, [int]$pix, [int]$pal) {
  $stride = ($w + 3) -band -4
  $imgSize = $stride * $h
  $ms = New-Object IO.MemoryStream
  $bw = New-Object IO.BinaryWriter $ms
  $bw.Write([byte[]][char[]]'BM'); $bw.Write([int](14 + 40 + 1024 + $imgSize)); $bw.Write([int]0); $bw.Write([int](14 + 40 + 1024))
  $bw.Write([int]40); $bw.Write([int]$w); $bw.Write([int]$h); $bw.Write([int16]1); $bw.Write([int16]8)
  $bw.Write([int]0); $bw.Write([int]$imgSize); $bw.Write([int]2835); $bw.Write([int]2835); $bw.Write([int]256); $bw.Write([int]256)
  for ($i = 0; $i -lt 256; $i++) { $bw.Write($src[$pal + $i * 3 + 2]); $bw.Write($src[$pal + $i * 3 + 1]); $bw.Write($src[$pal + $i * 3]); $bw.Write([byte]0) }
  $pad = New-Object byte[] ($stride - $w)
  for ($y = $h - 1; $y -ge 0; $y--) { $bw.Write($src, $pix + $y * $w, $w); if ($pad.Length) { $bw.Write($pad) } }
  $bw.Flush(); [IO.File]::WriteAllBytes($path, $ms.ToArray()); $bw.Dispose()
}

$written = 0; $skipped = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $count; $i++) {
  $e = $dirOff + $i * 32
  $fp = [BitConverter]::ToInt32($data, $e); $type = $data[$e + 12]; $comp = $data[$e + 13]
  $tex = [Text.Encoding]::ASCII.GetString($data, $e + 16, 16).Split([char]0)[0]
  $key = $tex.ToLower()
  if ($type -ne 0x43) { $skipped.Add("$tex (lump type 0x{0:x2})" -f $type); continue }
  if ($comp -ne 0) { throw "$tex is compressed; not supported" }
  if ($want.Count -and -not $want.ContainsKey($key)) { continue }
  # '+0'..'+9'/'+a'..'+j' animation and '-0'..'-9' random-tile frames go with any used frame of the family
  if ($used -and -not $used.ContainsKey($key) -and -not ($key -match '^([+-])[0-9a-j](.+)$' -and $used.ContainsKey("fam:$($matches[1])$($matches[2])"))) { continue }
  if ($SkipBase -and $toolTex.Contains($key)) { $skipped.Add("$tex (tool texture)"); continue }
  $w = [BitConverter]::ToInt32($data, $fp + 16); $h = [BitConverter]::ToInt32($data, $fp + 20)
  $o0 = [BitConverter]::ToInt32($data, $fp + 24); $o3 = [BitConverter]::ToInt32($data, $fp + 36)
  $pal = $fp + $o3 + ($w / 8) * ($h / 8) + 2
  $inBase = $base[$key]
  if ($List) { '{0,-16} {1,4}x{2,-4} {3}' -f $tex, $w, $h, $(if ($inBase) { "also in $inBase.wad" } else { '' }); continue }
  if ($SkipBase -and $inBase) { $skipped.Add("$tex (in $inBase.wad)"); continue }
  Write-Bmp (Join-Path $OutDir "$tex.bmp") $w $h $data ($fp + $o0) $pal
  $written++
}
if (-not $List) {
  "wrote $written BMP(s) to $OutDir"
  if ($skipped.Count) { "skipped $($skipped.Count): $($skipped -join ', ')" }
}
