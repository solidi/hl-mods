#Requires -Version 7.2
param(
    [string]$WorkspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$modelsRoot = Join-Path $WorkspaceRoot "models"
$convertExe = Join-Path $WorkspaceRoot "bin\convert.exe"

if (!(Test-Path $modelsRoot)) {
    throw "Models path not found: $modelsRoot"
}
if (!(Test-Path $convertExe)) {
    throw "ImageMagick convert.exe not found: $convertExe"
}

# Sleeve index order must match SLEEVE_* constants in common/const.h.
$sleeveOrder = @("orange", "blue", "red", "yellow", "green")
$colorMap = @{
    orange = "255,180,30"
    blue   = "0,160,255"
    red    = "255,80,0"
    yellow = "255,220,60"
    green  = "0,200,0"
}

$armTexturePattern = [regex]::new("(sleeve|glove|knuckle|HEV_leg_&_glove|PLAYER_(Boots|Calf1|FootTop1|Knee-Bck1|LegBck1|Legs1))", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
$textureTokenPattern = [regex]::new('"([^"]+)"')

$texturegroupHeaderPattern = [regex]::new('(?im)^\s*\$texturegroup\s+ice\s*\{')

$createdVariants = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
$updatedQcs = 0
$skippedQcs = 0

function Add-ColorSuffix {
    param(
        [string]$Token,
        [string]$ColorName
    )

    $extension = [System.IO.Path]::GetExtension($Token)
    if ([string]::IsNullOrEmpty($extension)) {
        return "$Token`_$ColorName"
    }

    $baseName = $Token.Substring(0, $Token.Length - $extension.Length)
    return "$baseName`_$ColorName$extension"
}

function Resolve-TokenPath {
    param(
        [string]$QcPath,
        [string]$Token
    )

    $qcDir = Split-Path $QcPath -Parent
    $normalized = $Token -replace '/', '\\'
    return [System.IO.Path]::GetFullPath((Join-Path $qcDir $normalized))
}

function New-VariantTexture {
    param(
        [string]$QcPath,
        [string]$SourceToken,
        [string]$TargetToken,
        [string]$ColorRgb
    )

    $sourcePath = Resolve-TokenPath -QcPath $QcPath -Token $SourceToken
    $targetPath = Resolve-TokenPath -QcPath $QcPath -Token $TargetToken

    if (Test-Path $targetPath) {
        return
    }

    if (!(Test-Path $sourcePath)) {
        throw "Missing source texture '$sourcePath' referenced by '$QcPath' token '$SourceToken'."
    }

    $targetDir = Split-Path $targetPath -Parent
    if (!(Test-Path $targetDir)) {
        [void](New-Item -ItemType Directory -Path $targetDir -Force)
    }

    $dstArg = "BMP3:$targetPath"
    & $convertExe $sourcePath -colorspace gray -fill "rgb($ColorRgb)" -tint 100 -depth 8 -type palette -compress none $dstArg | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "convert failed while creating '$targetPath' from '$sourcePath'."
    }

    [void]$createdVariants.Add($targetPath)
}

function Find-TexturegroupBlock {
    param([string]$Text)

    $header = $texturegroupHeaderPattern.Match($Text)
    if (!$header.Success) {
        return $null
    }

    $startIndex = $header.Index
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
        Start = $startIndex
        End = $scanIndex
        ContentStart = $header.Index + $header.Length
    }
}

function Get-TextureRows {
    param(
        [string]$Text,
        [int]$ContentStart,
        [int]$BlockEnd
    )

    $rows = @()
    $depth = 1
    $rowStart = -1
    $i = $ContentStart

    while ($i -lt $BlockEnd -and $depth -gt 0) {
        $ch = $Text[$i]
        if ($ch -eq '{') {
            $depth++
            if ($depth -eq 2) {
                $rowStart = $i
            }
        }
        elseif ($ch -eq '}') {
            if ($depth -eq 2 -and $rowStart -ge 0) {
                $rowText = $Text.Substring($rowStart, $i - $rowStart + 1)
                $tokens = @()
                foreach ($m in $textureTokenPattern.Matches($rowText)) {
                    $tokens += $m.Groups[1].Value
                }
                $rows += ,([PSCustomObject]@{
                    Tokens = $tokens
                })
                $rowStart = -1
            }
            $depth--
        }
        $i++
    }

    return $rows
}

