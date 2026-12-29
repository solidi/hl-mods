<#
.SYNOPSIS
    Builds every Cold Ice Remastered asset in dependency order with one command.

.DESCRIPTION
    Runs the per-asset build scripts in this order, each in its own pwsh
    process, and stops at the first failure:

      1. Tools           Build-Tools.ps1                     (bin\: studiomdl, sprgen, qlumpy, makels, hlcsg/hlbsp/hlvis/hlrad, RESGen...)
      2. Libraries       Build-Windows.ps1                   (grave_bot, ice.dll, client.dll, copied into redist*)
      3. Sprites         Build-Sprites.ps1                   (needs sprgen)
      4. Models          Build-Models.ps1                    (needs studiomdl)
      5. Sound           Build-Sound.ps1
      6. AddOns          add-ons\Copy-Addons.ps1             (add-on map/wad sources into maps\ and wads\, assets into redist\)
      7. Wads            Build-Wads.ps1                      (needs qlumpy/makels and the add-on wad sources; maps need the wads)
      8. Maps            Build-Maps.ps1                      (needs the map tools, RESGen, the wads and the add-on maps; slowest)
      9. DetailTextures  detailed-textures\Copy-To-Redist.ps1 (*_detail.txt into redist\maps, TGAs into redist\gfx\detail)

    Order constraints: AddOns runs after Sprites/Models/Sound because their
    -Clean deletes redist\sprites, models and sound, which would remove the
    add-on assets; it runs before Wads and Maps, which compile the add-on
    sources. DetailTextures runs after Maps because Build-Maps -Clean deletes
    redist\maps, and so its files win over the *_detail.txt that Compile-Map
    copies from each map folder (same order as package.yml).

    Default is a clean build: every build step gets -Clean (tools and libraries
    do an MSBuild Rebuild, asset steps delete their redist output first). With
    -Incremental, no step gets -Clean, so each script rebuilds only what is
    older than its sources (MSBuild up-to-date checks, timestamp checks in the
    Compile-* modules). The two copy steps always copy.

    AddOns needs the 'addons' list in the config file (steam.ps1 has it).
    With -Only, include AddOns when building add-on wads or maps from a fresh
    checkout, e.g. -Only AddOns,Wads,Maps.

    Packaging (fonts, zips, manifests) is not part of this script: run
    Build-Release.ps1 afterwards.

.PARAMETER ConfigFile
    Config script name next to this file, without .ps1 (default: steam).

.PARAMETER Incremental
    Build only what changed instead of cleaning and rebuilding everything.

.PARAMETER Fast
    Compile maps as drafts (Build-Maps.ps1 -Fast).

.PARAMETER UseWads
    Compile maps against external wads instead of the default -NoWad, which
    embeds textures in each .bsp. -NoWad is the default because Build-Maps'
    external wad list has no add-on wads (quadfrost etc. fail hlcsg with
    "texture not found"), and CI also compiles the add-on maps with -NoWad.

.PARAMETER BuildConfig
    MSBuild configuration for tools and libraries (default: Release).

.PARAMETER Only
    Run only these steps (Tools, Libraries, Sprites, Models, Sound, AddOns, Wads, Maps, DetailTextures).

.PARAMETER Skip
    Skip these steps.

.PARAMETER From
    Start at this step and run it and every later step. Combine with
    -Incremental to resume after a failure without cleaning again. -Only and
    -Skip still filter the remaining steps.

.EXAMPLE
    pwsh -File .\Build-All.ps1
    Clean rebuild of everything with steam.ps1.

.EXAMPLE
    pwsh -File .\Build-All.ps1 -Incremental
    Rebuild only what changed.

.EXAMPLE
    pwsh -File .\Build-All.ps1 -Incremental -Skip Maps
    Incremental build of everything except maps.

.EXAMPLE
    pwsh -File .\Build-All.ps1 -Incremental -From Maps
    Resume after a failed Maps step: maps already compiled are skipped, then
    DetailTextures runs.
