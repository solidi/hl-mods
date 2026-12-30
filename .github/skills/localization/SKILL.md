---
name: localization
description: >-
  Keep Cold Ice Remastered's translations in step with English: add or change
  player-facing text (titles.txt, GameUI resource, mode briefings, command
  menu, MOTD, console help files), turn server prints and client labels into #CI_* tokens, and
  validate the language overlays (Russian, German, Spanish). Also the checklist
  for adding another language.
---

# Localization skill

The step-by-step procedure for text work. The renderers, encodings, limits
and history live in
[workspace/ai/localization.md](../../../workspace/ai/localization.md) (called
"the reference", sections given as §n).

## When to use

- Any add, rename, removal or rewording of player-facing text in
  `workspace/redist/`, or new text in code (server prints, HUD, VGUI).
- A new mode, cvar, weapon, mutator message or command-menu entry.
- Adding another language (Procedure D).
- Run it as a sub-step of other skills (`mutator`, ...) whenever they add text.

## Ground rules

- **Localization is part of every text change**: the twins in every overlay
  (`workspace/redist_ru/`, `redist_de/`, `redist_es/`; the list is
  `powershell/Languages.psm1`) change in the same commit. If you cannot write
  good text in a language, add the entry with an English placeholder and say
  so in the hand-off; a missing entry is worse (raw `#Ice_*` token or blank HUD).
- The overlay replaces whole files, so every overlay file is complete, with
  the same entry names, structure and `%s` count/order as English.
- Encodings (§1, never change one without an in-game test):
  - `resource/ice_v1_3_<language>.txt`: **UTF-16 LE with BOM**, CRLF. Round-trip
    it with the PowerShell snippet in §4; `view`/`edit` assume UTF-8.
  - `titles.txt`, `modes/*.txt`, `commandmenu.txt`, `motd.txt`,
    `client_commands.txt`, `server_commands.txt`: **UTF-8
    without BOM**, CRLF, ASCII quotes and hyphens instead of `«»` / `„“` / `—`.
    Non-ASCII letters per overlay (what VGUI1 can draw): Russian only А-я
    (`е` for `ё`); German Ä Ö Ü ä ö ü ß; Spanish Á É Í Ó Ú Ü Ñ á é í ó ú ü ñ ¿ ¡.
  - Every overlay's titles.txt keeps `CI_VguiCharset` (`cyrillic` for English
    and Russian, `latin` for German and Spanish); it is a switch, not text.
- Style: German uses real umlauts and keeps short labels near English length;
  Spanish uses accents and ñ only where spelling requires them, with ¿ ¡.
- Limits (enforced by `Test-Localization`): command-menu labels 31 bytes or
  fewer (a Cyrillic, umlaut or accented letter is 2 bytes), titles lines under 500 bytes,
  `CI_*` templates 180 bytes or fewer, `modes/*.txt` under 1536 bytes.
- Never weaken or bypass `Test-Localization` to get a build through.

## Procedure A: text in `redist/` files

Use the §3 table:

| English change | Change in each overlay (`redist_ru`, `redist_de`, `redist_es`) |
| --- | --- |
| `Ice_*` token in `resource/ice_v1_3_english.txt` | same token in `resource/ice_v1_3_<language>.txt` (UTF-16) |
| `titles.txt` entry | same entry name and `%s` count in its `titles.txt` |
| new mode (`modes/<mode>.txt` + mode-name title) | `modes/<mode>.txt` + title, and the file in its `workspace/manifest_<xx>` |
| `commandmenu.txt` button/command | same key/command/submenu at the same place, translated label ≤ 31 bytes |
| `motd.txt` | its `motd.txt` |
| objective line (`gmsgObjective`) | key in `redist/objectives.txt` under its mode, translated entry in its `objectives.txt` (same `%s` count and order, 48 letters max) |
| `client_commands.txt` / `server_commands.txt` line | the same line at the same place; text before the first ` - ` verbatim, description translated (instant names before the colon stay English) |
| any new overlay file or folder | list it in each `workspace/manifest_<xx>` |
| game folder version bump | rename every `resource/ice_vX_<language>.txt`, update each `manifest_<xx>` |

