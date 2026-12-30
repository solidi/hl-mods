#Requires -Version 7.2
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
Set-PSDebug -Trace 0

function Set-ConsoleColor ($bc, $fc) {
    $Host.UI.RawUI.BackgroundColor = $bc
    $Host.UI.RawUI.ForegroundColor = $fc
    # Clear-Host
}
Set-ConsoleColor 'DarkCyan' 'White'

$Config = @{ }
[int]$verifyFiles = 1

# https://stackoverflow.com/questions/27794898/powershell-pass-named-parameters-to-argumentlist
([string]$args).split('-') | %{
    if ($_.Split(' ')[0].ToUpper() -eq "ConfigFile") {
        $configFile = $_.Split(' ')[1]
        . ("$PSScriptRoot\$configFile.ps1")
        echo "configuration file is $configFile..."
    } elseif ($_.Split(' ')[0].ToUpper() -eq "SkipVerify") {
        $verifyFiles = 0
        echo "skipping file verification..."
    }
}

$host.UI.RawUI.WindowTitle = "Packaging $($Config['projectName'])"

Import-Module $PSScriptRoot\powershell\Git-Utils.psm1 -Force -DisableNameChecking
Import-Module $PSScriptRoot\powershell\Compile-Font.psm1 -Force -DisableNameChecking
Import-Module $PSScriptRoot\powershell\Test-Manifest.psm1 -Force -DisableNameChecking
Import-Module $PSScriptRoot\powershell\Test-Localization.psm1 -Force -DisableNameChecking
Import-Module $PSScriptRoot\powershell\Test-Manual.psm1 -Force -DisableNameChecking
Import-Module $PSScriptRoot\powershell\Languages.psm1 -Force -DisableNameChecking
Import-Module $PSScriptRoot\powershell\PAK-File.psm1 -Force -DisableNameChecking
Import-Module $PSScriptRoot\powershell\Package-Release.psm1 -Force -DisableNameChecking

$rootDir = ${PSScriptRoot}.Trimend('\')
$redistDir = "${rootDir}\redist"
$redisthddir = "${rootDir}\redist_hd"
$redistSpDir = "${rootDir}\redist_sp"
$binDir = $Config['binDir'] ?? "${rootDir}\bin"
$gameFolder = $Config['gameFolder'] ?? "ice_v1_3"

Remove-Item $redistDir\debug.log -Force -ErrorAction Ignore
Remove-Item $redistDir\qconsole.log -Force -ErrorAction Ignore
Remove-Item $redistDir\steam_appid.txt -Force -ErrorAction Ignore
Remove-Item $redistDir\htmlcache -Recurse -Force -ErrorAction Ignore

Remove-Item $redistDir\dlls\\* -Recurse -Force -ErrorAction Ignore
Remove-Item $redistDir\cl_dlls\\* -Recurse -Force -ErrorAction Ignore
#Remove-Item $redistDir\pdbs\\* -Recurse -Force -ErrorAction Ignore
Remove-Item $redistDir\dlls -Force -ErrorAction Ignore
Remove-Item $redistDir\cl_dlls -Force -ErrorAction Ignore
#Remove-Item $redistDir\pdbs -Force -ErrorAction Ignore
[void](New-Item -ItemType directory -Path $redistDir\dlls)
[void](New-Item -ItemType directory -Path $redistDir\cl_dlls)

# SP
Remove-Item $redistSpDir\dlls\\* -Recurse -Force -ErrorAction Ignore
Remove-Item $redistSpDir\dlls -Force -ErrorAction Ignore
[void](New-Item -ItemType directory -Path $redistSpDir\dlls)

Copy-Item ${RootDir}\libs\dlls\ice.dll $redistDir\dlls -ErrorAction Ignore
Copy-Item ${RootDir}\libs\dlls\grave_bot.dll $redistDir\dlls -ErrorAction Ignore
Copy-Item ${RootDir}\libs\cl_dlls\client.dll $redistDir\cl_dlls -ErrorAction Ignore
Copy-Item ${RootDir}\libs\dlls\ice.so $redistDir\dlls -ErrorAction Ignore
Copy-Item ${RootDir}\libs\cl_dlls\client.so $redistDir\cl_dlls -ErrorAction Ignore
Copy-Item ${RootDir}\libs\dlls\gravebot.so $redistDir\dlls -ErrorAction Ignore

# SP
Copy-Item ${RootDir}\libs\dlls\ice.dll $redistSpDir\dlls -ErrorAction Ignore
Copy-Item ${RootDir}\libs\dlls\ice.so $redistSpDir\dlls -ErrorAction Ignore

Compile-Font $binDir $redistDir "Arial"

Remove-Item $redistDir\pak0.pak -Force -ErrorAction Ignore

# Add-ons removal
Remove-Item $redistDir\quadfrost.wad -ErrorAction Ignore
# Defroster has no wad file.
Remove-Item $redistDir\frost_party.wad -ErrorAction Ignore
Remove-Item $redistDir\cryotamination.wad -ErrorAction Ignore
Remove-Item $redistDir\rimewaste.wad -ErrorAction Ignore

# The manual is generated (redist\manual is gitignored): build it fresh from workspace\manual.
# Needs PowerShell 7; throws on any build warning.
Remove-Item $redistDir\manual -Recurse -Force -ErrorAction Ignore
try {
    Build-Manual $rootDir | ForEach-Object { Write-Output "  $_" }
} catch {
    if ($verifyfiles) {
        Throw
    }
    Write-Warning "The manual was not built, so the package has no manual: $_"
}

if ($verifyfiles) {
    Test-Manifest "${RootDir}\manifest" $redistDir
    Test-Manifest "${RootDir}\manifest_hd" $redisthddir
    Test-Manifest "${RootDir}\manifest_sp" $redistSPDir
    # the built manual must describe this release and be the only file in redist\manual
    Test-Manual $rootDir $gameFolder
    foreach ($lang in Get-LanguageOverlays) {
        Test-Manifest "${RootDir}\manifest_$($lang.Code)" "${rootDir}\redist_$($lang.Code)"
        Test-Localization $redistDir "${rootDir}\redist_$($lang.Code)" $gameFolder "${rootDir}\src" $lang.Name
    }
}

try {
    # Shift player models out of pak
    Move-Item $redistDir\models\player $redistDir -Force
    PAK-File $binDir $redistDir @("models", "sound", "sprites")
} catch {
    if ($verifyfiles) {
        Throw
    }
}

Package-Release $rootDir $redistDir $redistHdDir $redistSpDir $gameFolder

Set-Location -Path ${PSScriptRoot}
