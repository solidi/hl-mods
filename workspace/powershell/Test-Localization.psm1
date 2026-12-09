
# Checks that the Russian language overlay (redist_ru -> <gamedir>_russian) still
# matches the English sources in redist. See ai/localization.md.

function Get-StrictEncoding($codePage) {
    if ($codePage -eq 1251) {
        [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance)
    }
    return [Text.Encoding]::GetEncoding($codePage,
        [Text.EncoderFallback]::ExceptionFallback,
        [Text.DecoderFallback]::ExceptionFallback)
}

function Test-HasBom([byte[]]$bytes) {
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) -or
           ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE)
}

function Read-Utf8NoBom($path, $errors) {
    $bytes = [IO.File]::ReadAllBytes($path)
    if (Test-HasBom $bytes) {
        $errors.Add("${path}: must be UTF-8 without a BOM")
    }
    try {
        return (Get-StrictEncoding 65001).GetString($bytes)
    } catch {
        $errors.Add("${path}: is not valid UTF-8")
        return ""
    }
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
        $srcDir = $null
    )

    $errors = [System.Collections.Generic.List[string]]::new()
    $cp1251 = Get-StrictEncoding 1251
    $utf8 = Get-StrictEncoding 65001

    # GameUI resource: UTF-16 LE with BOM, same Ice_* token set as English.
    $enRes = "$redistDir\resource\${gameFolder}_english.txt"
    $ruRes = "$redistRuDir\resource\${gameFolder}_russian.txt"
    $ruResBytes = [IO.File]::ReadAllBytes($ruRes)
    if (!($ruResBytes.Length -ge 2 -and $ruResBytes[0] -eq 0xFF -and $ruResBytes[1] -eq 0xFE)) {
        $errors.Add("${ruRes}: must be UTF-16 LE with a BOM")
    }
    $enTokens = Get-ResourceTokens ([IO.File]::ReadAllText($enRes, [Text.Encoding]::Unicode))
    $ruText = [IO.File]::ReadAllText($ruRes, [Text.Encoding]::Unicode)
    $ruTokens = Get-ResourceTokens $ruText
    if ($ruText -notmatch '"Language"\s+"Russian"') {
        $errors.Add("${ruRes}: missing `"Language`" `"Russian`"")
    }
    Compare-Object $enTokens $ruTokens | ForEach-Object {
        $side = if ($_.SideIndicator -eq '<=') { "missing from $ruRes" } else { "not in $enRes" }
        $errors.Add("resource token $($_.InputObject) $side")
    }

    # titles.txt: CP1251, same entry names, same %s count, lines under 500 bytes.
    $ruTitlesPath = "$redistRuDir\titles.txt"
    $ruTitleBytes = [IO.File]::ReadAllBytes($ruTitlesPath)
    if (Test-HasBom $ruTitleBytes) {
        $errors.Add("${ruTitlesPath}: must not have a BOM")
    }
    $looksUtf8 = $false
    try { $u = $utf8.GetString($ruTitleBytes); $looksUtf8 = $u -match '[^\x00-\x7F]' } catch { }
    if ($looksUtf8) {
        $errors.Add("${ruTitlesPath}: looks UTF-8; it must be Windows-1251")
    }
    $ruTitles = Get-TitleEntries ($cp1251.GetString($ruTitleBytes))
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
            if ($cp1251.GetByteCount($line) -ge 500) {
                $errors.Add("titles entry ${name}: a line is 500+ bytes")
            }
        }
        # CI_* entries are TextMsg templates formatted into MSG_BUF_SIZE (128) on the client.
        if ($name.StartsWith('CI_')) {
            foreach ($pair in @(@('English', $enTitles[$name]), @('Russian', $ruTitles[$name]))) {
                $bytes = $cp1251.GetByteCount(($pair[1] -join "`n"))
                if ($bytes -gt 100) {
                    $errors.Add("titles entry ${name}: $($pair[0]) text is $bytes bytes; TextMsg templates must stay under 100")
                }
            }
        }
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

        # Client lookups pass the titles text as a printf format with a fixed argument list,
        # so the in-code English fallback and the titles entry must agree on the %s count.
        $lookups = Get-ChildItem "$srcDir\cl_dll" -Recurse -Include *.cpp |
            Select-String -Pattern 'Lookup(?:Line|Text)\s*\(\s*"(CI_[A-Za-z0-9_]+)"\s*,\s*"((?:[^"\\]|\\.)*)"' -AllMatches |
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
        [void](Read-Utf8NoBom $path $errors)
        if ((Get-Item $path).Length -ge 1536) {
            $errors.Add("${path}: 1536+ bytes, the MOTD would be cut off")
        }
    }

    [void](Read-Utf8NoBom "$redistRuDir\motd.txt" $errors)

    # commandmenu.txt: UTF-8, same keys/commands as English, labels fit cText[32].
    $ruMenuPath = "$redistRuDir\commandmenu.txt"
    $enMenu = Get-CommandMenu ([IO.File]::ReadAllText("$redistDir\commandmenu.txt"))
    $ruMenu = Get-CommandMenu (Read-Utf8NoBom $ruMenuPath $errors)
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
        Throw "Russian localization (redist_ru) is out of date: $($errors.Count) problem(s)."
    }
    Write-Output "Russian localization matches English sources."
}
