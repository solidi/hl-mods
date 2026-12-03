
function Git-Head-Branch-Name {
    $branchName = "unknown-head-branch"

    try {
        # pure PowerShell parsing: grep/cut are not on PATH in every Windows shell
        $line = git remote show origin 2>$null | Select-String -Pattern 'HEAD branch:\s*(\S+)' | Select-Object -First 1
        if ($line) { $branchName = $line.Matches[0].Groups[1].Value }
    } catch {
        Write-Warning "git is unavailable"
    }

    return $branchName
}

function Git-Current-Branch-Name {
    $branchName = "unknown-current-branch"

    try {
        $branchName = (git rev-parse --abbrev-ref HEAD)
    } catch {
        Write-Error "git is unavailable"
    }

    return $branchName
}

# Effective map compile mode: maps always get a full (final) compile on the repository's default branch,
# whatever -Fast asked for. $env:MAP_FULL_COMPILE ('true'/'false', set in CI by Get-MapBuildKey.ps1) wins,
# so the compile always matches the map cache key computed earlier in the same job.
function Get-Map-Full-Compile {
    param (
        [bool]$requested
    )

    if ($env:MAP_FULL_COMPILE -in 'true', 'false') {
        return $env:MAP_FULL_COMPILE -eq 'true'
    }

    $currentBranchName = $(Git-Current-Branch-Name)
    $headBranchName = $(Git-Head-Branch-Name)
    Write-Host "checking branches [currentBranchName=$currentBranchName, headBranchName=$headBranchName]"
    if ($currentBranchName -eq $headBranchName) {
        Write-Host "current branch is head branch, setting full compilation of maps..."
        return $true
    }
    return $requested
}

function Git-Hash {
    param (
        $withDate
    )

    $commitHash = "unknown"

    try {
        $commitHash = (git rev-parse HEAD).Substring(0,7)
    } catch {
        Write-Error "git is unavailable"
    }

    if ($withDate) {
        $versionDate = [System.DateTime]::Now.ToString('yyyy-MM-dd.HH:mm:ss') + "-"
    }
    $version = "${versionDate}git-$commitHash"

    return $version
}
