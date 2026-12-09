# Saci: Sabotagem no Vilarejo

A small stealth/sabotage prototype. You play the Saci, a folk trickster who lives in a
cave in the woods. If the village keeps cutting trees, the cave is found. Steal the tools
that keep the village running and keep the villagers from sleeping, so the forest edge
stays standing.

- Design: [GDD.md](GDD.md) (Portuguese)
- Staged implementation plan and notes: [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md)

Game text is in Brazilian Portuguese (pt-BR); code and docs are in English.

## Requirements

- **Godot 4.7.2** (the mono build works; the project is GDScript only), as `godot` on `PATH`.
- **Blender 5.3.1**, only to regenerate the models. The generated `.glb` files are committed.
- GNU Make. Developed on Ubuntu Linux.

To use other binaries, override the variables: `make test GODOT=/path/to/godot BLENDER=/path/to/blender`.

## Build, run, test

| Command       | What it does |
|---------------|--------------|
| `make run`    | Launch the game (`scenes/game.tscn`). |
| `make test`   | Import, parse-check every script, run all headless tests. Also fails if the engine prints errors while the tests run (log in `.godot/test.log`). |
| `make tour`   | Windowed walkthrough of the GDD §7 test route: prints PASS/FAIL checks, saves screenshots to `.godot/tour/` (`TOUR_OUT=dir` to change). Needs a display. |
| `make import` | Headless import of models and translations (the first run of a fresh clone needs it; `make test` runs it). |
| `make assets` | Regenerate `assets/models/**/*.glb` with the Blender scripts in `blender_scripts/`, then run `make import`. |
| `make world`  | Rebuild `scenes/main_world.tscn`, its thicket scene, the building scenes and the navmesh from `tools/build_main_world.gd`. Edit the map in that tool and rerun this; don't hand-edit those files. |
| `make clean`  | Remove the import cache (`.godot/`) and generated translations. |

A fresh clone runs `make test` (or `make import && make run`).

## Controls

| Key | Action |
|-----|--------|
| W A S D | Move |
| Mouse | Look (Esc frees the mouse, click captures it again) |
| Left Ctrl | Sneak: quieter steps and doors, harder to spot |
| Space | Jump |
| E | Interact: open/close doors, pick up an item, peek through a window |
| Q | Make noise: knock, to wake sleepers |
| V | Switch between third and first person |

The Saci carries one item at a time; walk into the cave's stash to drop it there.

Debug overlay (developer tool, English): **F3** opens it. While it is open, **F4** skips one
game hour, **F5** pauses the clock and **F6** cycles the clock speed (60 / 6 / 1 real seconds
per game hour). It shows world state and every NPC's state, sleep depth and rest quality.

## Project layout

```
assets/        models (.glb, generated), data (.tres items/routines/NPCs), i18n/strings.csv
blender_scripts/  Blender generators for buildings and props (make assets)
scenes/        game.tscn (main scene), main_world.tscn + main_world_thicket.scn + navmesh (generated map)
src/
  autoload/    EventBus, TimeManager, WorldState
  player/      SaciController, CameraRig, CarryComponent
  npcs/        Npc, NPCBrain, SleepComponent, perception, routines
  systems/     SoundSystem, FirewoodEconomy, SecuritySystem, noise emitters, guard hearing
  world/       buildings, doors, windows, stealable items, firewood depot, forest edge
  ui/          HUD, event feed, noise ring, debug overlay
tests/         headless test runner (run_tests.gd) and test_*.gd
tools/         build_main_world.gd (map generator), visual_tour*.gd (make tour)
```

## Tests

`tests/run_tests.gd` is a small runner (`extends SceneTree`). It loads every `.gd` under
`src/`, `tests/` and `tools/` to catch parse errors, then runs every `test_*` method of
every `tests/test_*.gd`. Tests extend `res://tests/test_case.gd` and use `check()` /
`check_eq()`. They may be coroutines. Any failure makes the exit code non-zero.

`tests/test_scenario.gd` plays three game days on the real game scene twice: once with the
village left alone, once with the Saci stealing the axe and keeping the lumberjack awake.
It checks how firewood, the forest edge, rest and the alert level evolve.

## Conventions

See [CLAUDE.md](CLAUDE.md): Conventional Commits, `snake_case` files, `PascalCase`
classes, statically typed GDScript. Player-facing text goes only through keys in
`assets/i18n/strings.csv` and `tr()`.
