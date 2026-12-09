# Implementation Plan — Saci: Sabotagem no Vilarejo

Source of truth: [GDD.md](../GDD.md) (v0.2). When this plan and the GDD disagree, the GDD wins
for design; this plan wins for engineering decisions listed under "Decisions".

## How to run a stage (protocol for each new agent)

Each stage is executed by a **fresh agent with no prior context**. The agent must:
1. Read `CLAUDE.md`, this file, and the GDD sections listed in the stage.
2. Confirm every previous stage is checked `[x]`; if not, stop and report.
3. Implement only its stage. Do not start the next one.
4. Run `make test` (and `make assets` when relevant); all must pass with no parse errors.
5. Tick the checklist items in this file, fill the stage's "Notes" with anything the next
   agent must know (deviations, new file paths, known gaps).
6. Commit with Conventional Commits (one or more commits, e.g. `feat(npc): add sleep component`),
   including the plan update.

Prompt template to launch a stage:
> Execute Stage N of docs/IMPLEMENTATION_PLAN.md in /home/mathias/Games/Sacy, following the
> "How to run a stage" protocol in that file.

## Global rules
- Code, identifiers, file names, comments, commit messages: **English**.
- All player-facing text (HUD, prompts, NPC names shown, item names): **Portuguese (pt-BR)**,
  via translation keys: `assets/i18n/strings.csv` (columns `keys,pt_BR`), loaded as a Godot
  translation; code uses `tr("HUD_CARRYING")`, never hard-coded Portuguese strings.
- Naming (GDD §8.1): `snake_case` files/folders, `PascalCase` classes/nodes, past-tense
  `snake_case` signals. Statically typed GDScript everywhere.
