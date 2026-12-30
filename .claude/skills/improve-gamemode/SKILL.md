---
name: improve-gamemode
description: >-
  Fix or rebalance a Cold Ice Remastered game mode from a terse report: the
  mode name plus one problem or a list of playtest problems. Locates the
  mode's context doc and server gamerules, finds root causes and patches them,
  then reviews Grave Bot against the change (the increment first, then a quick
  scan of the mode's bot AI against the current rules) and patches what is
  broken, builds, updates the mode doc, the game manual and the readme's Gameplay
  Improvements notes, then commits the round on one same-named branch per
  repo (submodules first, then the parent) and asks the user to test; repeats
  until the user is done. Never pushes.
---

The full procedure for this skill is maintained in [.github/skills/improve-gamemode/SKILL.md](../../../.github/skills/improve-gamemode/SKILL.md), shared with GitHub Copilot so both tools follow one source.

Read that file in full now and follow it exactly, including its "Done when" list. Resolve its relative links from `.github/skills/improve-gamemode/`.
