#Requires -Version 7.2
param(
    [string]$WorkspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
)

$u = Join-Path $WorkspaceRoot "src\cl_dll\util.cpp"
$a = Join-Path $WorkspaceRoot "src\cl_dll\ammo.cpp"
$r = Join-Path $WorkspaceRoot "src\cl_dll\StudioModelRenderer.cpp"

$util = Get-Content $u -Raw
$ammo = Get-Content $a -Raw
$renderer = Get-Content $r -Raw

$checks = @()
$checks += [pscustomobject]@{ Name = "HALFLIFE forces weapon normal"; Pass = ($util -match 'GetEffectiveWeaponModelIndex\([\s\S]*?IsHalfLifeModelOverrideActive\(\)[\s\S]*?return\s+SKIN_NORMAL;') }
$checks += [pscustomobject]@{ Name = "HALFLIFE forces sleeve orange"; Pass = ($util -match 'GetEffectiveSleeveModelIndex\([\s\S]*?IsHalfLifeModelOverrideActive\(\)[\s\S]*?return\s+SLEEVE_ORANGE;') }
$checks += [pscustomobject]@{ Name = "GOLDENGUNS forces viewmodel gold"; Pass = ($util -match 'if \(forViewModel\)[\s\S]*?MutatorEnabled\(MUTATOR_GOLDENGUNS\)[\s\S]*?skin\s*=\s*SKIN_GOLD;') }
$checks += [pscustomobject]@{ Name = "GunGame knife force still present"; Pass = ($util -match 'GAME_GUNGAME[\s\S]*?v_knife\.mdl[\s\S]*?SKIN_GOLD') }
$checks += [pscustomobject]@{ Name = "No SKIN_MUTATOR assignment in ammo"; Pass = (-not ($ammo -match 'SKIN_MUTATOR')) }
$checks += [pscustomobject]@{ Name = "Viewmodel uses combined skin path"; Pass = ($renderer -match 'GetCombinedViewModelSkinIndex\(') }
$checks += [pscustomobject]@{ Name = "Compatibility fallback present"; Pass = ($renderer -match 'numskinfamilies\s*>\s*combinedSkin') }

$failed = $checks | Where-Object { -not $_.Pass }
$checks | ForEach-Object {
    if ($_.Pass) {
        "[PASS] $($_.Name)"
    }
    else {
        "[FAIL] $($_.Name)"
    }
}

if ($failed.Count -gt 0) {
    exit 2
}