- Commits: Conventional Commits (`feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `build`),
  scope = area (`player`, `npc`, `world`, `systems`, `ui`, `assets`, `core`).
- Collision layers exactly as GDD §8.5.

## Decisions
- Engine Godot 4.7.2 (mono build, but **GDScript only**), Blender 5.3.1 headless.
- Renderer: **Forward+**. Physics: Jolt.
- Project lives at repo root (not `saci_sabotagem/`); otherwise follow the GDD §8.2 tree.
- Tests: own runner `tests/run_tests.gd` (`extends SceneTree`), test files `tests/test_*.gd`,
  invoked by `make test` → `godot --headless --path . --script res://tests/run_tests.gd`.
  Exit code ≠ 0 on any failure.

---

## Stage 0 — Project bootstrap
GDD: §8.1, §8.2, §8.6
- [x] Switch `project.godot` to Forward+, set project name "Saci: Sabotagem no Vilarejo".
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

## Stage 1 — Modular assets (Blender)
GDD: §3, §6 (all buildings), §8.3 mesh hierarchy (the unnamed block after §8.2), §8.6 step 1
- [x] `blender_scripts/common.py`: helpers (box walls with door/window openings, materials by color, glb export).
- [x] `blender_scripts/generate_buildings.py`: 10 whitebox buildings — cave, firewood_depot,
      lumberjack_house, bakery, fruit_stand, guard_post, smithy, healer_house, farm, tavern.
      Meshes `<name>_roof`, `<name>_walls_ns`, `<name>_walls_ew`, `<name>_floor_interior`,
      collision `-col`; 1 unit = 1 m, front −Z, origin at base center.
- [x] Door and window openings leave space for separate interactive door/window scenes.
- [x] `blender_scripts/generate_props.py`: axe, fruit crate, bread, scale, anvil, lantern, bed,
      firewood piles in 3 states (full/medium/low), trees (normal + stump).
- [x] `make assets` exports to `assets/models/*.glb`; `make import` imports cleanly.
- [x] Test: load each glb and assert required child mesh names exist.
Notes:
- Outputs: `assets/models/buildings/<name>.glb` (10) and `assets/models/props/<name>.glb` (12).
  The .glb files are committed, so the game runs without Blender; rerun `make assets` after
  editing a script, then `make import`.
- Imported building tree (direct children of the root Node3D):
  `<name>_roof|_walls_ns|_walls_ew|_floor_interior` (MeshInstance3D),
  `<name>_col` and `<name>_roof_col` (StaticBody3D with a trimesh CollisionShape3D, from Blender
  `-colonly` objects), plus Node3D markers `<name>_door_<i>`, `<name>_window_<i>`,
  `<name>_entrance_<i>` (doorless openings: cave mouth, smithy front, guard post hatch, depot's
  open front) and `<name>_spot_<label>` (bed, oven, axe_rack, drop_zone, pile_0..2, ...).
  Door markers sit at the bottom centre of the opening, window markers at its centre; all
  markers face outwards (local -Z = outward).
- Roof collision is a separate body (`<name>_roof_col`) so Stage 4 can keep the third-person
  SpringArm3D from hitting the roof (exclude it or disable it while inside).
- `assets/models/buildings/buildings.json`: per building, in Godot coordinates: `scene`,
  `footprint` [x, z], `wall_height`, `interior` {center, size} (use for the InteriorZone box),
  `openings` [{kind, node, wall, position, width, bottom, top}], `spots` [node names].
- Openings: doors 2.1 m high (0.9–1.4 m wide), windows 0.9–1.8 m. Openings are empty;
  door/window scenes go in Stages 3/5.
- Interior partitions are half walls inside `_floor_interior` (always visible), so they never
  block the third-person view.
- Prop roots get renamed by Godot when the mesh shares the file name (e.g. root `tree2`,
  mesh `tree`); look up children by name, not the root.
- Stealable props (axe, bread, fruit_crate, scale, lantern) have no collision; static props
  (anvil, bed, firewood_full/medium/low, tree, tree_stump) have `<name>_col`.
- The farm yard (fence, trough, cart) extends east of the house to x≈13 m (Godot +X).

## Stage 2 — Singletons & data
GDD: §2, §4.2, §4.3, §5, §8.4 A, §8.4 D (RoutineResource), §8.6 step 2
- [ ] `EventBus` (`noise_emitted`, `item_stolen`, `item_deposited`, `firewood_changed`,
      `alert_level_changed`, `npc_woke_up`, ...).
- [ ] `TimeManager`: configurable scale (default 1 real min = 1 game hour), `hour_changed`,
      `day_phase_changed` (DAWN/DAY/DUSK/NIGHT), day counter, pause/time-skip for debugging.
- [ ] `WorldState`: `firewood_stock` (0–100, cut threshold 40), `forest_edge_progress`,
      `security_alert_level` (0–2), `stolen_items`; signals on change.
- [ ] `ItemData` resource (id, display-name key, relevance weight, owner NPC id) + `.tres` for each item.
- [ ] `RoutineResource` / `RoutineBlock` (`start_hour`, `target_marker`, `action_state`,
      `required_item_id`) + `.tres` for the 9 NPCs from GDD §5 (sleep hours and depth profile per NPC).
- [ ] `NpcProfile` resource (id, display-name key, time_to_deep_sleep, tiredness factor).
- [ ] Tests: time phases, firewood clamping/thresholds, alert level transitions, all 9 routines load.
Notes:

## Stage 3 — Main world & navigation
GDD: §3, §6, §7, §8.4 D, §8.6 step 3
- [ ] `scenes/main_world.tscn`: terrain with cave ↔ forest ↔ forest edge ↔ village, no loading.
- [ ] Building scene wrappers `src/world/buildings/*.tscn` instancing glb + `InteriorZone` (Area3D, layer 5).
- [ ] Guard post near some doors and far from others (needed for §7 test route).
- [ ] Trees at the forest edge as nodes the lumberjack can remove (tied to `forest_edge_progress`),
      covering the cave path.
- [ ] Day/night: `DirectionalLight3D` + `WorldEnvironment` driven by `TimeManager`; lamps at night.
- [ ] Single `NavigationRegion3D` baked over roads, interiors (through doorways), forest trails.
- [ ] Routine `Marker3D`s named as referenced in the `.tres` routines (e.g. `ForestCutMarker`).
- [ ] Test: scene loads, all routine markers referenced by routines exist, nav map has a path
      from each NPC bed to its work marker.
Notes:

## Stage 4 — Player: Saci controller, hybrid camera, 1-slot carry
GDD: §2 pillar 1, §3, §8.3 InteriorZone behavior, §8.4 B
- [ ] `SaciController` (CharacterBody3D, group `player`): IDLE/WALK/SNEAK/JUMP/INTERACT;
      footstep noise via `EventBus` (smaller when sneaking).
- [ ] `CameraRig`: third-person SpringArm3D orbital ↔ first-person, 0.25 s tween.
- [ ] `InteriorZone`: in 3rd person sets `_roof`/`_walls_ew` to SHADOWS_ONLY; restores in
      1st person or on exit; cave hides its top.
- [ ] `WindowArea`: peek from outside in first person.
- [ ] `CarryComponent` (1 slot on Marker3D) + `StealableItem` + `CaveDropZone` → `WorldState.stolen_items`.
- [ ] Tests: carry refuses second item, drop zone registers, interior zone toggles shadow modes.
Notes:

## Stage 5 — Sound, doors & sleep
GDD: §3 doors/windows, §4.1, §8.4 C
- [ ] `InteractiveDoor` (CLOSED/OPEN/LOCKED), noise on open, sneak = −40 % radius and longer hold.
- [ ] `SoundSystem`: distance to `sound_listeners`, continuous emitter masking (anvil by day).
- [ ] `ContinuousNoiseEmitter` (anvil, tavern) toggled by schedule.
- [ ] `SleepComponent`: `sleep_depth` formula from §8.4 C, wake rule
      `noise_perceived > 1 - sleep_depth`, `rest_quality` penalty, dawn evaluation (< 0.5 → routine delay/failure).
- [ ] `GuardHearingZone` for the guard post → alert mode.
- [ ] Player "make noise" action (knock on walls/windows) for sleep sabotage.
- [ ] Tests: sleep depth curve, light vs deep sleep reaction, masking, sneak radius reduction.
Notes:

## Stage 6 — NPC brain & routines
GDD: §5, §8.4 D
- [ ] `NPCBrain` FSM: SLEEP, WALK_TO, WORK, IDLE, ALERT, INVESTIGATE, SEARCH_ITEM, CHASE.
- [ ] Executes `RoutineResource` blocks by `TimeManager` hour, uses NavigationAgent3D.
- [ ] Perception: vision cone + hearing; spotting the Saci → chase/raise alert.
- [ ] Seu Bento: 07:00 checks firewood < 40 and axe → cuts at `ForestCutMarker`; axe missing → SEARCH_ITEM at the smithy.
- [ ] Mestre Otto forges a replacement axe after a delay.
- [ ] 9 NPC scenes (whitebox capsules, distinct colors) placed and running.
- [ ] Tests: routine block selection by hour, Bento's decision tree, low rest_quality skips work.
Notes:

## Stage 7 — Firewood economy & security escalation
GDD: §2 pillar 4, §4.2, §4.3
- [ ] Bakery oven consumes firewood daily; lumberjack restocks after cutting.
- [ ] `FirewoodDepot` swaps full/medium/low visuals from `firewood_changed`.
- [ ] Cutting raises `forest_edge_progress` and removes edge trees; at threshold the cave is exposed (fail/warning state).
- [ ] `SecuritySystem`: sum relevance of stolen items → alert levels; level 2 spawns Capital Guards for a limited period, then decays.
- [ ] Bia spreads rumors (raises attention); Zulmira notices folk signs (flavor + small alert).
- [ ] Tests: consumption over N days, threshold → cut, relevance → alert level, guard timeout.
Notes:

## Stage 8 — UI & Portuguese text
GDD: §8.2 `src/ui/`, §7
- [ ] Minimal HUD: clock + day phase, carried item, noise ring indicator, firewood level, alert level.
- [ ] Interaction prompts ("Abrir porta", "Pegar machado", "Fazer barulho"...) via `tr()`.
- [ ] Event messages (e.g. "O machado de Seu Bento sumiu!", "Guardas da Capital chegaram").
- [ ] Debug overlay (F3): time skip, NPC states, sleep depth.
- [ ] Test: every key used in code exists in `strings.csv`; no hard-coded player-facing strings.
Notes:

## Stage 9 — Integration & validation
GDD: §7, §8.6 step 5
- [ ] `make test` validates: no parse errors, all glb imported, routine/sleep transitions.
- [ ] Scripted headless scenario: simulate 3 game days, assert firewood/forest/alert evolve as expected.
- [ ] Manual checklist from GDD §7 executed, results written in Notes.
- [ ] README.md (English) with how to build/run/test.
Notes:
