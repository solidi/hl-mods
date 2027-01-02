# VGUI Menu System — Spoke

> Parent: [client.md](client.md) · Grandparent: [cir.md](cir.md) · Sibling: [voting_system.md](voting_system.md)

Covers the retained-mode VGUI viewport, every menu panel mounted under it, and the dynamic map list that drives the map vote. For the cross-cutting flow of the gameplay/mutator/map vote sequence (server timer, message contract, tally rules), see [voting_system.md](voting_system.md).

## Viewport (`TeamFortressViewport`)

- File: `src/cl_dll/vgui_TeamFortressViewport.{h,cpp}`.
- Singleton: `gViewPort` (created during `HUD_VidInit`).
- Owns: `CSchemeManager` (font/color schemes), `ScorePanel`, the active `CMenuPanel*`, all VGUI message handlers.
- Display switching: `ShowVGUIMenu(MENU_*, timer)` sets the active panel; `HideVGUIMenu()` clears it.

`MENU_*` IDs are defined as enum entries near the top of `vgui_TeamFortressViewport.h`. The vote panels are `MENU_VOTEGAMEPLAY`, `MENU_VOTEMAP`, `MENU_VOTEMUTATOR`, `MENU_VOTEGAMEOPTIONS`, `MENU_VOTESERVEROPTIONS`, `MENU_VOTEBOTOPTIONS` (17, RTV only; not in the intermission allow-list of `ShowVGUIMenu`).

## Menu Panel Family

```
CMenuPanel (base; src/cl_dll/vgui_MenuPanel.cpp)
├── CClassMenuPanel
├── CTeamMenuPanel
├── CVoteGameplayPanel    — vote on next game mode
├── CVoteGameOptionsPanel — vote per-row mode-filtered game options (`gameoptions.txt`)
├── CVoteServerOptionsPanel — vote per-row global server options (`serveroptions.txt`)
├── CVoteBotOptionsPanel  — RTV-only per-row bot options (`botoptions.txt`); see [bot_options_system.md](bot_options_system.md)
├── CVoteMutatorPanel     — vote on next mutator (+ synthetic INSTANT MUTATORS toggle and CLEAR)
├── CVoteMapPanel         — vote on next map (dynamic; see below)
├── CCookiesPanel         — "Accept All Cookies" instant mutator wall (MENU_COOKIES)
├── CBSODPanel            — "bsod" instant mutator fake crash screen (MENU_BSOD)
├── CMOTDPanel
└── …
```

All of them implement at minimum:

- `Open()` — called once each time the panel becomes visible. Good place for lazy construction (`CVoteMapPanel` rebuilds its buttons here against the current dynamic map list).
- `Update()` — called every frame while visible. Update timer, vote tallies, button styling.
- `SlotInput(int iSlot)` — keyboard slot selection (1–9 keys).
- `Initialize()` — called on each new level start.

## Mouse Wheel Scrolling (All Extended Menu Scroll Panels)

Mouse wheel scrolling is now enabled for all retained-mode menu scroll panels that can extend past their visible region.

- Entry point: `CViewPortInputHandler::mouseWheeled` in `src/cl_dll/vgui_TeamFortressViewport.cpp`.
- Dispatch: the viewport forwards wheel delta to the currently open menu via `gViewPort->m_pCurrentMenu->MouseWheeled(delta)`.
- Legacy fallback: `TeamFortressViewport::KeyInput` also maps `K_MWHEELUP`/`K_MWHEELDOWN` to `MouseWheeled(+1/-1)` while a VGUI menu is open, for clients where wheel input is surfaced as key events instead of VGUI wheel callbacks.
- Base contract: `CMenuPanel::MouseWheeled(int)` defaults to `false`; panels with a scroll area override it.
- Shared behavior: `HandleScrollPanelMouseWheel(ScrollPanel*, int)` in `src/cl_dll/vgui_CustomObjects.cpp`.
- Button-hover forwarding: `CHandler_MenuButtonOver::mouseWheeled` and `CHandler_ButtonHighlight::mouseWheeled` also forward wheel input to the active menu so wheel scroll still works while cursor is over interactive vote buttons.
- Passive-child forwarding: `CHandler_MenuWheelForward::mouseWheeled` is attached to scroll clients and non-button label overlays (row labels / tally labels / wait labels) so wheel input is not lost when hovering text-only regions.

Helper behavior details:

- Preserves horizontal scroll and only adjusts vertical scroll.
- Normalizes wheel deltas (including `±120` Windows-style deltas), then clamps effective steps to `[-8, 8]` per event.
- Applies a fixed `24` pixel vertical increment per step.

Panels wired through this path:

- `CClassMenuPanel`
- `CTeamMenuPanel`
- `CVoteGameplayPanel`
- `CVoteMapPanel`
- `CVoteMutatorPanel`
- `CVoteGameOptionsPanel`
- `CVoteServerOptionsPanel`
- `CVoteBotOptionsPanel`
- `CMessageWindowPanel` (MOTD/text window)
- `CCookiesPanel` (cookie wall)

Extra hardening for panel-specific dead zones:

- `CVoteMapPanel`: wheel-forward input attached to scroll panel client + per-button tally labels.
- `CVoteMutatorPanel`: wheel-forward input attached to scroll panel client + per-button subtitle/tally labels + synthetic INSTANT/CLEAR subtitle/tally labels.
- `CVoteGameOptionsPanel`: wheel-forward input attached to scroll panel client + row labels + wait label + per-option tally labels.
- `CVoteServerOptionsPanel`: wheel-forward input attached to scroll panel client + row labels + wait label + per-option tally labels.
- `CVoteBotOptionsPanel`: same attachments as `CVoteServerOptionsPanel`.

Also wired for non-`CMenuPanel` extended scroll content:

- `ControlConfigPanel` (`src/cl_dll/vgui_ControlConfigPanel.cpp`) via `InputSignal` bridge objects attached to the scroll panel/client/table.

## RTV Vote Panel Dismiss Rules

- `CVoteGameplayPanel::Update()` and `CVoteMapPanel::Update()` auto-dismiss only for mid-game RTV (`!gHUD.m_iIntermission`) and now wait about 2.0 seconds after local vote selection before hiding.
- `CVoteGameOptionsPanel::Update()` and `CVoteServerOptionsPanel::Update()` RTV path (`flags bit0`) auto-dismiss about 2.0 seconds after the local player has voted all active rows.
- `CVoteBotOptionsPanel` is always RTV (`flags bit0` is always set) and dismisses the same way.
- End-of-game intermission votes remain server-driven: panels stay visible until the server closes the phase (`timer=0`), so players can continue to watch tallies.

## Late Manifest Rebuild (Bot-Options Panel)

Game/server option panels build rows only in `Open()`, so a panel opened before its manifest arrived stays on the "Waiting for ... manifest" placeholder. The bot manifest is streamed ~5s after connect, so `CVoteBotOptionsPanel` handles this:

- `MsgFunc_VoteBotOp` records the vote's revision in `g_iBotOptionsVoteRevisionClient`.
- `BotOptionsManifestReady()` = manifest fully received, its revision matches the vote's, and the active row count is > 0.
- `Update()` calls `BuildRows()` whenever `m_bWaitingForManifest` disagrees with readiness, so it switches to real rows when the manifest lands and back to the placeholder if a newer revision starts replacing it.

## RANDOM Goes First (Display) / Last (Index)

