---
name: localization
description: Russian language overlay (workspace/redist_ru -> ice_v1_2_russian). Read before changing any player-facing text in redist/ (titles.txt, resource/ice_v1_2_english.txt, modes/*.txt, commandmenu.txt, motd.txt) or adding a mode, cvar, mutator UI string or command-menu entry.
---

# Localization (Russian overlay)

Cold Ice Remastered ships a Russian translation as a **language overlay
folder**. When Steam runs in Russian, the HL25 engine mounts
`<gamedir>_russian` (`ice_v1_2_russian`) on top of `ice_v1_2`. Any file in the
overlay replaces the base file with the same path. That is why every overlay
file must be **complete**, not a diff. The setup was confirmed in game on
2026-12-07 (Phase 0).

**Rule: localization is part of every text change.** If you add, rename,
remove or reword a player-facing string in `redist/`, update its twin in
`redist_ru/` in the same change. CI fails the release when they drift (see
"Validation").

## 1. Layout and encodings

| Overlay file (`workspace/redist_ru/`) | English source (`workspace/redist/`) | Encoding | Rendered by |
|---|---|---|---|
| `resource/ice_v1_2_russian.txt` | `resource/ice_v1_2_english.txt` | **UTF-16 LE with BOM**, CRLF | VGUI2 GameUI (options, create server) |
| `titles.txt` | `titles.txt` | **Windows-1251 (CP1251)**, no BOM, CRLF | HUD and VGUI1 `#Token` lookups (`TextMessageGet`, drawn byte by byte through `pfnDrawCharacter`) |
| `modes/*.txt` (all 20) | `modes/*.txt` | UTF-8, no BOM, CRLF | Vote-gameplay panel (`vgui_VoteGameplayWindow.cpp`) and the mode MOTD (`world.cpp` sets `motdfile`) |
| `commandmenu.txt` | `commandmenu.txt` | UTF-8, no BOM, CRLF | VGUI1 command menu (`CreateCommandMenu`) |
| `motd.txt` | `motd.txt` | UTF-8, no BOM, CRLF | MOTD |

The owner chose these encodings: CP1251 for titles.txt, UTF-8 for the other
byte files. Do not change an encoding without a fresh in-game test.

Hard limits enforced by `Test-Localization`:
- **commandmenu labels: 31 bytes or fewer** (`cText[32]` in
  `vgui_TeamFortressViewport.cpp`). In UTF-8 a Cyrillic letter is 2 bytes, so
  a label holds about 15 letters. Abbreviate (`Полоса возрожд.`). Never split a
  multi-byte character.
- **commandmenu structure** (keys, commands, submenus, order) must match
  English exactly. Only the button text is translated.
- **titles.txt lines under 500 bytes** (engine 512-byte line buffer; one
  paragraph per line for `Cookies_Agreement` / `BSOD_Body`), same entry names
  as English, same `%s` count per entry.
- **modes/*.txt under 1536 bytes** (`MAX_MOTD_LENGTH`), same file set as
  English.
- **resource**: same `Ice_*` token set as English and `"Language" "Russian"`.

## 2. What is and is not translated (Phase 1)

Translated: all GameUI `Ice_*` tokens, every `titles.txt` entry (stock HL
campaign and hazard-course text included, credits names kept), the mode
briefings, the command menu labels and the MOTD.

In titles.txt, use `Е` rather than `ё` and ASCII quotes and hyphens instead of `«»` or `—`.
The byte-drawn HUD font may lack those glyphs.

Deliberately **not** translated yet:
- Hard-coded server strings (`UTIL_ClientPrintAll`, `ClientPrint`,
  `UTIL_SayText`, `UTIL_HudMessage`; about 280 sites, most in
  `dlls/*gamerules.cpp` and `dlls/client.cpp`). The server sends them as raw
  English, so no client file can translate them.
- Client literals (`new Label("...")`, `DrawHudString`, scoreboard and
  spectator panel text) and `sMutators[]` descriptions.
- `settings.scr` / `user.scr` labels, `readme.txt`, `server_commands.txt`,
  `client_commands.txt`, map `maps/*.txt` credits, `sound/sentences.txt`,
  bot chat, sprites and HUD graphics.
- `gameoptions.txt` / `serveroptions.txt` / `botoptions.txt` (server-defined
  vote rows; the server's copy wins).

Known source quirks mirrored on purpose: English `Ice_DualMag60` and
`Ice_DualSmg` text is swapped, and `Ice_SpawnProtection` appears twice. The
Russian file follows English token by token. Fix English first, then mirror.

## 3. When you change English text, also do this

| Change in `redist/` | Required change in `redist_ru/` |
|---|---|
| New/renamed `Ice_*` token in `resource/ice_v1_2_english.txt` (new cvar in `settings.scr`/`user.scr`, new weapon) | Same token in `resource/ice_v1_2_russian.txt` |
| New/renamed entry in `titles.txt` (new mode name, VGUI panel string, instant-mutator wall) | Same entry name in `titles.txt` (CP1251), same `%s` count |
| New game mode (`modes/<mode>.txt` + mode-name entry in `titles.txt`) | `modes/<mode>.txt` (UTF-8) + `titles.txt` entry, and add the file to `workspace/manifest_ru` |
| New/moved/removed `commandmenu.txt` button or command | Same key/command/submenu at the same place; translated label of 31 bytes or fewer |
| `motd.txt` wording | `motd.txt` |
| A new file added to the overlay | List it (and any new folder) in `workspace/manifest_ru` |
| Game folder version bump (`ice_v1_2` -> next) | Rename `resource/ice_vX_russian.txt` and update `manifest_ru` |

If you can't write good Russian, add the entry anyway with a clear English
placeholder and mention it in the change. A missing entry is worse: GameUI
shows the raw `#Ice_*` token, and the HUD shows nothing.

## 4. Editing the non-UTF-8 files safely

`view`/`edit` and most editors assume UTF-8. Round-trip CP1251 and UTF-16
files explicitly (PowerShell 7):

```powershell
[Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance)
$cp = [Text.Encoding]::GetEncoding(1251, [Text.EncoderFallback]::ExceptionFallback, [Text.DecoderFallback]::ExceptionFallback)
# titles.txt: decode -> edit as UTF-8 -> re-encode (strict: throws on characters CP1251 lacks)
$p = 'workspace\redist_ru\titles.txt'
[IO.File]::WriteAllText("$p.utf8", $cp.GetString([IO.File]::ReadAllBytes($p)), [Text.UTF8Encoding]::new($false))
# ...edit titles.txt.utf8...
[IO.File]::WriteAllBytes($p, $cp.GetBytes([IO.File]::ReadAllText("$p.utf8"))); Remove-Item "$p.utf8"
# resource: UTF-16 LE with BOM
$r = 'workspace\redist_ru\resource\ice_v1_2_russian.txt'
$t = [IO.File]::ReadAllText($r, [Text.Encoding]::Unicode)   # edit $t
[IO.File]::WriteAllText($r, $t, [Text.UnicodeEncoding]::new($false, $true))
```

Keep CRLF line endings. Write UTF-8 files with `[Text.UTF8Encoding]::new($false)`
(no BOM). A BOM would show up as garbage in the vote panel and MOTD.

## 5. Validation

`workspace/powershell/Test-Localization.psm1` checks everything in §1 and §3:

```powershell
cd workspace
Import-Module .\powershell\Test-Manifest.psm1 -Force -DisableNameChecking
Import-Module .\powershell\Test-Localization.psm1 -Force -DisableNameChecking
Test-Manifest "$PWD\manifest_ru" "$PWD\redist_ru"
Test-Localization "$PWD\redist" "$PWD\redist_ru" ice_v1_2
```

It runs in:
- `Build-Release.ps1` (with the other manifests, unless `-SkipVerify`),
- the `verify_localization` job in `.github/workflows/package.yml`, which
  `package_coldice` depends on.

In-game smoke test: set Steam's language to Russian. Then check the Options > Cold Ice extras, the
`+commandmenu` menu, the vote-gameplay panel, the scoreboard headers, and the
`cookies`/`bsod` instant mutators.

## 6. Packaging wiring

- `Build-Release.ps1` -> `Package-Release` copies `redist_ru` into the 7z as
  `<gameFolder>_russian` and appends the package version to its `motd.txt`.
- `Copy-Distribution.ps1` / `Start-Windows.ps1` -> `copyDistributionFiles`
  (`powershell/Launch-HL.psm1`) copies it to `<hl>\<gameFolder>_russian`.
- `start-ubuntu.sh` copies it to `${icefolder}_russian`.

## 7. Roadmap (not done)

1. **Reverse scan of hard-coded strings**: a
   `powershell/Find-HardcodedStrings.ps1` that lists every player-facing
   literal (sink, file, line, text, suggested token) as CSV, plus a stub of
   `titles.txt` entries. CI could use it to report new untokenized strings.
2. **Server strings to tokens** (about 80 high-visibility ones first: round
   win/draw center prints, mode names from `util.cpp`, common `client.cpp`
   replies). Send `#CI_*` tokens through `ClientPrint`/`UTIL_ClientPrintAll`
   with up to 4 `%s` args, so each client resolves them from its own
   `titles.txt`. That works per player on mixed-language servers with no
   protocol change. Add every new token to **both** titles files.
3. **Client literals** via `CHudTextMessage::BufferedLocaliseTextString`
   (scoreboard, spectator panel, HUD labels), and optional `#Mut_<name>`
   descriptions for `sMutators[]`.
