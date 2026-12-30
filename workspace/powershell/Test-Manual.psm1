# The game manual: redist/manual/cir_manual.html is generated from workspace/manual/source by
# workspace/manual/source/tools/build.ps1 (PowerShell 7; nothing else to install). The HTML is not
# committed (redist/manual/ is gitignored, like redist/maps/): Build-Release.ps1 and CI build it
# fresh for every package. See workspace/ai/manual.md.

# Builds the manual from its sources into $outFile (creating its folder) and returns the build's
# console output. Throws if the build fails or reports warnings (broken links, bad ids, unknown tags,
# unsupported markup).
function Build-Manual {
    param (
        $rootDir,
        $outFile = "${rootDir}\redist\manual\cir_manual.html"
    )

    $source = "${rootDir}\manual\source"
    $buildArgs = @("${source}\parts", "${source}\assets\icons", "${source}\tools\template.html", $outFile)
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        $output = & "${source}\tools\build.ps1" @buildArgs
    } else {
        # build.ps1 needs PowerShell 7 (System.Text.Json); Windows PowerShell hands it to pwsh.
        if (!(Get-Command pwsh -ErrorAction Ignore)) {
            Throw "Building the manual needs PowerShell 7 (pwsh): 'winget install Microsoft.PowerShell'."
        }
        $output = & pwsh -NoProfile -File "${source}\tools\build.ps1" @buildArgs 2>&1
        if ($LASTEXITCODE -ne 0) {
            Throw "Manual build failed:`n$($output -join "`n")"
        }
    }
    $text = $output -join "`n"
    if ($text -notmatch '(?m)^0 warnings') {
        Throw "Manual build reported warnings; fix the parts in ${source}\parts:`n$text"
    }
    return $output
}

# Checks a built manual (run Build-Manual first): it describes this release and is the only file
# in redist/manual.
function Test-Manual {
    param (
        $rootDir,
        $gameFolder
    )

    $html = "${rootDir}\redist\manual\cir_manual.html"
    if (!(Test-Path $html)) {
        Throw "Missing $html. Build it first: Import-Module .\powershell\Test-Manual.psm1; Build-Manual `$PWD"
    }
    $shipped = [IO.File]::ReadAllText($html)

    # 1. The manual describes this release (ice_v1_3 -> v1.3).
    if ($gameFolder -match '^ice_v(\d+)_(\d+)$') {
        $version = "v$($Matches[1]).$($Matches[2])"
        # Pages are embedded as script data, where "</" is written "<\/"; match up to the version only.
        if ($shipped -notmatch ([regex]::Escape("This manual covers version <strong>$version") + '<')) {
            Throw "The manual's welcome page (start-welcome in workspace\manual\source\parts\start.json) does not say it covers $version."
        }
        if (!$shipped.Contains($gameFolder)) {
            Throw "The manual never mentions the game folder $gameFolder."
        }
    }

    # 2. Only the HTML ships: the authoring files stay in workspace/manual.
    $extra = Get-ChildItem "${rootDir}\redist\manual" -Recurse | Where-Object { $_.Name -ne 'cir_manual.html' }
    if ($extra) {
        Throw "redist\manual must hold only cir_manual.html; move these to workspace\manual: $($extra.FullName -join ', ')"
    }

    Write-Output "manual verified: $html"
}
