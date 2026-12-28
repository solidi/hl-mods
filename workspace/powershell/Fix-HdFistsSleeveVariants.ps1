#Requires -Version 7.2
param(
    [string]$WorkspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$modelDir = Join-Path $WorkspaceRoot "models\hd\v_fists"
$qcPath = Join-Path $modelDir "v_fists.qc"
$convertExe = Join-Path $WorkspaceRoot "bin\convert.exe"

if (!(Test-Path $qcPath)) {
    throw "Missing QC file: $qcPath"
}
if (!(Test-Path $convertExe)) {
    throw "Missing convert.exe: $convertExe"
}

$sourceArm = Join-Path $modelDir "ice_HEV_arm.bmp"
if (!(Test-Path $sourceArm)) {
    throw "Missing source arm texture: $sourceArm"
}

$colorMap = @{
    orange = "255,180,30"
    blue   = "0,160,255"
    red    = "255,80,0"
    yellow = "255,220,60"
    green  = "0,200,0"
}

function New-ArmVariant {
    param(
        [string]$ColorName,
        [string]$ColorRgb
    )

    $target = Join-Path $modelDir ("ice_HEV_arm_{0}.bmp" -f $ColorName)
    if (Test-Path $target) {
        return
    }

    if ($ColorName -eq "blue") {
        Copy-Item $sourceArm $target
        return
    }

    $dstArg = "BMP3:$target"
    & $convertExe $sourceArm -colorspace gray -fill "rgb($ColorRgb)" -tint 100 -depth 8 -type palette -compress none $dstArg | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "convert failed while creating '$target'"
    }
}

function Find-TexturegroupBlock {
    param([string]$Text)

    $header = [regex]::Match($Text, '(?im)^\s*\$texturegroup\s+ice\s*\{')
    if (!$header.Success) {
        return $null
    }

    $start = $header.Index
    $scanIndex = $header.Index + $header.Length
    $depth = 1

    while ($scanIndex -lt $Text.Length -and $depth -gt 0) {
        $ch = $Text[$scanIndex]
        if ($ch -eq '{') {
            $depth++
        }
        elseif ($ch -eq '}') {
            $depth--
        }
        $scanIndex++
    }

    if ($depth -ne 0) {
        throw "Unbalanced braces in texturegroup block"
    }

    return [PSCustomObject]@{
        Start = $start
        End = $scanIndex
    }
}

function Build-Row {
    param(
        [string[]]$Tokens,
        [string]$NewLine
    )

    $tokenLines = foreach ($token in $Tokens) {
        ('    "{0}"' -f $token)
    }

    return "  {${NewLine}$($tokenLines -join $NewLine)${NewLine}  }"
}

foreach ($color in $colorMap.Keys) {
    New-ArmVariant -ColorName $color -ColorRgb $colorMap[$color]
}

$text = Get-Content $qcPath -Raw
$newLine = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$block = Find-TexturegroupBlock -Text $text
if ($null -eq $block) {
    throw "Could not find $texturegroup block in $qcPath"
}

$sleeveByIndex = @("orange", "blue", "red", "yellow", "green")
$rowBlocks = @()

for ($row = 0; $row -lt 30; $row++) {
    if ($row -eq 0) {
        $tokens = @("HEV_arm.bmp", "HEV_leg_&_glove.bmp")
    }
    else {
        $sleeve = $sleeveByIndex[$row % 5]
        $tokens = @(
            ("ice_HEV_arm_{0}.bmp" -f $sleeve),
            ("ice_HEV_leg_&_glove_{0}.bmp" -f $sleeve)
        )
    }

    $rowBlocks += Build-Row -Tokens $tokens -NewLine $newLine
}

$replacement = "`$texturegroup ice${newLine}{${newLine}$($rowBlocks -join $newLine)${newLine}}"
$newText = $text.Substring(0, $block.Start) + $replacement + $text.Substring($block.End)
Set-Content -Path $qcPath -Value $newText

Write-Output "Updated HD v_fists sleeve variants and texturegroup mapping."