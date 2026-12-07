<#
.SYNOPSIS
  Renders a map's spectator overview (overviews/<name>.bmp + .txt) from its .map geometry.
.DESCRIPTION
  Draws the walkable floors a player can reach (flood fill from spawns, weapons, ammo and items, as
  New-Spawns.ps1 does, so roofs and unreachable ledges are left out) plus func_water surfaces, top-down,
  textured with each face's own texture alignment and shaded by height, with dark wall outlines on the
  green background the other overviews use. Output is a 1024x768 8-bit palettised BMP (787,510 bytes).
  ZOOM/ORIGIN fit the floors to the image for ROTATED 1, using the projection in
  cl_dll/hud_spectator.cpp (DrawOverviewLayer): pixel (px,py) -> x = ox + (px-512)*8/zoom,
  y = oy + (384-py)*8/zoom. HEIGHT is the lowest floor - 32. Check the result in game (dev_overview 1).
  -AddonWad <name> also reads wads\<name>.wad (an add-on's own textures), as Retexture-Map.ps1 does.
.EXAMPLE
  pwsh .\powershell\New-Overview.ps1 -In add-ons\cryotamination\maps\cryotamination\cryotamination.map `
    -OutDir add-ons\cryotamination\redist\overviews -AddonWad cryotamination
#>
param(
  [Parameter(Mandatory)][string]$In,
  [Parameter(Mandatory)][string]$OutDir,
  [string]$Name = [IO.Path]::GetFileNameWithoutExtension($In),
  [string]$WadsDir = "$PSScriptRoot\..\wads",
  [string[]]$AddonWad = @(),
  [double]$Step = 32
)
$ErrorActionPreference = 'Stop'
Add-Type -Path "$PSScriptRoot\Retexture\RetextureLib.cs", "$PSScriptRoot\Retexture\Overview.cs"
New-Item -ItemType Directory $OutDir -Force | Out-Null
$bmp = Join-Path (Resolve-Path $OutDir) "$Name.bmp"
$r = [Retex.Overview]::Render((Resolve-Path $In).Path, (Resolve-Path $WadsDir).Path, $bmp, $Step, [string[]]@($AddonWad | ForEach-Object { $_ -split ',' } | Where-Object { $_ }))
$inv = [Globalization.CultureInfo]::InvariantCulture
$txt = "global `r`n{{`r`n`tZOOM`t{0}`r`n`tORIGIN`t{1} `t{2}`t{3}`r`n`tROTATED`t1`r`n}}`r`n`r`nlayer `r`n{{`r`n`tIMAGE`t`"overviews/{4}.bmp`"`r`n`tHEIGHT`t{5}`r`n}}`r`n"
[IO.File]::WriteAllText((Join-Path (Resolve-Path $OutDir) "$Name.txt"), [string]::Format($inv, $txt, $r.Zoom, $r.OriginX, $r.OriginY, $r.OriginZ, $Name, $r.Height))
[string]::Format($inv, 'wrote {0}.bmp/.txt: ZOOM {1} ORIGIN {2} {3} {4} HEIGHT {5}; {6} reachable floor faces, x {7:F0}..{8:F0} y {9:F0}..{10:F0} z {11:F0}..{12:F0}',
  $Name, $r.Zoom, $r.OriginX, $r.OriginY, $r.OriginZ, $r.Height, $r.Faces, $r.Bounds[0], $r.Bounds[1], $r.Bounds[2], $r.Bounds[3], $r.Bounds[4], $r.Bounds[5])
