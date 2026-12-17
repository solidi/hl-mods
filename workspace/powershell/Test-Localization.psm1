
# Checks that a language overlay (redist_<code> -> <gamedir>_<language>, see Languages.psm1)
# still matches the English sources in redist. See ai/localization.md.

Import-Module $PSScriptRoot\Languages.psm1 -Force -DisableNameChecking

function Get-StrictEncoding($codePage) {
    return [Text.Encoding]::GetEncoding($codePage,
        [Text.EncoderFallback]::ExceptionFallback,
        [Text.DecoderFallback]::ExceptionFallback)
}

function Test-HasBom([byte[]]$bytes) {
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) -or
           ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE)
}

function Read-Utf8NoBom($path, $errors, $lang) {
    $bytes = [IO.File]::ReadAllBytes($path)
    if (Test-HasBom $bytes) {
        $errors.Add("${path}: must be UTF-8 without a BOM")
    }
    try {
        $text = (Get-StrictEncoding 65001).GetString($bytes)
    } catch {
        $errors.Add("${path}: is not valid UTF-8")
        return ""
    }
    # VGUI1 converts these files to one byte per letter (Utf8ToVgui) and its bitmap fonts carry
    # either Cyrillic (Windows-1251 cells) or the stock Latin-1 letters, so anything beyond ASCII
    # and the language's letters shows as '?' in menus. Russian keeps е for ё for consistency.
    $bad = [regex]::Matches($text, "[^\x00-\x7F$($lang.Letters)]") | ForEach-Object { $_.Value } | Sort-Object -Unique
    if ($bad) {
        $errors.Add("${path}: characters VGUI1 cannot show: $($bad -join ' ') (allowed: ASCII and $($lang.Letters); use ASCII quotes and hyphens)")
    }
    return $text
}

