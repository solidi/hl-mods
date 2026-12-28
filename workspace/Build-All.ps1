<#
.SYNOPSIS
    Builds every Cold Ice Remastered asset in dependency order with one command.

.DESCRIPTION
    Runs the per-asset build scripts in this order, each in its own pwsh
    process, and stops at the first failure:

      1. Tools      Build-Tools.ps1    (bin\: studiomdl, sprgen, qlumpy, makels, hlcsg/hlbsp/hlvis/hlrad, RESGen...)
      2. Libraries  Build-Windows.ps1  (grave_bot, ice.dll, client.dll, copied into redist*)
      3. Wads       Build-Wads.ps1     (needs qlumpy/makels; maps need the wads)
      4. Sprites    Build-Sprites.ps1  (needs sprgen)
      5. Models     Build-Models.ps1   (needs studiomdl)
      6. Sound      Build-Sound.ps1
      7. Maps       Build-Maps.ps1     (needs the map tools, RESGen and the wads; slowest, so last)

    Default is a clean build: every step gets -Clean (tools and libraries do an
    MSBuild Rebuild, asset steps delete their redist output first). With
    -Incremental, no step gets -Clean, so each script rebuilds only what is
    older than its sources (MSBuild up-to-date checks, timestamp checks in the
    Compile-* modules).

    Packaging (fonts, zips, manifests) is not part of this script: run
    Build-Release.ps1 afterwards.

.PARAMETER ConfigFile
    Config script name next to this file, without .ps1 (default: steam).

.PARAMETER Incremental
    Build only what changed instead of cleaning and rebuilding everything.

.PARAMETER Fast
    Compile maps as drafts (Build-Maps.ps1 -Fast).

.PARAMETER BuildConfig
    MSBuild configuration for tools and libraries (default: Release).

.PARAMETER Only
    Run only these steps (Tools, Libraries, Wads, Sprites, Models, Sound, Maps).

.PARAMETER Skip
    Skip these steps.

.EXAMPLE
    pwsh -File .\Build-All.ps1
    Clean rebuild of everything with steam.ps1.

.EXAMPLE
    pwsh -File .\Build-All.ps1 -Incremental
    Rebuild only what changed.

.EXAMPLE
    pwsh -File .\Build-All.ps1 -Incremental -Skip Maps
    Incremental build of everything except maps.
#>
#Requires -Version 7.2
[CmdletBinding()]
param(
    [string]$ConfigFile = 'steam',
    [switch]$Incremental,
    [switch]$Fast,
    [string]$BuildConfig = 'Release',
    [ValidateSet('Tools', 'Libraries', 'Wads', 'Sprites', 'Models', 'Sound', 'Maps')]
    [string[]]$Only = @(),
    [ValidateSet('Tools', 'Libraries', 'Wads', 'Sprites', 'Models', 'Sound', 'Maps')]
    [string[]]$Skip = @()
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$rootDir = ${PSScriptRoot}.TrimEnd('\')

if (-not (Test-Path "$rootDir\$ConfigFile.ps1")) {
    throw "Config file '$rootDir\$ConfigFile.ps1' not found."
}

# The child scripts parse their arguments by splitting on '-', so pass them as
# "-Name value" strings, not as PowerShell parameters.
$steps = @(
    @{ Name = 'Tools';     Script = 'Build-Tools.ps1';   Extra = @('-BuildConfig', $BuildConfig) }
    @{ Name = 'Libraries'; Script = 'Build-Windows.ps1'; Extra = @('-BuildConfig', $BuildConfig) }
    @{ Name = 'Wads';      Script = 'Build-Wads.ps1';    Extra = @() }
    @{ Name = 'Sprites';   Script = 'Build-Sprites.ps1'; Extra = @() }
    @{ Name = 'Models';    Script = 'Build-Models.ps1';  Extra = @() }
    @{ Name = 'Sound';     Script = 'Build-Sound.ps1';   Extra = @() }
    @{ Name = 'Maps';      Script = 'Build-Maps.ps1';    Extra = $(if ($Fast) { @('-Fast') } else { @() }) }
)

$selected = $steps | Where-Object {
    ($Only.Count -eq 0 -or $Only -contains $_.Name) -and ($Skip -notcontains $_.Name)
}
if (-not $selected) {
    throw "No build steps selected (check -Only / -Skip)."
}

$mode = if ($Incremental) { 'incremental' } else { 'clean' }
Write-Host "Build-All: $mode build with config '$ConfigFile' -> $(($selected | ForEach-Object Name) -join ', ')" -ForegroundColor Cyan

$results = [System.Collections.Generic.List[object]]::new()
$total = [System.Diagnostics.Stopwatch]::StartNew()
$failed = $null

foreach ($step in $selected) {
    $stepArgs = @('-ConfigFile', $ConfigFile)
    if (-not $Incremental) { $stepArgs += '-Clean' }
    $stepArgs += $step.Extra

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
    exit 1
}
Write-Host "Build-All finished: all $($results.Count) step(s) succeeded." -ForegroundColor Green
