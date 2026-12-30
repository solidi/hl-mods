---
name: version-bump
description: >-
  Bump Cold Ice Remastered to its next release version (e.g. v1.2 to v1.3) in
  one pass: move the finished readme features to changelog.txt, roll over the
  roadmap, rename the game folder (ice_vX_Y) everywhere (liblist/gameinfo,
  scripts, workflows, manifests, language resource files, MOTD and welcome
  text, docs), bump the game manual (version, folder names, changelog
  citations, rebuild), validate, build and commit on a branch, then delete the old
  version's ice_vX_Y* folders from the Half-Life install. Parent repo only:
  the submodules need no change.
---

The full procedure for this skill is maintained in [.github/skills/version-bump/SKILL.md](../../../.github/skills/version-bump/SKILL.md), shared with GitHub Copilot so both tools follow one source.

Read that file in full now and follow it exactly, including its "Done when" list. Resolve its relative links from `.github/skills/version-bump/`.
