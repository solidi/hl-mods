<#
.SYNOPSIS
  Content key for one compiled map, used by CI to reuse the last successful build of a map whose inputs
  did not change (actions/cache, path workspace/redist/maps).
.DESCRIPTION
  The key is a SHA-256 over the git object ids (blob SHAs, submodule commit SHAs) of everything that can
  change the compiled .bsp/.res/.wpt/.gbw/.txt of the map:
    - map sources:   workspace/maps/<map>/ (.map, <map>.txt briefing, .gbw waypoints, detail txt)
                     or, for an add-on, workspace/add-ons/<map>/maps/, its wads/ and add-ons/Copy-Addons.ps1
    - textures:      workspace/wads/ (core WAD sources and checked-in WADs); for -NoWad flavors also every
                     add-on's wads/ (Compile-Map's -NoWad list includes add-on WADs such as quadfrost.wad)
    - lighting:      workspace/maps/lights.rad
    - build scripts: Build-Maps.ps1, powershell/Compile-Map.psm1, powershell/Git-Utils.psm1 (compile mode),
                     Build-Wads.ps1, powershell/Compile-Wad.psm1 (CI rebuilds the WADs every run),
                     Build-Tools.ps1, powershell/Compile-DLL.psm1 (builds every tool)
    - compilers:     the vhlt (hlcsg/hlbsp/hlvis/hlrad), bsp-tools (waypoints) and resgen submodule commits
    - WAD tools:     makels / qlumpy sources in the src submodule (utils/makels, utils/qlumpy, utils/common);
                     only those paths, so gameplay commits to src do not rebuild every map. This needs src
                     checked out; otherwise the src submodule commit is used (with a warning).
  Packaging inputs (sounds, sprites, overviews, detail TGAs) are left out on purpose: packaging always runs.
  Object ids come from the committed tree, so the key is the same on every runner.

  The compile mode is part of the key and is resolved the way Build-Maps.ps1 resolves it
  (Get-Map-Full-Compile in Git-Utils.psm1): -Fast is overridden to a full compile on the repository's
  default branch. Default-branch cache entries are visible to every branch, so a key that only said "fast"
  would let a branch's fast build reuse a full compile (or the reverse). The resolved mode is also exported
  as MAP_FULL_COMPILE to $GITHUB_ENV, and Build-Maps.ps1 honours it, so the compile always matches the key.
  Prints "<prefix>-<full|fast>[-nowad]-<map>-<hash>" and writes key=... to $GITHUB_OUTPUT.
.EXAMPLE
  pwsh workspace/powershell/Get-MapBuildKey.ps1 -Map frost_party -Fast -NoWad
#>
param(
  [Parameter(Mandatory)][string]$Map,
  [switch]$Fast,
  [switch]$NoWad,
  [string]$Prefix = 'map-v1',
  [string]$RepoRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
)
$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot\Git-Utils.psm1" -Force -DisableNameChecking
Push-Location $RepoRoot
try {
  $full = Get-Map-Full-Compile (-not $Fast)
  $Flavor = $(if ($full) { 'full' } else { 'fast' }) + $(if ($NoWad) { '-nowad' } else { '' })
  if ($env:GITHUB_ENV) { "MAP_FULL_COMPILE=$($full.ToString().ToLower())" | Add-Content -Path $env:GITHUB_ENV }
  $paths = @(
    "workspace/maps/$Map", 'workspace/wads', 'workspace/maps/lights.rad',
    # map build scripts (Git-Utils decides the effective fast/full compile mode)
    'workspace/Build-Maps.ps1', 'workspace/powershell/Compile-Map.psm1', 'workspace/powershell/Git-Utils.psm1',
    # WAD build scripts: CI compiles the WADs every run, so their bytes depend on these
    'workspace/Build-Wads.ps1', 'workspace/powershell/Compile-Wad.psm1',
    # tool build scripts and the compiler / waypoint / res submodules
    'workspace/Build-Tools.ps1', 'workspace/powershell/Compile-DLL.psm1',
    'workspace/vhlt', 'workspace/bsp-tools', 'workspace/resgen'
  )
  $lines = @(git ls-tree -r HEAD -- @paths)
  if ($LASTEXITCODE -ne 0) { throw 'git ls-tree failed' }

  # WAD tools (makels, qlumpy) are built from workspace/src, the game-code submodule. Key on just their
  # sources so gameplay commits do not rebuild every map; without a checkout fall back to the submodule commit.
  $src = 'workspace/src'
  if (Test-Path "$src/.git") {
    $lines += @(git -C $src ls-tree -r HEAD -- utils/qlumpy utils/makels utils/common | ForEach-Object { "src/$_" })
    if ($LASTEXITCODE -ne 0) { throw 'git ls-tree failed in src' }
  } else {
    Write-Warning "$src is not checked out: keying on its submodule commit, so any game-code change rebuilds this map"
    $lines += @(git ls-tree HEAD -- $src)
  }

  $addons = 'workspace/add-ons'
  # Add-on WADs (e.g. quadfrost.wad) are only in Compile-Map's -NoWad list, so only those builds depend on them.
  $useAddonWads = [bool]$NoWad
  if (Test-Path "$addons/.git") {
    $addonPaths = @()
    if (Test-Path "$addons/$Map") { $addonPaths += "$Map/maps", "$Map/wads", 'Copy-Addons.ps1' }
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