#>
#Requires -Version 7.2
[CmdletBinding()]
param(
    [string]$ConfigFile = 'steam',
    [switch]$Incremental,
    [switch]$Fast,
    [switch]$UseWads,
    [string]$BuildConfig = 'Release',
    [ValidateSet('Tools', 'Libraries', 'Sprites', 'Models', 'Sound', 'AddOns', 'Wads', 'Maps', 'DetailTextures')]
    [string[]]$Only = @(),
    [ValidateSet('Tools', 'Libraries', 'Sprites', 'Models', 'Sound', 'AddOns', 'Wads', 'Maps', 'DetailTextures')]
    [string[]]$Skip = @(),
    [ValidateSet('Tools', 'Libraries', 'Sprites', 'Models', 'Sound', 'AddOns', 'Wads', 'Maps', 'DetailTextures')]
    [string]$From = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$rootDir = ${PSScriptRoot}.TrimEnd('\')

if (-not (Test-Path "$rootDir\$ConfigFile.ps1")) {
    throw "Config file '$rootDir\$ConfigFile.ps1' not found."
}

# The child scripts parse their arguments by splitting on '-', so pass them as
# "-Name value" strings, not as PowerShell parameters.
# Args set on a step replaces the common '-ConfigFile <name> [-Clean]' arguments.
# Copy-Addons dot-sources "<its folder>\<ConfigFile>.ps1", so point it one level up.
$steps = @(
    @{ Name = 'Tools';          Script = 'Build-Tools.ps1';                      Extra = @('-BuildConfig', $BuildConfig) }
    @{ Name = 'Libraries';      Script = 'Build-Windows.ps1';                    Extra = @('-BuildConfig', $BuildConfig) }
    @{ Name = 'Sprites';        Script = 'Build-Sprites.ps1';                    Extra = @() }
    @{ Name = 'Models';         Script = 'Build-Models.ps1';                     Extra = @() }
    @{ Name = 'Sound';          Script = 'Build-Sound.ps1';                      Extra = @() }
    @{ Name = 'AddOns';         Script = 'add-ons\Copy-Addons.ps1';              Args = @('-ConfigFile', "..\$ConfigFile") }
    @{ Name = 'Wads';           Script = 'Build-Wads.ps1';                       Extra = @() }
    @{ Name = 'Maps';           Script = 'Build-Maps.ps1';                       Extra = @(if ($Fast) { '-Fast' }) + @(if (-not $UseWads) { '-NoWad' }) }
    @{ Name = 'DetailTextures'; Script = 'detailed-textures\Copy-To-Redist.ps1'; Args = @() }
)

$fromIndex = 0
if ($From) {
    $fromIndex = [array]::IndexOf(@($steps | ForEach-Object { $_.Name }), $From)
}

$selected = @(for ($i = $fromIndex; $i -lt $steps.Count; $i++) { $steps[$i] }) | Where-Object {
    ($Only.Count -eq 0 -or $Only -contains $_.Name) -and ($Skip -notcontains $_.Name)
}
if (-not $selected) {
    throw "No build steps selected (check -From / -Only / -Skip)."
}

$mode = if ($Incremental) { 'incremental' } else { 'clean' }
Write-Host "Build-All: $mode build with config '$ConfigFile' -> $(($selected | ForEach-Object Name) -join ', ')" -ForegroundColor Cyan

$results = [System.Collections.Generic.List[object]]::new()
$total = [System.Diagnostics.Stopwatch]::StartNew()
$failed = $null

foreach ($step in $selected) {
    if ($step.ContainsKey('Args')) {
        $stepArgs = @($step.Args)
    } else {
        $stepArgs = @('-ConfigFile', $ConfigFile)
        if (-not $Incremental) { $stepArgs += '-Clean' }
        $stepArgs += $step.Extra
    }

    Write-Host ""
    Write-Host "==> [$($step.Name)] $($step.Script) $($stepArgs -join ' ')" -ForegroundColor Cyan
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    & pwsh -NoProfile -File "$rootDir\$($step.Script)" @stepArgs
    $code = $LASTEXITCODE
    $watch.Stop()

    $results.Add([pscustomobject]@{
        Step     = $step.Name
        Result   = $(if ($code -eq 0) { 'OK' } else { "FAILED ($code)" })
        Duration = $watch.Elapsed.ToString('hh\:mm\:ss')
    })

    if ($code -ne 0) {
        $failed = $step.Name
        break
    }
}

$total.Stop()
Set-Location -Path $rootDir

Write-Host ""
$results | Format-Table -AutoSize | Out-String | Write-Host
Write-Host "Total: $($total.Elapsed.ToString('hh\:mm\:ss'))"

if ($failed) {
    Write-Host "Build-All stopped: step '$failed' failed. Later steps were not run." -ForegroundColor Red
    Write-Host "Resume after fixing it: pwsh -File .\Build-All.ps1 -ConfigFile $ConfigFile -Incremental -From $failed" -ForegroundColor Yellow
    exit 1
}
Write-Host "Build-All finished: all $($results.Count) step(s) succeeded." -ForegroundColor Green
