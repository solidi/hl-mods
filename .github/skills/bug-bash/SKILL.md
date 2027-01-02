---
name: bug-bash
description: >-
  Run a time-boxed Cold Ice Remastered bug bash: fan out read-only finder and
  verifier agents over 22 areas of the game code, Grave Bot, assets, docs,
  build and configs; review their proposed patches; commit each accepted fix
  as its own atomic commit on one bug-bash-<date> branch per repo; push and
  open one PR per repo; and hand back at most ten doubtful findings for the
  owner to decide. Defects only, never features or polish.
---

# Bug bash skill

Trigger: the user says "perform a bug bash" (or "run a bug bash"). Saying so is
the opt-in for the multi-agent Workflow below. Optional overrides in the same
message: a patch cap ("limit 15"), a subset of areas ("only bots and weapons"),
or a different time box.

## Rules

- **Defects only.** Crashes, memory or engine safety, logic errors, behavior
  that contradicts its docs or intent, build and packaging breakage, lockstep
  lists out of sync, wrong facts in docs, spelling and grammar. Never feature
  ideas, refactors, balance opinions or polish (a separate "polish party"
  covers that).
- **Time box: 1 hour** for investigation plus review. Finders stop at about
  25 minutes, verifiers at about 15.
- **Confidence bar.** Commit only fixes you are confident in after reading the
  code yourself. Everything plausible but unproven is a "doubtful" item.
- **Patch cap: 30 commits** across all repos by default, at most **3 per
  area**. Past the cap keep the most severe (crash, then gameplay/logic, then
  build/packaging, then text). Confident fixes cut by the cap go to a
  "Found, not patched" list in the parent PR, not the doubtful list.
- **Spelling and grammar:** one commit per file or per overlay file family.
- **Doubtful list: at most 10**, prioritized, shown to the user at the end
  (and in the parent PR). Drop the rest; do not overwhelm.
- **One branch per repo**, all named `bug-bash-YYYY-MM-DD` (the day it runs),
  created only in repos that get a patch (`src`, `grave-bot-src`,
  `detailed-textures`, `add-ons`, and always the parent). Each patch is its
  own atomic commit with an imperative subject.
- **Fix forward.** Do not build after every commit. Build once at the end; a
  broken intermediate commit is fine if a later fix-forward commit makes the
  branch build.

## Preflight (before any agent runs)

1. Every repo must be on `main`/`master`, clean apart from untracked files,
   with no modified submodule pointers in the parent:
   `git submodule foreach --quiet 'echo "$sm_path $(git branch --show-current) $(git status --porcelain | wc -l)"'`.
   Tool submodules (`zhlt`, `vhlt`, `qpakman`, `resgen`, `bsp-tools`) may be
   detached at their pinned commit. If a repo is on another branch, or dirty
   with tracked changes, **stop and tell the user** so they can fix it first.
   Note untracked files (for example work-in-progress `.map` sources) and
   leave them alone.
2. `git fetch` / fast-forward the parent `main`, then create
   `bug-bash-<date>` in the parent, `workspace/src` and
   `workspace/grave-bot-src` (other repos on first patch).

## Areas

Defined with scope and context docs in
[`.claude/workflows/bug-bash.js`](../../../.claude/workflows/bug-bash.js)
(`AREAS`). Edit that table to add or retune an area.

| Group | Keys |
|---|---|
| Game code (`workspace/src`) | `gamemodes`, `mutators`, `weapons`, `voting`, `player`, `netcode`, `clienthud`, `singleplayer` |
| Grave Bot | `botgeneral`, `botnav`, `botcombat` |
| Parent assets and docs | `docs`, `models`, `maps`, `sprites`, `wads` (incl. detailed-textures, add-ons), `manual`, `localization` |
| Extra | `buildci`, `linux`, `cvars`, `sound` |

## Run

1. Launch the saved workflow `bug-bash` (script
   `.claude/workflows/bug-bash.js`) **several times in parallel**, two areas
   per run, because one workflow runs only 2 agents at a time. Eleven runs
   cover all 22 areas in one wave (~40 minutes):
   `Workflow({scriptPath: ".claude/workflows/bug-bash.js", args: {areas: ["gamemodes","singleplayer"], date: "<date>"}})`.
   Each run returns, per area, the finder's findings (with exact-text edits)
   and the verifier's verdicts.
