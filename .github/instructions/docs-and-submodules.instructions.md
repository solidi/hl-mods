---
applyTo: "workspace/ai/**,workspace/plan/**,workspace/redist/*.txt,workspace/redist_*/*.txt,.github/**"
---

# Reviewing docs in hl-mods

- The C++ these docs describe lives in the `workspace/src` and `workspace/grave-bot-src` submodules. A PR that changes them includes a one-line submodule pointer change, but that change is not in the file list or diff you are given. Your own "files changed" table leaves it out even when it is there.
- Never comment that a PR is missing a submodule pointer update, a source change, or "the server/client/bot changes". Never ask whether the documented code already exists or whether the docs are retrospective. Assume the code ships in the same PR.
- Review these files for accuracy against the rest of the docs, clarity, broken repo links, and the doc rules in `.github/copilot-instructions.md` (cite files and function names, not line numbers; link to repo files only).
