export const meta = {
  name: 'bug-bash',
  description: 'Cold Ice Remastered bug bash: per-area read-only finders propose exact-text patches, adversarial verifiers confirm or refute them',
  whenToUse: 'Run by the bug-bash skill (.github/skills/bug-bash/SKILL.md). args: { areas: [area keys], date: "YYYY-MM-DD" }. Launch several copies with disjoint area lists in parallel.',
  phases: [
    { title: 'Find', detail: 'one read-only finder per area' },
    { title: 'Verify', detail: 'one adversarial verifier per area' },
  ],
}

// ---------------------------------------------------------------------------
// Area catalogue. Keys are passed in args.areas. Keep scopes disjoint-ish.
// Paths are relative to C:/hl-mods.
// ---------------------------------------------------------------------------
const AREAS = {
  // --- game code: workspace/src (repo "src") ---
  gamemodes: {
    title: 'Game modes', repo: 'src',
    scope: 'workspace/src/dlls/gamerules.cpp, multiplay_gamerules.cpp, teamplay_gamerules.cpp and every workspace/src/dlls/*_gamerules.cpp (arena, busters, chilldemic, coldskull, coldspot, ctc, ctf, gungame, horde, instagib, jvs, kts, lms, loot, prophunt, shidden, snowball). Round state, scoring, win conditions, respawn, team assignment, timers, objective HUD messages.',
    docs: 'workspace/ai/gamerules.md and the per-mode workspace/ai/*_gamerules.md for modes you inspect.',
  },
  mutators: {
    title: 'Mutators', repo: 'src',
    scope: 'Full and instant mutators: workspace/src/dlls/gamerules.cpp (g_szMutators, instant_mutator_e, AddInstantMutator, MutatorAllowed), dlls files implementing mutator effects, workspace/src/cl_dll/mutator_*.cpp, cl_dll/vgui_TeamFortressViewport.cpp sMutators. ID/list lockstep, per-mode filters, strstr name collisions, state not cleared when a mutator ends.',
    docs: 'workspace/ai/mutator_system.md (HUGE: grep "## " headings and read only needed sections, esp. catalogue section 8 and 3.3/3.4).',
  },
  weapons: {
    title: 'Weapons', repo: 'src',
    scope: 'workspace/src/dlls/ weapon files (weapons.cpp/h, each weapon .cpp, weaponbox, ammo), workspace/src/cl_dll/hl/hl_weapons.cpp, cl_dll/ev_hldm.cpp, skill.cfg values. Ammo accounting, reload/fire timing, client/server prediction parity, dual-wield, secondary attacks, precache gaps.',
    docs: 'workspace/ai/weapons.md (large: grep headings), workspace/plan/weapon-checklist.md.',
  },
  voting: {
    title: 'Voting', repo: 'src',
    scope: 'Server and client voting: intermission map/mode/mutator votes, RTV, game-options and server-options votes (grep -ril vote workspace/src/dlls workspace/src/cl_dll). Tallying, ties, timeouts, players leaving mid-vote, bots voting, vote menu indices.',
    docs: 'workspace/ai/voting_system.md, game_options_system.md, server_options_system.md.',
  },
  player: {
    title: 'Player mechanics', repo: 'src',
    scope: 'workspace/src/dlls/player.cpp/h, client.cpp (ClientPutInServer, ClientCommand, spawn), combat.cpp, workspace/src/pm_shared/, grappling hook, runes, spawn protection, observer/spectator. Per-life vs per-connection state reset, movement, damage, death, respawn.',
    docs: 'workspace/ai/player.md, pm_shared_system.md, observer.md, runes.md, grappling_hook.md.',
  },
  netcode: {
    title: 'Server/client communication', repo: 'src',
    scope: 'User messages: gmsg* registration and WRITE_* in workspace/src/dlls vs READ_* in workspace/src/cl_dll hud_msg.cpp and Msg* handlers; message field order/size mismatches, string buffer overflows in READ_STRING copies, delta.lst (workspace/src/network/delta.lst vs workspace/redist/delta.lst byte-identical), weapon_data/clientdata lanes, entity_state usage, MSG_ONE to invalid/bot edicts.',
    docs: 'workspace/ai/server.md and client.md (message sections).',
  },
  clienthud: {
    title: 'Client HUD and effects', repo: 'src',
    scope: 'workspace/src/cl_dll/ HUD elements (hud*.cpp, ammo, health, death, radar, lifebar, banner, objective, scoreboard, VGUI vgui_*.cpp), particle system, FX, renderers. Null derefs, rotating Lookup* buffers stored, signed-char charWidths index, buffer sizes, drawing off-screen, state not reset on level change.',
    docs: 'workspace/ai/client.md, hud_effects.md, vgui_system.md, particle_system.md, radar_system.md, lifebar.md, banner_system.md.',
  },
  singleplayer: {
    title: 'Single player and HD/SP overlays', repo: 'src',
    scope: 'CHalfLifeRules (workspace/src/dlls/singleplay_gamerules.cpp and SP-only paths: IsMultiplayer() branches), workspace/redist_sp/ and workspace/redist_hd/ overlays with workspace/manifest_sp and manifest_hd. Multiplayer-only code that crashes or misbehaves in single player, overlay files out of step with redist.',
    docs: 'workspace/ai/gamerules.md (single player sections), workspace/ai/cir.md.',
  },
  // --- Grave Bot: workspace/grave-bot-src (repo "grave-bot-src") ---
  botgeneral: {
    title: 'Bot general behaviors', repo: 'grave-bot-src',
    scope: 'workspace/grave-bot-src/dlls/bot.cpp, bot_start.cpp, bot_client.cpp, bot_chat.cpp, bot_models.cpp, dll.cpp, engine.cpp, bot_prophunt.cpp, bot_shidden.cpp: bot lifecycle, mode awareness, message hooks, edict safety, const.h mirror vs workspace/src/common/const.h.',
    docs: 'workspace/ai/gravebot.md, bot_options_system.md.',
  },
  botnav: {
    title: 'Bot navigation', repo: 'grave-bot-src',
    scope: 'workspace/grave-bot-src/dlls/bot_navigate.cpp, waypoint*.cpp/h, floyd.c: route matrix bounds, ladder/lift/jump traversal, stuck detection, waypoint file loading.',
    docs: 'workspace/ai/gravebot.md (navigation sections).',
  },
  botcombat: {
    title: 'Bot combat', repo: 'grave-bot-src',
    scope: 'workspace/grave-bot-src/dlls/bot_combat.cpp, bot_weapons*.cpp/h: target selection, aim, weapon choice and ids vs the server weapon list, ammo checks, friendly fire, mode-specific combat rules.',
    docs: 'workspace/ai/gravebot_combat.md, weapons.md (weapon ids only).',
  },
  // --- parent repo assets / docs ---
  docs: {
    title: 'Documentation', repo: 'parent',
    scope: 'workspace/ai/*.md, workspace/plan/*.md, CLAUDE.md, .github/copilot-instructions.md, .github/skills/*/SKILL.md, workspace/redist/readme.txt, changelog.txt, credits.txt: factual errors vs the current code (wrong file/function names, stale cvar names/defaults, broken repo links), spelling and grammar. Do not rewrite style.',
    docs: 'workspace/ai/cir.md (hub).',
  },
  models: {
    title: 'Models', repo: 'parent',
    scope: 'workspace/models/ (QC files, SMD texture names vs texturegroup tokens, $cd/$cdtexture paths, missing referenced files) and workspace/powershell/Build-Models.ps1 / Compile-Model.psm1 entries; model paths referenced from code (grep PRECACHE_MODEL "models/ in workspace/src/dlls) vs workspace/redist/models and workspace/manifest.',
    docs: 'workspace/ai/weapons.md (viewmodel sections only as needed).',
  },
  maps: {
    title: 'Maps', repo: 'parent',
    scope: 'Tracked map sources under workspace/maps/ (git ls-files; ignore untracked .map files), workspace/redist/maps (bsp, res, txt), mapcycle.txt, overviews, workspace/Build-Maps.ps1 registration, workspace/redist/coldiceremastered.fgd vs entities the code links (LINK_ENTITY_TO_CLASS). Missing .res entries, map listed but not shipped, FGD keys that do not exist in code.',
    docs: 'workspace/ai/map_retexture.md (large: grep headings).',
  },
  sprites: {
    title: 'Sprites', repo: 'parent',
    scope: 'workspace/sprites/ and workspace/redist/sprites/: hud.txt line-1 declaration count in both copies, weapon_*.txt sprite files, sprite names referenced from code (SPR_Load, "sprites/ strings in workspace/src) vs shipped files and workspace/manifest, Build-Sprites.ps1 entries.',
    docs: 'workspace/ai/hud_effects.md.',
  },
  wads: {
    title: 'WADs and textures', repo: 'parent',
    scope: 'workspace/wads/ (tracked only), workspace/redist/*.wad, Build-Wads.ps1, detail textures in workspace/detailed-textures (repo "detailed-textures": maps/*_detail.txt entries pointing at missing TGAs, wrong scale syntax) and workspace/add-ons (repo "add-ons").',
    docs: 'workspace/detailed-textures/ai/detail_textures.md.',
  },
  manual: {
    title: 'Game manual', repo: 'parent',
    scope: 'workspace/manual/source/parts/*.json: statements that contradict current code/configs (cvar names and defaults, mutator/instant index numbers, weapon numbers, mode rules), broken anchors, JSON validity, spelling/grammar. Verify facts against the code before claiming a mismatch.',
    docs: 'workspace/ai/manual.md.',
  },
  localization: {
    title: 'Localization', repo: 'parent',
    scope: 'workspace/redist_ru, redist_de, redist_es vs workspace/redist: missing/extra titles.txt, objectives.txt, resource/ice_v1_3_*.txt tokens, modes/*.txt, commandmenu.txt, motd.txt, *_commands.txt twins; %s count/order mismatches; forbidden characters/encodings per the copilot-instructions Localization rules; manifest_<xx> coverage. Also #CI_* / #O_* tokens used in workspace/src code but missing from titles.txt/objectives.txt.',
    docs: 'workspace/ai/localization.md.',
  },
  // --- extra areas ---
  buildci: {
    title: 'Build, CI and packaging', repo: 'parent',
    scope: 'workspace/*.ps1, workspace/powershell/*.psm1/*.ps1, .github/workflows/*.yml, workspace/manifest* vs redist contents (Test-Manifest logic), Package-Release.psm1. Wrong paths, unhandled errors, steps that silently skip, manifest entries for files that do not exist or redist files missing from the manifest.',
    docs: 'workspace/ai/cir.md "Building" section.',
  },
  linux: {
    title: 'Linux build parity', repo: 'parent',
    scope: 'workspace/build-linux.sh, setup-ubuntu.sh, start-ubuntu.sh, workspace/docker/, the makefiles in workspace/src (linux/ or dlls makefiles) and workspace/grave-bot-src/dlls/makefile vs the .vcxproj source lists (a .cpp in the vcxproj but missing from a makefile, or the reverse), CRLF in *.sh, Windows-only APIs/headers used unguarded in shared code. Use repo "src" or "grave-bot-src" for fixes inside those submodules.',
    docs: 'workspace/ai/cir.md "Building" section.',
  },
  cvars: {
    title: 'Cvars and configs', repo: 'parent',
    scope: 'Registered cvars (CVAR_REGISTER / gEngfuncs.pfnRegisterVariable in workspace/src) vs workspace/redist/server_commands.txt, client_commands.txt (alphabetical), settings.scr, user.scr, config.cfg, listenserver.cfg, skill.cfg, gameoptions.txt, serveroptions.txt, botoptions.txt, grave_bot.cfg; defaults that disagree between code and docs/configs; cvars documented but not registered; #Ice_* label tokens missing from resource files. Use repo "src" for code-side fixes.',
    docs: 'workspace/ai/game_options_system.md, server_options_system.md, bot_options_system.md.',
  },
  sound: {
    title: 'Sound', repo: 'parent',
    scope: 'workspace/sound/, workspace/Build-Sound.ps1 Compile-Sound lines (missing source throws and skips every later sound), workspace/redist/sound and workspace/manifest; sound paths used in code (PRECACHE_SOUND, EMIT_SOUND, PlaySound, sentences) in workspace/src and workspace/grave-bot-src vs shipped files; sound used but not precached.',
    docs: 'workspace/ai/client.md (PlaySound notes).',
  },
}