Gameplay/mutator/map vote panels follow this convention. The full rationale lives in [voting_system.md → conventions](voting_system.md#1-random-is-always-displayed-first-but-indexed-last); the short version:

| | Display position | Array index / vote ID |
|---|---|---|
| RANDOM | row 0, column 0 (top-left, **first** visible cell) | `count` / vote ID `count + 1` (**last**) |
| Real entries | grid cells 1..N filled left-to-right, top-to-bottom | 0..count-1 / vote IDs 1..count |

`CVoteMapPanel::BuildButtons()` is the canonical (dynamic-count) implementation; `CVoteGameplayPanel` and `CVoteMutatorPanel` constructors do the equivalent with their fixed-size arrays.

## Mutator Panel Synthetic Entries

`CVoteMutatorPanel` lays out the grid two columns wide:

| Row | Left | Right |
|---|---|---|
| 0 | RANDOM (`sMutators[]` last entry) | CHAOS |
| 1 | INSTANT ("swapped stats, tripmines, etc.") | CLEAR ("No mutators, please.") |
| 2+ | remaining mutators in `sMutators[]` order | |

- INSTANT and CLEAR come from the `s_MutatorSpecialSlots[]` table in `vgui_VoteMutatorWindow.cpp` (vote ID, title, subtitle) and share one creation and one update path (`m_pSpecialButtons[]`, `m_pSpecialButtonBorders[]`, `m_pSpecialVoteTallyLabels[]`, `MUTATOR_MENU_SPECIAL_SLOTS` = 2). A new synthetic button is one table row plus a vote ID in `common/const.h`.
- Vote commands: `vote MUTATOR_VOTE_INSTANT` and `vote MUTATOR_VOTE_CLEAR` (IDs in `common/const.h`; see [voting_system.md → Mutator Vote Synthetic Slots](voting_system.md#mutator-vote-synthetic-slots)).
- Not backed by `sMutators[]` / `g_szMutators[]`.
- `Update()` counts every vote ID in one pass (`votes[]` slot = vote ID − 1). The green top-3 outline skips CLEAR; when CLEAR ties or beats the leader, only CLEAR is outlined, matching the server tally. The title shows `Your Vote: CLEAR`.

## Cookie Wall Panel (`CCookiesPanel`)

- File: `src/cl_dll/vgui_CookiesWindow.cpp`; menu ID `MENU_COOKIES` (15).
- Opened by the `Cookies` user message (`MsgFunc_Cookies`), sent by instant mutator 4 (`accept all cookies`) to alive, active, non-bot players. See [mutator_system.md §3.3.1](mutator_system.md).
- Layout: darkened full screen, centred window with title, scrollable agreement text, `Accept All Cookies` button bottom-left, `Reject All Cookies` bottom-right. Built once in the constructor; `Open()` recolours the border with `HudColor()` and scrolls back to the top.
- `Open()` plays `acceptall.wav`. Accept closes it (`HideTopMenu()`); Reject closes it and runs `disconnect`, unless the server flagged the player as the listen-server host. Clicks in the first 0.5 s are ignored.
- `ShowVGUIMenu` closes the wall when a vote panel opens on top of it, so a vote is never queued behind it.
- Strings: `#Cookies_Title`, `#Cookies_Accept`, `#Cookies_Reject`, `#Cookies_Agreement` in `redist/titles.txt` (twins in the `redist_ru`/`redist_de`/`redist_es` titles.txt, see [localization.md](localization.md)). The agreement is read with `LookupString` (not the 1024-byte `BufferedLocaliseTextString`) and CRs are stripped before wrapping.

## Blue Screen Panel (`CBSODPanel`)

- File: `src/cl_dll/vgui_BSODWindow.cpp`; menu ID `MENU_BSOD` (16).
- Opened by the empty `BSOD` user message (`MsgFunc_BSOD`), sent by instant mutator 6 (`bsod`) to alive, active, non-bot players. See [mutator_system.md §3.3.2](mutator_system.md).
- Layout: `paintBackground` fills the full screen with opaque BSOD blue `(0, 0, 170)`. Gray title block with blue text centred near the top, white wrapped body text below (no scroll panel, so the body must fit at 640x480), `Failed Successfully` button bottom-right (white, inverts to blue-on-white when hovered).
- `Open()` plays `bsod.wav`; the button closes it with `HideTopMenu()` after the 0.5 s click guard.
- Like the cookie wall, it is skipped (not queued) when another menu is up, and `ShowVGUIMenu` closes it when a vote panel arrives.
- Strings: `#BSOD_Title`, `#BSOD_Button`, `#BSOD_Body` in `redist/titles.txt` (twins in the `redist_ru`/`redist_de`/`redist_es` titles.txt).

## Dynamic Map List

Pre-2026, the client carried a hard-coded `sBuiltInMaps[]` array (38 maps + RANDOM). It is now built from the server's `mapcyclefile` at runtime.

### Wire Format — `MapList` user message

Registered in `player.cpp::LinkUserMessages()` as `REG_USER_MSG("MapList", -1)` (variable length). Queued by `CHalfLifeMultiplay::InitHUD` and streamed by `PumpClientManifestSends()` (one paced chunk per client per 0.1s, ahead of the option manifests; see [voting_system.md → Manifest Streaming](voting_system.md#manifest-streaming-connect-time-balancing)). Chunked at 4 maps/chunk to stay under the ~192-byte message cap.

Each chunk:

```
BYTE  seq            // chunk index, 0-based
BYTE  isLast         // 1 on the final chunk
BYTE  total          // total map count (only meaningful when seq == 0)
BYTE  numInChunk     // 1..MAP_LIST_MAPS_PER_CHUNK
repeat numInChunk times:
  BYTE   size        // MAP_SIZE_SMALL/MEDIUM/LARGE/MEGA (0..3), or MAP_SIZE_NONE (255) = no label
  STRING name        // null-terminated map name (≤31 chars + null)
```

Even an empty list still sends one chunk so the client knows the manifest arrived.

### Client-side storage

Defined in `vgui_TeamFortressViewport.cpp`, declared `extern` in `vgui_TeamFortressViewport.h`:

```cpp
char g_szClientMaps[MAX_CLIENT_MAPS][32];   // MAX_CLIENT_MAPS = 129 (= 128 server maps + RANDOM slot)
int  g_iClientMapSizes[MAX_CLIENT_MAPS];
int  g_iClientMapCount;                     // real maps only; RANDOM is implicit at index count
bool g_bMapListReceived;
const char *MapSizeLabel(int size);         // "small" / "medium" / "large" / "mega", NULL for any other value
void FormatMapVoteLabel(char *dst, int dstSize, int mapIndex); // " <map> (<size>)", or " <map>" when unsized
```

`MsgFunc_MapList` resets the list on `seq == 0` and sets `g_bMapListReceived = true` on `isLast`. If the list never arrives (private server, modded build, etc.), `CVoteMapPanel::BuildButtons()` falls back to a RANDOM-only menu.

### Server-side storage (mirror)

In `multiplay_gamerules.cpp`:

```cpp
char g_szServerMaps[MAX_SERVER_MAPS][32];   // MAX_SERVER_MAPS = 128
int  g_iServerMapSizes[MAX_SERVER_MAPS];
int  g_iServerMapCount;
```

Built by `BuildServerMapList()` (parses `mapcyclefile`, reads `\size\` info-string key, validates with `IS_MAP_VALID`, de-dupes, sorts case-insensitive). `EnsureServerMapList()` is the cached entry point used by the vote tally and `PumpClientManifestSends()`.

Map size is admin-annotated in `mapcycle.txt`:

```
bounce2 \size\large
canyon  \size\mega
coldice \size\medium
```

A missing or unknown `\size\` value becomes `MAP_SIZE_NONE`: `ParseMapSize` prints a console warning naming the map (once per list build, since it runs after the de-dupe), and the vote button shows the map name with no size suffix (`FormatMapVoteLabel`, used by both `CVoteMapPanel::BuildButtons()` and `Update()`). It used to fall back to `medium` silently, which labelled every map "(medium)" on servers whose `mapcycle.txt` had no size keys.

### Vote Tally Contract

- Vote IDs are 1-based.
- IDs `1..g_iServerMapCount` map to real maps (server arithmetic) / `g_szClientMaps[id-1]` (client display).
- ID `g_iServerMapCount + 1` is RANDOM. Server-side tally re-rolls into a real index when RANDOM wins.
- `g_pGameRules->m_iVoteCount[entindex - 1]` stores each player's current vote.
- Bots (when `sv_botsvote 1`) pick `RANDOM_LONG(1, g_iServerMapCount + 1)` 0.75-4.5s after the menu opens (`ScheduleBotVotes`, see [voting_system.md §4](voting_system.md#4-bots-vote-shortly-after-the-panel-opens-sv_botsvote)).

## Hooking a New Vote Panel — Cheatsheet

1. Subclass `CMenuPanel` in `vgui_<Name>Window.cpp`. Construct the static furniture (title label, scroll panel) in the ctor; defer dynamic content to `Open()`. Add the new file to `src/projects/vs2019/hl_cdll.vcxproj`, `hl_cdll.vcxproj.filters` (`Source Files\cl_dll`) and `src/linux/Makefile.hl_cdll`.
2. Add a `MENU_<NAME>` enum value in `vgui_TeamFortressViewport.h`.
3. Wire it up in `TeamFortressViewport::ShowVGUIMenu` (the giant switch).
4. Server side: register the `Vote<X>` message in `player.cpp` (≤10 chars), broadcast it from the relevant `Think()` branch, and have `Vote()` in `client.cpp` understand the new vote-mode constant.
5. **Always** put RANDOM at display position (0,0) and array index `count`.

## Client Option Surface (Weapon/Sleeves)

Player-facing model customization is now split into two cvars:

- `cl_weaponmodel` (`0..5`) for weapon finish.
- `cl_sleevemodel` (`0..4`) for HEV sleeve color.

The command menu exposes both under Weapons:

- Models (weapon finish)
- HEV Sleeves (arm color)

When working on VGUI/menu-adjacent option UX, keep this split intact; do not reintroduce mixed options where a single value controls both weapon and sleeve appearance.