2. While they run, nothing else to do beyond small prep; do not duplicate
   their work.

## Review and commit

For each area result, in severity order:

1. Skip `refuted`. For `confirmed` + `patch_ok` (or with `corrected_edits`),
   read the cited code yourself. Accept only if you agree it is a defect and
   the fix is minimal and correct.
2. Apply the edits (use `corrected_edits` when given), check the lockstep
   rules from `.github/copilot-instructions.md` (overlay twins, manual part,
   context doc, manifest; not the readme, see step 5), and commit in the
   owning repo:
   `git -C <repo> commit -m "<subject>" -m "Bug bash <date>: <area>. <one-line why>"`
   with the session's attribution trailer.
3. `doubtful` items, and confirmed items you could not satisfy yourself on,
   go to the doubtful pool.
4. Stop at the cap.
5. After the last fix, one parent commit adds readme notes for the fixes a
   player, host or bot user would notice (`workspace/redist/readme.txt`, the
   current release's Features list). Technical fixes (buffer bounds, guards,
   crashes nobody hit, docs) stay out: the list already ends with
   "- General patches and stability fixes", which covers them (add that line
   if missing). Keep it short and human readable, one line per fix, under the
   existing category headers (`- Gameplay Improvements` with the mode as a
   sub-bullet, `- Weapon Improvements`, `- Bot Improvements`,
   `- Rune Improvements`, `- HUD Improvements`, ...); add a header only when
   none fits. Example from 2027-01-02:
   ```
   - Gameplay Improvements
       - Prop Hunt
           - Removed lifebars from props
   - Weapon Improvements
       - Chaingun clip reload fixed
   - Bot Improvements
       - Fixed bot skin randomization
       - Improved waypoint file handling
   ```
   This commit does not count toward the cap.

## Validate (once, at the end)

- `pwsh -File .\Build-Windows.ps1 -ConfigFile steam` from `workspace/` when
  any `src` or `grave-bot-src` commit exists.
- `Build-Manual` when a manual part changed; `Test-Localization` when overlay
  text changed; `Test-Manifest` when redist or a manifest changed.
- Fix failures forward with additional commits.

## Publish

1. Push each repo's branch (submodules first) and open one PR per repo
   against its default branch. Submodule PRs list their commits with a
   one-line why each.
2. The parent branch gets a final commit bumping the submodule pointers to the
   bug-bash branch heads. The parent PR links the submodule PRs and carries:
   commit list by repo and area, "Found, not patched" (cap overflow), and the
   top-10 doubtful list.
3. Never merge. The owner walks the commits and merges.

## Lessons from past runs

- 2027-01-02: eleven parallel runs finished in 6-16 minutes (code areas first, docs and assets last). The code areas alone produced about 45 confirmed findings, so hold back roughly a third of the cap for the areas that report late, and rank across areas rather than first come, first served.
- `workspace/redist/sprites/` and `workspace/redist/manual/` are gitignored build outputs: commit the source (`workspace/sprites/hud.txt`, manual parts), not the redist copy.
- Built models are not committed, so a `.qc` texturegroup fix only takes effect after a model rebuild. Treat it as lower value within the cap.
- If `gh` is missing, open the PRs through the GitHub REST API (`POST /repos/<owner>/<repo>/pulls`), using the token from `git credential fill` for github.com. Never print the token.
- Finder patches often skip the manual lockstep. Before committing any visible change (an asset alias, count, cvar, message or mode rule), grep `workspace/manual/source/parts/` and `workspace/manual/DOCS_VS_CODE.md` for the old fact. In 2027-01-02 a `hud.txt` alias left six manual lines stale.
- File-parsing fixes must check every `fread` result, not just bound the values that were read.
- A finding whose edits span repos (code plus a parent doc) becomes one commit per repo with the same subject.

## Done when

- Every patching repo has a pushed `bug-bash-<date>` branch and an open PR.
- Commits ≤ cap, each atomic, each a defect fix.
- The readme lists the user-facing fixes (step 5), above "General patches
  and stability fixes".
- The final state builds (and the manual/localization/manifest checks pass
  when touched).
- The user has the PR links and the prioritized top-10 doubtful list (each
  with area, file, the suspected defect and why it was not patched).