function Build-NewRows {
    param(
        [string]$QcPath,
        [array]$Rows
    )

    # Legacy rows: 0=normal/orange, 1=invert, 2=ring, 3=ice edition, 4=normal/blue, 5=silver, 6=gold
    # New weapon-order rows drop the legacy blue-HEV slot and keep normal from row 4.
    $templateIndexes = @(4, 1, 2, 3, 5, 6)
    $baseArmTokens = $Rows[0].Tokens
    $blueArmTokens = $Rows[4].Tokens

    $newRows = @()
    foreach ($templateIndex in $templateIndexes) {
        $templateTokens = $Rows[$templateIndex].Tokens

        foreach ($sleeveColor in $sleeveOrder) {
            $rowTokens = @()
            for ($tokenIndex = 0; $tokenIndex -lt $templateTokens.Count; $tokenIndex++) {
                $token = $templateTokens[$tokenIndex]
                $baseToken = [string]$baseArmTokens[$tokenIndex]
                $blueToken = [string]$blueArmTokens[$tokenIndex]
                $keySensitive = ($baseToken -ine $blueToken)

                if ($keySensitive) {
                    if ($sleeveColor -eq "orange") {
                        # Row-0 tokens define the replacement keys. They must match the
                        # mesh's original arm texture names for skin families to work.
                        $rowTokens += $baseToken
                    }
                    elseif ($sleeveColor -eq "blue") {
                        $rowTokens += $blueToken
                    }
                    else {
                        if ($armTexturePattern.IsMatch($blueToken)) {
                            $coloredToken = Add-ColorSuffix -Token $blueToken -ColorName $sleeveColor
                            New-VariantTexture -QcPath $QcPath -SourceToken $blueToken -TargetToken $coloredToken -ColorRgb $colorMap[$sleeveColor]
                            $rowTokens += $coloredToken
                        }
                        else {
                            # Some key-sensitive slots (e.g. HEV arm diffuse) do not have
                            # per-color variants; keep the blue token for non-orange sleeves.
                            $rowTokens += $blueToken
                        }
                    }
                }
                else {
                    $rowTokens += $token
                }
            }
            $newRows += ,$rowTokens
        }
    }

    return $newRows
}

function Format-TexturegroupBlock {
    param(
        [array]$Rows,
        [string]$NewLine
    )

    $rowBlocks = foreach ($rowTokens in $Rows) {
        $tokenLines = foreach ($token in $rowTokens) {
			('    "{0}"' -f $token)
        }
        "  {${NewLine}$($tokenLines -join $NewLine)${NewLine}  }"
    }

    return "`$texturegroup ice${NewLine}{${NewLine}$($rowBlocks -join $NewLine)${NewLine}}"
}

$qcFiles = Get-ChildItem $modelsRoot -Recurse -Filter "v_*.qc" | Sort-Object FullName

foreach ($qc in $qcFiles) {
    $text = Get-Content $qc.FullName -Raw
    $newLine = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

    $block = Find-TexturegroupBlock -Text $text
    if ($null -eq $block) {
        $skippedQcs++
        continue
    }

    $rows = Get-TextureRows -Text $text -ContentStart $block.ContentStart -BlockEnd $block.End
    if ($rows.Count -ne 7) {
        $skippedQcs++
        continue
    }

    $newRows = Build-NewRows -QcPath $qc.FullName -Rows $rows
    $replacement = Format-TexturegroupBlock -Rows $newRows -NewLine $newLine

    $newText = $text.Substring(0, $block.Start) + $replacement + $text.Substring($block.End)
    if ($newText -ne $text) {
        Set-Content -Path $qc.FullName -Value $newText
        $updatedQcs++
    }
}

Write-Host "Updated QC files: $updatedQcs"
Write-Host "Skipped QC files: $skippedQcs"
Write-Host "Created sleeve variant textures: $($createdVariants.Count)"