const REPO_ROOT = {
  parent: 'C:/hl-mods',
  src: 'C:/hl-mods/workspace/src',
  'grave-bot-src': 'C:/hl-mods/workspace/grave-bot-src',
  'detailed-textures': 'C:/hl-mods/workspace/detailed-textures',
  'add-ons': 'C:/hl-mods/workspace/add-ons',
}

const RULES = `
BUG BASH RULES (Cold Ice Remastered, GoldSrc/Half-Life 1 mod):
- You are READ-ONLY. Do NOT edit, write, create or delete any file, do not run git commands that change state, do not build. Read, grep and reason only. The coordinator applies patches.
- Hunt DEFECTS only: crashes, memory/engine safety, logic errors, gameplay behaving unlike its docs/intent, build/packaging breakage, lockstep lists out of sync, wrong facts in docs, spelling/grammar errors. NOT features, NOT refactors, NOT style/polish, NOT balance opinions, NOT "could be nicer".
- Time box: about 25 minutes and about 60 tool calls, then report what you have. Prefer depth on a few real bugs over a long list of guesses.
- Report at most 6 findings, most severe first (crash > gameplay/logic > build/packaging > text).
- Large docs (mutator_system.md, weapons.md, map_retexture.md, learnings.md): grep the "## " headings and read only the sections you need.
- Check workspace/plan/buglist.md: if a finding is already listed there, say so in evidence and set confidence to "medium" at most.
- Not bugs here: MUTATOR_* or instant index renumbering for alphabetical order; submodule pointer state; archived mods (cir/, hla/, hlpro/, ci/, pong/); untracked .map files; generated workspace/redist/manual/cir_manual.html.
- A fix must be complete per the CLAUDE.md lockstep rules: text changes in workspace/redist that players see need the same change in every overlay (redist_ru/de/es) in the same finding; visible behavior changes need the manual part updated. Do not edit readme.txt for a fix; the lead adds one readme line per user-facing fix at the end. If the lockstep part is too big to write, set confidence "medium" and describe it.
- Patches are exact text replacements: each edit has file (path relative to C:/hl-mods, forward slashes), old_text (must occur EXACTLY ONCE in that file today, copy it verbatim incl. indentation; include surrounding lines to make it unique), new_text. Keep patches minimal. One finding = one atomic commit; it may touch several files in the SAME repo only. If a fix spans repos, make separate findings and cross-reference them.
- Files in workspace/redist*/resource/*.txt are UTF-16 LE: do not give edits for them; describe the change in evidence and leave edits empty.
- confidence "high" = you traced the code path and are sure it is a defect and the patch is correct; "medium" = likely but unverified or the fix needs a design decision; "low" = suspicion. Only "high" findings should normally carry edits, but include edits for medium ones when you can.
- C++ code: 32-bit MSVC + GCC; keep C++98-ish style matching surrounding code; dlls/*.cpp may also build into the client (hl_cdll), so do not add server-only symbols to shared files.
`

