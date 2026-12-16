
# Language overlays shipped next to the base game folder. Steam mounts <gameFolder>_<Name>
# on top of <gameFolder> when it runs in that language. See ai/localization.md.
#   Code     suffix of workspace/redist_<Code> and workspace/manifest_<Code>
#   Name     Steam language name (folder suffix and resource/<gameFolder>_<Name>.txt)
#   Display  "Language" value inside the GameUI resource file
#   Charset  VGUI1 charset, the CI_VguiCharset entry of its titles.txt: cyrillic patches
#            Cyrillic into the bitmap fonts (Windows-1251), latin keeps the stock
#            Latin-1 glyphs (Windows-1252)
#   Letters  non-ASCII letters allowed in its UTF-8 files (what VGUI1 can draw)
$script:LanguageOverlays = @(
    [pscustomobject]@{ Code = 'ru'; Name = 'russian'; Display = 'Russian'; Charset = 'cyrillic'; Letters = 'А-я' }
    [pscustomobject]@{ Code = 'de'; Name = 'german';  Display = 'German';  Charset = 'latin';    Letters = 'ÄÖÜäöüß' }
    [pscustomobject]@{ Code = 'es'; Name = 'spanish'; Display = 'Spanish'; Charset = 'latin';    Letters = 'ÁÉÍÓÚÜÑáéíóúüñ¿¡' }
)

function Get-LanguageOverlays {
    param ($Code = $null)
    if ($Code) {
        return $script:LanguageOverlays | Where-Object { $_.Code -eq $Code -or $_.Name -eq $Code }
    }
    return $script:LanguageOverlays
}

Export-ModuleMember -Function Get-LanguageOverlays
