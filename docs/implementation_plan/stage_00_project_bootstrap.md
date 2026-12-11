# Stage 0 — Project bootstrap
GDD: §8.1, §8.2, §8.6
- [x] Switch `project.godot` to Forward+, set project name "Saci: Travessuras no Vilarejo".
- [x] Create folder tree from GDD §8.2 (`blender_scripts/`, `assets/{models,audio,materials,i18n}`,
      `src/{autoload,player,npcs,world,systems,ui}`, `scenes/`, `tests/`).
- [x] Named collision layers (§8.5) and input map (move, sneak, jump, interact, toggle_camera,
      make_noise) in `project.godot`.
- [x] `assets/i18n/strings.csv` with pt_BR column registered as translation; locale pt_BR.
- [x] `tests/run_tests.gd` runner + one smoke test.
- [x] `Makefile` targets: `assets`, `import` (`godot --headless --import`), `test`, `run`, `clean`.
- [x] `.gitignore` covers `.godot/`, Blender backups (`*.blend1`).
Notes:
- Input actions (physical keys): move_forward W, move_back S, move_left A, move_right D,
  sneak Left Ctrl, jump Space, interact E, toggle_camera V, make_noise Q.
- Translations: add rows to `assets/i18n/strings.csv` (`keys,pt_BR`). The generated
  `strings.pt_BR.translation` is gitignored and rebuilt by `make import` (`make test` runs it first).
  `internationalization/locale/fallback="pt_BR"`, so pt_BR is used on any OS locale.
- Tests: extend `"res://tests/test_case.gd"` by path (no class_name needed), name files
  `tests/test_*.gd` and methods `test_*`, use `check()` / `check_eq()`. The runner also loads
  every `.gd` under `res://src` and `res://tests`, so any parse error fails `make test`.
- `make assets` runs every `blender_scripts/generate_*.py` with
  `blender --background --factory-startup --python` (none exist yet).
- Empty folders are kept with `.gitkeep`; delete them once a folder has real files.
- Commit `.uid` and `.import` files alongside their sources.