const FINDINGS_SCHEMA = {
  type: 'object',
  properties: {
    area_summary: { type: 'string', description: 'What you covered and what you did not get to (one paragraph).' },
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          id: { type: 'string', description: 'area-key + number, e.g. weapons-1' },
          title: { type: 'string' },
          category: { type: 'string', enum: ['crash', 'gameplay', 'build', 'packaging', 'lockstep', 'docs', 'text'] },
          confidence: { type: 'string', enum: ['high', 'medium', 'low'] },
          repo: { type: 'string', enum: ['parent', 'src', 'grave-bot-src', 'detailed-textures', 'add-ons'] },
          evidence: { type: 'string', description: 'The defect, the exact code path / file:function that proves it, and the player- or operator-visible symptom.' },
          edits: {
            type: 'array',
            items: {
              type: 'object',
              properties: {
                file: { type: 'string' },
                old_text: { type: 'string' },
                new_text: { type: 'string' },
              },
              required: ['file', 'old_text', 'new_text'],
            },
          },
          commit_message: { type: 'string', description: 'Imperative subject line under 70 chars, optional body after a blank line.' },
          followups: { type: 'string', description: 'Lockstep updates not included, validation steps, or empty.' },
        },
        required: ['id', 'title', 'category', 'confidence', 'repo', 'evidence', 'edits', 'commit_message'],
      },
    },
  },
  required: ['area_summary', 'findings'],
}

