<#
Assemble the Cold Ice Remastered manual into one self-contained HTML file.

Usage: pwsh build.ps1 PARTS_DIR ICONS_DIR TEMPLATE OUT.html
Reads every *.json part (see BRIEF.md), sanitises the HTML to the allowed subset, resolves links,
builds the search index and writes one offline file. Needs PowerShell 7 (pwsh) only.

The build is deterministic: the same sources give the same bytes. It reproduces the first edition's
build.py (Python) exactly, so its ordering, escaping and JSON rules follow Python's: ordinal string
order, insertion-ordered maps, json.dumps(ensure_ascii=False, separators=(',', ':')).

The HTML tokenizer is strict where build.py was lenient: page HTML may use only the allowed tags,
attributes in quotes, and named or numeric character references. Anything else (comments, a stray
"<" or "&") is a warning, and Build-Manual fails on any warning.
#>
param(
    [Parameter(Mandatory)] [string] $PartsDir,
    [Parameter(Mandatory)] [string] $IconsDir,
    [Parameter(Mandatory)] [string] $TemplateFile,
    [Parameter(Mandatory)] [string] $OutFile,
    # spectator overviews (<map>.bmp) for pages with an "overview" key; default: the game folder's overviews/
    [string] $OverviewsDir = (Join-Path $PartsDir '..\..\..\redist\overviews'),
    # add-on maps' overviews are gitignored in redist/overviews until Copy-Addons runs; the fallback is the
    # add-ons submodule's own copy, <AddOnsDir>\<map>\redist\overviews\<map>.bmp
    [string] $AddOnsDir = (Join-Path $PartsDir '..\..\..\add-ons')
)

Set-StrictMode -Version 3
$ErrorActionPreference = 'Stop'

$CATEGORY_ORDER = @(
    'Getting Started', 'Weapons', 'Game Modes', 'Mutators', 'Moves & Abilities', 'Items & Runes', 'Bots', 'Voting',
    'Game Rules & Servers', 'HUD & Interface', 'Commands & Settings', 'Maps', 'Mapping', 'Modding & SDK', 'Single Player'
)
# optional fixed section order per category; sections not listed are ordered by their lowest page order
$SECTION_ORDER = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
$SECTION_ORDER['Weapons'] = @('Guides', 'Slot 1: melee', 'Slot 2: pistols & SMGs', 'Slot 3: shotguns & rifles',
                  'Slot 4: heavy weapons', 'Slot 5: throwables & equipment', 'Slot 6: dual weapons',
                  'Slot 7: heavy duals', 'Ammunition', 'Icon gallery')
# HUD lists whose weapon has another classname in the code
$ICON_PAGE = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
$ICON_PAGE['weapon_9mmhandgun'] = 'weapon-glock'; $ICON_PAGE['weapon_357'] = 'weapon-python'; $ICON_PAGE['weapon_9mmar'] = 'weapon-mp5'
$ALLOWED = [Collections.Generic.HashSet[string]]::new([string[]]@(
    'h2', 'h3', 'h4', 'p', 'ul', 'ol', 'li', 'table', 'thead', 'tbody', 'tr', 'th', 'td',
    'code', 'pre', 'strong', 'em', 'a', 'br', 'div', 'span', 'kbd', 'blockquote', 'b', 'i'))
$VOID = [Collections.Generic.HashSet[string]]::new([string[]]@('br'))
$CLASS_OK = [Collections.Generic.HashSet[string]]::new([string[]]@('div', 'span', 'table'))
$ID_RE = [regex]'^[a-z0-9][a-z0-9-]*$'
$warnings = [Collections.Generic.List[string]]::new()
$ORD = [StringComparison]::Ordinal

function Add-Warning([string] $msg) { $warnings.Add($msg) }

# ---------------------------------------------------------------- Python-compatible helpers
# A fresh insertion-ordered, case-sensitive map (Python dict).
function New-Map { return [Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal) }

# A case-sensitive lookup table (PowerShell's @{} ignores case; Python's dict does not).
function New-Dict { return , [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal) }

# Python str() of a JSON value.
function ConvertTo-PyStr($v) {
    if ($null -eq $v) { return 'None' }
    if ($v -is [bool]) { if ($v) { return 'True' } else { return 'False' } }
    if ($v -is [double]) { return $v.ToString('R', [Globalization.CultureInfo]::InvariantCulture) }
    return [string]$v
}

# Python truthiness of a JSON value.
function Test-PyTrue($v) {
    if ($null -eq $v) { return $false }
    if ($v -is [string]) { return $v.Length -gt 0 }
    if ($v -is [bool]) { return $v }
    if ($v -is [long] -or $v -is [double]) { return $v -ne 0 }
    if ($v -is [Collections.ICollection]) { return $v.Count -gt 0 }
    return $true
}

# Python dict.get(key, default).
function Get-Key($map, [string] $key, $default = $null) {
    # the comma keeps a list a list (PowerShell would unroll it)
    if ($map.Contains($key)) { return , $map[$key] }
    return , $default
}

