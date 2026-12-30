---
name: localization
description: Language overlays (workspace/redist_ru, redist_de, redist_es -> ice_v1_3_russian, _german, _spanish). Read before changing any player-facing text in redist/ (titles.txt, resource/ice_v1_3_english.txt, modes/*.txt, commandmenu.txt, motd.txt) or adding a mode, cvar, mutator UI string or command-menu entry.
---

# Localization (language overlays)

Cold Ice Remastered ships each translation as a **language overlay folder**.
When Steam runs in that language, the HL25 engine mounts `<gamedir>_<language>`
(e.g. `ice_v1_3_russian`) on top of `ice_v1_3`. Any file in the overlay
replaces the base file with the same path. That is why every overlay file must
be **complete**, not a diff. The setup was confirmed in game on 2026-12-07
(Phase 0, Russian).

| Overlay | Ships as | Manifest | VGUI1 charset (`CI_VguiCharset`) | Non-ASCII letters allowed |
|---|---|---|---|---|
| `workspace/redist_ru/` | `ice_v1_3_russian` | `manifest_ru` | `cyrillic` (Windows-1251) | А-я |
| `workspace/redist_de/` | `ice_v1_3_german` | `manifest_de` | `latin` (Latin-1) | Ä Ö Ü ä ö ü ß |
| `workspace/redist_es/` | `ice_v1_3_spanish` | `manifest_es` | `latin` (Latin-1) | Á É Í Ó Ú Ü Ñ á é í ó ú ü ñ ¿ ¡ |

The table lives in code in `powershell/Languages.psm1` (`Get-LanguageOverlays`);
`Test-Localization`, `Build-Release.ps1`, `Package-Release`, `copyDistributionFiles`
and CI loop over it (`start-ubuntu.sh` keeps its own copy of the list). German and
Spanish were added on 2026-12-15 and are not tested in game yet. Steam's Latin
American Spanish (`latam`) is not shipped.

**Rule: localization is part of every text change.** If you add, rename,
remove or reword a player-facing string in `redist/`, update its twin in
**every** overlay (`redist_ru/`, `redist_de/`, `redist_es/`) in the same change.
CI fails the release when they drift (see "Validation"). The step-by-step procedure is the `localization` skill
([`.github/skills/localization/SKILL.md`](../../.github/skills/localization/SKILL.md));
this file is the reference behind it.

## 1. Layout and encodings

| Overlay file (`workspace/redist_<xx>/`) | English source (`workspace/redist/`) | Encoding | Rendered by |
|---|---|---|---|
| `resource/ice_v1_3_<language>.txt` (`"Language" "Russian"`/`"German"`/`"Spanish"`) | `resource/ice_v1_3_english.txt` | **UTF-16 LE with BOM**, CRLF | VGUI2 GameUI (options, create server) |
| `titles.txt` | `titles.txt` | **UTF-8, no BOM**, CRLF | `#Token` lookups (`TextMessageGet`) shown in chat, console, center prints and HUD strings (engine font, decodes UTF-8) and in VGUI1 panels (converted to one byte per letter by `Utf8ToVgui`, see §1.1) |
| `modes/*.txt` (all 20) | `modes/*.txt` | UTF-8, no BOM, CRLF | Vote-gameplay panel (`vgui_VoteGameplayWindow.cpp`) and the mode MOTD (`world.cpp` sets `motdfile`) |
| `commandmenu.txt` | `commandmenu.txt` | UTF-8, no BOM, CRLF | VGUI1 command menu (`CreateCommandMenu`) |
| `motd.txt` | `motd.txt` | UTF-8, no BOM, CRLF | MOTD |
| `objectives.txt` | `objectives.txt` | UTF-8, no BOM, CRLF | Objective HUD lines, top left (`cl_dll/objective.cpp`, engine font, UTF-8); §2.4 |
| `client_commands.txt`, `server_commands.txt` | same | UTF-8, no BOM, CRLF | Read in a text editor; the console `help` / `help_server` commands point players to them (`client.cpp`) |

This table is **the overlay file set**: every overlay must contain all of it,
and `Test-Localization` fails when a file is missing, so a new language or a
new overlay file is caught by CI. A new player-facing file in `redist/` joins
the set by adding a row here, a check in `Test-Localization.psm1`, a
translated copy in every overlay and a line in every `manifest_<xx>`.

Every byte-encoded overlay file is UTF-8 without a BOM. `titles.txt` started
out as CP1251 and was switched to UTF-8 on 2026-12-08 after in-game tests (§1.1).
Do not change an encoding without a fresh in-game test.

### 1.1 Renderers (tested in game 2026-12-08)

| Path | Code | Cyrillic |
|---|---|---|
| Chat, console, notify (`SayTextPrint`, `ConsolePrint`, `DrawConsoleString`), HUD strings (`pfnDrawString`: pro tips, HUD scoreboard) | HL25 engine font | **UTF-8 only.** CP1251 bytes are dropped (blank gaps); typed `say Привет` shows correctly |
| Center prints (`HUD_PRINTCENTER`) | engine `pfnCenterPrint` lays out one glyph per byte, so UTF-8 shows as widely spaced junk | Non-ASCII center prints are drawn by `CHudTextMessage::DrawCenterPrint` (`SetCenterPrint` in `text_message.cpp`) with `DrawHudString`, centered at 35% height for `scr_centertime`. `CHud::Redraw` calls it outside the HUD visibility gates (`hud_draw 0`, `HIDEHUD_ALL`, No HUD mutator, intermission), matching the engine center print. ASCII still uses the engine path |
| VGUI1 panels (spectator bar, vote windows, VGUI scoreboard, MOTD and mode briefing panels, command menu) | `vgui::Label`/`Button` with the bitmap fonts `gfx/vgui/fonts/<res>_<scheme>.tga`. The engine draws one glyph per byte and takes each byte's width from its own font metrics, not from the bitmap or from a `vgui::Font` subclass (2026-12-09: a blank 1 px lead-byte cell still advanced by the width of the Latin letter in that slot, leaving a letter-wide gap before every UTF-8 letter) | **Yes, on Windows: one byte per letter.** Text entering VGUI1 is converted by `Utf8ToVgui` (`cl_dll/text_message.cpp`) to Windows-1251 Cyrillic, or to Latin-1 (U+00A0-U+00FF) when the mounted titles.txt has `CI_VguiCharset` = `latin` (German, Spanish; `VguiCharsetIsLatin`): VGUI code uses `CHudTextMessage::VguiLine`/`VguiText`/`BufferedLocaliseVgui`/`LocaliseVgui` instead of `LookupLine`/`LookupText`/`BufferedLocaliseTextString`/`LocaliseTextString`, and file text (command menu labels, mode briefings, map/class briefings, the VGUI MOTD), player names in the scoreboard and spectator buttons, and the Cookies/BSOD bodies are converted in place. With the `cyrillic` charset (English, Russian) `PatchBitmapFontCyrillic` (`cl_dll/cyrillic_glyphs.cpp`, called from `vgui_SchemeManager.cpp`) draws А-я into cells `C0-FF` and Ё/ё into `A8`/`B8`, styled to match the bitmap's Latin `A`; Latin-1 letters in those cells are lost in VGUI1. With `latin` the patch is skipped and the stock bitmaps already carry ä ö ü ß á é í ó ú ñ ¿ ¡ (checked 2026-12-15 in `1024_Briefing Text.tga`); Cyrillic then shows as `?`. The charset is read once from titles.txt when the fonts load (`VGui_Startup`), so a language switch needs a game restart, like the overlay itself. **New VGUI1 text from titles.txt or a file must go through these helpers**, or it shows as two-letter Latin junk per Cyrillic letter. HUD, chat and console keep UTF-8. Linux keeps the stock bitmaps |
| `titles.txt` HUD messages with effects (`message.cpp` → `pfnDrawCharacter`, one byte per call) | engine | Untested with UTF-8; a byte-per-call draw cannot decode multi-byte characters |
| GameUI (options, create server) | VGUI2 + `resource/ice_v1_3_<language>.txt` | Works |

Hard limits enforced by `Test-Localization`:
- **commandmenu labels: 31 bytes or fewer** (`cText[32]` in
  `vgui_TeamFortressViewport.cpp`). In UTF-8 a Cyrillic letter, umlaut or
  accented letter is 2 bytes, so a Russian label holds about 15 letters.
  Abbreviate (`Полоса возрожд.`). Never split a multi-byte character.
- **commandmenu structure** (keys, commands, submenus, order) must match
  English exactly. Only the button text is translated.
- **titles.txt** must decode as UTF-8 without a BOM. **Lines under 500 bytes**
  (engine 512-byte line buffer; in UTF-8 a Cyrillic letter is 2 bytes, so split
  long paragraphs such as `Cookies_Agreement` / `BSOD_Body` at sentence ends),
  same entry names as English, same `%s` count per entry.
- **modes/*.txt under 1536 bytes** (`MAX_MOTD_LENGTH`), same file set as
  English.
- **resource**: same `Ice_*` token set as English and `"Language" "<Display>"`
  (`Russian`, `German`, `Spanish`).
- **charset**: titles.txt entry `CI_VguiCharset` equals the overlay's charset
  in `Languages.psm1` (English and Russian `cyrillic`, German and Spanish `latin`).
- **letters**: the UTF-8 files hold only ASCII and the overlay's letters
  (table at the top). Everything else would show as `?` in VGUI1.

## 2. What is and is not translated (Phase 1)

Translated: all GameUI `Ice_*` tokens, every `titles.txt` entry (stock HL
campaign and hazard-course text included, credits names kept), the mode
briefings, the command menu labels and the MOTD. Phase 2 (2026-12-08) added
81 `CI_*` entries: 63 server messages and team words, plus the 18 scoreboard mode names (§2.1).
The reverse-scan batch (§2.2) added 211 more, which covers every player-facing
`ClientPrint`/`UTIL_ClientPrintAll` literal on the server. Phase 3 (§2.3)
added 108 client entries: HUD, scoreboard, pro tips and VGUI labels.

In every UTF-8 overlay file (titles.txt, commandmenu.txt, modes, motd), use
ASCII quotes and hyphens instead of `«»`, `„“` or `—`. Russian writes `е` for
`ё`. VGUI1 can only show ASCII and the overlay's letters (§1.1); `Test-Localization`
rejects anything else. German uses real umlauts and ß and keeps short labels
close to English length; Spanish uses accents and ñ where spelling requires
them and keeps the opening ¿ and ¡ (maintainer decisions, 2026-12-15).

German and Spanish (2026-12-15) translate the same set as Russian, with the
same things kept in English.

`client_commands.txt` and `server_commands.txt` (2026-12-17) are translated in
every overlay. Each is a line-for-line copy of English: on `- "cmd [args]" -
text` lines everything before the first ` - ` stays verbatim (on a quoted line without ` - `, such as the `"allguns" (n)` note, only the quoted name and index) (commands,
arguments, mode and mutator names, instant indices) and only the description
is translated; instant-mutator names before the colon, console commands and
cvar values inside the prose, entity names and product names stay English.
Quoted UI text uses the overlay's own titles/GameUI wording (e.g.
`BSOD_Button`). `Test-Localization` compares that structure line by line.
The console `help` replies themselves stay English (`HUD_PRINTCONSOLE`); the
translated files live in the `<gamedir>_<language>` folder.

Deliberately **not** translated yet:
- Server prints kept in English on purpose: the JOPE easter eggs
  (`[GSS] ALL HAIL KING JOPE!`, `You've been JOPED!`, `The JOPE is over
  with!`) and `[Mutators] %s!`, whose only content is the English mutator name.
  `HUD_PRINTCONSOLE` replies (usage lines, `*_status` dumps, the
  `"You're on team '%s'"` join hints) stay English as console output.
- Names passed as parameters stay English: mutator, weapon, item, rune and
  ammo names, gameplay-mode names in vote results, Loot team model names, and
  vote-row titles from `gameoptions.txt`/`serveroptions.txt`/`botoptions.txt`.
- `WRITE_STRING` payloads of messages other than `gmsgObjective` (§2.4), e.g.
  `gmsgBanner` (`"You Are On Team %s"`), which the client draws without a lookup.
- The arena spectator line `"%s (%.0f/%.0f) vs. %s (%.0f/%.0f)"` (names and
  numbers only) and the `send` debug command's objective test.
- Client text left in English: mutator names on the vote-mutator buttons
  (they are the vote identifiers; their descriptions are `CI_MD_*`, §2.3),
  weapon names in the scoreboard award line, the server browser's
  `LAN` button, placeholders (`0`, `00:00`, `/`, `x`, `Extra Info`, the
  `? ` vote titles before the first update), and the unused
  `vgui_ControlConfigPanel` (never created; it does not include `hud.h`).
- `settings.scr` / `user.scr` labels, `readme.txt`, the game manual `manual/cir_manual.html` (English only, [manual.md](manual.md)), map `maps/*.txt` credits, `sound/sentences.txt`,
  bot chat, sprites and HUD graphics.
- `gameoptions.txt` / `serveroptions.txt` / `botoptions.txt` (server-defined
  vote rows; the server's copy wins).

Known source quirks mirrored on purpose: English `Ice_DualMag60` and
`Ice_DualSmg` text is swapped, and `Ice_SpawnProtection` appears twice. The
overlay files follow English token by token. Fix English first, then mirror.

### 2.1 Server messages as `#CI_*` tokens (Phase 2)

The server sends a token instead of English text, and each client resolves it
from its own `titles.txt`. Players in different languages can share one server,
and the network protocol is unchanged.

```cpp
// before
UTIL_ClientPrintAll(HUD_PRINTCENTER, UTIL_VarArgs("%s is the victor!\n", STRING(plr->pev->netname)));
// after: up to 4 string params, filled into %s in order
UTIL_ClientPrintAll(HUD_PRINTCENTER, "#CI_Victor", STRING(plr->pev->netname));
ClientPrint(pPlayer->pev, HUD_PRINTCENTER, "#CI_HaveFlag", "#CI_Team_Blue");   // a param can be a token too
UTIL_ClientPrintAll(HUD_PRINTTALK, "#CI_WonRoundOf", name, UTIL_dtos1(round), UTIL_dtos2(limit));
```

How it works and the rules:
- **Client** (`cl_dll/text_message.cpp`, `CHudTextMessage::MsgFunc_TextMsg`).
  `LookupString` resolves the message and each parameter that starts with `#`.
  `safe_sprintf` then fills the `%s` slots. Parameters are always strings: send
  numbers with `UTIL_dtos1..4` (separate static buffers) or a single
  `UTIL_VarArgs("%.0f", x)`. Never call `UTIL_VarArgs` twice in one call.
  Positional `%1$s` is not supported, so every translation must use the
  parameters in the same order as English.
- **Chat timestamp.** `UTIL_ClientPrintAll`/`ClientPrint` prefix
  `HUD_PRINTTALK` text with `[HH:MM] ` (`dlls/util.cpp`). `SplitTimestampPrefix`
  splits `[HH:MM] #Token` so the token still resolves.
- **Line endings.** The engine (`tmessage.cpp`) cuts only the final `\n` of an
  entry. In a CRLF titles file every entry therefore keeps a trailing `\r`, and
  multi-line entries keep `\r\n`. `NormalizeNewlines` collapses these and
  guarantees a trailing `\n` for chat, notify and console. Write a multi-line
  center print as a multi-line entry, and never type a literal `\n` in titles.txt.
- **Size.** The client formats into `MSG_BUF_SIZE` (256 bytes) including the
  timestamp and parameters. Keep each `CI_*` template at 180 bytes or less (UTF-8: a Cyrillic letter is 2 bytes);
  `Test-Localization` enforces this.
- **Tags** like `[Demic]`, `[Royale]` and `[Loot]` stay English. Shared sentences take the tag
  as the first parameter (`#CI_RoundNoWinners`, `"[Horde]"`).
- **Team words** `#CI_Team_Red` / `#CI_Team_Blue` are Russian genitive
  (`красных`/`синих`), so they fit `Флаг %s` and `команде %s`.
- **Labels on the client** use `CHudTextMessage::LookupLine("CI_x", "English
  fallback")`, as `GetGameName()` in `cl_dll/util.cpp` does for `CI_Mode_*`. It
  returns a single trimmed line, or the fallback when titles.txt lacks the entry.
- Leave console-only admin and debug output (`HUD_PRINTCONSOLE` usage lines, `*_status`
  dumps) in English.

**Adding or converting a server message:** pick a `CI_<Name>` token. Add the
English entry to the `// Server messages` block at the end of
`redist/titles.txt` and the twins to `redist_ru/`, `redist_de/` and `redist_es/titles.txt` (UTF-8, same
`%s` count and order). Then send `"#CI_<Name>"` plus params. `Test-Localization`
(with `srcDir`) fails when code uses a `#CI_*` token that has no entry in English
titles.txt. **The server and client DLLs must ship together**: an older client
shows the raw `#CI_*` token.

### 2.2 Reverse scan: `powershell/Find-HardcodedStrings.ps1`

The script lists English literals passed to text sinks in `src/dlls` and
`src/cl_dll` (comments are ignored):

- server: `UTIL_ClientPrintAll`, `ClientPrint` (literal or `UTIL_VarArgs("...")`),
  `UTIL_SayText(All)`, `UTIL_HudMessage(All)`
- client: `new Label/CommandButton/...("...")`, `DrawHudString*`,
  `DrawConsoleString`, `CenterPrint`

```powershell
cd workspace
& .\powershell\Find-HardcodedStrings.ps1                              # summary + rows
& .\powershell\Find-HardcodedStrings.ps1 -Category player -Side server # what still needs a token
& .\powershell\Find-HardcodedStrings.ps1 -OutCsv hardcoded.csv          # worklist with SuggestedToken
```

The categories are `player` (center/talk/notify or client label: localize),
`console` (`HUD_PRINTCONSOLE`: usually keep English) and `token` (already
`#...`). Run it in-process (`&`). Through `pwsh -File` the objects reach the
caller as text. It only sees literals at the call site, so a message built
earlier in a buffer (`snprintf(message, ...)` then `ClientPrint(..., message)`)
needs a manual search.

The 2026-12-08 pass converted every server `player` row except the
intentional ones in §2. Most of the 236 sites went through a one-off converter
with these rules:
`%s` stays a parameter, `%d`/`%i` becomes `UTIL_dtosN(x)`, the first float
becomes `UTIL_VarArgs("%.Nf", x)`, and a second `%.0f` becomes
`UTIL_dtosN((int)(x + 0.5f))`. Literal `%` is written `%%` in titles.txt. The
plurals (`Point%s`, `monster%s`), ternary messages and `snprintf` buffers were
converted by hand into pairs of tokens (`#CI_SpotScored1` / `#CI_SpotScored`).
Use the same rules for new prints. In CI, `verify_localization` prints the
remaining server `player` rows as a non-blocking report.

### 2.3 Client text (Phase 3)

Client strings live in titles.txt too (UTF-8; see §1.1 for which renderers can
show them). Look them up with an English
fallback, so the client still works with an older titles.txt:

```cpp
gHUD.DrawHudString( x, y, ScreenWidth, (char *)CHudTextMessage::LookupLine( "CI_Sb_Deaths", "Deaths" ), r, g, b );
commands->setText( CHudTextMessage::LookupText( "CI_Spec_Commands", "Switch targets [ +ATTACK ]\nSwitch mode [ +JUMP ]\nView inset [ +USE ]" ) );
ProTip( KNIFE_TIP, "#CI_Tip_KNIFE_TIP" );   // protip.cpp resolves the token and copies it
```

- `LookupLine` returns the first line only and `LookupText` keeps every line.
  Both return the fallback when the entry is missing. Results sit in small
  rotating static buffers (4 for `LookupLine`, 8 for `LookupText`), so copy
  anything you keep (as `CHudProTip` does into `protip_s.message[256]`).
- **Formats:** the titles text is used as the printf format with a fixed
  argument list, so it may contain only `%s`. Pre-format numbers into strings
  (`sprintf(szTimeLeft, "%.1f", t)`). `Test-Localization` with `srcDir` fails
  when an in-code fallback and its titles entry disagree on the `%s` count.
  A mismatch would crash the client.
- **Byte widths:** index `gHUD.m_scrinfo.charWidths[]` with
  `(unsigned char)c`. A plain `char` is negative for Cyrillic and reads out of
  bounds. Fixed in `protip.cpp`, `banner.cpp`, `MOTD.cpp` and `message.cpp`.
- **Centering HUD text:** measure text drawn with `DrawHudString` by calling
  `gHUD.HudStringWidth(text[, length])`, not by summing `charWidths`. Those
  widths are per byte and cannot measure a two-byte UTF-8 letter, so
  `HudStringWidth` measures non-ASCII text with the engine font itself (drawn
  unlit below the screen). ASCII still uses `charWidths`, so English layout
  does not change. Used by the center print, pro tips, the HUD MOTD and the
  banner subtitle.
- Token groups: `CI_Sb_*` (HUD scoreboard; `CI_Sb_AssistsCaps` for the VGUI
  board), `CI_Award_<n>` (`g_szAwardNames` index, built at runtime in
  `GetAwardName`), `CI_Spree_*`, `CI_Ammo_*`, `CI_Hud_*` (crosshair labels,
  respawn countdown), `CI_Tip_<TIP_ID>`, `CI_TextTip_NN` (the `cl_showtips`
  chat tips: the `s_szTextTips` token/fallback table in `CHud::ShowTextTips`,
  `hud_redraw.cpp`; a new tip gets the next number in both titles files), `CI_Spec_*`, `CI_Sv_*` (server
  browser), `CI_Vote_Wait*`, `CI_VoteHdr*` (vote window titles), `CI_Vote_None`,
  `CI_Vote_NoModeDesc`, `CI_UnknownServer`, and `CI_MD_<name>` (2026-12-16:
  vote-mutator button subtitles, looked up with `VguiLine` in
  `vgui_VoteMutatorWindow.cpp` with the `sMutators[]` description as fallback).
  `CI_MD_*` is keyed by mutator name, not ID, because IDs are renumbered; the
  five rows whose description equals the name (`slowmo`, `speedup`,
  `topsyturvy`, `itemsexplode`, `explosiveai`) have no button and no entry.
  Each is one line of 55 letters or fewer; keep translations about as long as
  English (fixed-width button). `Test-Localization` with `srcDir` fails when a
  visible `sMutators[]` row has no English `CI_MD_<name>`.
- **titles.txt capacity** (engine parser, `tmessage.cpp` in ReHLDS): at most
  1000 entries (`MAX_MESSAGES`, a fatal `Sys_Error` at startup) and 16384
  bytes of entry names including terminators (`NAME_HEAP_SIZE`; overflow
  silently drops the whole file). On 2026-12-16 every titles.txt had 773
  entries and 12244 name bytes. `Test-Localization` fails at 950 entries or
  15000 name bytes (HL25 may differ from ReHLDS, so keep the margin). Prefer
  short token names.
- Russian, German and Spanish usually run longer than English. Fixed-width spots
  (scoreboard columns, server browser buttons, command menu) use short words, so
  check them in game.

### 2.4 Objective HUD lines (`gmsgObjective`, 2026-12-17)

The three objective lines (goal, info, wins/round) in the top-left corner come
from `objectives.txt`, not titles.txt: titles.txt was near the engine's entry
and name-heap limits (§2.3), and the client DLL parses this file itself, with
no limits.

- **Server.** Each `WRITE_STRING` in a `gmsgObjective` message sends a key:
  `WRITE_STRING( "#O_ArenaFinished" )`, or with up to four string parameters
  `WRITE_STRING( UTIL_ObjStr( "#O_RoundOf", UTIL_dtos1( round ), UTIL_dtos2( limit ) ) )`.
  `UTIL_ObjStr` (`dlls/util.cpp`) joins the key and parameters with
  `OBJ_PARAM_SEP` (`'\x01'`) into one of four rotating 192-byte buffers, so a
  few results can be held at once (a title and a detail line). Copy a result
  that has to survive a loop calling `UTIL_ObjStr` (coldspot `szObjective`).
  Numbers go through `UTIL_dtos1..4`; one `UTIL_VarArgs` per call at most.
- **Words that inflect** (team colours, "Survivors"/"Skeletons" winners) are
  whole-sentence keys chosen with a ternary, not parameters:
  `(team == TEAM_RED) ? "#O_YouReOnRedTeam" : "#O_YouReOnBlueTeam"`. German
  and Russian inflect them differently per sentence.
- **Client** (`CHudObjective::ResolveText`, `cl_dll/objective.cpp`). Loads
  `objectives.txt` once through the engine filesystem, so the language overlay
  wins. A string that starts with `#` is a key: `objectives.txt` first, then
  titles.txt, else the key name is shown. Parameters that start with `#` are
  looked up the same way; other parameters (names, numbers) are inserted as
  sent. The template is filled by hand (`%s` in order, `%%`), so a bad
  translation cannot crash a printf. Plain strings (maps, old servers) are
  shown unchanged. Output is cut at 191 bytes without splitting a UTF-8 letter.
- **File format.** One `O_<Key> "text"` per line, `//` comments, grouped by
  game mode. Only `%s` and `%%`; no double quotes. At most 48 letters per text
  (not counting `%s`): the lines sit next to the radar.
- **Checks** (`Test-Localization`): every overlay has the same keys and `%s`
  counts, the letter rules (§1), the 48-letter cap, every `"#O_*"` in
  `src/dlls` has an English entry, and every English entry is still sent by
  some code (remove dead keys from every `objectives.txt`).
- Server and client DLLs ship together: an old client shows `#O_...` keys.

## 3. When you change English text, also do this

| Change in `redist/` | Required change in **each** overlay (`redist_ru/`, `redist_de/`, `redist_es/`) |
|---|---|
| New/renamed `Ice_*` token in `resource/ice_v1_3_english.txt` (new cvar in `settings.scr`/`user.scr`, new weapon) | Same token in `resource/ice_v1_3_<language>.txt` |
| New/renamed entry in `titles.txt` (new mode name, VGUI panel string, instant-mutator wall) | Same entry name in `titles.txt` (UTF-8), same `%s` count |
| New game mode (`modes/<mode>.txt` + mode-name entry in `titles.txt`) | `modes/<mode>.txt` (UTF-8) + `titles.txt` entry, and add the file to every `workspace/manifest_<xx>` |
| New/moved/removed `commandmenu.txt` button or command | Same key/command/submenu at the same place; translated label of 31 bytes or fewer |
| `motd.txt` wording | `motd.txt` |
| New or changed objective line (`gmsgObjective` in `src/dlls`) | Send `"#O_<Key>"` / `UTIL_ObjStr`, add the key to `redist/objectives.txt` (under its mode) and the translated entry to every overlay's `objectives.txt`, same `%s` count and order; remove a key nobody sends from all of them |
| `client_commands.txt` / `server_commands.txt` line (new cvar, command, mode, mutator or instant index; renumbering) | The same line at the same place: the part before the first ` - ` (command, arguments, quoted names, indices) verbatim, the description translated. Instant-mutator names before the colon stay English |
| A new file added to the overlay | List it (and any new folder) in its `workspace/manifest_<xx>` |
| Game folder version bump (`ice_v1_3` -> next) | Rename every `resource/ice_vX_<language>.txt` and update each `manifest_<xx>` |

If you can't write good Russian, German or Spanish, add the entry anyway with
a clear English placeholder and mention it in the change. A missing entry is worse: GameUI
shows the raw `#Ice_*` token, and the HUD shows nothing.

## 4. Editing the non-UTF-8 files safely

`view`/`edit` and most editors assume UTF-8, which is right for everything
except the GameUI resource file (UTF-16 LE). Round-trip that one explicitly
(PowerShell 7):

```powershell
# resource: UTF-16 LE with BOM
$r = 'workspace\redist_ru\resource\ice_v1_3_russian.txt'
$t = [IO.File]::ReadAllText($r, [Text.Encoding]::Unicode)   # edit $t
[IO.File]::WriteAllText($r, $t, [Text.UnicodeEncoding]::new($false, $true))
```

In VS Code, open it with **Reopen with Encoding → UTF-16 LE**; text with a
space between every letter means it was opened with the wrong encoding.

Keep CRLF line endings. Write UTF-8 files with `[Text.UTF8Encoding]::new($false)`
(no BOM). A BOM would show up as garbage in the vote panel and MOTD.

## 5. Validation

`workspace/powershell/Test-Localization.psm1` checks everything in §1 and §3:

```powershell
cd workspace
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

The fifth argument is the language (`russian` by default). The optional fourth argument (`srcDir`) also checks that every `"#CI_*"`
token in `src/dlls` and `src/cl_dll` has a `redist/titles.txt` entry, and that
each `CI_*` template is 180 bytes or less.

It runs in:
- `Build-Release.ps1` (with the other manifests, unless `-SkipVerify`),
- the `verify_localization` job in `.github/workflows/package.yml`, which
  `package_coldice` depends on.

In-game smoke test: set Steam's language to Russian, German and Spanish in
turn. In German and Spanish, check that umlauts/accents/ñ/¿ show in the VGUI1
panels (command menu, vote and briefing panels, VGUI scoreboard) and in the
HUD and chat. Then check the Options > Cold Ice extras, the
`+commandmenu` menu, the vote-gameplay panel, the scoreboard headers, and the
`cookies`/`bsod` instant mutators. For Phase 2, also check the scoreboard
title (mode name), the welcome chat line (the `[HH:MM]` prefix must stay), and
the `Battle will begin in N` countdown and round-end prints of a round-based
mode (Arena, LMS). In CTF, pick up and return a flag. Run the same checks in
English to confirm nothing regressed.

## 6. Packaging wiring

Every step loops over `Get-LanguageOverlays` (`powershell/Languages.psm1`):
- `Build-Release.ps1` -> `Package-Release` copies each `redist_<xx>` into the 7z
  as `<gameFolder>_<language>` and appends the package version to its `motd.txt`.
- `Copy-Distribution.ps1` / `Start-Windows.ps1` -> `copyDistributionFiles`
  (`powershell/Launch-HL.psm1`) copies each to `<hl>\<gameFolder>_<language>`.
- `start-ubuntu.sh` copies each to `${icefolder}_<language>` (its own
  `ru:russian de:german es:spanish` list; keep it in step).

## 6.1 Adding another language

1. Add a row to `powershell/Languages.psm1` (code, Steam language name, display
   name, charset, allowed letters) and to the list in `start-ubuntu.sh`.
2. Create `workspace/redist_<xx>/` with complete copies of every overlay file
   (resource `ice_v1_3_<language>.txt` with `"Language" "<Display>"`, titles.txt
   with its `CI_VguiCharset`) and `workspace/manifest_<xx>`.
3. Pick the VGUI1 charset with the maintainer. `latin` covers Western European
   languages whose letters are all in Latin-1 (French, Italian, Portuguese:
   check œ, which is not). Other scripts need a new charset in `Utf8ToVgui`
   and a glyph patch like `PatchBitmapFontCyrillic`; Simplified Chinese cannot
   be drawn by the one-byte VGUI1 bitmap fonts at all.
4. Update the table at the top of this file and run the validation (§5).

## 7. Roadmap (not done)

1. **Other HUD payloads:** `gmsgBanner` and other `WRITE_STRING` messages
   still carry English. The `objectives.txt` pattern (§2.4) fits them: a
   client-side table, keys plus parameters.
2. **Optional:** `settings.scr`/`user.scr` labels and translated `readme.txt`
   files.