const VERDICTS_SCHEMA = {
  type: 'object',
  properties: {
    verdicts: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          id: { type: 'string' },
          verdict: { type: 'string', enum: ['confirmed', 'doubtful', 'refuted'] },
          patch_ok: { type: 'boolean', description: 'true if every edit old_text occurs exactly once and the new_text is a correct, minimal, compiling fix' },
          reason: { type: 'string' },
          corrected_edits: {
            type: 'array',
            description: 'Only when the idea is right but the edits are wrong/non-unique/incomplete: the full replacement edit list.',
            items: {
              type: 'object',
              properties: { file: { type: 'string' }, old_text: { type: 'string' }, new_text: { type: 'string' } },
              required: ['file', 'old_text', 'new_text'],
            },
          },
        },
        required: ['id', 'verdict', 'patch_ok', 'reason'],
      },
    },
  },
  required: ['verdicts'],
}

const keys = (args && args.areas) || Object.keys(AREAS)
const unknown = keys.filter(k => !AREAS[k])
if (unknown.length) throw new Error('Unknown bug-bash areas: ' + unknown.join(', '))
log(`Bug bash ${(args && args.date) || ''}: areas ${keys.join(', ')}`)

const finderPrompt = (key, a) => `You are the "${a.title}" finder in a bug bash of the Cold Ice Remastered repos rooted at C:/hl-mods (Windows; use forward-slash paths).
Primary repo for this area: ${a.repo} (${REPO_ROOT[a.repo]}).
SCOPE: ${a.scope}
CONTEXT DOCS (read the relevant sections first, they describe intended behavior): ${a.docs}
${RULES}
Return your findings via the structured output. ids must start with "${key}-".`

