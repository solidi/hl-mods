#Requires -Version 7.2
param(
    [string]$RepoRoot = "c:\hl-mods",
    [string]$ModelsRoot = "c:\hl-mods\workspace\models",
    [switch]$CheckOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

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
                foreach ($m in [regex]::Matches($rowText, '"([^"]+)"')) {
                    $tokens += $m.Groups[1].Value
                }
                $rows += ,([PSCustomObject]@{ Tokens = $tokens })
                $rowStart = -1
            }
            $depth--
        }
        $i++
    }

    return $rows
}

function Format-TexturegroupBlock {
    param(
        [array]$Rows,
        [string]$NewLine
    )

    $rowBlocks = foreach ($row in $Rows) {
        $tokenLines = foreach ($token in $row.Tokens) {
            ('    "{0}"' -f $token)
        }
        "  {${NewLine}$($tokenLines -join $NewLine)${NewLine}  }"
    }

    return "`$texturegroup ice${NewLine}{${NewLine}$($rowBlocks -join $NewLine)${NewLine}}"
}

$qcFiles = Get-ChildItem $ModelsRoot -Recurse -Filter "*.qc" | Sort-Object FullName

$updated = 0
$skipped = 0
$checkedQcs = 0
$mismatchedQcs = 0
$mismatchedTokens = 0
$mismatchDetails = New-Object System.Collections.Generic.List[string]

foreach ($qc in $qcFiles) {
    $relativePath = [System.IO.Path]::GetRelativePath($RepoRoot, $qc.FullName) -replace '\\', '/'

    $currentText = Get-Content $qc.FullName -Raw
    $currentBlock = Find-TexturegroupBlock -Text $currentText
    if ($null -eq $currentBlock) {
        $skipped++
        continue
    }

    $currentRows = Get-TextureRows -Text $currentText -ContentStart $currentBlock.ContentStart -BlockEnd $currentBlock.End
    if ($currentRows.Count -ne 30) {
        $skipped++
        continue
    }

    $headText = git -C $RepoRoot show "HEAD:$relativePath" 2>$null | Out-String
    if ([string]::IsNullOrWhiteSpace($headText)) {
        $skipped++
        continue
    }

    $headBlock = Find-TexturegroupBlock -Text $headText
    if ($null -eq $headBlock) {
        $skipped++
        continue
    }

    $headRows = Get-TextureRows -Text $headText -ContentStart $headBlock.ContentStart -BlockEnd $headBlock.End
    if ($headRows.Count -ne 7) {
        $skipped++
        continue
    }

    $checkedQcs++

    $tokenCount = [Math]::Min([Math]::Min($currentRows[0].Tokens.Count, $headRows[0].Tokens.Count), $headRows[4].Tokens.Count)
    $changed = $false
    $fileMismatchCount = 0

    for ($i = 0; $i -lt $tokenCount; $i++) {
        $baseToken = [string]$headRows[0].Tokens[$i]
        $blueToken = [string]$headRows[4].Tokens[$i]

        # Any index where legacy row 0 differs from legacy row 4 is a key-sensitive
        # texture replacement token. Row 0 in expanded texturegroups must match legacy
        # row 0 so studiomdl's replacement keys line up with mesh texture names.
        if ($baseToken -ine $blueToken) {
            $currentToken = [string]$currentRows[0].Tokens[$i]
            if ($currentToken -ine $baseToken) {
                $fileMismatchCount++
                $mismatchedTokens++
                [void]$mismatchDetails.Add("$relativePath token[$i]: row0='$currentToken' expected='$baseToken' (legacy row4='$blueToken')")
                $currentRows[0].Tokens[$i] = $baseToken
                $changed = $true
            }
        }
    }

    if ($fileMismatchCount -gt 0) {
        $mismatchedQcs++
    }

    if ($changed -and !$CheckOnly) {
        $newLine = if ($currentText.Contains("`r`n")) { "`r`n" } else { "`n" }
        $replacement = Format-TexturegroupBlock -Rows $currentRows -NewLine $newLine
        $newText = $currentText.Substring(0, $currentBlock.Start) + $replacement + $currentText.Substring($currentBlock.End)
        Set-Content -Path $qc.FullName -Value $newText
        $updated++
    }
}

Write-Output "Updated QC files: $updated"
Write-Output "Skipped QC files: $skipped"
Write-Output "Checked QC files: $checkedQcs"
Write-Output "Mismatched QC files: $mismatchedQcs"
Write-Output "Mismatched tokens: $mismatchedTokens"

if ($mismatchDetails.Count -gt 0) {
    Write-Output "Mismatch details:"
    $mismatchDetails | Sort-Object | ForEach-Object { Write-Output "  $_" }
}