Known quirks are mirrored on purpose (§2): fix English first, then mirror.

## Procedure B: server messages players see (§2.1)

1. Pick a token `CI_<Name>`. Add the English entry to the
   `// Server messages` block at the end of `redist/titles.txt` and the
   twins to `redist_ru/`, `redist_de/` and `redist_es/titles.txt`.
2. Send the token with up to four string parameters, filled into `%s` in
   order (no positional `%1$s`, so translations keep the English order):
   ```cpp
   UTIL_ClientPrintAll(HUD_PRINTTALK, "#CI_WonRoundOf", name, UTIL_dtos1(round), UTIL_dtos2(limit));
   ClientPrint(pPlayer->pev, HUD_PRINTCENTER, "#CI_HaveFlag", "#CI_Team_Blue"); // a param may be a token
   ```
   Numbers go through `UTIL_dtos1..4`; at most one `UTIL_VarArgs` per call.
   Literal `%` is `%%` in titles.txt; never type `\n` (use a multi-line
   entry). Tags like `[Horde]` stay English and are passed as a parameter.
3. Keep English on purpose: `HUD_PRINTCONSOLE` usage/debug output, the JOPE
   easter eggs, and names passed as parameters (mutators, weapons, items).
4. Find leftovers with
   `& .\powershell\Find-HardcodedStrings.ps1 -Category player -Side server`
   (from `workspace/`, in-process with `&`). Messages built in a buffer first
   need a manual search.
5. Server and client DLLs ship together: an older client shows the raw token.

## Procedure B2: objective HUD lines (§2.4)

1. In a `gmsgObjective` message, never send English: `WRITE_STRING( "#O_<Key>" )`
   or `WRITE_STRING( UTIL_ObjStr( "#O_<Key>", p1, ... ) )` (up to four string
   parameters; numbers via `UTIL_dtos1..4`). Reuse an existing key when the
   English text is the same (`O_RoundOf`, `O_WaitingForOtherPlayers`).
2. A word that changes with the situation (team colour, which side won) picks
   a whole-sentence key with a ternary; never pass it as a parameter.
3. Add `O_<Key> "text"` to `redist/objectives.txt` under the mode's `//`
   group and the translation to every overlay's `objectives.txt`; at most 48
   letters, only `%s` / `%%`, no double quotes.
4. `UTIL_ObjStr` rotates four buffers: copy a result you keep across a loop
   that calls it again.

## Procedure C: client text (§1.1, §2.3)

1. HUD/chat/console text: `CHudTextMessage::LookupLine("CI_x", "English
   fallback")` (first line) or `LookupText` (all lines). Copy the result if
   you keep it (rotating buffers).
2. VGUI1 panels (vote windows, spectator bar, VGUI scoreboard, MOTD and
   briefing panels, command menu): use `VguiLine` / `VguiText` /
   `BufferedLocaliseVgui` / `LocaliseVgui`, and pass file text or player
   names through `Utf8ToVgui`. Never `LookupLine`/`LookupText`/
   `BufferedLocaliseTextString` directly in VGUI1 code.
3. A template used as a printf format may contain only `%s`; pre-format
   numbers into strings. The in-code fallback and the titles entry must have
   the same `%s` count (a mismatch crashes the client).
4. Index `charWidths[]` with `(unsigned char)c`; measure or centre
   `DrawHudString` text with `gHUD.HudStringWidth(text[, len])`, never by
   summing `charWidths`.
5. Use the existing token groups (`CI_Sb_*`, `CI_Hud_*`, `CI_Spec_*`,
   `CI_Vote_*`, `CI_Tip_*`, `CI_TextTip_NN`, ...); Russian, German and
   Spanish run longer, so check fixed-width spots in game.

## Procedure D: adding another language

Russian, German and Spanish ship today; the tooling loops over
`powershell/Languages.psm1`. A new language `<lang>` (Steam mounts
`<gamedir>_<lang>`, e.g. `ice_v1_3_french`) needs, in one change:

1. **Decide the VGUI1 charset first; ask the maintainer.** VGUI1 draws one
   byte per letter from bitmap fonts. `cyrillic` (Russian, English) converts
   to Windows-1251 and patches А-я over cells `C0-FF`; `latin` (German,
   Spanish) converts to Latin-1 and keeps the stock glyphs there. Languages
   whose letters are all in Latin-1 can use `latin` (check French `œ`, which
   is not). Other scripts need a new charset in `Utf8ToVgui`
   (`cl_dll/text_message.cpp`) and a glyph patch; Simplified Chinese cannot be
   drawn by the one-byte VGUI1 bitmap fonts at all. The HUD, chat and console
   (engine font, UTF-8) and GameUI (VGUI2) work for any language.
2. A row in `Languages.psm1` (code, Steam name, display name, charset,
   allowed letters) and in the overlay list of `start-ubuntu.sh`. Build,
   CI, packaging and `copyDistributionFiles` pick it up from the module.
3. `workspace/redist_<xx>/` with a complete translated copy of **every file
   in the overlay file set** (the reference §1 table; copy the file list of
   an existing `manifest_<xx>`): resource file `ice_v1_3_<lang>.txt` with
   `"Language" "<Lang>"`, `titles.txt` with `CI_VguiCharset`, all
   `modes/*.txt`, `commandmenu.txt`, `motd.txt`, `client_commands.txt` and
   `server_commands.txt`; plus `workspace/manifest_<xx>`. Large files can be
   translated in parallel by sub-agents, one per file or per language, each
   told the structure rules of its file. `Test-Localization` fails on any
   missing file.
4. Update the reference (overlay table at the top, §5, §6.1), then follow
   Procedures A-C for its text.

## Procedure E: a new player-facing file in `redist/`

When English gains a file players read (another help file, a briefing, a
readme meant for players), it joins the overlay file set in the same change:
a translated copy in **every** overlay, a line in every `manifest_<xx>`, a row
in the reference §1 table, and a check in `Test-Localization.psm1` (presence,
encoding and letters through `Read-Utf8NoBom`, and a structure comparison
with English like `Get-HelpStructure`), so later languages cannot miss it.

Exception: the game manual (`redist/manual/cir_manual.html`, generated from
`workspace/manual/`) is English-only and is not part of the overlay set; no
overlay gets a copy. When a player-facing text change is also described in
the manual, update the English manual page as well (`workspace/ai/manual.md`).

## Validate (from `workspace/`)

```powershell
$root = $PWD.Path   # Test-Manifest changes the current directory
Import-Module .\powershell\Test-Manifest.psm1 -Force -DisableNameChecking
Import-Module .\powershell\Test-Localization.psm1 -Force -DisableNameChecking
Import-Module .\powershell\Languages.psm1 -Force -DisableNameChecking
foreach ($lang in Get-LanguageOverlays) {
    Test-Manifest "$root\manifest_$($lang.Code)" "$root\redist_$($lang.Code)"
    Test-Localization "$root\redist" "$root\redist_$($lang.Code)" ice_v1_3 "$root\src" $lang.Name
}
Set-Location $root
```

Pass: "Russian/German/Spanish localization matches English sources." Use
absolute paths (relative ones resolve against the wrong folder). The `src`
argument also checks that every `#CI_*` token in code has an English entry
and that fallbacks match `%s` counts. Rebuild the DLLs that changed
(`hldll.sln`, `hl_cdll.sln`).

In-game smoke test (§5): Steam language Russian, German, Spanish in turn, then
Options > Cold Ice extras, `+commandmenu`, vote panels, scoreboard, the touched
messages; repeat in English to confirm no regression.
## Done when

- [ ] Every English change has its twin in every overlay (or a flagged placeholder), including `client_commands.txt` / `server_commands.txt` lines.
- [ ] Encodings, letters and limits respected; each `manifest_<xx>` lists new files.
- [ ] Code sends `#CI_*` tokens / uses the lookup helpers (VGUI1 via `Vgui*`).
- [ ] `Test-Manifest` and `Test-Localization` pass; changed DLLs build.
- [ ] Reference updated when a rule, token group or renderer finding changed.