const verifyPrompt = (key, a, found) => `You are the adversarial verifier for the "${a.title}" area of a Cold Ice Remastered bug bash (repos under C:/hl-mods).
A finder reported the findings below. For EACH finding, try hard to REFUTE it: read the cited code yourself, check callers, guards elsewhere, the context docs (${a.docs}) and workspace/plan/buglist.md, and whether the "bug" is intended design or a feature request in disguise (those are "refuted").
Then check the patch: every old_text must occur exactly once in its file today (grep for it), new_text must be correct, minimal, compile on MSVC and GCC, and respect lockstep rules (overlays, manual; readme.txt is not edited per fix). If the idea is right but the edits are wrong or incomplete, return corrected_edits with the full edit list.
verdict: "confirmed" = real defect and you are confident; "doubtful" = plausible but unproven or needs an owner decision; "refuted" = not a bug, already handled, or not a defect.
You are READ-ONLY: never edit files. Time box about 15 minutes.
${RULES}
FINDINGS:
${JSON.stringify(found.findings, null, 1)}`

const results = await pipeline(
  keys,
  key => agent(finderPrompt(key, AREAS[key]), { label: `find:${key}`, phase: 'Find', schema: FINDINGS_SCHEMA }),
  (found, key) => {
    if (!found || !found.findings || !found.findings.length) return { key, found, verdicts: [] }
    return agent(verifyPrompt(key, AREAS[key], found), { label: `verify:${key}`, phase: 'Verify', schema: VERDICTS_SCHEMA })
      .then(v => ({ key, found, verdicts: (v && v.verdicts) || [] }), e => ({ key, found, verdicts: [], error: String(e && e.message) }))
  },
)

return results.map((r, i) => r || { key: keys[i], found: null, verdicts: [], error: 'finder failed' })