function Get-ResourceTokens($text) {
    return [regex]::Matches($text, '(?m)^\s*"(Ice_[^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
}

# Returns ordered entries of a titles.txt: name -> body lines.
function Get-TitleEntries($text) {
    $entries = [ordered]@{}
    $lines = $text -split "`r?`n"
    $name = $null
    $inBody = $false
    $prev = $null
    foreach ($raw in $lines) {
        $line = $raw.Trim()
        if ($inBody) {
            if ($line -eq '}') { $inBody = $false; $name = $null; continue }
            $entries[$name] += , $raw
            continue
        }
        if ($line -eq '{' -and $prev) {
            $name = $prev
            $entries[$name] = @()
            $inBody = $true
            continue
        }
        if ($line -and -not $line.StartsWith('//') -and -not $line.StartsWith('$')) {
            $prev = $line
        }
    }
    return $entries
}

# objectives.txt: `Key "text"` lines (cl_dll/objective.cpp). Returns @{ Entries; Bad }.
function Get-ObjectiveEntries($text) {
    $entries = [ordered]@{}
    $bad = [System.Collections.Generic.List[string]]::new()
    foreach ($raw in $text -split "`r?`n") {
        $line = $raw.Trim()
        if (!$line -or $line.StartsWith('//')) { continue }
        $m = [regex]::Match($line, '^(O_[A-Za-z0-9_]+)\s+"([^"]*)"$')
        if (!$m.Success) { $bad.Add($line); continue }
        $entries[$m.Groups[1].Value] = $m.Groups[2].Value
    }
    return @{ Entries = $entries; Bad = $bad }
}

# Problems shared by the English and translated objectives.txt.
function Test-ObjectiveText($path, $key, $text, $errors) {
    $letters = ($text -replace '%s', '').Length
    if ($letters -gt 48) {
        $errors.Add("${path}: $key is $letters letters; objective lines are drawn next to the radar (48 max)")
    }
    if ([regex]::Replace($text, '%[s%]', '').Contains('%')) {
        $errors.Add("${path}: $key may only use %s and %%")
    }
}

# Structure of a console help file (client_commands.txt, server_commands.txt): per line, the
# indentation plus what must stay verbatim. On '- "cmd [args]" - text' lines that is everything
# before the first ' - ' (commands, arguments, mode/mutator names, indices); other bullets and
# headers are prose, so only their shape counts.
function Get-HelpStructure($text) {
    return ($text -split "`r?`n" | ForEach-Object {
        $indent = [regex]::Match($_, '^\s*').Value
        $line = $_.Trim()
        if ($line.StartsWith('- "')) {
            $cut = $line.IndexOf(' - ', 3)
            # A note like '- "allguns" (5) only rolls ...' keeps just the name and index.
            $indent + $(if ($cut -ge 0) { $line.Substring(0, $cut) } else { [regex]::Match($line, '^- "[^"]*"(\s*\(\d+\))?').Value })
        } elseif ($line.StartsWith('- ')) {
            "$indent- *"
        } elseif ($line) {
            "$indent*"
        } else {
            ''
        }
    })
}

# Parses commandmenu.txt the way CreateCommandMenu does: key, label, then "{" or a command.
function Get-CommandMenu($text) {
    $noComments = ($text -split "`r?`n" | ForEach-Object { $_ -replace '//.*$', '' }) -join "`n"
    $tokens = [regex]::Matches($noComments, '"[^"]*"|[{}]|\S+') | ForEach-Object { $_.Value }
    $structure = [System.Collections.Generic.List[string]]::new()
    $labels = [System.Collections.Generic.List[string]]::new()
    $i = 0
    while ($i -lt $tokens.Count) {
        $t = $tokens[$i]
        if ($t -eq '}') { $structure.Add('}'); $i++; continue }
        $key = $t
        $label = if ($i + 1 -lt $tokens.Count) { $tokens[$i + 1].Trim('"') } else { '' }
        $next = if ($i + 2 -lt $tokens.Count) { $tokens[$i + 2] } else { '' }
        $labels.Add($label)
        if ($next -eq '{') {
            $structure.Add("$key {")
        } else {
            $structure.Add("$key $next")
        }
        $i += 3
    }
    return @{ Structure = $structure; Labels = $labels }
}

function Test-Localization {
    param (
        $redistDir,
        $redistRuDir,
        $gameFolder = "ice_v1_2",
        $srcDir = $null,
        $language = 'russian'
    )

    $lang = Get-LanguageOverlays $language
    if (!$lang) {
        Throw "Unknown language overlay '$language' (see Languages.psm1)."
    }
    $errors = [System.Collections.Generic.List[string]]::new()
    $utf8 = Get-StrictEncoding 65001

    # GameUI resource: UTF-16 LE with BOM, same Ice_* token set as English.
    $enRes = "$redistDir\resource\${gameFolder}_english.txt"
    $ruRes = "$redistRuDir\resource\${gameFolder}_$($lang.Name).txt"
    $ruResBytes = [IO.File]::ReadAllBytes($ruRes)
    if (!($ruResBytes.Length -ge 2 -and $ruResBytes[0] -eq 0xFF -and $ruResBytes[1] -eq 0xFE)) {
        $errors.Add("${ruRes}: must be UTF-16 LE with a BOM")
    }
    $enTokens = Get-ResourceTokens ([IO.File]::ReadAllText($enRes, [Text.Encoding]::Unicode))
    $ruText = [IO.File]::ReadAllText($ruRes, [Text.Encoding]::Unicode)
    $ruTokens = Get-ResourceTokens $ruText
    if ($ruText -notmatch "`"Language`"\s+`"$($lang.Display)`"") {
        $errors.Add("${ruRes}: missing `"Language`" `"$($lang.Display)`"")
    }
    Compare-Object $enTokens $ruTokens | ForEach-Object {
        $side = if ($_.SideIndicator -eq '<=') { "missing from $ruRes" } else { "not in $enRes" }
        $errors.Add("resource token $($_.InputObject) $side")
    }

    # titles.txt: UTF-8 without BOM (the HL25 engine font decodes UTF-8), same entry names,
    # same %s count, lines under 500 bytes.
    $ruTitlesPath = "$redistRuDir\titles.txt"
    $ruTitles = Get-TitleEntries (Read-Utf8NoBom $ruTitlesPath $errors $lang)
    $enTitles = Get-TitleEntries ([IO.File]::ReadAllText("$redistDir\titles.txt"))
    Compare-Object ([string[]]$enTitles.Keys) ([string[]]$ruTitles.Keys) | ForEach-Object {
        $side = if ($_.SideIndicator -eq '<=') { "missing from $ruTitlesPath" } else { "not in redist\titles.txt" }
        $errors.Add("titles entry $($_.InputObject) $side")
    }
    foreach ($name in $enTitles.Keys) {
        if (!$ruTitles.Contains($name)) { continue }
        $enArgs = ([regex]::Matches(($enTitles[$name] -join "`n"), '%s')).Count
        $ruArgs = ([regex]::Matches(($ruTitles[$name] -join "`n"), '%s')).Count
        if ($enArgs -ne $ruArgs) {
            $errors.Add("titles entry ${name}: has $ruArgs %s, English has $enArgs")
        }
        foreach ($line in $ruTitles[$name]) {
            if ($utf8.GetByteCount($line) -ge 500) {
                $errors.Add("titles entry ${name}: a line is 500+ bytes")
            }
        }
        # CI_* entries are TextMsg templates formatted into MSG_BUF_SIZE (256) on the client,
        # together with the [HH:MM] prefix and the parameters.
        if ($name.StartsWith('CI_')) {
            foreach ($pair in @(@('English', $enTitles[$name]), @($lang.Display, $ruTitles[$name]))) {
                $bytes = $utf8.GetByteCount(($pair[1] -join "`n"))
                if ($bytes -gt 180) {
                    $errors.Add("titles entry ${name}: $($pair[0]) text is $bytes bytes; TextMsg templates must stay under 180")
                }
            }
        }
    }

    # Engine parser (tmessage.cpp in ReHLDS): MAX_MESSAGES 1000 entries is a fatal Sys_Error, and
    # entry names share a NAME_HEAP_SIZE 16384-byte heap; overflowing it drops the whole file.
    # HL25 may differ, so keep a margin under both.
    foreach ($pair in @(@('redist\titles.txt', $enTitles), @($ruTitlesPath, $ruTitles))) {
        $count = $pair[1].Count
        $nameBytes = 0
        foreach ($key in $pair[1].Keys) { $nameBytes += $utf8.GetByteCount($key) + 1 }
        if ($count -ge 950) {
            $errors.Add("$($pair[0]): $count entries; the engine stops at 1000 (keep under 950)")
        }
        if ($nameBytes -ge 15000) {
            $errors.Add("$($pair[0]): entry names take $nameBytes bytes; the engine name heap is 16384 (keep under 15000)")
        }
    }

    # Vote-mutator subtitles: one line in a fixed-width button, drawn one byte per letter.
    foreach ($name in $ruTitles.Keys) {
        if (!$name.StartsWith('CI_MD_')) { continue }
        $text = ($ruTitles[$name] -join ' ').Trim()
        if ($ruTitles[$name].Count -ne 1 -or $text.Length -gt 55) {
            $errors.Add("titles entry ${name}: must be one line of 55 letters or fewer (vote-mutator button)")
        }
    }

    # The client picks the VGUI1 bitmap font charset from this entry (vgui_SchemeManager.cpp).
    $charset = if ($ruTitles.Contains('CI_VguiCharset')) { ($ruTitles['CI_VguiCharset'] -join '').Trim() } else { '' }
    if ($charset -ne $lang.Charset) {
        $errors.Add("titles entry CI_VguiCharset in ${ruTitlesPath} is '$charset', must be '$($lang.Charset)'")
    }

    # Every #CI_* token the game code sends or looks up must exist in titles.txt.
    if ($srcDir) {
        $used = Get-ChildItem "$srcDir\dlls", "$srcDir\cl_dll" -Recurse -Include *.cpp, *.h |
            Select-String -Pattern '"#?(CI_[A-Za-z0-9_]+)"' -AllMatches |
            ForEach-Object { $_.Matches } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
        foreach ($token in $used) {
            if (!$enTitles.Contains($token)) {
                $errors.Add("source uses #$token but redist\titles.txt has no entry for it")
            }
        }

        # CI_MD_<name> is built at runtime from sMutators[] (vgui_VoteMutatorWindow.cpp), so the token
        # scan above cannot see it. Rows whose description is just the name are hidden from the panel.
        $viewport = Get-Content "$srcDir\cl_dll\vgui_TeamFortressViewport.cpp" -Raw
        $table = [regex]::Match($viewport, '(?s)MutatorInfo\s+sMutators\[\]\s*=\s*\{(.*?)\n\};').Groups[1].Value
        foreach ($m in [regex]::Matches($table, '\{\s*"([^"]+)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*\}')) {
            $mutator = $m.Groups[1].Value
            if ($m.Groups[2].Value -eq $mutator) { continue }
            if (!$enTitles.Contains("CI_MD_$mutator")) {
                $errors.Add("sMutators[] has '$mutator' but redist\titles.txt has no CI_MD_$mutator entry")
            }
        }

        # Client lookups pass the titles text as a printf format with a fixed argument list,
        # so the in-code English fallback and the titles entry must agree on the %s count.
        $lookups = Get-ChildItem "$srcDir\cl_dll" -Recurse -Include *.cpp |
            Select-String -Pattern '(?:Lookup|Vgui)(?:Line|Text)\s*\(\s*"(CI_[A-Za-z0-9_]+)"\s*,\s*"((?:[^"\\]|\\.)*)"' -AllMatches |
            ForEach-Object { $_.Matches }
        foreach ($m in $lookups) {
            $token = $m.Groups[1].Value
            if (!$enTitles.Contains($token)) { continue }
            $codeArgs = ([regex]::Matches($m.Groups[2].Value, '%s')).Count
            $titleArgs = ([regex]::Matches(($enTitles[$token] -join "`n"), '%s')).Count
            if ($codeArgs -ne $titleArgs) {
                $errors.Add("client fallback for $token has $codeArgs %s, titles.txt has $titleArgs")
            }
        }
    }

    # Mode briefings: same files, UTF-8, within the MOTD cap (MAX_MOTD_LENGTH 1536).
    $enModes = (Get-ChildItem "$redistDir\modes" -Filter *.txt).Name | Sort-Object
    $ruModes = (Get-ChildItem "$redistRuDir\modes" -Filter *.txt -ErrorAction Ignore).Name | Sort-Object
    Compare-Object @($enModes) @($ruModes) | ForEach-Object {
        $side = if ($_.SideIndicator -eq '<=') { "missing from $redistRuDir\modes" } else { "not in $redistDir\modes" }
        $errors.Add("mode briefing $($_.InputObject) $side")
    }
    foreach ($mode in $ruModes) {
        $path = "$redistRuDir\modes\$mode"
        [void](Read-Utf8NoBom $path $errors $lang)
        if ((Get-Item $path).Length -ge 1536) {
            $errors.Add("${path}: 1536+ bytes, the MOTD would be cut off")
        }
    }

    [void](Read-Utf8NoBom "$redistRuDir\motd.txt" $errors $lang)

    # objectives.txt: objective HUD lines, keyed "#O_*" by the server (UTIL_ObjStr).
    $enObjPath = "$redistDir\objectives.txt"
    $enObj = Get-ObjectiveEntries ([IO.File]::ReadAllText($enObjPath))
    foreach ($b in $enObj.Bad) { $errors.Add("${enObjPath}: malformed line '$b'") }
    foreach ($k in $enObj.Entries.Keys) { Test-ObjectiveText $enObjPath $k $enObj.Entries[$k] $errors }
    $trObjPath = "$redistRuDir\objectives.txt"
    if (!(Test-Path $trObjPath)) {
        $errors.Add("${trObjPath}: missing (translate $enObjPath)")
    } else {
        $trObj = Get-ObjectiveEntries (Read-Utf8NoBom $trObjPath $errors $lang)
        foreach ($b in $trObj.Bad) { $errors.Add("${trObjPath}: malformed line '$b'") }
        Compare-Object ([string[]]$enObj.Entries.Keys) ([string[]]$trObj.Entries.Keys) | ForEach-Object {
            $side = if ($_.SideIndicator -eq '<=') { "missing from $trObjPath" } else { "not in $enObjPath" }
            $errors.Add("objective $($_.InputObject) $side")
        }
        foreach ($k in $trObj.Entries.Keys) {
            Test-ObjectiveText $trObjPath $k $trObj.Entries[$k] $errors
            if ($enObj.Entries.Contains($k)) {
                $enArgs = ([regex]::Matches($enObj.Entries[$k], '%s')).Count
                $trArgs = ([regex]::Matches($trObj.Entries[$k], '%s')).Count
                if ($enArgs -ne $trArgs) {
                    $errors.Add("objective ${k}: $($lang.Display) has $trArgs %s, English has $enArgs")
                }
            }
        }
    }
    if ($srcDir) {
        $objUsed = Get-ChildItem "$srcDir\dlls" -Recurse -Include *.cpp, *.h |
            Select-String -Pattern '"#(O_[A-Za-z0-9_]+)"' -AllMatches |
            ForEach-Object { $_.Matches } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
        foreach ($k in $objUsed) {
            if (!$enObj.Entries.Contains($k)) { $errors.Add("source uses #$k but $enObjPath has no entry for it") }
        }
        foreach ($k in $enObj.Entries.Keys) {
            if ($objUsed -notcontains $k) { $errors.Add("$enObjPath has $k, but no code sends it (remove it from every objectives.txt)") }
        }
    }

    # Console help files ("help" / "help_server" point players to them): complete translations,
    # same lines and verbatim commands as English.
    foreach ($help in 'client_commands.txt', 'server_commands.txt') {
        $helpPath = "$redistRuDir\$help"
        if (!(Test-Path $helpPath)) {
            $errors.Add("${helpPath}: missing (translate $redistDir\$help)")
            continue
        }
        $enHelp = Get-HelpStructure ([IO.File]::ReadAllText("$redistDir\$help"))
        $trHelp = Get-HelpStructure (Read-Utf8NoBom $helpPath $errors $lang)
        if ($enHelp.Count -ne $trHelp.Count) {
            $errors.Add("${helpPath}: $($trHelp.Count) lines, English has $($enHelp.Count)")
        }
        $max = [Math]::Min($enHelp.Count, $trHelp.Count)
        $shown = 0
        for ($i = 0; $i -lt $max -and $shown -lt 5; $i++) {
            if ($enHelp[$i] -cne $trHelp[$i]) {
                $errors.Add("${helpPath} line $($i + 1): expected '$($enHelp[$i])', found '$($trHelp[$i])'")
                $shown++
            }
        }
    }

    # commandmenu.txt: UTF-8, same keys/commands as English, labels fit cText[32].
    $ruMenuPath = "$redistRuDir\commandmenu.txt"
    $enMenu = Get-CommandMenu ([IO.File]::ReadAllText("$redistDir\commandmenu.txt"))
    $ruMenu = Get-CommandMenu (Read-Utf8NoBom $ruMenuPath $errors $lang)
    if (($enMenu.Structure -join "`n") -ne ($ruMenu.Structure -join "`n")) {
        Compare-Object $enMenu.Structure $ruMenu.Structure | Select-Object -First 5 | ForEach-Object {
            $errors.Add("commandmenu structure differs ($($_.SideIndicator) English): $($_.InputObject)")
        }
        if (!($errors | Where-Object { $_ -like 'commandmenu structure*' })) {
            $errors.Add("commandmenu structure order differs from English")
        }
    }
    foreach ($label in $ruMenu.Labels) {
        if ($utf8.GetByteCount($label) -gt 31) {
            $errors.Add("commandmenu label '$label' is $($utf8.GetByteCount($label)) bytes; the client keeps 31")
        }
    }

    if ($errors.Count -gt 0) {
        $errors | ForEach-Object { Write-Host "localization: $_" }
        Throw "$($lang.Display) localization ($(Split-Path $redistRuDir -Leaf)) is out of date: $($errors.Count) problem(s)."
    }
    Write-Output "$($lang.Display) localization matches English sources."
}
