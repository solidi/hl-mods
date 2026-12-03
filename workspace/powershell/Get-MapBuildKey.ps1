<#
.SYNOPSIS
  Content key for one compiled map, used by CI to reuse the last successful build of a map whose inputs
  did not change (actions/cache, path workspace/redist/maps).
.DESCRIPTION
  The key is a SHA-256 over the git object ids (blob SHAs, submodule commit SHAs) of everything that can
  change the compiled .bsp/.res/.wpt/.gbw/.txt of the map:
    - map sources:   workspace/maps/<map>/ (.map, <map>.txt briefing, .gbw waypoints, detail txt)
                     or, for an add-on, workspace/add-ons/<map>/maps/ and its wads/
    - textures:      workspace/wads/ (core WAD sources and checked-in WADs); for -NoWad flavors also every
                     add-on's wads/ (Compile-Map's -NoWad list includes add-on WADs such as quadfrost.wad)
    - lighting:      workspace/maps/lights.rad
    - build scripts: Build-Maps.ps1, Build-Tools.ps1, powershell/Compile-Map.psm1
    - compilers:     the vhlt (hlcsg/hlbsp/hlvis/hlrad), bsp-tools (waypoints) and resgen submodule commits
  Packaging inputs (sounds, sprites, overviews, detail TGAs) are left out on purpose: packaging always runs.
  Object ids come from the committed tree, so the key is the same on every runner and needs no submodule
  checkout for the compiler part. Prints "<prefix>-<flavor>-<map>-<hash>" and writes key=... to $GITHUB_OUTPUT.
.EXAMPLE
  pwsh workspace/powershell/Get-MapBuildKey.ps1 -Map frost_party -Flavor fast-nowad
#>
param(
  [Parameter(Mandatory)][string]$Map,
  [Parameter(Mandatory)][string]$Flavor,
  [string]$Prefix = 'map-v1',
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
)
$ErrorActionPreference = 'Stop'
Push-Location $RepoRoot
try {
  $paths = @(
    "workspace/maps/$Map", 'workspace/wads', 'workspace/maps/lights.rad',
    'workspace/Build-Maps.ps1', 'workspace/Build-Tools.ps1', 'workspace/powershell/Compile-Map.psm1',
    'workspace/vhlt', 'workspace/bsp-tools', 'workspace/resgen'
  )
  $lines = @(git ls-tree -r HEAD -- @paths)
  if ($LASTEXITCODE -ne 0) { throw 'git ls-tree failed' }

  $addons = 'workspace/add-ons'
  # Add-on WADs (e.g. quadfrost.wad) are only in Compile-Map's -NoWad list, so only those builds depend on them.
  $useAddonWads = $Flavor -match 'nowad'
  if (Test-Path "$addons/.git") {
    $addonPaths = @()
    if (Test-Path "$addons/$Map") { $addonPaths += "$Map/maps", "$Map/wads" }
    if ($useAddonWads) { $addonPaths += Get-ChildItem $addons -Directory | Where-Object { Test-Path "$($_.FullName)/wads" } | ForEach-Object { "$($_.Name)/wads" } }
    if ($addonPaths) {
      $lines += @(git -C $addons ls-tree -r HEAD -- @($addonPaths | Sort-Object -Unique) | ForEach-Object { "add-ons/$_" })
      if ($LASTEXITCODE -ne 0) { throw 'git ls-tree failed in add-ons' }
    }
  } elseif ($useAddonWads -and (Test-Path $addons)) {
    # submodule not checked out: fall back to its commit (any add-on change rebuilds)
    $lines += @(git ls-tree HEAD -- $addons)
  }

  $text = ($lines | Sort-Object) -join "`n"
  $sha = [Security.Cryptography.SHA256]::Create()
  $hash = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)) | Select-Object -First 16 | ForEach-Object { $_.ToString('x2') })
  $key = "$Prefix-$Flavor-$Map-$hash"
  Write-Host "map build inputs for ${Map}: $($lines.Count) objects"
  if ($env:GITHUB_OUTPUT) { "key=$key" | Add-Content -Path $env:GITHUB_OUTPUT }
  $key
} finally { Pop-Location }