# Python html.escape(s, quote).
function ConvertTo-HtmlEscaped([string] $s, [bool] $quote = $true) {
    $s = $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;')
    if ($quote) { $s = $s.Replace('"', '&quot;').Replace("'", '&#x27;') }
    return $s
}

function ConvertFrom-HtmlEscaped([string] $s) { return [Net.WebUtility]::HtmlDecode($s) }

# JSON reading without PowerShell's conversions (ConvertFrom-Json turns date-like strings into DateTime).
function ConvertFrom-JsonElement([Text.Json.JsonElement] $e) {
    switch ($e.ValueKind) {
        'Object' {
            $m = New-Map
            foreach ($prop in $e.EnumerateObject()) { $m[$prop.Name] = ConvertFrom-JsonElement $prop.Value }
            return $m
        }
        'Array' {
            $l = [Collections.Generic.List[object]]::new()
            foreach ($item in $e.EnumerateArray()) { $l.Add((ConvertFrom-JsonElement $item)) }
            return , $l
        }
        'String' { return $e.GetString() }
        'Number' {
            [long]$n = 0
            if ($e.TryGetInt64([ref]$n)) { return $n }
            return $e.GetDouble()
        }
        'True' { return $true }
        'False' { return $false }
        default { return $null }
    }
}

# json.dumps(..., ensure_ascii=False, separators=(',', ':')) of maps, lists, strings, integers and null.
$JSON_CTRL = [regex]'[\x00-\x1f]'
function Write-JsonValue([Text.StringBuilder] $sb, $v) {
    if ($null -eq $v) { [void]$sb.Append('null'); return }
    if ($v -is [string]) {
        $s = $v.Replace('\', '\\').Replace('"', '\"')
        if ($JSON_CTRL.IsMatch($s)) {
            $s = $JSON_CTRL.Replace($s, {
                param($m)
                switch ([int][char]$m.Value) {
                    8 { '\b' } 9 { '\t' } 10 { '\n' } 12 { '\f' } 13 { '\r' }
                    default { '\u{0:x4}' -f [int][char]$m.Value }
                }
            })
        }
        [void]$sb.Append('"').Append($s).Append('"')
        return
    }
    if ($v -is [bool]) { [void]$sb.Append($(if ($v) { 'true' } else { 'false' })); return }
    if ($v -is [int] -or $v -is [long]) { [void]$sb.Append($v.ToString([Globalization.CultureInfo]::InvariantCulture)); return }
    if ($v -is [Collections.IDictionary]) {
        [void]$sb.Append('{')
        $first = $true
        foreach ($k in $v.Keys) {
            if (!$first) { [void]$sb.Append(',') }
            $first = $false
            Write-JsonValue $sb ([string]$k)
            [void]$sb.Append(':')
            Write-JsonValue $sb $v[$k]
        }
        [void]$sb.Append('}')
        return
    }
    if ($v -is [Collections.IEnumerable]) {
        [void]$sb.Append('[')
        $first = $true
        foreach ($x in $v) {
            if (!$first) { [void]$sb.Append(',') }
            $first = $false
            Write-JsonValue $sb $x
        }
        [void]$sb.Append(']')
        return
    }
    Throw "build.ps1: cannot write $($v.GetType()) as JSON"
}

# Python's repr() of a flat str->int dict, for the console summary.
function Format-PyDict($map) {
    $items = foreach ($k in $map.Keys) { "'$k': $($map[$k])" }
    return '{' + ($items -join ', ') + '}'
}

# A stable sort by a key list, compared like Python tuples (numbers by value, strings by code point).
function Compare-Key($a, $b) {
    for ($i = 0; $i -lt $a.Count; $i++) {
        $x = $a[$i]; $y = $b[$i]
        if ($x -is [string]) { $c = [string]::CompareOrdinal($x, $y) } else { $c = ([double]$x).CompareTo([double]$y) }
        if ($c -ne 0) { return $c }
    }
    return 0
}

# ---------------------------------------------------------------- load parts
$pages = [Collections.Generic.List[object]]::new()
$seen = New-Dict
$partFiles = [string[]]@(Get-ChildItem -LiteralPath $PartsDir -File | ForEach-Object Name | Where-Object { $_.EndsWith('.json', [StringComparison]::Ordinal) })
[Array]::Sort($partFiles, [StringComparer]::Ordinal)
foreach ($fn in $partFiles) {
    try {
        $doc = [Text.Json.JsonDocument]::Parse([IO.File]::ReadAllText((Join-Path $PartsDir $fn), [Text.Encoding]::UTF8))
        $data = ConvertFrom-JsonElement $doc.RootElement
        $doc.Dispose()
    } catch {
        Add-Warning "${fn}: does not parse: $($_.Exception.Message)"
        continue
    }
    foreach ($p in (Get-Key $data 'pages' @())) {
        $pid_ = (ConvertTo-PyStr (Get-Key $p 'id' '')).Trim().ToLowerInvariant()
        if (!$ID_RE.IsMatch($pid_)) {
            Add-Warning "${fn}: bad page id '$pid_'"
            continue
        }
        if ($seen.ContainsKey($pid_)) {
            Add-Warning "${fn}: duplicate page id $pid_ (also in $($seen[$pid_])); later one renamed"
            $n = 2
            while ($seen.ContainsKey("$pid_-$n")) { $n++ }
            $pid_ = "$pid_-$n"
        }
        $seen[$pid_] = $fn
        $p['id'] = $pid_
        $p['_part'] = $fn
        $pages.Add($p)
    }
}

$pageIds = [Collections.Generic.HashSet[string]]::new([string[]]@($pages | ForEach-Object { $_['id'] }), [StringComparer]::Ordinal)

# ---------------------------------------------------------------- sanitiser
# Tokens: a start or end tag, or the text between tags. Attribute values are in double or single quotes.
$TAG_RE = [regex]'<(/?)([a-zA-Z][a-zA-Z0-9]*)((?:\s+[a-zA-Z_:][-a-zA-Z0-9_:.]*(?:\s*=\s*(?:"[^"]*"|''[^'']*''))?)*)\s*(/?)>'
$ATTR_RE = [regex]'([a-zA-Z_:][-a-zA-Z0-9_:.]*)(?:\s*=\s*(?:"([^"]*)"|''([^'']*)''))?'
$BAD_TEXT_RE = [regex]'<|&(?!(?:#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z][a-zA-Z0-9]*);)'
$CLASS_RE = [regex]'^[a-z0-9-]+$'

function Invoke-Sanitiser([string] $pid_, [string] $html) {
    # Inline on purpose: a function or scriptblock call per tag would make the build several times slower.
    $out = [Collections.Generic.List[object]]::new()
    $stack = [Collections.Generic.List[string]]::new()
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $links = [Collections.Generic.List[object]]::new()   # (index in out, href, data-search)

    # one list of tokens: text between tags as strings, tags as matches
    $tokens = [Collections.Generic.List[object]]::new()
    $pos = 0
    foreach ($m in $TAG_RE.Matches($html)) {
        if ($m.Index -gt $pos) { $tokens.Add($html.Substring($pos, $m.Index - $pos)) }
        $tokens.Add($m)
        $pos = $m.Index + $m.Length
    }
    if ($pos -lt $html.Length) { $tokens.Add($html.Substring($pos)) }

    foreach ($tok in $tokens) {
        if ($tok -is [string]) {
            $bad = $BAD_TEXT_RE.Match($tok)
            if ($bad.Success) {
                $at = $tok.Substring($bad.Index, [Math]::Min(20, $tok.Length - $bad.Index))
                $warnings.Add("${pid_}: unsupported markup near '$at' (write < as &lt; and & as &amp;; no comments)")
            }
            # Python html.escape(html.unescape(text), quote=False)
            $out.Add([Net.WebUtility]::HtmlDecode($tok).Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;'))
            continue
        }
        $tag = $tok.Groups[2].Value.ToLowerInvariant()
        if ($tag -ceq 'b') { $tag = 'strong' } elseif ($tag -ceq 'i') { $tag = 'em' }
        $isEnd = $tok.Groups[1].Length -gt 0
        if (!$isEnd) {
            if (!$ALLOWED.Contains($tag)) {
                $warnings.Add("${pid_}: dropped <$tag>")
                continue
            }
            $attrs = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
            foreach ($am in $ATTR_RE.Matches($tok.Groups[3].Value)) {
                $v = if ($am.Groups[2].Success) { $am.Groups[2].Value } elseif ($am.Groups[3].Success) { $am.Groups[3].Value } else { '' }
                $attrs[$am.Groups[1].Value.ToLowerInvariant()] = [Net.WebUtility]::HtmlDecode($v)
            }
            $open = $tag
            if ($attrs.ContainsKey('id')) {
                $aid = $attrs['id'].Trim().ToLowerInvariant()
                if ($ID_RE.IsMatch($aid) -and !$ids.Contains($aid)) {
                    [void]$ids.Add($aid)
                    $open += " id=`"$pid_--$aid`""
                } else {
                    $warnings.Add("${pid_}: bad/duplicate anchor '$aid'")
                }
            }
            if ($attrs.ContainsKey('class') -and $CLASS_OK.Contains($tag)) {
                $cls = ($attrs['class'] -split '\s+' | Where-Object { $_ -and $CLASS_RE.IsMatch($_) }) -join ' '
                if ($cls) { $open += " class=`"$cls`"" }
            }
            if ($tag -ceq 'a') {
                $href = if ($attrs.ContainsKey('href')) { $attrs['href'] } else { '' }
                $term = if ($attrs.ContainsKey('data-search')) { $attrs['data-search'] } else { '' }
                $links.Add(@($out.Count, $href, $term))
                $out.Add($null)   # placeholder, filled in later
                $stack.Add($tag)
                if ($tok.Groups[4].Length -eq 0) { continue }
            } else {
                $out.Add("<$open>")
                if ($VOID.Contains($tag)) { continue }
                $stack.Add($tag)
            }
            if ($tok.Groups[4].Length -eq 0) { continue }   # <x/> closes at once
        }
        # end tag: close everything up to the matching open tag; ignore one that is not open
        if (!$ALLOWED.Contains($tag) -or $VOID.Contains($tag) -or !$stack.Contains($tag)) { continue }
        while ($stack.Count) {
            $t = $stack[$stack.Count - 1]
            $stack.RemoveAt($stack.Count - 1)
            $out.Add("</$t>")
            if ($t -ceq $tag) { break }
        }
    }
    while ($stack.Count) {
        $out.Add("</$($stack[$stack.Count - 1])>")
        $stack.RemoveAt($stack.Count - 1)
    }
    return @{ Out = $out; Ids = $ids; Links = $links }
}

function Get-StrippedTags([string] $s) {
    $s = [regex]::Replace($s, '<pre[^>]*>', ' ')
    $s = [regex]::Replace($s, '<[^>]+>', ' ')
    return (ConvertFrom-HtmlEscaped ([regex]::Replace($s, '\s+', ' '))).Trim()
}

# first pass: sanitise, collect anchors
$san = New-Dict
$anchors = New-Dict
foreach ($p in $pages) {
    $html = Get-Key $p 'html' ''
    $s = Invoke-Sanitiser $p['id'] $(if (Test-PyTrue $html) { [string]$html } else { '' })
    $san[$p['id']] = $s
    $anchors[$p['id']] = $s.Ids
}

# entry index by name for data-search resolution
$entryNames = New-Dict
function Add-EntryName([string] $name, $hit) {
    if (!$entryNames.ContainsKey($name)) { $entryNames[$name] = [Collections.Generic.List[object]]::new() }
    $entryNames[$name].Add($hit)
}
foreach ($p in $pages) {
    $entries = Get-Key $p 'entries'
    if (Test-PyTrue $entries) {
        foreach ($e in $entries) {
            $nm = (ConvertTo-PyStr (Get-Key $e 'name' '')).Trim().ToLowerInvariant()
            if ($nm -and $anchors[$p['id']].Contains(([string](Get-Key $e 'anchor' '')).ToLowerInvariant())) {
                Add-EntryName $nm @($p['id'], ([string]$e['anchor']).ToLowerInvariant())
            }
        }
    }
    Add-EntryName (ConvertTo-PyStr (Get-Key $p 'title' '')).Trim().ToLowerInvariant() @($p['id'], '')
}

$stats = New-Map
foreach ($k in 'links', 'broken_page', 'broken_anchor', 'search_links', 'resolved_search') { $stats[$k] = 0 }

$PAGE_LINK_RE = [regex]'^#/p/([a-z0-9-]+)(?:/([a-z0-9-]+))?$'
function Get-LinkHtml([string] $pid_, [string] $href, [string] $term) {
    $href = $href.Trim()
    $term = $term.Trim()
    $stats['links']++
    if ($href.StartsWith('#', $ORD) -and !$href.StartsWith('#/', $ORD)) { $href = "#/p/$pid_/$($href.Substring(1))" }
    $m = if ($href) { $PAGE_LINK_RE.Match($href.ToLowerInvariant()) } else { $null }
    if ($m -and $m.Success) {
        $tp = $m.Groups[1].Value
        $ta = if ($m.Groups[2].Success) { $m.Groups[2].Value } else { '' }
        if (!$pageIds.Contains($tp)) {
            $stats['broken_page']++
            Add-Warning "${pid_}: link to missing page $tp"
            return $null  # caller turns into search link using the link text
        }
        if ($ta -and !$anchors[$tp].Contains($ta)) {
            $stats['broken_anchor']++
            Add-Warning "${pid_}: link to missing anchor $tp/$ta"
            $ta = ''
        }
        return "<a href=`"#/p/$tp" + $(if ($ta) { "/$ta" } else { '' }) + '">'
    }
    if ($href.StartsWith('http://', $ORD) -or $href.StartsWith('https://', $ORD)) {
        return "<a href=`"$(ConvertTo-HtmlEscaped $href)`" target=`"_blank`" rel=`"noopener`">"
    }
    if ($term) {
        # $hits is the List of (page, anchor) pairs for this name; resolve only an unambiguous one
        $hits = $null
        if ($entryNames.TryGetValue($term.ToLowerInvariant(), [ref]$hits) -and $hits.Count -eq 1) {
            $stats['resolved_search']++
            $tp, $ta = $hits[0]
            return "<a href=`"#/p/$tp" + $(if ($ta) { "/$ta" } else { '' }) + '">'
        }
        $stats['search_links']++
        return "<a class=`"slink`" href=`"#/s/$(ConvertTo-HtmlEscaped ([Uri]::EscapeDataString($term)))`">"
    }
    return $null
}

foreach ($p in $pages) {
    $s = $san[$p['id']]
    $tokens = $s.Out
    foreach ($link in $s.Links) {
        $idx, $href, $term = $link
        # link text = data up to the matching </a>
        $j = $idx + 1
        $txt = [Text.StringBuilder]::new()
        while ($j -lt $tokens.Count -and $tokens[$j] -ne '</a>') {
            if ($tokens[$j] -and !$tokens[$j].StartsWith('<', $ORD)) { [void]$txt.Append($tokens[$j]) }
            $j++
        }
        $text = (ConvertFrom-HtmlEscaped $txt.ToString()).Trim()
        $tag = Get-LinkHtml $p['id'] $href $term
        if ($null -eq $tag) {
            $q = if ($term) { $term } else { $text }
            $tag = "<a class=`"slink`" href=`"#/s/$(ConvertTo-HtmlEscaped ([Uri]::EscapeDataString($q)))`">"
            $stats['search_links']++
        }
        $tokens[$idx] = $tag
    }
    $joined = [Text.StringBuilder]::new()
    foreach ($x in $tokens) { if ($null -ne $x) { [void]$joined.Append($x) } }
    $p['html'] = $joined.ToString()
    $title = Get-Key $p 'title'
    if ((Test-PyTrue $title) -and [regex]::IsMatch($p['html'], '<h2[^>]*>\s*' + [regex]::Escape((ConvertTo-HtmlEscaped ([string]$title) $false)) + '\s*</h2>')) {
        Add-Warning "$($p['id']): page repeats its title as h2"
    }
}

# ---------------------------------------------------------------- icons
$iconFiles = New-Dict
foreach ($f in Get-ChildItem -LiteralPath $IconsDir -File) {
    if ($f.Name.EndsWith('.png', [StringComparison]::Ordinal)) { $iconFiles[$f.Name.Substring(0, $f.Name.Length - 4)] = $f.FullName }
}

function Get-IconFor($cn) {
    if (!(Test-PyTrue $cn)) { return $null }
    $cn = (ConvertTo-PyStr $cn).ToLowerInvariant().Trim()
    foreach ($c in @($cn, $cn.Replace('-', '_'), $cn.Replace('weapon_', '').Replace('weapon-', ''))) {
        if ($iconFiles.ContainsKey($c)) { return $c }
    }
    return $null
}

$usedIcons = New-Map
$noIcon = 0
foreach ($p in $pages) {
    # overview/guide pages about many weapons get no single weapon's picture
    $ic = if ($p['id'] -match '^weapon-(list|guide)-') { $null } else { Get-IconFor (Get-Key $p 'icon') }
    if ((Test-PyTrue (Get-Key $p 'icon')) -and !$ic) { $noIcon++ }
    if ($ic) { $usedIcons[$ic] = 1 }
    $p['_icon'] = $ic
}

# ---------------------------------------------------------------- order + index
$catRank = New-Dict
for ($i = 0; $i -lt $CATEGORY_ORDER.Count; $i++) { $catRank[$CATEGORY_ORDER[$i]] = $i }
foreach ($p in $pages) {
    $cat = Get-Key $p 'category'
    if (!($cat -is [string] -and $catRank.ContainsKey($cat))) { Add-Warning "$($p['id']): unknown category '$cat'" }
}
# section order = min page order in the section
$secMin = New-Dict
foreach ($p in $pages) {
    $k = "$(ConvertTo-PyStr (Get-Key $p 'category'))`0$(ConvertTo-PyStr $(if (Test-PyTrue (Get-Key $p 'section')) { $p['section'] } else { '' }))"
    $o = [double]1000
    $ord = Get-Key $p 'order' 1000
    if ($ord -is [long] -or $ord -is [double]) { $o = [double]$ord }
    elseif ($ord -is [string]) { if (![double]::TryParse($ord.Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$o)) { $o = 1000 } }
    $p['_order'] = $o
    $secMin[$k] = [Math]::Min($(if ($secMin.ContainsKey($k)) { $secMin[$k] } else { 1e9 }), $o)
}
$secMin["Weapons`0Icon gallery"] = [double]99999

function Get-SortKey($p) {
    $cat = Get-Key $p 'category'
    $catStr = ConvertTo-PyStr $cat
    $sec = if (Test-PyTrue (Get-Key $p 'section')) { [string]$p['section'] } else { '' }
    $lst = [object[]]@(if ($cat -is [string] -and $SECTION_ORDER.ContainsKey($cat)) { $SECTION_ORDER[$cat] })
    $li = [Array]::IndexOf($lst, $sec)
    if ($li -ge 0) { $r1 = $li; $r2 = 0 }
    else {
        $r1 = $lst.Count
        $r2 = if ($secMin.ContainsKey("$catStr`0$sec")) { $secMin["$catStr`0$sec"] } else { 1e9 }
    }
    $rank = if ($cat -is [string] -and $catRank.ContainsKey($cat)) { $catRank[$cat] } else { 99 }
    return @($rank, $catStr, $r1, $r2, $sec, $p['_order'], (ConvertTo-PyStr (Get-Key $p 'title')))
}

function Get-SortedPages {
    $keyed = for ($i = 0; $i -lt $pages.Count; $i++) { , @((Get-SortKey $pages[$i]) + $i) }
    $sorted = [Collections.Generic.List[object]]::new([object[]]$keyed)
    $sorted.Sort([Comparison[object]] { param($a, $b) Compare-Key $a $b })
    $result = [Collections.Generic.List[object]]::new()
    foreach ($k in $sorted) { $result.Add($pages[$k[$k.Count - 1]]) }
    return , $result
}

$pages = Get-SortedPages

# ---------------------------------------------------------------- generated: HUD icon gallery
function New-Gallery {
    $groups = New-Map
    $seenIc = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($p in $pages) {
        $ic = $p['_icon']
        if ($ic -and (Get-Key $p 'category') -ceq 'Weapons' -and !$seenIc.Contains($ic)) {
            $want = if ($ICON_PAGE.ContainsKey($ic)) { $ICON_PAGE[$ic] } else { 'weapon-' + $ic.Replace('weapon_', '').Replace('_', '-') }
            if ($p['id'] -ceq $want) {
                [void]$seenIc.Add($ic)
                $sec = if (Test-PyTrue (Get-Key $p 'section')) { [string]$p['section'] } else { [string]$p['category'] }
                $gk = "Weapons`0$sec"
                if (!$groups.Contains($gk)) { $groups[$gk] = [Collections.Generic.List[object]]::new() }
                $groups[$gk].Add(@($ic, [string]$p['title'], "#/p/$($p['id'])"))
            }
        }
    }
    $hud = [Collections.Generic.List[object]]::new()
    foreach ($p in $pages) {
        $ic = $p['_icon']
        if ($ic -and (Get-Key $p 'category') -cne 'Weapons' -and !$seenIc.Contains($ic)) {
            [void]$seenIc.Add($ic)
            $hud.Add(@($ic, [string]$p['title'], "#/p/$($p['id'])"))
        }
    }
    if ($hud.Count) { $groups["Weapons`0HUD symbols"] = $hud }
    $h = [Text.StringBuilder]::new()
    [void]$h.Append('<p>Every weapon picture the manual uses, cut from the HUD sprites in Cold Ice Remastered''s <code>pak0.pak</code> ' +
        '(the sheets <code>640hud*.spr</code> and <code>640hudof*.spr</code>) at the place each <code>sprites/weapon_*.txt</code> gives for the weapon selection menu. ' +
        'Eight weapons have no list of their own and use Half-Life''s list from the valve folder. Nine pictures come from sheets the mod does not ship, so the game shows Half-Life''s own art for them: ' +
        'the crossbow, gauss, egon, hornet gun and RPG (<code>640hud2.spr</code>), and the hand grenade, satchel, tripmine and snark (<code>640hud3.spr</code>). ' +
        'Click a picture to open its page.</p>')
    $n = 0
    foreach ($gk in $groups.Keys) {
        $sec = $gk.Substring($gk.IndexOf([char]0) + 1)
        [void]$h.Append("<h2 id=`"weapon-x-icon-gallery--g$n`">$(ConvertTo-HtmlEscaped $sec)</h2><div class=`"gal`">")
        foreach ($item in $groups[$gk]) {
            $k, $t, $href = $item
            $usedIcons[$k] = 1
            [void]$h.Append("<a class=`"gi`" href=`"$href`"><img data-icon=`"$k`" alt=`"`"><span>$(ConvertTo-HtmlEscaped $t)</span></a>")
        }
        [void]$h.Append('</div>')
        $n++
    }
    $g = New-Map
    $g['id'] = 'weapon-x-icon-gallery'
    $g['title'] = 'Weapon picture gallery'
    $g['category'] = 'Weapons'
    $g['section'] = 'Icon gallery'
    $g['_order'] = [double]99999
    $g['summary'] = 'All weapon pictures from the game''s HUD on one page, each linking to its manual page.'
    $g['keywords'] = [Collections.Generic.List[object]]::new([object[]]@('icons', 'hud', 'sprites', 'gallery', 'pictures', 'weapon icons'))
    $g['html'] = $h.ToString()
    $g['entries'] = [Collections.Generic.List[object]]::new()
    $g['_icon'] = $null
    return $g
}

$gp = New-Gallery
$pages.Add($gp)
[void]$pageIds.Add($gp['id'])
$anchors[$gp['id']] = [Collections.Generic.HashSet[string]]::new()
$pages = Get-SortedPages

$iconsB64 = New-Map
foreach ($k in $usedIcons.Keys) {
    $iconsB64[$k] = 'data:image/png;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($iconFiles[$k]))
}

# ---------------------------------------------------------------- map overviews
# A page with "overview": "<map>" shows overviews/<map>.bmp above its facts table. The game's overviews are
# 8-bit palettised BMPs (~770 KB each), too big to embed, so they are re-encoded as indexed PNGs: lossless,
# same palette, deterministic (fixed zlib level), no System.Drawing. The key-colour background (pure green)
# becomes transparent, so the map sits on the manual's panel colour.
Add-Type -TypeDefinition @'
public static class ManualPng {
    static uint[] crcTable;
    static uint Crc(byte[] type, byte[] data) {
        if (crcTable == null) { crcTable = new uint[256]; for (uint n = 0; n < 256; n++) { uint c = n; for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1; crcTable[n] = c; } }
        uint r = 0xFFFFFFFFu;
        foreach (byte x in type) r = crcTable[(r ^ x) & 0xFF] ^ (r >> 8);
        foreach (byte x in data) r = crcTable[(r ^ x) & 0xFF] ^ (r >> 8);
        return r ^ 0xFFFFFFFFu;
    }
    static void Chunk(System.IO.Stream s, string type, byte[] data) {
        byte[] t = System.Text.Encoding.ASCII.GetBytes(type);
        Be(s, (uint)data.Length); s.Write(t, 0, 4); s.Write(data, 0, data.Length); Be(s, Crc(t, data));
    }
    static void Be(System.IO.Stream s, uint v) { s.WriteByte((byte)(v >> 24)); s.WriteByte((byte)(v >> 16)); s.WriteByte((byte)(v >> 8)); s.WriteByte((byte)v); }
    static int I32(byte[] b, int o) { return System.BitConverter.ToInt32(b, o); }
    // 8-bit uncompressed BMP -> indexed PNG; null when the BMP is another kind
    public static byte[] FromBmp8(byte[] b) {
        if (b.Length < 54 || b[0] != 'B' || b[1] != 'M') return null;
        int off = I32(b, 10), hs = I32(b, 14), w = I32(b, 18), h = I32(b, 22), bpp = System.BitConverter.ToInt16(b, 28), comp = I32(b, 30), nc = I32(b, 46);
        if (bpp != 8 || comp != 0 || w <= 0 || h == 0) return null;
        bool topDown = h < 0; if (topDown) h = -h; if (nc <= 0 || nc > 256) nc = 256;
        int stride = (w + 3) & ~3;
        var raw = new byte[h * (w + 1)];
        for (int y = 0; y < h; y++) System.Buffer.BlockCopy(b, off + (topDown ? y : h - 1 - y) * stride, raw, y * (w + 1) + 1, w);   // filter byte 0 = None
        var plte = new byte[nc * 3];
        for (int i = 0; i < nc; i++) { int p = 14 + hs + i * 4; plte[i * 3] = b[p + 2]; plte[i * 3 + 1] = b[p + 1]; plte[i * 3 + 2] = b[p]; }
        byte[] idat;
        using (var ms = new System.IO.MemoryStream()) {
            using (var z = new System.IO.Compression.ZLibStream(ms, System.IO.Compression.CompressionLevel.SmallestSize, true)) z.Write(raw, 0, raw.Length);
            idat = ms.ToArray();
        }
        using (var o = new System.IO.MemoryStream()) {
            o.Write(new byte[] { 137, 80, 78, 71, 13, 10, 26, 10 }, 0, 8);
            var ihdr = new byte[13];
            ihdr[0] = (byte)(w >> 24); ihdr[1] = (byte)(w >> 16); ihdr[2] = (byte)(w >> 8); ihdr[3] = (byte)w;
            ihdr[4] = (byte)(h >> 24); ihdr[5] = (byte)(h >> 16); ihdr[6] = (byte)(h >> 8); ihdr[7] = (byte)h;
            ihdr[8] = 8; ihdr[9] = 3;   // 8-bit, palette
            // overview backgrounds are the key colour pure green (0,255,0): make it transparent
            int last = -1; for (int i = 0; i < nc; i++) if (plte[i * 3] == 0 && plte[i * 3 + 1] == 255 && plte[i * 3 + 2] == 0) last = i;
            Chunk(o, "IHDR", ihdr); Chunk(o, "PLTE", plte);
            if (last >= 0) {
                var trns = new byte[last + 1];
                for (int i = 0; i <= last; i++) trns[i] = (byte)(plte[i * 3] == 0 && plte[i * 3 + 1] == 255 && plte[i * 3 + 2] == 0 ? 0 : 255);
                Chunk(o, "tRNS", trns);
            }
            Chunk(o, "IDAT", idat); Chunk(o, "IEND", new byte[0]);
            return o.ToArray();
        }
    }
}
'@
$overviewsB64 = New-Map
foreach ($p in $pages) {
    $ov = Get-Key $p 'overview'
    if (!(Test-PyTrue $ov)) { continue }
    $ov = ConvertTo-PyStr $ov
    if ($overviewsB64.Contains($ov)) { continue }
    $bmp = Join-Path $OverviewsDir "$ov.bmp"
    if (!(Test-Path -LiteralPath $bmp)) {
        $addOnBmp = Join-Path $AddOnsDir "$ov\redist\overviews\$ov.bmp"
        if (!(Test-Path -LiteralPath $addOnBmp)) { Add-Warning "$($p['id']): overview '$ov' has neither $bmp nor $addOnBmp (add-on maps need the add-ons submodule)"; continue }
        $bmp = $addOnBmp
    }
    $png = [ManualPng]::FromBmp8([IO.File]::ReadAllBytes($bmp))
    if ($null -eq $png) { Add-Warning "$($p['id']): overview $bmp is not an 8-bit uncompressed BMP"; continue }
    $overviewsB64[$ov] = 'data:image/png;base64,' + [Convert]::ToBase64String($png)
}

function ConvertTo-StrList($v) {
    $l = [Collections.Generic.List[object]]::new()
    if (Test-PyTrue $v) { foreach ($x in $v) { $l.Add((ConvertTo-PyStr $x)) } }
    return , $l
}

$outPages = [Collections.Generic.List[object]]::new()
foreach ($p in $pages) {
    $ents = [Collections.Generic.List[object]]::new()
    $entries = Get-Key $p 'entries'
    if (Test-PyTrue $entries) {
        foreach ($e in $entries) {
            $a = (ConvertTo-PyStr (Get-Key $e 'anchor' '')).ToLowerInvariant()
            if (!$anchors[$p['id']].Contains($a)) {
                Add-Warning "$($p['id']): entry '$(Get-Key $e 'name')' anchor '$a' not in html"
                $a = ''
            }
            $em = New-Map
            $em['a'] = $a
            $em['n'] = ConvertTo-PyStr (Get-Key $e 'name' '')
            $em['s'] = ConvertTo-PyStr (Get-Key $e 'summary' '')
            $em['k'] = ConvertTo-StrList (Get-Key $e 'keywords')
            $ents.Add($em)
        }
    }
    $o = New-Map
    $o['id'] = $p['id']
    $o['t'] = ConvertTo-PyStr (Get-Key $p 'title' $p['id'])
    $o['c'] = ConvertTo-PyStr (Get-Key $p 'category' 'Other')
    $o['sec'] = ConvertTo-PyStr $(if (Test-PyTrue (Get-Key $p 'section')) { $p['section'] } else { '' })
    $o['s'] = ConvertTo-PyStr (Get-Key $p 'summary' '')
    $o['k'] = ConvertTo-StrList (Get-Key $p 'keywords')
    $o['i'] = $p['_icon']
    $ovk = Get-Key $p 'overview'
    if ((Test-PyTrue $ovk) -and $overviewsB64.Contains((ConvertTo-PyStr $ovk))) { $o['o'] = ConvertTo-PyStr $ovk }
    $o['h'] = $p['html']
    $o['e'] = $ents
    $o['x'] = (Get-StrippedTags $p['html']).ToLowerInvariant()
    $outPages.Add($o)
}

$counts = New-Map
foreach ($p in $outPages) { $counts[$p['c']] = 1 + $(if ($counts.Contains($p['c'])) { $counts[$p['c']] } else { 0 }) }
$nEntries = 0
foreach ($p in $outPages) { $nEntries += $p['e'].Count }

$statsOut = New-Map
$statsOut['pages'] = $outPages.Count
$statsOut['entries'] = $nEntries
$statsOut['counts'] = $counts
$payload = New-Map
$payload['pages'] = $outPages
$payload['icons'] = $iconsB64
$payload['overviews'] = $overviewsB64
$payload['cats'] = [Collections.Generic.List[object]]::new([object[]]$CATEGORY_ORDER)
$payload['stats'] = $statsOut
$sb = [Text.StringBuilder]::new(8MB)
Write-JsonValue $sb $payload
$js = $sb.ToString().Replace('</', '<\/')

# Read the template like Python's text mode (universal newlines) and write LF.
$tpl = [IO.File]::ReadAllText($TemplateFile, [Text.Encoding]::UTF8).Replace("`r`n", "`n").Replace("`r", "`n")
$doc = $tpl.Replace('/*__MANUAL_DATA__*/null', $js)
$outDir = Split-Path -Parent ([IO.Path]::GetFullPath($OutFile))
if ($outDir) { [void](New-Item -ItemType Directory -Force -Path $outDir) }
[IO.File]::WriteAllText($OutFile, $doc, [Text.UTF8Encoding]::new($false))

Write-Output "pages $($outPages.Count)  entries $nEntries  icons $($iconsB64.Count)  overviews $($overviewsB64.Count)  size $([Math]::Floor($doc.Length / 1024)) KB"
Write-Output "per category: $(Format-PyDict $counts)"
Write-Output "links: $(Format-PyDict $stats)"
Write-Output "$noIcon pages name an icon the game has no real HUD picture for (shown without one)"
Write-Output "$($warnings.Count) warnings"
foreach ($w in $warnings) { Write-Output "  $w" }
