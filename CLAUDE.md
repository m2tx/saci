# Saci: Travessuras no Vilarejo

Godot 4.7.2 (GDScript only, Forward+, Jolt) + Blender 5.3.1 headless. Ubuntu Linux.

- Design source of truth: [GDD.md](GDD.md).
- Staged work and checklist: [docs/implementation_plan/](docs/implementation_plan/README.md).
  One file per stage; the folder README has the "How to run a stage" protocol, rules and the stage
  index. Before working on any stage, read that protocol and the GDD
  sections the stage lists. Work on one stage only, then tick its checklist and fill its Notes.

## Rules
- Code, identifiers, file names, comments and commit messages in **English**.
- Player-facing game text in **Portuguese (pt-BR)**, only through translation keys in
  `assets/i18n/strings.csv` and `tr()`. No hard-coded player-facing strings.
- Commits follow **Conventional Commits** (`feat(scope): ...`, `fix`, `refactor`, `test`,
  `docs`, `chore`, `build`); scopes: `core`, `player`, `npc`, `world`, `systems`, `ui`, `assets`.
- Naming (GDD §8.1): `snake_case` files/folders, `PascalCase` classes/nodes, past-tense
  `snake_case` signals. Statically typed GDScript.
- Collision layers as in GDD §8.5.
- `make test` must pass (no parse errors) before committing.
