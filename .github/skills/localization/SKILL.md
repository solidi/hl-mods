---
name: localization
description: >-
  Keep Cold Ice Remastered's translations in step with English: add or change
  player-facing text (titles.txt, GameUI resource, mode briefings, command
  menu, MOTD), turn server prints and client labels into #CI_* tokens, and
  validate the Russian overlay. Also the checklist for adding another language.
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

- **Localization is part of every text change**: the Russian twin in
  `workspace/redist_ru/` changes in the same commit. If you cannot write good
  Russian, add the entry with an English placeholder and say so in the
  hand-off; a missing entry is worse (raw `#Ice_*` token or blank HUD).
- The overlay replaces whole files, so every overlay file is complete, with
  the same entry names, structure and `%s` count/order as English.
- Encodings (§1, never change one without an in-game test):
  - `resource/ice_v1_2_russian.txt`: **UTF-16 LE with BOM**, CRLF. Round-trip
    it with the PowerShell snippet in §4; `view`/`edit` assume UTF-8.
  - `titles.txt`, `modes/*.txt`, `commandmenu.txt`, `motd.txt`: **UTF-8
    without BOM**, CRLF. Only ASCII and Cyrillic А-я: write `е` for `ё`,
    ASCII quotes and hyphens instead of `«»` / `—`.
- Limits (enforced by `Test-Localization`): command-menu labels 31 bytes or
  fewer (a Cyrillic letter is 2 bytes), titles lines under 500 bytes,
  `CI_*` templates 180 bytes or fewer, `modes/*.txt` under 1536 bytes.
- Never weaken or bypass `Test-Localization` to get a build through.

## Procedure A: text in `redist/` files

Use the §3 table:

| English change | Russian change |
| --- | --- |
| `Ice_*` token in `resource/ice_v1_2_english.txt` | same token in `resource/ice_v1_2_russian.txt` (UTF-16) |
| `titles.txt` entry | same entry name and `%s` count in `redist_ru/titles.txt` |
| new mode (`modes/<mode>.txt` + mode-name title) | `redist_ru/modes/<mode>.txt` + title, and the file in `workspace/manifest_ru` |
| `commandmenu.txt` button/command | same key/command/submenu at the same place, translated label ≤ 31 bytes |
| `motd.txt` | `redist_ru/motd.txt` |
| any new overlay file or folder | list it in `workspace/manifest_ru` |
| game folder version bump | rename `resource/ice_vX_russian.txt`, update `manifest_ru` |

Known quirks are mirrored on purpose (§2): fix English first, then mirror.

## Procedure B: server messages players see (§2.1)

1. Pick a token `CI_<Name>`. Add the English entry to the
   `// Server messages` block at the end of `redist/titles.txt` and the
   Russian twin to `redist_ru/titles.txt`.
2. Send the token with up to four string parameters, filled into `%s` in
   order (no positional `%1$s`, so Russian keeps the English order):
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
   `CI_Vote_*`, `CI_Tip_*`, `CI_TextTip_NN`, ...); Russian runs longer, so
   check fixed-width spots in game.

## Procedure D: adding another language (not done yet)

Every piece of tooling is Russian-only today. A new language `<lang>` (Steam
mounts `<gamedir>_<lang>`, e.g. `ice_v1_2_german`) needs, in one change:

1. `workspace/redist_<xx>/` with complete copies of the overlay files
   (resource file `ice_v1_2_<lang>.txt` with `"Language" "<Lang>"`) and a
   `workspace/manifest_<xx>`.
2. Generalize `powershell/Test-Localization.psm1` (it hard-codes
   `_russian`, `"Language" "Russian"` and the Russian messages) and call it
   per language in `Build-Release.ps1` and the `verify_localization` job of
   `.github/workflows/package.yml`.
3. Packaging and launch: `powershell/Package-Release.psm1` (rename to
   `<gamedir>_<lang>`, version line in its `motd.txt`), `Copy-Distribution.ps1`,
   `Start-Windows.ps1` and `start-ubuntu.sh`.
4. **Decide the VGUI1 encoding first; ask the maintainer.** VGUI1 converts
   UTF-8 to Windows-1251 (`Utf8ToVgui`) and `PatchBitmapFontCyrillic` draws
   А-я over bitmap font cells `C0-FF`, which is exactly where Latin-1 puts
   accented letters (ä, é, ñ, ü, ß). Spanish, German and French therefore
   cannot share the Cyrillic patch as is: the conversion and glyph patch
   must become per-language (Windows-1252 and the stock glyphs for Western
   European languages). Simplified Chinese cannot be drawn by the one-byte
   VGUI1 bitmap fonts at all and would need its own renderer plan. The HUD,
   chat and console (engine font, UTF-8) and GameUI (VGUI2) work for any
   language.
5. Update the reference (§1 table, §5, §6) with the new language, then
   follow Procedures A-C for its text.

## Validate (from `workspace/`)

```powershell
$root = $PWD.Path   # Test-Manifest changes the current directory
Import-Module .\powershell\Test-Manifest.psm1 -Force -DisableNameChecking
Import-Module .\powershell\Test-Localization.psm1 -Force -DisableNameChecking
Test-Manifest "$root\manifest_ru" "$root\redist_ru"
Test-Localization "$root\redist" "$root\redist_ru" ice_v1_2 "$root\src"
Set-Location $root
```

Pass: "Russian localization matches English sources." Use absolute paths
(relative ones resolve against the wrong folder). The `src` argument also checks that every `#CI_*`
token in code has an English entry and that fallbacks match `%s` counts.
Rebuild the DLLs that changed (`hldll.sln`, `hl_cdll.sln`).

In-game smoke test (§5): Steam language Russian, then Options > Cold Ice
extras, `+commandmenu`, vote panels, scoreboard, the touched messages; repeat
in English to confirm no regression.

## Done when

- [ ] Every English change has its Russian twin (or a flagged placeholder).
- [ ] Encodings and limits respected; `manifest_ru` lists new files.
- [ ] Code sends `#CI_*` tokens / uses the lookup helpers (VGUI1 via `Vgui*`).
- [ ] `Test-Manifest` and `Test-Localization` pass; changed DLLs build.
- [ ] Reference updated when a rule, token group or renderer finding changed.
