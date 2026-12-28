# Cold Ice Remastered (hl-mods)

GoldSrc (Half-Life 1) mod. This repo holds assets, packaging and build scripts; the game code lives in submodules.

## Layout
- `workspace/src/`: Cold Ice Remastered C++ source (submodule `coldice-remastered`): `cl_dll/` client, `dlls/` server, `common/` shared, `pm_shared/` movement.
- `workspace/grave-bot-src/`: Grave Bot (submodule).
- `workspace/redist/`: English release files; `redist_ru/`, `redist_de/`, `redist_es/` are full-file language overlays (also `redist_hd/`, `redist_sp/`), each with a matching `workspace/manifest_<xx>`.
- `workspace/maps/`, `workspace/wads/`: map sources and WADs; `workspace/powershell/` + `workspace/*.ps1`: build and release scripts.
- `workspace/ai/*.md`: system reference docs (mutators, game modes, weapons, voting, localization, map retexture, etc.). Read the relevant one before changing a system, and update it in the same change.
- `cir/`, `hla/`, `hlpro/`, `ci/`, `pong/`: archived older mods.

## Shared rules with GitHub Copilot
These files are the source of truth and are also read by Copilot. Edit them there, not here.

@.github/copilot-instructions.md

@workspace/src/.github/copilot-instructions.md

## Skills
Procedures live in `.github/skills/<name>/SKILL.md`; `.claude/skills/` has thin wrappers that point to them: `mutator`, `localization`, `map-retexture`, `detail-textures`.
