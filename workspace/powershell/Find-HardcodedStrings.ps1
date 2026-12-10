<#
.SYNOPSIS
    Reverse scan for player-facing English hard-coded in the game code.

.DESCRIPTION
    Finds string literals passed to text sinks in src/dlls and src/cl_dll and
    reports them as CSV, so they can be moved to titles.txt (#CI_* tokens).
    See ai/localization.md.

    Server sinks: UTIL_ClientPrintAll, ClientPrint (literal or UTIL_VarArgs("...")),
                  UTIL_SayText(All), UTIL_HudMessage(All).
    Client sinks: new Label/CommandButton/... ("..."), DrawHudString*, DrawConsoleString,
                  CenterPrint.

    Category:
      player  - shown on screen or in chat (CENTER/TALK/NOTIFY, client labels). Localize.
      console - HUD_PRINTCONSOLE replies (usage lines, admin dumps). Usually keep English.
      token   - already a "#Token". Nothing to do.

.EXAMPLE
    .\powershell\Find-HardcodedStrings.ps1 -OutCsv hardcoded.csv
    .\powershell\Find-HardcodedStrings.ps1 -Category player -Side server | Format-Table
#>
param (
    [string]$SrcDir = (Join-Path $PSScriptRoot '..\src'),
    [string]$OutCsv,
    [ValidateSet('all', 'player', 'console', 'token')]
    [string]$Category = 'all',
    [ValidateSet('all', 'server', 'client')]
    [string]$Side = 'all'
)

$ErrorActionPreference = 'Stop'
$SrcDir = (Resolve-Path $SrcDir).Path

$literal = '"((?:[^"\\]|\\.)*)"'

$sinks = @(
    @{ Side = 'server'; Name = 'ClientPrint';   Start = '\b(UTIL_ClientPrintAll|ClientPrint)\s*\(' },
    @{ Side = 'server'; Name = 'SayText';       Start = '\bUTIL_SayText(All)?\s*\(' },
    @{ Side = 'server'; Name = 'HudMessage';    Start = '\bUTIL_HudMessage(All)?\s*\(' },
    @{ Side = 'client'; Name = 'Label';         Start = '\bnew\s+(Label|CommandButton|ColorButton|CheckButton|ToggleCommandButton|SpectButton|CTFButton)\s*\(' },
    @{ Side = 'client'; Name = 'DrawHudString'; Start = '\b(gHUD\.)?DrawHudString\w*\s*\(' },
    @{ Side = 'client'; Name = 'DrawConsole';   Start = '\b(gEngfuncs\.pfn)?DrawConsoleString\s*\(' },
    @{ Side = 'client'; Name = 'CenterPrint';   Start = '\bCenterPrint\s*\(' }
)

function Get-Statement([string]$text, [int]$start) {
    # Reads from the sink's opening '(' to its matching ')', skipping string contents.
    $depth = 0; $i = $text.IndexOf('(', $start); $inStr = $false
    for (; $i -lt $text.Length; $i++) {
        $c = $text[$i]
        if ($inStr) {
            if ($c -eq '\') { $i++; continue }
            if ($c -eq '"') { $inStr = $false }
            continue
        }
        if ($c -eq '"') { $inStr = $true; continue }
        if ($c -eq '(') { $depth++ }
        elseif ($c -eq ')') { $depth--; if ($depth -eq 0) { return $text.Substring($start, $i - $start + 1) } }
        elseif ($c -eq ';') { break }
    }
    return $text.Substring($start, [Math]::Min(400, $text.Length - $start))
}

function Get-SuggestedToken([string]$s) {
    $s = $s -replace '^\[[^\]]*\]\s*', '' -replace '\\n', ' ' -replace '%[-+ #0-9.]*[sdifcu]', ' ' -replace "[^A-Za-z0-9 ]", ' '
    $words = ($s -split '\s+' | Where-Object { $_ } | Select-Object -First 4 | ForEach-Object { $_.Substring(0, 1).ToUpper() + $_.Substring(1).ToLower() })
    if (!$words) { return '' }
    return 'CI_' + ($words -join '')
}

$results = [System.Collections.Generic.List[object]]::new()
$files = Get-ChildItem (Join-Path $SrcDir 'dlls'), (Join-Path $SrcDir 'cl_dll') -Recurse -Include *.cpp

foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file.FullName)
    # Blank out comments (keeping offsets) so commented-out prints are not reported.
    $code = [regex]::Replace($text, '//[^\r\n]*|/\*[\s\S]*?\*/', { param($m) $m.Value -replace '[^\r\n]', ' ' })
    $lineStarts = [System.Collections.Generic.List[int]]::new(); $lineStarts.Add(0)
    for ($i = 0; $i -lt $code.Length; $i++) { if ($code[$i] -eq "`n") { $lineStarts.Add($i + 1) } }
    $rel = $file.FullName.Substring($SrcDir.Length + 1)
    $fileSide = if ($rel.StartsWith('dlls')) { 'server' } else { 'client' }

    foreach ($sink in $sinks) {
        if ($sink.Side -ne $fileSide) { continue }
        foreach ($m in [regex]::Matches($code, $sink.Start)) {
            # Skip the helper definitions/declarations themselves.
            $before = $code.Substring([Math]::Max(0, $m.Index - 20), [Math]::Min(20, $m.Index))
            if ($before -match '(void|char|int|\*)\s*$') { continue }

            $stmt = Get-Statement $code $m.Index
            $lit = [regex]::Match($stmt, $literal)
            if (!$lit.Success) { continue }
            $str = $lit.Groups[1].Value
            if ($str -match '^\s*(%[-+ #0-9.]*[sdifc]|\\n)*\s*$') { continue }

            $dest = ([regex]::Match($stmt, 'HUD_PRINT(\w+)')).Groups[1].Value
            $cat = if ($str.StartsWith('#') -or $stmt -match '(Lookup|Vgui)(Line|Text)\s*\(|Localise(TextString|Vgui)\s*\(') { 'token' }
                        elseif ($dest -eq 'CONSOLE') { 'console' }
                        else { 'player' }

            $line = [Array]::BinarySearch($lineStarts.ToArray(), $m.Index)
            if ($line -lt 0) { $line = (-bnot $line) - 1 }

            $results.Add([pscustomobject]@{
                File           = $rel
                Line           = $line + 1
                Side           = $sink.Side
                Sink           = $sink.Name
                Dest           = $dest
                Category       = $cat
                VarArgs        = [bool]($stmt -match 'UTIL_VarArgs\s*\(\s*"')
                Text           = $str
                SuggestedToken = if ($cat -eq 'player') { Get-SuggestedToken $str } else { '' }
            })
        }
    }
}

$out = $results | Where-Object {
    ($Category -eq 'all' -or $_.Category -eq $Category) -and ($Side -eq 'all' -or $_.Side -eq $Side)
} | Sort-Object File, Line

if ($OutCsv) {
    $out | Export-Csv -Path $OutCsv -NoTypeInformation -Encoding utf8
    Write-Host "Wrote $(@($out).Count) rows to $OutCsv"
}

$results | Group-Object Side, Category | Sort-Object Name | ForEach-Object {
    Write-Host ("{0,-20} {1,5}" -f $_.Name, $_.Count)
}

if (!$OutCsv) { $out }
