# The game manual: redist/manual/cir_manual.html is generated from workspace/manual/source by
# workspace/manual/source/tools/build.py (Python 3, standard library only). The HTML is not
# committed (redist/manual/ is gitignored, like redist/maps/): Build-Release.ps1 and CI build it
# fresh for every package. See workspace/ai/manual.md.

function Get-ManualPython {
    foreach ($name in @('python3', 'python', 'py')) {
        $cmd = Get-Command $name -CommandType Application -ErrorAction Ignore | Select-Object -First 1
        if (!$cmd) { continue }
        # Skip the Windows Store alias, which prints "Python was not found" instead of running.
        $major = & $cmd.Source -c "import sys; print(sys.version_info[0])" 2>$null
        if ($LASTEXITCODE -eq 0 -and "$major".Trim() -eq '3') { return $cmd.Source }
    }
    Throw "Python 3 is required to build or verify the manual (workspace/manual). Install it, e.g. 'winget install Python.Python.3.12'."
}

# Builds the manual from its sources into $outFile (creating its folder) and returns the build's
# console output. Throws if the build fails or reports warnings (broken links, bad ids, unknown tags).
function Build-Manual {
    param (
        $rootDir,
        $outFile = "${rootDir}\redist\manual\cir_manual.html"
    )

    $python = Get-ManualPython
    # redist/manual is gitignored, so a fresh clone has no folder; build.py does not create it.
    [void](New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outFile))
    $source = "${rootDir}\manual\source"
    $output = & $python -I "${source}\tools\build.py" "${source}\parts" "${source}\assets\icons" "${source}\tools\template.html" $outFile 2>&1
    if ($LASTEXITCODE -ne 0) {
        Throw "Manual build failed:`n$($output -join "`n")"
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
