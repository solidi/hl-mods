#Requires -Version 7.2
param(
    [string]$WorkspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$convertExe = Join-Path $WorkspaceRoot "bin\convert.exe"
if (!(Test-Path $convertExe)) {
    throw "ImageMagick convert.exe not found: $convertExe"
}

$targets = @(
    (Join-Path $WorkspaceRoot "models\v_leg"),
    (Join-Path $WorkspaceRoot "models\v_dual_leg")
)

$baseNames = @(
    "PLAYER_Boots.bmp",
    "PLAYER_Calf1.bmp",
    "PLAYER_FootTop1.bmp",
    "PLAYER_Knee-Bck1.bmp",
    "PLAYER_LegBck1.bmp",
    "PLAYER_Legs1.bmp"
)

$colorMap = @{
    red    = "255,80,0"
    yellow = "255,220,60"
    green  = "0,200,0"
}

function New-VariantTexture {
    param(
        [string]$SourcePath,
        [string]$TargetPath,
        [string]$ColorRgb
    )

    if (Test-Path $TargetPath) {
        return
    }

    if (!(Test-Path $SourcePath)) {
        throw "Missing source texture: $SourcePath"
    }

    $dstArg = "BMP3:$TargetPath"
    & $convertExe $SourcePath -colorspace gray -fill "rgb($ColorRgb)" -tint 100 -depth 8 -type palette -compress none $dstArg | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "convert failed while creating '$TargetPath' from '$SourcePath'"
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
        throw "Unbalanced braces in texturegroup block."
    }

    return [PSCustomObject]@{
        Start = $start
        End = $scanIndex
    }
}

function Build-RowBlock {
    param([string[]]$Tokens, [string]$NewLine)

    $tokenLines = foreach ($token in $Tokens) {
        ('    "{0}"' -f $token)
    }
    return "  {${NewLine}$($tokenLines -join $NewLine)${NewLine}  }"
}

function Rewrite-LegTexturegroup {
    param([string]$QcPath)

    $text = Get-Content $QcPath -Raw
    $newLine = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

    $block = Find-TexturegroupBlock -Text $text
    if ($null -eq $block) {
        throw "No texturegroup block found in $QcPath"
    }

    $rowsBySleeve = @(
        @("PLAYER_Boots.bmp", "PLAYER_Calf1.bmp", "PLAYER_FootTop1.bmp", "PLAYER_Knee-Bck1.bmp", "PLAYER_LegBck1.bmp", "PLAYER_Legs1.bmp"),
        @("blue_PLAYER_Boots.bmp", "blue_PLAYER_Calf1.bmp", "blue_PLAYER_FootTop1.bmp", "blue_PLAYER_Knee-Bck1.bmp", "blue_PLAYER_LegBck1.bmp", "blue_PLAYER_Legs1.bmp"),
        @("red_PLAYER_Boots.bmp", "red_PLAYER_Calf1.bmp", "red_PLAYER_FootTop1.bmp", "red_PLAYER_Knee-Bck1.bmp", "red_PLAYER_LegBck1.bmp", "red_PLAYER_Legs1.bmp"),
        @("yellow_PLAYER_Boots.bmp", "yellow_PLAYER_Calf1.bmp", "yellow_PLAYER_FootTop1.bmp", "yellow_PLAYER_Knee-Bck1.bmp", "yellow_PLAYER_LegBck1.bmp", "yellow_PLAYER_Legs1.bmp"),
        @("green_PLAYER_Boots.bmp", "green_PLAYER_Calf1.bmp", "green_PLAYER_FootTop1.bmp", "green_PLAYER_Knee-Bck1.bmp", "green_PLAYER_LegBck1.bmp", "green_PLAYER_Legs1.bmp")
    )

    $rowBlocks = @()
    for ($i = 0; $i -lt 30; $i++) {
        $rowBlocks += Build-RowBlock -Tokens $rowsBySleeve[$i % 5] -NewLine $newLine
    }

    $replacement = "`$texturegroup ice${newLine}{${newLine}$($rowBlocks -join $newLine)${newLine}}"
    $newText = $text.Substring(0, $block.Start) + $replacement + $text.Substring($block.End)
    Set-Content -Path $QcPath -Value $newText
}

foreach ($dir in $targets) {
    foreach ($name in $baseNames) {
        $blueSource = Join-Path $dir ("blue_" + $name)
        foreach ($colorName in @("red", "yellow", "green")) {
            $target = Join-Path $dir ("$colorName`_" + $name)
            New-VariantTexture -SourcePath $blueSource -TargetPath $target -ColorRgb $colorMap[$colorName]
        }
    }

    $qcName = (Split-Path $dir -Leaf) + ".qc"
    $qcPath = Join-Path $dir $qcName
    Rewrite-LegTexturegroup -QcPath $qcPath
}

Write-Output "Generated missing leg sleeve color textures and rewrote v_leg/v_dual_leg texturegroups."