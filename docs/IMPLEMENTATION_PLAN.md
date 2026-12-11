# Implementation Plan — Saci: Travessuras no Vilarejo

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
- [x] `EventBus` (`noise_emitted`, `item_stolen`, `item_deposited`, `firewood_changed`,
      `alert_level_changed`, `npc_woke_up`, ...).
- [x] `TimeManager`: configurable scale (default 1 real min = 1 game hour), `hour_changed`,
      `day_phase_changed` (DAWN/DAY/DUSK/NIGHT), day counter, pause/time-skip for debugging.
- [x] `WorldState`: `firewood_stock` (0–100, cut threshold 40), `forest_edge_progress`,
      `security_alert_level` (0–2), `stolen_items`; signals on change.
- [x] `ItemData` resource (id, display-name key, relevance weight, owner NPC id) + `.tres` for each item.
- [x] `RoutineResource` / `RoutineBlock` (`start_hour`, `target_marker`, `action_state`,
      `required_item_id`) + `.tres` for the 9 NPCs from GDD §5 (sleep hours and depth profile per NPC).
- [x] `NpcProfile` resource (id, display-name key, time_to_deep_sleep, tiredness factor).
- [x] Tests: time phases, firewood clamping/thresholds, alert level transitions, all 9 routines load.
Notes:
- Autoloads (`src/autoload/`, registered in project.godot): `EventBus`, `TimeManager`,
  `WorldState`. They exist in headless `--script` test runs too, but are not in the tree yet
  during `_initialize`, so never gate logic on `is_inside_tree()`.
- `EventBus` signals: `noise_emitted(origin, radius, intensity, source_type)`, `item_stolen(id)`
  (picked up), `item_deposited(id)` (in cave), `item_missing_noticed(id, npc_id)`,
  `firewood_changed(stock, previous)`, `forest_edge_changed(progress)`, `cave_exposed()`,
  `alert_level_changed(level, previous)`, `npc_woke_up(npc_id, cause)`,
  `player_spotted(npc_id, position)`. Add new cross-system signals here.
- `TimeManager`: game minutes in `total_minutes`; starts day 1 06:00. Signals `hour_changed`,
  `day_phase_changed` (DAWN 5–7, DAY 7–17, DUSK 17–19, NIGHT 19–5), `day_changed`,
  `time_advanced(game_minutes)` (use it for sleep accumulation / consumption).
  `advance_minutes()` emits every crossed hour, so `skip_to_hour()` never skips routine blocks.
  `real_seconds_per_game_hour` (default 60) and `paused` for debugging.
- `WorldState`: setters clamp and emit on EventBus; `reset()` restores a new game and emits.
  Enums `AlertLevel {NORMAL, HEIGHTENED, CAPITAL_GUARDS}`, `FirewoodLevel {LOW <40, MEDIUM, FULL >=70}`.
  Helpers: `consume_firewood`, `add_firewood`, `needs_firewood`, `advance_forest_edge`,
  `is_cave_exposed` (>= 1.0), `raise_alert`/`lower_alert`, `deposit_item`, `is_item_stolen`.
  Escalation rules by item relevance are Stage 7.
- Resources: `ItemData` (`src/world/item_data.gd`), `RoutineBlock`, `RoutineResource`,
  `NpcProfile` (`src/npcs/`). Data in `assets/data/{items,routines,npcs}/*.tres`; edit them in
  the editor (they were generated once, no generator is kept).
- NPC ids: bento, joaquim, tiago, clara, otto, zulmira, tadeu, bia, ze. Load
  `assets/data/npcs/<id>.tres` (NpcProfile → routine, home_building, sleep profile, color).
- Item ids: lumberjack_axe (relevance 7), guard_lantern (5), fruit_scale (3), fruit_crate (2),
  bread (1); each points to its prop .glb in `model`.
- `RoutineBlock.Action`: SLEEP, IDLE, WORK, PATROL, GATHER, DELIVER, SOCIALIZE, CUT_WOOD.
  Blocks are sorted; the last one wraps past midnight. Bento's 07:00 CUT_WOOD block has
  `condition = FIREWOOD_LOW`, `required_item_id = lumberjack_axe` and a fallback to IDLE at
  `lumberjack_house_spot_chopping_block` (GDD §8.4 D).
- Routine targets are building spot markers from Stage 1 (`<building>_spot_<label>`) plus four
  world markers that **Stage 3 must create** with these exact node names: `ForestCutMarker`,
  `ForestEdgeHerbsMarker`, `PlazaMarker`, `VillagePatrolRoute` (parent of patrol points).
  `tests/test_data.gd` checks every routine marker is one of these.
- Bakery got a second bed (`bakery_spot_bed_helper`) for Bia. Tiago has no bed: he sleeps
  (light, `time_to_deep_sleep_hours = 8`) at `guard_post_spot_seat`.
- Display names, roles, items and day phases are in `strings.csv` (`NPC_*`, `ROLE_*`, `ITEM_*`, `PHASE_*`).

## Stage 3 — Main world & navigation
GDD: §3, §6, §7, §8.4 D, §8.6 step 3
- [x] `scenes/main_world.tscn`: terrain with cave ↔ forest ↔ forest edge ↔ village, no loading.
- [x] Building scene wrappers `src/world/buildings/*.tscn` instancing glb + `InteriorZone` (Area3D, layer 5).
- [x] Guard post near some doors and far from others (needed for §7 test route).
- [x] Trees at the forest edge as nodes the lumberjack can remove (tied to `forest_edge_progress`),
      covering the cave path.
- [x] Day/night: `DirectionalLight3D` + `WorldEnvironment` driven by `TimeManager`; lamps at night.
- [x] Single `NavigationRegion3D` baked over roads, interiors (through doorways), forest trails.
- [x] Routine `Marker3D`s named as referenced in the `.tres` routines (e.g. `ForestCutMarker`).
- [x] Test: scene loads, all routine markers referenced by routines exist, nav map has a path
      from each NPC bed to its work marker.
Notes:
- **`tools/build_main_world.gd` is the source of truth for the map** (`make world`). It
  regenerates `src/world/buildings/<id>.tscn`, `scenes/main_world.tscn` and
  `scenes/main_world_navmesh.res`. Do not hand-edit those files: change the tool's LAYOUT /
  constants and rerun. Each rebuild changes node unique_ids, so expect a large diff.
- **Gameplay nodes do not go into main_world.tscn.** Stage 4 should create `scenes/game.tscn`
  that instances `main_world.tscn` and adds the player, NPCs and UI, then point
  `run/main_scene` (currently main_world.tscn) at it and remove/disable `OverviewCamera`.
- World axes: village south (+Z), forest north (-Z), cave at (-10, 0, -85) facing south,
  trail along x = -10 from the village (z ≈ -14) to the cave. Main street along z = 0,
  plaza around (-2, 0, 1). Building positions/yaws are in the tool's `LAYOUT`.
- Node paths in main_world: `Buildings/<PascalCaseId>` (script `Building`, child `Model` = glb,
  child `InteriorZone`), `Forest/TreeNNN`, `ForestEdge/EdgeTreeNN/{Tree,Stump}`,
  `RouteMarkers/{ForestCutMarker, ForestEdgeHerbsMarker, PlazaMarker, SaciSpawn,
  VillagePatrolRoute/PatrolPoint0..6}`, `Navigation` (NavigationRegion3D), `Sun`,
  `WorldEnvironment`, `DayNightCycle`, `StreetLamps`, `BuildingLights`, `Ground`, `Roads`.
- `Building` (`src/world/building.gd`): `get_part(suffix)`, `get_hideable_meshes()`
  (roof + walls_ew), `get_spot(label)`, `get_interior_zone()`.
- `InteriorZone` (`src/world/interior_zone.gd`): Area3D, layer 5, mask 2; emits
  `player_entered(building)` / `player_exited(building)` for bodies in group `player`.
  Stage 4 implements the roof/east-west wall hiding on top of these signals.
- `ForestEdge`: children in cut order (farthest from the trail first, trail cover last);
  `apply_progress(p)` swaps trees for stumps and disables cut trees' collision. Listens to
  `EventBus.forest_edge_changed`.
- `DayNightCycle.apply_hour(h)` drives the sun/moon, sky, ambient and fog colours; `daylight`
  goes 0→1→0 from 06:00 to 18:00. `NightLight` (OmniLight3D) is on at DUSK and NIGHT.
- Guard post sits at (18, 0, 8): the tavern, smithy and fruit stand doors are within 20 m,
  while the lumberjack house, bakery front, healer house and farm are 30+ m away
  (checked by `tests/test_main_world.gd`). Stage 5 should pick a hearing radius in that gap.
- Navmesh: cell 0.1 m (project `navigation/3d/default_cell_size/height` = 0.1), agent radius
  0.3, height 1.6, climb 0.3; parsed from layer-1 static colliders, roofs excluded,
  `region_min_size` 16 drops furniture-top islands. Doorways (0.9–1.4 m) stay walkable; doors
  added in Stage 5 must not be on layer 1, or the navmesh must be rebaked.
- Spot markers on furniture (beds, counters) are above the navmesh: NPCs should navigate to
  the marker's floor position (y ≈ 0.05) and then face/use it.
- Tests: `tests/run_tests.gd` now awaits coroutine tests (`await wait_frames(n)` in
  `test_case.gd`), and treats scripts that fail to compile as failures (`can_instantiate()`;
  `load()` alone returns a broken script). Navigation queries in tests need the map and
  region synced first (see `_wait_for_region_sync`).
- Scripts referencing autoloads must not be referenced by class_name from a `--script` main
  script (autoload names are not registered yet when it compiles); load them by path instead.

## Stage 4 — Player: Saci controller, hybrid camera, 1-slot carry
GDD: §2 pillar 1, §3, §8.3 InteriorZone behavior, §8.4 B
- [x] `SaciController` (CharacterBody3D, group `player`): IDLE/WALK/SNEAK/JUMP/INTERACT;
      footstep noise via `EventBus` (smaller when sneaking).
- [x] `CameraRig`: third-person SpringArm3D orbital ↔ first-person, 0.25 s tween.
- [x] `InteriorZone`: in 3rd person sets `_roof`/`_walls_ew` to SHADOWS_ONLY; restores in
      1st person or on exit; cave hides its top.
- [x] `WindowArea`: peek from outside in first person.
- [x] `CarryComponent` (1 slot on Marker3D) + `StealableItem` + `CaveDropZone` → `WorldState.stolen_items`.
- [x] Tests: carry refuses second item, drop zone registers, interior zone toggles shadow modes.
Notes:
- **`scenes/game.tscn` is the main scene** (`run/main_scene`): instances `main_world.tscn` as
  `World`, the player `src/player/saci.tscn` as `Saci`, `Items/*` (StealableItem) and
  `CaveDropZone`. Add NPCs (Stage 6) and the HUD (Stage 8) here, not in main_world.
  The world's `OverviewCamera` stays; the Saci's camera calls `make_current()` and wins.
- Gameplay nodes find their place by marker name through `MarkerLookup`
  (`find`, `place_at(node, marker, offset)`; offset is in the marker's local space), so they
  survive `make world` rebuilds. Saci uses `spawn_marker = &"SaciSpawn"`.
- `SaciController` (`src/player/saci_controller.gd`): group `player`, layer 2, mask 1|3|4
  (world, npcs, interactables — Stage 5 doors should be bodies on layer 4 so they block the
  Saci but not the navmesh). States IDLE/WALK/SNEAK/JUMP/INTERACT (`state_changed`).
  Noise on EventBus: `&"footstep"` every 0.9 m (radius 6, intensity 0.4) and `&"landing"`
  (radius 9, 0.6), both × 0.35 when sneaking (`get_noise_radius`, `emit_noise`).
  `simulate(delta, input_dir, sneaking, jump)` is the input-free step; `input_enabled` turns
  input off (tests, cutscenes). Exposes `carry`, `camera_rig`, `is_first_person()` and relays
  `camera_mode_changed(first_person)`.
- Interaction protocol: subclass `Interactable` (`src/world/interactable.gd`, Area3D on
  layer 4, group `interactable`) and override `can_interact(player)`, `interact(player)`,
  `get_prompt_key()`. The Saci's `InteractionArea` (radius 1.1 m) picks the nearest one
  (`get_interaction_target()`, `try_interact()`). Stage 5 doors and noise spots should use it;
  Stage 8 shows `tr(target.get_prompt_key())`.
- `CameraRig`: one Camera3D on a SpringArm3D (arm collision mask 0 on purpose: roofs and
  walls are hidden instead). Third person: 7 m, pitch -45° (-70..-20). First person: arm 0,
  eye height 0.95. `set_mode(mode, animate)`, `toggle_mode()`, 0.25 s tween, `mode_changed`.
  Mouse look when captured (Esc releases, click recaptures; skipped headless). First person
  hides the Saci's meshes (shadows kept).
- `InteriorZone` now hides roof + walls_ew (SHADOWS_ONLY) while the player is inside in third
  person, restores in first person / on exit (`update_visibility(inside, first_person)`).
  The cave's top and outer boulders are in its roof mesh, so they hide too.
- Windows: each wrapper has `Windows/WindowArea_<i>` (generated by the world tool) 0.7 m
  outside the window, -Z looking in. Interact = `camera_rig.peek_through(window)`; the peek
  ends when the Saci moves > 1.6 m away or returns to third person.
- `CarryComponent`: `pick_up(item, visual)` (false while holding one; emits
  `EventBus.item_stolen`), `deposit()` (→ `WorldState.deposit_item`, `item_deposited`).
  A carried-but-not-deposited item is already missing for its owner: Stage 6 should treat
  `EventBus.item_stolen` as "item gone", not only `WorldState.stolen_items`.
- `StealableItem` (`item`, `anchor_marker`, `anchor_offset`) builds its visual from
  `item.model`. `CaveDropZone` (at `cave_spot_drop_zone`) deposits on body enter and lines
  the stored models up on the stash platform.
- Ambient light is mostly a neutral colour driven by `DayNightCycle` (sky contribution 0.35),
  because interiors stay in the hidden roof's shadow.
- `tests/test_player.gd` has an integration test that runs `game.tscn` with physics
  (spawn, item placement, pickup via the real overlap query, interior hiding, deposit).
  After moving bodies, wait **physics** frames before reading Area3D overlaps
  (`await tree.physics_frame`); render frames can outpace physics headless and make it flaky.

## Stage 5 — Sound, doors & sleep
GDD: §3 doors/windows, §4.1, §8.4 C
- [x] `InteractiveDoor` (CLOSED/OPEN/LOCKED), noise on open, sneak = −40 % radius and longer hold.
- [x] `SoundSystem`: distance to `sound_listeners`, continuous emitter masking (anvil by day).
- [x] `ContinuousNoiseEmitter` (anvil, tavern) toggled by schedule.
- [x] `SleepComponent`: `sleep_depth` formula from §8.4 C, wake rule
      `noise_perceived > 1 - sleep_depth`, `rest_quality` penalty, dawn evaluation (< 0.5 → routine delay/failure).
- [x] `GuardHearingZone` for the guard post → alert mode.
- [x] Player "make noise" action (knock on walls/windows) for sleep sabotage.
- [x] Tests: sleep depth curve, light vs deep sleep reaction, masking, sneak radius reduction.
Notes:
- **Wake rule deviation:** the GDD/plan rule `noise_perceived > 1 - sleep_depth` is inverted
  (deep sleep, depth 1, would wake at any noise, contradicting §4.1). Implemented as
  `noise_perceived > sleep_depth` (`SleepComponent.would_wake`): light sleepers wake at a door,
  deep sleepers do not. While asleep the depth never drops below 0.1 (`LIGHT_SLEEP_MIN`).
- **Stage 3 distance note was wrong.** Door distances from `guard_post_spot_hearing_center`:
  tavern doors 12 m, farm_door_0 19.6, smithy_door_0 21.9 | bakery_door_0 24.2, farm_door_1 25.1,
  fruit_stand_door_0 29.8, bakery_door_1 32.5, lumberjack 44, healer 65+. `GuardHearingZone`
  uses `hearing_radius = 23.5` (checked in `tests/test_sound_sleep.gd`).
- `SoundSystem` is a new autoload (`src/systems/sound_system.gd`). On `EventBus.noise_emitted`
  it calls `hear_noise(noise: NoiseEvent)` on **every** node in group `sound_listeners`
  (Node3D; perceived may be 0, so listeners with their own reach can decide).
  `NoiseEvent`: origin, radius, intensity, source_type, distance, masking, perceived.
  perceived = clamp(intensity × (1 − distance/radius) − masking, 0, 1). Masking = strongest
  active `ContinuousNoiseEmitter` covering the origin or the listener
  (`masking_strength × (1 − d/radius)`). No wall occlusion. Pure helpers for tests/AI:
  `SoundSystem.build_event(...)`, `attenuate(...)`, `masking_at(...)`; `noise_processed` signal
  for the Stage 8 noise ring.
- Noise source types in use: `footstep`, `landing`, `knock` (Saci), `door_open`, `door_close`,
  `door_force`. Door open 12 m / 0.6 (× 0.6 radius sneaking), close 8 m / 0.4, force 16 m / 0.9,
  knock 10 m / 0.8 (not reduced by sneaking, 1 s cooldown).
- `InteractiveDoor` (`src/world/interactive_door.gd`, extends `Interactable`): generated by
  `tools/build_main_world.gd` as `Buildings/<Id>/Doors/InteractiveDoor_<i>` (one per `door`
  opening; entrances have none). Origin = doorway bottom centre, -Z outward. Builds `Hinge/Panel`
  (AnimatableBody3D, layer 4) at runtime, so the navmesh is unchanged and **NPCs (mask 1) walk
  through closed doors**: Stage 6 should call `open()`/`close()` when an NPC passes (silent
  variants may be wanted) or accept it. API: `open(sneaking, side)`, `close(sneaking)`, `lock()`,
  `unlock()`, `force()` (3 loud attempts break a lock → CLOSED), `state_changed`. Prompts
  `PROMPT_OPEN_DOOR` / `PROMPT_CLOSE_DOOR` / `PROMPT_FORCE_DOOR`. Doors start CLOSED; nobody
  locks them yet.
- `Interactable.get_interact_duration(player)` (negative = player default) sets how long the
  Saci stays in INTERACT; doors use 0.5 s, × 2 when sneaking (`SaciController.is_sneaking()`).
- `SaciController.make_noise()` (input `make_noise`, Q): `knock` noise at the Saci, short INTERACT lock.
- `SleepComponent` (`src/npcs/sleep_component.gd`, Node3D listener at the sleeper): set `profile`
  (copies time_to_deep_sleep / tiredness) and `npc_id`. The brain calls `begin_rest()` at its
  SLEEP block and `end_rest()` when getting up. Depth advances on `TimeManager.time_advanced`.
  Each awakening: −0.2 `rest_quality`, `woke_up(cause)` + `EventBus.npc_woke_up`; a resting NPC
  dozes off again after 20 game minutes (depth curve restarts). At DAWN `evaluate_rest()` →
  `DayOutcome` NORMAL (≥ 0.5), DELAYED (≥ 0.2, `get_routine_delay_hours()` = 2), FAILED (< 0.2,
  skip work); emits `rest_evaluated` and `EventBus.npc_rest_evaluated`. The next `begin_rest()`
  starts a fresh night (quality back to 1). `tiredness_factor` is writable (Bento after cutting).
- `GuardHearingZone` (`src/systems/guard_hearing_zone.gd`, Area3D layer 5, listener) in
  `game.tscn` at `Sound/GuardHearingZone`, placed at `guard_post_spot_hearing_center`. Hears only
  door/knock types, with reach = min(hearing_radius, noise radius × 2) and its own linear falloff
  minus masking; > 0.02 → `alert_mode` for 60 game minutes, `alert_started`/`alert_ended`,
  `EventBus.guard_alerted(origin, type)`, `last_alert_origin`. `enabled` is for Stage 6 (Tiago on duty).
- `ContinuousNoiseEmitter` (`src/systems/continuous_noise_emitter.gd`): `active_periods`
  (Vector2 start/end hours, wraps past midnight), `follow_schedule`, `set_active()`,
  `anchor_marker`. In `game.tscn`: `Sound/AnvilNoise` (smithy anvil, 8–12 & 13–18, 15 m, 0.5)
  and `Sound/TavernNoise` (bar, 17–03, 12 m, 0.3). Masking only; they do not emit noise events.
- New EventBus signals: `guard_alerted(origin, source_type)`, `npc_rest_evaluated(npc_id, rest_quality, outcome)`.

## Stage 6 — NPC brain & routines
GDD: §5, §8.4 D
- [x] `NPCBrain` FSM: SLEEP, WALK_TO, WORK, IDLE, ALERT, INVESTIGATE, SEARCH_ITEM, CHASE.
- [x] Executes `RoutineResource` blocks by `TimeManager` hour, uses NavigationAgent3D.
- [x] Perception: vision cone + hearing; spotting the Saci → chase/raise alert.
- [x] Seu Bento: 07:00 checks firewood < 40 and axe → cuts at `ForestCutMarker`; axe missing → SEARCH_ITEM at the smithy.
- [x] Mestre Otto forges a replacement axe after a delay.
- [x] 9 NPC scenes (whitebox capsules, distinct colors) placed and running.
- [x] Tests: routine block selection by hour, Bento's decision tree, low rest_quality skips work.
Notes:
- Scenes: `src/npcs/npc.tscn` (base) and `src/npcs/villagers/<id>.tscn` (9 inherited scenes that
  set `profile`; Otto adds `ReplacementForge`, Tiago sets `NPCBrain.responds_to_guard_alerts`).
  Instanced in `game.tscn` under `NPCs/<Id>` (Bento, Joaquim, Tiago, Clara, Otto, Zulmira, Tadeu,
  Bia, Ze). `Items` now has the `ItemSpawner` script.
- `Npc` (`src/npcs/npc.gd`, CharacterBody3D, group `npcs`, layer 3, mask 1, capsule r 0.22 so it
  never scrapes walls the r 0.3 navmesh hugs). Children: `Visual/{Body,Face,Perception}`,
  `SleepComponent`, `NavigationAgent3D`, `NPCBrain`. API: `navigate_to(point, run)`, `stop()`,
  `teleport_to(point)` (stops moving), `floor_point(point)`, `lie_down(spot)` / `get_up()`,
  `face_point()`, `get_facing()`, signal `arrived`. Walk 2.2 m/s, run 3.8. If no progress for 4 s
  it warps to the next path point (max 5 times, then counts as arrived): the healer house's back
  door step snags NPCs once in a while. `is_navigation_ready()` waits until the map has synced the
  region (closest-point probe ≠ ZERO); brains start only then.
- `NPCBrain` (`src/npcs/npc_brain.gd`): `Npc._ready` calls `brain.setup(npc)` (children are ready
  before parents). On start it **snaps** each NPC to its current block's target (sleepers lie in
  bed) instead of walking from home. Each `TimeManager.time_advanced` it replans when the block
  changes (or the work block flag flips), only in routine states. Interruptions: ALERT (woken in
  bed → stays alert until it dozes off; heard a noise awake → 5 game min, then INVESTIGATE the
  origin for 20 game min), CHASE (Saci seen for 0.5 s; lose sight 3 s → INVESTIGATE last seen
  point; within 1 m → `EventBus.player_caught`, 5 s cooldown). **Catching the Saci has no
  consequence yet** (Stage 7/9 decides: drop the item? alert?). PATROL blocks cycle the children of
  `VillagePatrolRoute` (10 game min at each). Tiago investigates `EventBus.guard_alerted` and the
  `GuardHearingZone` is enabled only while he is awake.
- `RoutineDecision` (`src/npcs/routine_decision.gd`) is the pure decision tree: work blocked
  (bad night) → IDLE at the bed marker (TIRED); condition false → fallback; required item
  `WorldState.is_item_missing` → SEARCH_ITEM at `smithy_spot_anvil`, then the fallback after 30 game
  min. On arrival the NPC emits `item_missing_noticed` and `replacement_requested`.
- Bad nights: `NPCBrain.compute_blocked_until(routine, outcome, now, delay_hours)` on
  `SleepComponent.rest_evaluated` (dawn). DELAYED → work starts at first work block + 2 h; FAILED
  → no work until the next SLEEP block. Non-work blocks (meals, tavern, sleep) still happen.
- Woodcutting: when a CUT_WOOD decision ends with ≥ 1 game hour at the forest, the brain emits
  `EventBus.wood_cut(npc_id, hours)` and that night's tiredness is × 1.5 (deep sleep sooner).
  **Stage 7 must connect `wood_cut`** to restock firewood and advance `forest_edge_progress`.
- WorldState now has `missing_items` (filled on `EventBus.item_stolen`, i.e. picked up),
  `is_item_missing`, `restore_item` (→ `EventBus.item_replaced`). `stolen_items` still only holds
  stashed items (Stage 7 relevance).
- `ReplacementForge` (on Otto): `request(item_id)` (only for missing items, no duplicates), works
  off `forge_hours = 4` of Otto's WORK time at `smithy_*` markers, then `WorldState.restore_item`.
  `ItemSpawner` re-creates the StealableItem at its original anchor on `item_replaced`.
- `NpcPerception`: cone 110°, 14 m day / 10 m dawn-dusk / 6 m night, × 0.6 against a sneaking Saci,
  line of sight blocked by layer 1. Awake hearing: perceived > 0.15 of door_*, knock, landing,
  footstep (a sneaking Saci's footsteps max out at 0.14, so they are never heard). Disabled while asleep.
- New EventBus signals: `replacement_requested`, `item_replaced`, `wood_cut`, `player_caught`,
  `npc_state_changed(npc_id, state)` (for the Stage 8 debug overlay).
- NPCs still walk through closed doors (doors are layer 4, NPC mask is 1); nobody locks doors.
- `tests/test_npc.gd`; the game-scene test pauses the clock and drives it with
  `TimeManager.skip_to_hour` / `advance_minutes`. To skip a walk in tests set `global_position`
  directly (`teleport_to` cancels the move, so `arrived` never fires). Stage 5's guard test now
  turns Tiago's guard duty off (he sleeps at 06:00). Stage 4's camera test waits real time for
  the tween (it was frame-count based and flaky).

## Stage 7 — Firewood economy & security escalation
GDD: §2 pillar 4, §4.2, §4.3
- [x] Bakery oven consumes firewood daily; lumberjack restocks after cutting.
- [x] `FirewoodDepot` swaps full/medium/low visuals from `firewood_changed`.
- [x] Cutting raises `forest_edge_progress` and removes edge trees; at threshold the cave is exposed (fail/warning state).
- [x] `SecuritySystem`: sum relevance of stolen items → alert levels; level 2 spawns Capital Guards for a limited period, then decays.
- [x] Bia spreads rumors (raises attention); Zulmira notices folk signs (flavor + small alert).
- [x] Tests: consumption over N days, threshold → cut, relevance → alert level, guard timeout.
Notes:
- New nodes in `game.tscn`: `FirewoodDepot` (Node3D) and `Systems/{FirewoodEconomy, SecuritySystem}`.
  Bia's scene adds a `RumorSpreader` child, Zulmira's a `FolkSignWatcher` child.
- `FirewoodEconomy` (`src/systems/firewood_economy.gd`): the oven burns
  `oven_daily_consumption = 15` units over a 3 h shift (`oven_hours` 4–7), **only while Dona
  Clara is in WORK at `bakery_spot_oven`** (found in group `npcs` by `baker_npc_id`), so a Clara
  kept awake (work blocked) burns nothing. With no baker in the tree, or for a single
  `time_advanced` longer than `max_live_minutes = 60` (big skips, NPCs do not simulate those),
  it burns by the schedule (`scheduled_minutes_between`). Fractions carry in `burn_carry`.
  From a new game (70, day 1 06:00) the stock is 65 / 50 / 35 at 07:00 on days 1–3, so Bento
  cuts on **day 3**. On `EventBus.wood_cut(npc_id, hours)`: +8 firewood and +0.05 forest
  progress per hour, applied right away (no carrying to the depot). Bento's 07–12 cut = 5 h =
  +40 units and +0.25 progress (≈ 10 of the 38 edge trees), so the 4th full cut exposes the cave.
- Cave threat: `WorldState.CAVE_WARNING_PROGRESS = 0.75` → `EventBus.cave_threatened(progress)`
  once (`is_cave_threatened()`); 1.0 → `EventBus.cave_exposed` (the fail state). **Nothing
  happens on exposure yet beyond the signal**: Stage 8 shows the warning / game-over message,
  Stage 9 decides whether the run ends.
- `FirewoodDepot` (`src/world/firewood_depot.gd`): one `Pile<i>` at each
  `firewood_depot_spot_pile_<i>` with `Full`/`Medium`/`Low` model children;
  `state_for_stock()` → FULL ≥ 70, MEDIUM ≥ 40, LOW > 0, EMPTY at 0 (all hidden). Hidden models
  are `PROCESS_MODE_DISABLED`, so their collision goes away. The piles collide (layer 1) but sit
  behind the depot's check spot, off the NPC paths; the navmesh is unchanged.
- `SecuritySystem` (`src/systems/security_system.gd`, Node3D) owns `attention` (float, not in
  WorldState; `reset()` clears it) and writes `WorldState.security_alert_level`.
  Attention sources: `item_stolen` → + `ItemData.relevance` (every pickup, so re-stealing a
  forged axe counts again), `rumor_spread` → + relevance × 0.5, `folk_sign_noticed` → +1,
  `player_caught` → +2 (this is the catching consequence for now; the Saci keeps its item).
  Levels: ≥ 5 HEIGHTENED, ≥ 10 CAPITAL_GUARDS. Decay 2 per game day (paused while guards are
  here). At 10 it spawns `guard_count = 2` `src/npcs/capital_guard.tscn` (an Npc with
  `assets/data/npcs/capital_guard.tres`, one 24 h PATROL block on `VillagePatrolRoute`, no sleep)
  as its children, spread over the patrol points, ids `capital_guard_0/1`, for
  `guard_duration_hours = 24`; then frees them, sets attention to 5 (HEIGHTENED) and decay
  resumes. Level 2 does not stack or extend while they are here. Examples: axe alone (7) →
  HEIGHTENED; axe + Bia's rumor (10.5) → Capital Guards. Signals:
  `security_attention_changed`, `capital_guards_arrived(count)`, `capital_guards_left`.
- HEIGHTENED effect: `NpcPerception.get_view_distance` × `alert_factor = 1.25` while the level
  is ≥ HEIGHTENED (all NPCs, guards included). `view_distance_for` is unchanged.
- `RumorSpreader` (`src/npcs/rumor_spreader.gd`): learns each `item_stolen` (one pending rumor
  per item) and tells all pending rumors when Bia is IDLE in a SOCIALIZE block (plaza 10–12 and
  17–19, tavern 19–21:30) → `EventBus.rumor_spread(item_id, npc_id)`.
- `FolkSignWatcher` (`src/npcs/folk_sign_watcher.gd`): signs `vanished_object` (any
  `item_stolen`) and `night_whistle` (`npc_woke_up` with cause `knock`, her own included).
  While Zulmira is awake she recognises the oldest pending sign, at most one per 12 game hours →
  `EventBus.folk_sign_noticed(npc_id, sign)`. Text keys in `SIGN_TEXT_KEYS`
  (`FOLK_SIGN_VANISHED_OBJECT`, `FOLK_SIGN_NIGHT_WHISTLE`) are in `strings.csv` for Stage 8, as
  are `NPC_CAPITAL_GUARD` / `ROLE_CAPITAL_GUARD`.
- `tests/test_economy_security.gd`. Nodes added to the root in a test need `await wait_frames(1)`
  first, or `_ready` does not run (the tree is not live during the runner's first synchronous
  tests).

## Stage 8 — UI & Portuguese text
GDD: §8.2 `src/ui/`, §7
- [x] Minimal HUD: clock + day phase, carried item, noise ring indicator, firewood level, alert level.
- [x] Interaction prompts ("Abrir porta", "Pegar machado", "Fazer barulho"...) via `tr()`.
- [x] Event messages (e.g. "O machado de Seu Bento sumiu!", "Guardas da Capital chegaram").
- [x] Debug overlay (F3): time skip, NPC states, sleep depth.
- [x] Test: every key used in code exists in `strings.csv`; no hard-coded player-facing strings.
Notes:
- `game.tscn` now instances `src/ui/hud.tscn` as `Hud` (CanvasLayer 5) and
  `src/ui/debug_overlay.tscn` as `DebugOverlay` (CanvasLayer 20). Both scenes are a root with
  a script; the controls are built in code (`Hud._build`), so there is no UI text in any .tscn.
- `UiText` (`src/ui/ui_text.gd`, static): key tables `PHASE_KEYS` / `ALERT_KEYS` /
  `FIREWOOD_KEYS` (arrays indexed by the enum values), `clock_text`, `item_name`,
  `item_name_in_sentence` (first letter lower-cased), `npc_name(id, context)` (a live NPC's
  profile first, so `capital_guard_0` → "Guarda da Capital"), `action_key_label(action)` (key
  from the InputMap, e.g. "E"), `prompt_text(interactable)` → `"[E] Abrir porta"`.
- Prompts: `Interactable.get_prompt_args()` (new, default `[]`) fills `%s` in the prompt key;
  `StealableItem` passes the item name, so `PROMPT_PICK_UP` = "Pegar %s" → "Pegar machado do
  lenhador". "Fazer barulho" is in the always-on hints line (`HUD_HINTS`: Q / Ctrl / V).
- `Hud` (`src/ui/hud.gd`): `refresh()` every frame reads TimeManager, WorldState and the Saci
  (group `player`): `clock_label`, `firewood_label` + `firewood_bar` (coloured by pile state),
  `alert_label`, `carry_label`, `stance_label` ("Furtivo"), `prompt_label`, `hints_label`,
  `game_over_label` (visible while `WorldState.is_cave_exposed()`, `MSG_GAME_OVER_CAVE`; the
  run does not end, Stage 9 decides). `Hud.style_label()` is the shared outline style.
- `NoiseRing` (`src/ui/noise_ring.gd`): flashes for `SoundSystem.noise_processed` whose origin is
  within 2.5 m of the Saci (its steps, knocks and doors), ring radius ∝ noise radius (16 m =
  edge), brightness/width ∝ intensity, fades in 1 s; a quieter noise does not replace a louder
  ring still visible.
- `EventFeed` (`src/ui/event_feed.gd`, inside the HUD): up to 5 lines, 6 s each, no
  immediate repeats. Messages: `item_missing_noticed` (`MSG_MISSING_<ITEM_ID>`, generic
  `MSG_ITEM_MISSING` fallback), `item_deposited`, `item_replaced`, `rumor_spread`,
  `folk_sign_noticed`, Capital Guards arrive/leave, alert → HEIGHTENED / back to NORMAL,
  `cave_threatened`, `cave_exposed`, `player_spotted`, `player_caught`, `guard_alerted`,
  `npc_woke_up` (only knock/door causes), bad-night outcomes (`npc_rest_evaluated` DELAYED /
  FAILED), firewood below 40 / empty, `wood_cut`. Adding an item means adding its
  `MSG_MISSING_<ID>` row (the test checks it).
- `DebugOverlay` (`src/ui/debug_overlay.gd`): new input actions `toggle_debug` F3,
  `debug_skip_hour` F4 (+1 game hour), `debug_pause` F5, `debug_speed` F6 (60 / 6 / 1 real s per
  game hour). Clock keys only work while it is open. Shows clock, firewood, forest, alert,
  attention, guards, missing/stashed items and one line per NPC (state, target marker, sleep
  depth, rest quality, BLOCKED). English on purpose (developer tool) and exempt from the strings
  test. `SecuritySystem` joined group `security_system` (`SecuritySystem.GROUP`) for it.
- `tests/test_ui.gd`: the key test scans string literals in `src/**/*.gd` that look like keys
  (`UPPER_SNAKE` with an underscore), `*_key = "..."` in `assets/data/**/*.tres` and the
  per-item missing keys, and checks each is in `strings.csv` and translates at runtime; it also
  validates the csv (2 columns, no duplicates, no empty texts). The hard-coded test fails on
  any literal in `src/**/*.gd` with two words or an accented letter (outside lines with
  `push_warning(` / `push_error(` / `print(` / `errors.append(` / `assert(`), and on
  `text = "..."` in any .tscn. Keep developer messages on those lines or in the exempt overlay.
- CSV rows with commas must be quoted (the Stage 8 rows were written with Python's csv module).
- A screenshot from a real window (1280×720) looked right: status top-left, messages top centre,
  noise ring bottom-left, prompt/hints bottom centre, carried item bottom-right.

## Stage 9 — Integration & validation
GDD: §7, §8.6 step 5
- [x] `make test` validates: no parse errors, all glb imported, routine/sleep transitions.
- [x] Scripted headless scenario: simulate 3 game days, assert firewood/forest/alert evolve as expected.
- [x] Manual checklist from GDD §7 executed, results written in Notes.
- [x] README.md (English) with how to build/run/test.
Notes:
- `make test` now also **fails if the engine prints `SCRIPT ERROR` / `ERROR:` / `USER ERROR`**
  while the tests run (log in `.godot/test.log`; the Makefile uses bash + `pipefail`). Tests must
  not trigger `push_error` on purpose. `tests/test_models.gd::test_every_glb_is_imported` checks the
  `.glb` files on disk are exactly the expected ones (22 then; 31 since Stage 10; 35 since Stage 12), each with a `.import` and loading as a scene.
- `tests/test_scenario.gd` plays 3 game days on `game.tscn` in 10-minute clock steps; after each
  step every walking NPC is dropped at `agent.target_position` (walks are covered by other tests).
  Expected outcomes, from a new game:
  - **Quiet village:** firewood 65 / 50 / 35 at 07:00 on days 1–3; Bento cuts 07–12 on day 3
    (`wood_cut` 5 h → +40, forest 0.25); 65 at day 4 06:00, depot MEDIUM; alert NORMAL; all 9
    villagers rest NORMAL at every dawn; each went to SLEEP every night, walked between blocks
    and worked/idled every day; nobody woke, chased or was alerted.
  - **Sabotage** (axe stolen + stashed day 1 23:00; knock next to Bento every 30 min from day 2
    22:00 to 04:30): attention 7 → HEIGHTENED; Zulmira's sign (vanished object) day 2 01:40 and
    Bia's rumor at the plaza day 2 10:10 → Capital Guards (24 h, leave day 3 10:00); Bento's day 3
    FAILED (15 wakes), so he neither cuts nor asks Otto for an axe; firewood 25 at day 4 06:00,
    forest 0, axe still stashed; alert back to NORMAL; the Saci is never caught.
  On failure the test appends the event timeline (`d<day> hh:mm event`) to the message.
- **Fixed (Stage 7 bug found by the scenario):** `FirewoodEconomy` lost the last clock step of
  Clara's oven shift whenever her brain handled `time_advanced` before the economy (she leaves
  the oven in the same step). At 60 fps that was ~1 game second, but an F4 hour skip or 10-min
  steps lost a whole step (66/52/38 instead of 65/50/35). Her time at the oven is now timestamped
  from `EventBus.npc_state_changed` (`_oven_start`, `_closed_oven_minutes`, `_counted_until`), so
  burning no longer depends on step size or handler order. `test_ui`'s overlay check had
  "firewood 70" baked in from that bug; it now compares with the live stock.
- **GDD §7 walkthrough** = `make tour` (`tools/visual_tour.gd` + `visual_tour_driver.gd`, windowed,
  1280×720): drives the real game (places the Saci, skips the clock, drops walkers at their
  targets), prints PASS/FAIL and saves screenshots to `.godot/tour/`. Run on 2026-12-09 on
  Wayland/NVIDIA: **all 29 checks passed**, screenshots reviewed:
  1. Firewood/routines: HUD shows "Lenha: 65 (médio)"; at 10:00 shops are open (Joaquim at the stall,
     Otto at the anvil with anvil masking on, Clara at the counter, Bia at the plaza, Zé asleep);
     at 23:00 six villagers sleep, Zé runs the tavern, Tiago on guard duty, anvil quiet, street
     lamps lit.
  2. Camera: inside the bakery in 3rd person the roof and E/W walls are hidden (N/S walls stay);
     1st person shows the normal view with ceiling; back to 3rd hides them again, and leaving restores
     them; the cave's top is removed while inside. Peeking through a tavern window puts a level eye
     at window height looking into the room. Doors: opening the tavern door at night (near the guard
     post, Tiago awake) alerts the guard ("O vigia ouviu algo suspeito!"), the alert times out; the
     lumberjack door (far) raises no alert, but woke Bento next to it (light sleep after 21:00).
  3. Sabotage: a knock beside sleeping Bento wakes him; the bread is picked up ("Carregando: Pão"),
     the crate is refused while carrying, walking into the stash deposits it ("Escondido na caverna:
     Pão"). Routine/firewood/guard impact is the sabotage scenario above.
- Observations (not changed, for later tuning):
  - After the Capital Guards leave, attention is set to exactly `heightened_threshold` and keeps
    decaying, so HEIGHTENED lasts one clock step (10 min in the scenario) before NORMAL. If the
    village should stay wary for a while, drop attention to a value above the threshold instead.
  - One night of knocks can yield two "night whistle" folk signs (the sign is re-queued by later
    knocks after Zulmira recognises it), i.e. +2 attention for the same night.
  - `TimeManager.skip_to_hour` / F4 over several hours does not simulate walks, so a CUT_WOOD block
    skipped over yields no cut (the tour's day 3 has no cut for that reason; firewood keeps falling).
  - In 3rd person outdoors, roofs between camera and Saci can hide it (spring arm has no collision
    by design); near the cave's south wall the stash is hidden by the N/S wall that stays visible.
  - A Saci standing in the open plaza by day is spotted by Bia (CHASE → INVESTIGATE), as designed.
  - The window peek sets the eye height once; peeking while still falling/jumping leaves the eye
    low (the player normally peeks standing).

---

## Stage 10 — Forest & texture pass
GDD: §3 (map), §4.2 (forest edge), §6.1 (cave in the forest)
- [x] No road to the cave: the forest trail is gone; the lumberjack's footpath ends at the forest
      edge and the cave sits deep in the trees with only a small entrance clearing.
- [x] Tree variety and detail: broadleaf, yellow and pink ipê, araucária, embaúba and palm trees
      (roots, branches, irregular leaf clumps, fronds), plus bushes and ferns as undergrowth.
- [x] Every model material is textured with colour variation; ground and roads use noise textures.
Notes:
- **Textures** (`blender_scripts/common.py`): `material()` generates a tiling 256² albedo per
  palette key with numpy (bundled with Blender), packs it, and the glTF export embeds it as JPEG.
  The pattern comes from `MATERIAL_PATTERN` (planks, bricks, stones, rock, tiles, thatch, bark,
  leaves, plaster, plain); per-plank/brick/tile brightness and tint jitter gives colour variation.
  Texture seeds are `crc32(name)`, so output is deterministic. `MeshBuilder.to_object` box-projects
  UVs in metres (`TEXTURE_TILE_METRES` = 1.5), so no model needs hand-made UVs.
  Palette colours are linear and converted to sRGB once when written into the image.
- New `MeshBuilder` helpers: `blob` (noise-displaced icosphere), `limb` (tapered cylinder between
  two points), `frond` (double-sided drooping leaf strip).
- New props: `tree_broadleaf` (`tree.glb` stays as an alias), `tree_ipe`, `tree_ipe_pink`,
  `tree_araucaria`, `tree_embauba`, `tree_palm` (all with a 0.3 m trunk `_col` at the origin), and
  `bush_a`, `bush_b`, `fern` with **no collision** (navmesh unchanged). The glb count is now 31.
- **World** (`tools/build_main_world.gd`): `TREE_SCENES` / `UNDERGROWTH_SCENES` are weighted
  dictionaries; forest = 260 trees with 2.8–4.5 m spacing, 260 undergrowth plants, edge slots pick
  random variants (`ForestEdge` still only needs the `Tree`/`Stump` children). `TRAIL_X` became
  `CAVE_APPROACH_X`: it only sets the edge cut order and the footpath. `_in_cave_area` keeps trees
  out of the cave footprint and the clearing in front of the entrance (`CAVE_CLEARING_*`).
  Ground planes use `_ground_material` (world-triplanar `NoiseTexture2D` with a 3-colour ramp).
- Tests: `test_models` covers the new props, the decor props without collision and that sample
  models have albedo textures; `test_main_world::test_cave_is_hidden_in_the_forest` checks no road
  passes the forest edge, ≥ 4 tree kinds, trees around the cave and the undergrowth.

## Stage 11 — Sky & building identity
GDD: §2 (pillar 2, day/night), §3 (map), §8.3 (buildings)
- [x] Sky shows the sun's path by day (east → west), a moon with phases and stars by night, and
      drifting clouds at all hours.
- [x] Every house and shop has its own exterior: wall material/colour, plinth, painted barrado,
      door/window frames and corner posts; relief textures have normal maps.
Notes:
- **Sky** (`assets/shaders/village_sky.gdshader`, `shader_type sky`): every uniform is pushed by
  `DayNightCycle` (`sun_direction`, `moon_direction`, `daylight`, `twilight`, `moon_phase`,
  `star_rotation`); it does not read LIGHTn. Clouds are FBM on a plane drifting with `TIME`
  (real time, not game time); fewer octaves and no stars in `AT_CUBEMAP_PASS`. `Sky` uses
  `PROCESS_MODE_REALTIME` with 256 radiance. `fog_sky_affect = 0` (fog used to wash out the sky).
- **DayNightCycle**: static `sun_direction_for_hour`, `moon_direction_for_hour`, `moon_phase_at(day,
  hour)` (continuous, 0 new / 0.5 full, `MOON_CYCLE_DAYS` = 8, full on night 2) and
  `illumination_for_phase`. The sun leans north (southern hemisphere); a separate `Moon`
  `DirectionalLight3D` crosses the sky 18h → 6h with energy by illumination and takes the shadow
  when the sun is down; lights below the horizon are hidden. `apply_hour(hour, day = -1)` uses
  `TimeManager.get_day()` when no day is given. Public `moon_phase` / `moon_illumination`.
- **Textures** (`blender_scripts/common.py`): `TEXTURE_SIZE` = 512; patterns in `NORMAL_STRENGTH`
  also write `<name>_normal` (Sobel of the brightness field, OpenGL convention) through a Normal Map
  node, so the glTF has `normalTexture`. New patterns `plaster_wall`, `painted`, `logs`, `taipa`,
  `masonry`, `tiles_moss`; `ACCENT_COLOR` gives the colour shown by a pattern's accent mask.
- **Buildings** (`blender_scripts/generate_buildings.py`): `BUILDING_STYLE` sets `trim`, `barrado`,
  `corners` and `base` per building (cave has none). `_wall` adds plinth/barrado on outer faces of
  ground segments (cut at doors) and frames around doors/windows (never inside the opening; not on
  entrances), all in the same `walls_ns`/`walls_ew` meshes, ≤ 4 cm proud (8 cm window sills).
- When a building's material changes, Godot leaves the old extracted `*_albedo.jpg`: delete the
  textures no `.glb` references anymore.
- **Cave as a mountain** (`build_cave`): it was a stone box with a flat roof and read as a house.
  Now `cave_roof` is a ~46 × 27 m mountain, ~20 m high (polar heightfield: 3 m steep foot so it
  can't be climbed, cone, ridged noise, summits). Its curved rock face (`rock_cliff`) holds an
  arched mouth in an alcove, with a 2.4 m passage, and there is a low rock dome over the chamber.
  `cave_walls_ns` is the lower rock ring (≤ 2.2 m) and `cave_walls_ew` the upper ring, the passage
  lintel and the stalactites, so in 3rd person inside the whole mountain hides (shadows kept).
  Spot positions and the InteriorZone size are unchanged. `buildings.json` gives the cave an
  `outline` (mountain base, local x/z): `build_main_world.gd` keeps trees and undergrowth outside it
  (`_in_cave_area`) and leaves `cave_roof_col` in the navmesh bake, so the foot is an obstacle.
  The clearing moved to z = -75.5. The wrapper gets a `CaveDarkness` ReflectionProbe (ambient
  colour, interior), so the mouth reads dark from outside. Its box reaches 2.5 m below the floor,
  because a probe's light fades within `blend_distance` of every box face (with a box bottom just
  under the floor, the floor stayed sky-lit). Tour shot `05a_cave_mountain`; tests
  `test_models::test_cave_is_a_mountain` and an updated `test_cave_is_hidden_in_the_forest`.
- Tests: `test_main_world::test_day_night_lighting` covers the sun arc, the moon and its phases and
  the sky shader parameters; `test_models::test_building_walls_have_identity` checks wall normal
  maps and ≥ 5 distinct wall materials.

## Stage 12 — Lake, forest ring, distant mountains & map border
GDD: §3 (map)
- [x] A lake south-west of the village; the Saci cannot enter the water and NPCs walk round it.
- [x] Forest surrounds the village on every side, not only to the north.
- [x] Distant mountains close the horizon all round.
- [x] The forest thickens towards the map border until it cannot be crossed; nobody can reach
      the edge of the ground or fall off the map.
Notes:
- **Areas** (`tools/build_main_world.gd`): `VILLAGE_CLEARING` (meadow polygon, houses + farm +
  lake; north side on the forest line), `PLAYABLE_RECT` (x −100..100, z −128..92), whose border
  is the invisible `WorldBoundary` (4 boxes, layer 1, 20 m high). Ground is now 900 m square:
  `ForestFloor` everywhere, the `Grass` meadow is a mesh of the clearing grown by `MEADOW_MARGIN`.
  `_is_forest_ground()` keeps trees off the meadow, the lake, the ForestEdge band, the cave area
  and the healer's garden; `_wall_distance()` is the signed distance to the wall.
- **Walkable forest** (`Forest`, `Undergrowth`): individual scenes as before, 430 trees / 440
  plants over the whole forest inside the thicket (a spatial hash replaces the O(n²) spacing check).
- **Thicket** (`_build_thicket`): a jittered 1.2 m grid from 18 m inside the wall out to 184 m
  beyond it; trunk spacing 3.2 → 1.2 m inside (`ThicketTrunks`: one StaticBody3D with a cylinder
  per trunk), 1.5 m for 14 m outside, then thinning to 6 m (distant forest). Drawn with
  `ScatterMultiMesh` (`src/world/scatter_multimesh.gd`) per 32 m chunk and variant: full trees and
  bushes up to `DETAIL_RANGE` (100 m), coloured canopy blobs (unit spheres in the tree's AABB)
  beyond; `DistantForest` is blobs only. **A MultiMesh's instances are not saved by a headless
  build** (dummy renderer), so `ScatterMultiMesh` stores a `buffer` (MultiMesh.buffer layout) and
  the model path, and fills its MultiMesh in `_ready`. The whole thicket is saved apart, as
  `scenes/main_world_thicket.scn` (binary, compressed, ~1.6 MB), and instanced as `Thicket`; in
  text it made main_world.tscn 12 MB.
- **Navmesh**: baked only inside the thicket's inner edge (with the trunks it was 6× bigger and
  made the scenario test flaky: NPCs waited on the map sync). The lake's `lake_col` is taken out
  of the parse (like the roofs) and a `NavigationObstacle3D` (`affect_navigation_mesh`) cuts
  the lake out.
- **Lake** (`blender_scripts/generate_scenery.py` → `assets/models/scenery/lake.glb`): the ground
  plane cannot be dug, so the bed sits just above it inside a low bank, water at 0.3 m. `lake_col`
  is a solid block over the water, 3 m high (the Saci jumps ~1.3 m). `scenery.json` gives the
  waterline `outline` (local x/z) and `water_level`; the builder makes the `Water` mesh from it
  with `assets/shaders/lake_water.gdshader` (noise-normal ripples, depth tint, fresnel).
- **Mountains**: `mountain_a/b/c.glb` (no collision), bell-shaped forested hills 32–55 m high
  with ridged noise; 10 of them in a ring 250–320 m round the village (`DistantMountains`).
  Steep faces use `rock_mountain`, a plain texture: with a normal map those huge faces glared
  white through the fog.
- `blender_scripts/common.py` now holds `noise2`, `fbm2`, `ridged2` (moved from
  generate_buildings.py; the buildings export byte-identical).
- Tests: `test_main_world::test_village_is_ringed_by_forest`, `test_forest_thickens_toward_the_edge`,
  `test_player_cannot_leave_the_map` (32 physics rays from the plaza only hit the wall, inside the
  ground), `test_lake`, `test_distant_mountains`; `test_models::test_scenery_models`.
  Tour shots `05b_lake`, `05c_forest_border`, `05d_mountains`.

## Stage 13 — Gamepad support
GDD: §3 (camera), §8.4 B (player)
- [x] Every gameplay action also has a gamepad binding (SDL standard layout): left stick moves,
      A jumps, X interacts, LT/B sneak, Y toggles the camera, RB knocks, Back toggles debug.
- [x] The right stick turns the camera (new `look_*` actions), in both camera modes.
- [x] `InputDevice` autoload tracks the last device used (`device_changed`); HUD hints and prompts
      show gamepad button labels ("X", "LB"...) when it is the gamepad, key names otherwise.
- [x] Tests: bindings exist, labels follow the device, the right stick turns the camera.
Notes:
- **Bindings** (`project.godot`, device −1, SDL standard layout): left stick axes 0/1 on
  `move_*` (deadzone 0.25), A `jump`, X `interact`, LT (axis 4) and B `sneak`, Y `toggle_camera`,
  RB `make_noise`, Back `toggle_debug`; new `look_left/right/up/down` on right stick axes 2/3
  (deadzone 0.2). Start is already in Godot's built-in `ui_cancel` (releases the mouse).
  Analog movement needed no change: `simulate` already scales speed by the stick length.
- **Camera** (`camera_rig.gd`): `apply_look(yaw_deg, pitch_deg)` is shared by mouse and stick;
  `_process` feeds `apply_stick(Input.get_vector(look_*), delta)` × `stick_sensitivity`
  (150°/s); `stick_enabled` turns it off. The stick works whether or not the mouse is captured.
- **`InputDevice`** autoload (`src/autoload/input_device.gd`): `using_gamepad` from `_input`
  (joypad buttons; axes past 0.5; keys, mouse buttons, mouse motion > 2 px switch back),
  `device_changed(using_gamepad)` only on change; `notice_event()` / `set_using_gamepad()` for tests.
- **Labels** (`UiText.action_key_label`): Xbox names ("A", "X", "LB", "LT"...) from the action's
  first joypad event when `InputDevice.using_gamepad`, key names otherwise
  (`UiText.action_button_label` gives the gamepad label alone). Not translated, like key names.
  The HUD rebuilds hints and the prompt every frame, so it follows the device with no signal.
- Tests: `tests/test_input.gd`.


## Stage 14 — NPC character models
GDD: §5 (cast), §8.3, §8.6 step 1
- [x] `blender_scripts/generate_characters.py`: rigged, animated `villager_male.glb` and
      `villager_female.glb` (clips idle, walk, run, sleep, work, alert), recolourable material
      slots (skin, hair, shirt, pants, shoes, accent) and trade accessories (`acc_*`).
- [x] `NpcProfile` describes each NPC's look (body, colours, accessories); all 10 profiles filled.
- [x] `NpcAppearance` replaces the whitebox capsule and plays the clip matching the NPC's state;
      `CharacterAnimator` (shared with the Saci) crossfades and loops clips.
- [x] Tests: model bones/clips/slots/accessories; moving NPC walks, lying NPC sleeps.
Notes:
- **Generator** (`blender_scripts/generate_characters.py`, run by `make assets`): `Body(kind)`
  holds joint heights (female = male × 0.955, narrower shoulders, skirt instead of trousers,
  no thigh mesh); `build_villager_body` builds rigid low-poly parts (`loft` elliptical tubes,
  limbs, spheres) and binds each to one bone. Accessories are separate skinned meshes, one
  builder each in `ACCESSORY_BUILDERS`; male body: straw_hat, flannel_hat, guard_cap,
  capital_helmet, beard, leather_apron, vest; female: apron, headscarf, straw_hat. Clips are
  pose functions of t ∈ 0..1 (`VILLAGER_CLIP_SPECS`), sampled into keys; walk/run clip speeds
  match `Npc.walk_speed`/`run_speed` (`NpcAppearance.walk_clip_speed`/`run_clip_speed`).
- **`blender_scripts/rigging.py`** (not a generator): `build_armature`, `SkinnedBuilder`
  (`bind(bone)` weights every still-unweighted vertex: bmesh reuses freed vertex slots, so
  new vertices are *not* always last; an index-range bind left vertices on the exporter's
  `neutral_bone` and they spiked when animated), `add_clip` (one action + NLA track per clip,
  every bone keyed; poses are degrees in armature axes relative to rest, `root_offset` moves
  the hips). `common.export_glb(path, animations=True)` exports actions as glTF animations
  (static models now pass `export_animations=False`: byte-identical output).
- **Import settings** (`assets/models/characters/*.glb.import`, keep them when regenerating):
  `animation/import_rest_as_RESET=true` (the importer drops constant tracks; bones a clip does
  not move fall back to RESET instead of keeping the last clip's pose), `meshes/generate_lods`
  and `meshes/create_shadow_meshes` off (their vertex merging ignores bone weights and joins
  neighbouring rigid parts).
- Material slots `skin, hair, shirt, pants, shoes, accent` have near-white textures; Godot
  tints a per-NPC duplicate (`albedo_color`). Fixed materials: `eye_dark`, `straw`, `leather`,
  `metal`, `apron_white`.
- **`NpcProfile`**: `body`, `skin_color`, `hair_color`, `pants_color`, `shoes_color`,
  `accent_color`, `accessories`; `color` is the shirt. All 10 profiles filled.
- **`NpcAppearance`** (`src/npcs/npc_appearance.gd`, `Visual/Appearance` in `npc.tscn`, replaces
  the capsule): `apply(profile, npc)`, `update_clip()` each frame — lying/asleep → sleep;
  moving → walk/run (speed-scaled); WORK → work; ALERT/INVESTIGATE/CHASE → alert; else idle.
  **`CharacterAnimator`** (`src/world/character_animator.gd`): loops given clips, `play` crossfades,
  `restart` for one-shots, `find_player(model)`.
- `Npc.lie_down` now lays the body face up (rotation x = +90°, yaw + 180°: head still towards
  the spot's −Z) and slides it `LYING_CENTER_OFFSET` (0.85 m) so the middle of the body, not the
  feet, is on the spot. The two crosswise beds' spots got a yaw (bakery `bed_helper` 90°,
  tavern `bed` −90°) so those sleepers lie along their beds.
- Tests: `test_models::test_character_models`, `test_npc::test_npc_appearance_follows_profile`,
  clip checks in `test_game_scene_npcs_run_routines`. Tour shots `01b_villagers`,
  `01c_villager_clips`, `01d_villager_clips_close`, `01e_joaquim_working`, `02b_otto_sleeping`.


## Stage 15 — Saci model
GDD: §1, §2 pillar 1, §8.4 B
- [x] `saci.glb`: one-legged Saci with red cap, pipe and shorts, rigged, clips idle, hop,
      sneak_idle, sneak_hop, jump, fall, land, interact, carry_idle, carry_hop.
- [x] `saci.tscn` uses it; the carried item sits in his hands; first person hides every mesh.
- [x] `SaciAnimator` plays the clip matching the controller state and carry.
- [x] Tests: model bones/clips/slots; animator picks the right clip; first-person hiding.
Notes:
- **Model** (`generate_saci` in `blender_scripts/generate_characters.py`): 1.09 m to the top of the
  head (1.4 m with the cap), one leg under the middle of the body (bones `thigh`, `shin`, `foot`
  without side suffix), cap on bones `cap` + `cap_tip` (the tip sways in every clip). Fixed
  materials `saci_skin`, `saci_cap`, `saci_shorts`, `saci_pipe` (+ `eye_white`, `eye_dark`): the
  Saci is not tinted, so his slots have their own names instead of the villagers' `skin`/`cap`.
  Clips: idle, hop (12 frames = one 1.2 m hop), sneak_idle, sneak_hop (two 0.9 m hops a second),
  jump/land/interact (one-shot), fall, carry_idle, carry_hop. `characters.json` lists `looping`.
  `saci.glb.import` has the same three settings as the villagers (RESET, no LODs, no shadow meshes).
- **Scene** (`src/player/saci.tscn`): `Visual/Model` is the glb; `CarryAnchor` is under
  `Visual/Model/Armature/Skeleton3D/CarryBone` (BoneAttachment3D on `chest`, offset 0.27 m in
  front), so the item is held in both hands in the carry pose and follows the hop. Deviation
  from the stage plan: the anchor rides the chest, not `hand.R` (two-handed carry reads better
  and fits every item size).
- **`SaciAnimator`** (`src/player/saci_animator.gd`, `Animator` node): `choose_clip(state, speed,
  vertical_speed, carrying, landing)` (static, tested) and `update(delta)`: INTERACT → interact,
  JUMP → jump/fall by vertical speed, SNEAK → sneak_hop/sneak_idle, WALK → hop, IDLE → idle or
  `land` for `land_seconds` after touching down; carrying swaps idle/hop/sneak for the carry clips.
  Hop speed scale = ground speed / `hop_clip_speed` (2.4 m/s).
- `SaciController.get_body_meshes()` = every mesh under `Visual` except the carried item; first
  person hides those (shadows only), so the item stays visible in the hands.
- Foot contact: `_saci_leg` sets the hips' height from the leg angles (a bent leg is shorter
  by thigh·(1−cos) + shin·(1−cos)), so crouched poses keep the foot on the ground; hops pass
  `lift`. Never hand-tune `root_offset` in a grounded Saci pose.
  `test_models::test_saci_foot_stays_on_the_ground` checks the ankle in every clip.
- Known gap: footstep noise still fires every `footstep_distance` (0.9 m), not on each hop's
  landing.
- Tests: `test_models::test_character_models` (Saci included), `test_player::test_saci_animator_picks_clips`,
  `test_camera_rig_switches_modes` checks every body mesh. Tour shots `01f_saci`, `01g_saci_sneaking`.


## Stage 16 — Cartoony character pass
GDD: §1, §5 (cast), §8.3
- [x] Caricature proportions (about 3.5 heads: big head, short chunky body, mitten hands,
      boots), fewer vertices, smooth shading with plain-colour textures; NPCs and the Saci.
- [x] Four villager bodies: `male`, `male_stout`, `female`, `female_stout`.
- [x] Signature accessories for every NPC (worn only: tools such as the axe or the lantern are
      stealable items, so no one holds them); Saci with a floppy carapuça, big pipe and pipe smoke.
- [x] Tests: vertex budget, head proportion, all four bodies; tour screenshots regenerated.
Notes:
- **Generator** (`blender_scripts/generate_characters.py`): `KIND_SHAPE` holds each body kind's
  data (scale, widths, torso/lower rings, arm splay, limb/hand radii, nose); `Body` adds surface
  queries (`ring_at`, `front_y`, `back_y`, `head_front`) that the accessories use to sit on the
  clothes and face. New shape helpers: `ellipsoid` (with poles, `dome` = top half), `ribbon`
  (flat strip along a y-z polyline: aprons, towel, bandana), `strap` (one continuous square
  cord). Heads are 12×6 ellipsoids; hats sit above `head_center + 0.45 r` (brows at 0.38 r).
- **Every body carries all 26 accessories** (flat `ACCESSORIES` list), so any profile can wear any
  of them; profiles pick theirs. Looks: Bento wool_cap+beard+suspenders; Joaquim (stout)
  straw_hat+mustache+apron; Tiago guard_cap+whistle+baton_belt; Clara (female_stout)
  baker_hat+apron+hair_bun; Otto (stout) beard+leather_apron+goggles+gloves; Zulmira
  (female_stout) headscarf+shawl+beads+herb_pouch; Tadeu straw_hat+kerchief+suspenders; Bia
  hair_bow+braids+satchel+apron; Zé (stout) vest+mustache+bar_towel; capital guard
  capital_helmet+crossbelt+mustache. `acc_flannel_hat` became `acc_wool_cap`.
- New fixed materials `cloth_white`, `brass`, `beads_red`; character materials no longer use the
  plaster pattern. `rigging.SkinnedBuilder.to_object` now smooth-shades (edges above
  `SHARP_ANGLE` = 62° stay hard) and puts every UV on one texel (no UV-seam splits). Imported
  bodies are about 1050 vertices (Stage 14: 2540–2924).
- **Godot**: `NpcAppearance.BODY_SCENES` has the stout bodies; walk/run clips are quicker (18/14
  frames) with `walk_clip_speed` 1.55 and `run_clip_speed` 2.8 (stride of the 0.52 m legs).
  `Npc.LYING_BACK_HEIGHT` 0.2 (the big head is the deepest part), `LYING_CENTER_OFFSET` 0.8.
  `villager_*_stout.glb.import` copy the villagers' settings (RESET, no LODs, no shadow meshes).
- **Saci**: friendly face (round ears, no brows, pupils straight ahead, wide upturned smile),
  shorter body (hip 0.4, knee 0.23, ankle still 0.06), 0.19 m head radius, cap bones
  re-placed so the tip droops back. Shoulder to chest base is still 0.12 m, but the hands meet
  lower (the carried item sits about 0.53 m up, the test bound is now 0.45). `PipeSmoke`
  (GPUParticles3D on a `HeadBone` attachment at the pipe bowl) is hidden in first person
  (`SaciController.pipe_smoke`).
- Previewing without Godot: build the bodies in Blender and render with Cycles CPU (the module
  only runs `main()` as `__main__`, so another script can import it).
- Tests: `test_models::test_character_poly_budget` (body ≤ 1400, accessory ≤ 300 imported
  vertices), `test_character_head_proportion` (head ≥ 25% of the height), the four bodies in
  `test_character_models`; `test_player` checks the smoke hiding. Tour lineup spacing 0.95 m.


## Stage 17 — Opened doors let characters through
GDD: §4.1, §8.4 C, §8.5
- [x] Reproduce: an opened door still blocked the Saci (test first).
- [x] Fix the door swing so the Panel's collider and mesh follow the opening.
- [x] Tests: collider matches the swing, the Saci walks through an opened door (both swing
      directions, over the 5 cm threshold step), a closed door still blocks.
Notes:
- **Cause**: `InteractiveDoor` tweened a `Hinge` Node3D and the `Panel` (AnimatableBody3D) was
  its child. An AnimatableBody3D with `sync_to_physics` only takes its *own* transform changes
  and writes the physics state back to the node, so a rotating parent left both the collider
  and the mesh across the doorway.
- **Fix**: no more `Hinge` node. The Panel is a direct child of the door, and the tweened
  `angle_degrees` property sets `panel.transform` as a rotation around the hinge
  (x = -width/2). `InteractiveDoor.hinge` is gone; `panel` is still exposed.
- NPCs still ignore layer 4 and walk through doors (unchanged).
- Tests: `tests/test_doors.gd`.


## Stage 18 — Village props and fire torches
GDD: §2, §6.10, §6.11, §8.3
- [x] New low-poly props with collision: barrels, crates, hay bale, water trough, cart, sacks.
- [x] Place them around the village (tavern, farm, smithy, market) clear of roads, doors and routes.
- [x] Street lamps become fire torches (`torch_post` prop + runtime `Torch` node: flickering
      light and flame); tavern lamp posts become torch posts. No electricity in the village.
- [x] Tests: props in the models list, torches on at dusk/night, off by day.
Notes:
- **Props** (`generate_props.py`, static with box/cylinder colliders): `barrel`, `barrel_stack`,
  `crate`, `crate_stack`, `hay_bale`, `water_trough`, `cart`, `sack_pile`, `torch_post`. New
  materials `sack`, `water`. `torch_post`'s bowl top is `TORCH_FLAME_HEIGHT` = 2.3 m (mirrored
  in `build_main_world.gd`).
- **Placement**: `VILLAGE_PROPS` in `tools/build_main_world.gd` (`[name, position, yaw,
  optional y offset]`) → `MainWorld/VillageProps/<Name>_<n>`. Their `_col` bodies are layer 1,
  so they are in the navmesh. `test_village_props_clear_of_doors_and_spots` keeps each prop
  1.8 m from every door, building spot and route marker; the routine walkability test still passes.
- **Torches**: `src/world/torch.gd` (`class_name Torch`, group `torches`) builds an OmniLight3D
  (noise flicker), a GPUParticles3D flame and an emissive ember at runtime. `lit = dusk/night
  and not doused`; `douse()`/`relight()` and `doused_changed` are ready for Stage 19; `exposed`
  marks torches rain can reach (all of them for now). It turns off shadow casting on its parent's
  meshes (the post's bowl would shadow the ground under the flame).
- `MainWorld/StreetTorches/TorchPost<i>/Torch`: the six `TORCH_POSTS` plus the two
  `TAVERN_TORCHES` by the tavern door. The tavern model lost its baked lamp posts and the old
  `StreetLamps`/tavern `NightLight`s are gone; only the guard post lantern is still a `NightLight`.
- Tests: `test_main_world::test_street_torches`, `test_village_props_clear_of_doors_and_spots`,
  `test_day_night_lighting` (lantern only), `test_models` `STATIC_PROPS`.


## Stage 19 — Rare rain; doused torches relit by the guard
GDD: §5 (Tiago), §6.11, §8.4 A
- [x] `WeatherManager` autoload: small daily chance of a few hours of rain (seedable).
- [x] Rain visuals (particles, clouds, darker light) and a mild stealth bonus (noise masking,
      shorter NPC sight).
- [x] Rain douses the outdoor torches; they stay out until Tiago relights them at the end of
      the next afternoon (routine block `LIGHT_TORCHES`, `TorchRoute`).
- [x] GDD and strings updated; tests for weather, torches and the guard routine.
Notes:
- **`WeatherManager`** (`src/autoload/weather_manager.gd`, after `TimeManager`): rolls each
  day's shower at midnight (`rain_chance_per_day` 0.08, 2–5 h, start 00–22h; the first day
  never rains in the first game hour) and switches on `hour_changed`. `start_rain(hours)` /
  `stop_rain()` for debugging and tests, `set_seed()`. `random_weather = false` turns the
  rolls off: **`tests/run_tests.gd` does that** so random showers never change NPC senses
  mid-test.
- **Stealth**: `SoundSystem.masking_at` starts from `WeatherManager.get_noise_masking()` (0.15
  while raining; the strongest masking wins, as with emitters); `NpcPerception.get_view_distance`
  multiplies by `get_view_factor()` (0.8).
- **Visuals**: `MainWorld/RainEffect` (`src/world/rain_effect.gd`): GPUParticles3D streaks
  that follow the camera, plus a follow-camera heightfield collider so drops stop on roofs and
  the ground. `DayNightCycle.rain_amount` eases over `RAIN_FADE_SECONDS` (6 real s) and dims
  the sun/moon (×0.3) and ambient (×0.75), greys the ambient, thickens the fog (0.025) and drives
  the sky shader's new `rain` uniform and `cloud_coverage` (→ 1). No rain sound yet (no audio
  assets in the project).
- **Torches**: an exposed `Torch` douses itself when `weather_changed` says RAIN (by day too,
  and at `_ready` if it is already raining). `WorldState.get_doused_torches()` /
  `needs_torch_relight()` (doused torches and not raining).
- **Guard**: `RoutineBlock.Action.LIGHT_TORCHES` (8) and `Condition.TORCHES_DOUSED` (2), both
  added at the end of their enums because routines store integers. Tiago's routine has a 17:00
  block → `TorchRoute` (fallback: PATROL `VillagePatrolRoute`, as before). The condition is
  only checked when the block starts (or on a replan after an interruption), so rain that stops
  after 17:00 waits for the next day. `NPCBrain`: on the torch route it starts at the first point
  with a doused torch in `torch_reach` (3 m), relights it on arrival (never in the rain), waits
  `light_torch_minutes` (3) and walks to the next doused one; when none are left it replans
  (→ patrol).
- `TorchRoute` (`RouteMarkers/TorchRoute/TorchPoint<i>`, generated): one point
  `TORCH_ROUTE_OFFSET` (1.2 m) from each torch, towards the plaza, sorted west → east.
- HUD: the clock shows "· Chuva" while it rains (`HUD_CLOCK_WEATHER`, `WEATHER_RAIN`).
- Tests: `tests/test_weather.gd` (rolls, clock, dousing, stealth, routine decision, Tiago relighting
  every torch in the game scene), `test_ui` clock text.


## Stage 20 — Noise ring shows pursuit
GDD: §4.1, §8.4 D
- [x] `NPCBrain.Pursuit` (NONE / SEARCHING / CHASING) and `get_pursuit()`.
- [x] HUD noise ring: amber dot and outer ring while someone searches for the Saci, pulsing red
      while someone chases it; unchanged otherwise.
- [x] Tests: ring colours, brain pursuit through chase → lost sight → routine.
Notes:
- SEARCHING = the INVESTIGATE that `_update_chase` starts after `lose_sight_seconds`
  (`_searching_for_player`). A noise heard while searching keeps it SEARCHING; any other
  investigate (guard alert, plain noise) or `resume_routine()` clears it.
- `Hud.get_pursuit()` takes the strongest value over `Npc.GROUP` each `refresh()` and sets
  `NoiseRing.pursuit`; colours are `NoiseRing.searching_color` / `chasing_color`
  (`chase_pulse_rate` 2 Hz). No text, so no new strings.
- Tests: `test_ui::test_hud_shows_world_state`, `test_npc::test_game_scene_npcs_run_routines`.


## Stage 21 — Forest slows pursuers; at night they stay out
GDD: §3, §4, §5
- [x] `VillageClearing` node (meadow polygon) with `is_in_forest`, `forest_depth`, `edge_point_towards`.
- [x] NPCs move slower in the forest (run ×0.6, walk ×0.8).
- [x] At night villagers stop chases/investigations at the forest edge; guards go in only a few metres
      (`NpcProfile.night_forest_reach`).
- [x] GDD note and tests.
Notes:
- **`VillageClearing`** (`src/world/village_clearing.gd`, group `village_clearing`,
  `VillageClearing.find(node)`): `MainWorld/VillageClearing`, its `polygon` is the builder's
  `VILLAGE_CLEARING`. Everything outside it is forest (the forest-edge band and Zulmira's herb
  marker too). `forest_depth` > 0 in the forest; `edge_point_towards` = closest outline point,
  `EDGE_INSET` (1 m) on the meadow side. Without a clearing (bare test scenes) nothing is forest.
- **Speed**: (removed in Stage 26, replaced by stamina) `Npc.get_move_speed()` × `forest_run_factor`
  0.6 / `forest_walk_factor` 0.8 while `Npc.is_in_forest()`.
- **Night** (`TimeManager.is_night()`, NIGHT phase only): `NPCBrain.forest_forbids(point)` =
  `forest_depth(point) > profile.night_forest_reach` (0 villagers, 8 m Tiago and the capital
  guard). A chase whose target is forbidden becomes an INVESTIGATE at the edge point (pursuit
  SEARCHING, `investigate_minutes` looking at the trees, then the routine). `investigate()` clamps
  any forbidden point to the edge (noises, guard alerts). Seeing the Saci in forbidden forest
  only turns the NPC to face it (no chase, no `player_spotted`). Routine moves are not clamped.
- `make world` rewrites every wrapper/scene `unique_id` (churn only).
- Tests: `tests/test_forest_escape.gd`.


## Stage 22 — Stealable item set + subtle glint
GDD: §2, §4.3, §5
- [x] One item per villager: add smith_hammer (Otto), herb_basket (Zulmira), egg_basket (Tadeu),
      cachaca_jug (Zé), errand_basket (Bia) — models, ItemData, strings, spots.
- [x] Missing hammer: anvil silent, no forging.
- [x] `ItemGlint`: small sparkle every few seconds, only when the Saci is within ~7 m.
- [x] GDD item table; tests.
Notes:
- **Models** (`generate_props.py`, no collision): `smith_hammer`, `herb_basket`, `egg_basket`,
  `cachaca_jug`, `errand_basket` (shared `_basket` helper). Only `generate_props.py` was run; the
  old props came out byte-identical.
- **Items** (`assets/data/items/*.tres`, `ITEM_*` + `MSG_MISSING_*` keys) are placed in
  `scenes/game.tscn` under `Items` on existing spots, with offsets onto table/bench tops:
  hammer `smithy_spot_workbench`, herbs `healer_house_spot_herb_shelf` (on the table), eggs
  `farm_spot_sacks` (on the table), jug `tavern_spot_bar` (counter), errand basket
  `bakery_spot_work_table`. `ItemData.load_by_id(id)`.
- **Noticing**: `NPCBrain.notice_owned_missing_at(marker)` runs on arrival at a routine
  destination: an owner notices its missing items whose anchor (`ItemSpawner.anchor_marker_of`,
  group `item_spawners`) is in the same building (`NPCBrain.building_of`: text before `_spot_`).
  `notice_missing` sends `item_missing_noticed` once per item until `item_replaced`. The scenario
  now expects Bento to notice the empty axe rack at 05:30 on day 2.
- **Hammer**: `ContinuousNoiseEmitter.required_item_id` (AnvilNoise = `smith_hammer`) keeps it
  inactive while missing. `ReplacementForge.tool_item_id`: without it only the hammer itself is
  forged, at `improvised_factor` 0.5; Otto orders it when anyone notices it missing.
- **Glint** (`src/world/item_glint.gd`, child `Glint` of every StealableItem, fitted above the
  model's AABB): three additive billboard quads (star), `flash_at` = half-sine for
  `flash_seconds` 0.45 every `period` 3 s (random phase), shown only while the Saci is within
  `glint_distance` 7 m. Not checked in a windowed run yet.
- Tests: `tests/test_items.gd`, `test_models` stealable list, `test_scenario` notice.


## Stage 23 — Firewood seen at the lumberjack's house; visible woodcutting
GDD: §4.2, §5 (Bento), §6.2, §6.3
- [x] Remove the firewood_depot building; firewood piles stand at the lumberjack's house.
- [x] HUD and event feed no longer show the firewood level (debug overlay keeps it).
- [x] Bento cuts the next standing edge tree at the forest entrance (work clip, chop noise).
- [x] GDD and tests.
Notes:
- **Depot gone**: `build_firewood_depot` and its glb/textures/wrapper are deleted; 9 buildings now.
  `FirewoodDepot` (class kept, still `game.tscn/FirewoodDepot`) uses markers
  `LumberjackWoodpile0..2`.
- **Woodpile**: new static prop `woodpile_shelter` (`generate_props.py`: deck on sleeper logs,
  `WOODPILE_DECK_HEIGHT` 0.32, four posts, lean-to thatch roof; collision = deck + posts).
  `tools/build_main_world.gd::_build_woodpile` → `MainWorld/LumberjackWoodpile` at
  `WOODPILE_POSITION` (-20.15, 0, -12.3), against the house's east wall (no window there), with
  `Shelter` and the three pile markers on the deck (yaw 90, logs along the wall). The deck is in
  the navmesh bake, so NPCs go round it. Bento's 16:00 check is `LumberjackWoodpileCheck`
  (world marker east of it).
- **UI**: HUD firewood label/bar, `UiText.firewood_state_name`, the event-feed firewood lines and
  keys `HUD_FIREWOOD`, `FIREWOOD_*`, `MSG_FIREWOOD_*` are removed. The debug overlay keeps the number.
- **Woodcutting**: on a CUT_WOOD block `NPCBrain` targets `ForestEdge.get_next_standing_slot()`
  (`ForestEdge.GROUP`; `_cut_target` overrides the marker, `ForestCutMarker` is the fallback),
  faces it on arrival and plays the work clip. Every `chop_minutes` (3) of cutting it emits
  `&"axe_chop"` (14 m, 0.45): not suspicious to awake NPCs, but it can wake a light sleeper in
  range. The block's required item is hidden on its rack while he works
  (`ItemSpawner.set_held_by_owner` → `StealableItem.held_by_owner`: invisible, not monitorable) and
  put back in `_finish_block()` (also when an interruption replans). Trees still fall when the
  block ends (economy on `wood_cut`). He has no axe model in hand.
- Tests: `tests/test_woodcutting.gd`; depot/HUD/feed/marker updates in `test_ui`, `test_data`,
  `test_models`, `test_main_world`, `test_economy_security`.


## Stage 24 — Ambient, chatter and snoring audio
GDD: §3, §4.1
- [x] `tools/generate_audio.py` + `make audio`: synthesized forest, village, animal, babble, snore
      and axe sounds in `assets/audio/`.
- [x] `AmbientAudio`: forest ↔ village crossfade by forest depth, day/night variants, animal one-shots.
- [x] `NpcVoice`: chatter when idle near another awake NPC, snoring while asleep.
- [x] Tests.
Notes:
- **Generator** (`tools/generate_audio.py`, stdlib only, seeded, ~4 s): 22.05 kHz mono 16-bit.
  Building blocks: RBJ `biquad`, harmonic `tone` with glides, envelopes; formant-vowel
  `babble`; loops wrap their events round the end (`mix(..., wrap=True)`) and crossfade their
  noise beds (`seamless_bed`), and carry a WAV `smpl` loop chunk, so Godot's default import
  (`edit/loop_mode=0`, detect) loops them. Committed with their `.import` files (~4.4 MB).
- **Buses**: `default_bus_layout.tres` adds `Ambient` and `Voices` (→ Master).
- **`AmbientAudio`** (`src/systems/ambient_audio.gd`) lives in `game.tscn` at `Sound/AmbientAudio`
  (not in the world builder, which keeps `make world` out of this stage). Four always-playing loops
  weighted by `target_weights(depth, hour, raining)`: forest = smoothstep(`forest_fade` -14..16 m of
  `VillageClearing.forest_depth`), village = 1 − smoothstep(`village_fade` -6..24 m), night crossfade
  18–19 h / 5–6 h (`night_amount`), rain leaves `rain_bird_share` 0.3 of the day birds. The weights
  ease at `follow_speed`. The listener is the Saci (or the camera). Animal calls (`AudioStreamPlayer3D`, 10–25 m
  away, 4–8 m up) every 5–14 s when the forest weight is above 0.3: owl at night, a monkey roar sometimes deep in
  the forest, birds otherwise.
- **`NpcVoice`** (`src/npcs/npc_voice.gd`, an `AudioStreamPlayer3D` that `Npc._ready` creates as `Voice`;
  `Npc.voice`): `mode_for(state, asleep, has_neighbour)` → SNORE (asleep, volume from
  `sleep_depth`), CHAT (IDLE/WORK/WALK_TO/SEARCH_ITEM with another calm awake NPC within 4 m;
  babble every 3–8 s; `female*` bodies use the high voices; per-NPC pitch) or SILENT. Its child
  `Effects` plays `axe_chop` when the brain emits a chop. None of these sounds go through `noise_emitted`.
- Headless tests run on the dummy audio driver. Not listened to in a windowed run yet.
- Tests: `tests/test_audio.gd`.


## Stage 25 — Thinner deep forest
GDD: §3
- [x] Lower the thicket density (spacing, bushes); the map border stays closed.
- [x] Rebuild the world; tests and tour screenshots.
Notes:
- `tools/build_main_world.gd`: `THICKET_SPACING` (3.2, 1.2) → (3.4, 2.2), `THICKET_OUTSIDE_SPACING`
  1.5 → 2.4, new `THICKET_BUSH_CHANCE` 0.4 (was a literal 0.6). `main_world_thicket.scn` went from
  1.58 to 1.07 MB. The border is still closed by the `WorldBoundary` wall and the tour's "border"
  check passes. The existing thicket test thresholds (wall gap < 1.6 m, > 500 trunks, wall twice
  as dense as the forest) still hold, so they are unchanged.
- The tour (`make tour`) got two shots: `01h_woodpile` (day view of the shelter and piles) and
  `01i_item_glint` (a twinkle held at its peak over the smithy hammer). It saves screenshots only to a
  folder that exists, and `TOUR_OUT` outside the project did not get files in this environment.
- The smithy hammer moved onto the inner half of the workbench (offset z -0.65 → -0.5): the bench
  pokes through the smithy wall.


## Stage 26 — NPC stamina; guards search at random
GDD: §4.4
- [x] Remove the forest slowdown; NPCs run on stamina and walk while winded until it refills.
- [x] Guards (`NpcProfile.is_guard`) get more stamina (`NpcProfile.stamina_seconds`).
- [x] After losing the Saci (pursuit SEARCHING): villagers look briefly and resume the routine;
      guards walk between random points around where it was lost, then give up.
- [x] GDD note and tests.
Notes:
- **Stamina** (`src/npcs/npc.gd`): `stamina` (real seconds, full = `profile.stamina_seconds`: 5 for
  villagers, 12 for Tiago and the capital guard) drains while `moving and is_sprinting()` and refills
  at `stamina_recovery_rate` 0.5/s otherwise. Empty → `winded`, which clears only on a full bar.
  `is_sprinting()` = `running and not winded`; `get_move_speed()` = run (3.8) if sprinting, else walk
  (2.2), anywhere. Routines never run, so only chases use stamina. `NpcAppearance` plays run/walk by
  `is_sprinting()`. `is_in_forest()` stays (unused by speed now).
- **Search** (`src/npcs/npc_brain.gd`): `start_player_search(point)` (used by both chase-ending
  branches of `_update_chase`) = an INVESTIGATE with `_searching_for_player`, `_search_center` and
  `_search_minutes`. Villagers: `resume_routine()` `player_search_minutes` (8) after arriving.
  Guards: every `guard_search_pause_minutes` (3) after arriving, `pick_search_point()` (uniform in a
  `guard_search_radius` 10 m disc, `floor_point`-snapped, night forest clamped to the edge by
  `_walk_to_investigate`), walked not run; after `guard_search_minutes` (45) total, the routine. A
  noise while searching moves the search there (timer kept). Plain noise/guard-alert investigations
  still use `investigate_minutes`.
- Tests: `tests/test_npc_stamina.gd`; `test_forest_escape.gd` lost its slowdown test.


## Stage 27 — Narrower thicket
GDD: §3
- [x] Halve the dense band inside the map border; the border stays closed.
- [x] Keep the walkable forest as dense over its larger area; the cave mouth stays hidden.
- [x] Rebuild the world; tests and tour.
Notes:
- `tools/build_main_world.gd`: `THICKET_INSIDE` 18 → 9 m (the 3.4 → 2.2 m trunk gradient now spans
  the last 9 m; the walkable forest, undergrowth and navmesh bake area grow by 9 m on each side).
  `FOREST_TREE_COUNT` 430 → 560 and `UNDERGROWTH_COUNT` 440 → 570 keep the density (~0.019 trees/m²).
  `main_world_thicket.scn` 1.07 → 0.97 MB; the navmesh grew (more forest to walk).
- With the new scatter only 5 trees stood near the cave mouth (test wants ≥ 8): the first
  `CAVE_COVER_TREES` (12) forest trees are now placed within `CAVE_COVER_RADIUS` (14 m) of the cave
  clearing, so the cave stays hidden regardless of the seed.
- Thicket test thresholds unchanged and passing; the tour's border check passes (the Saci stops
  ~8 m before the wall).


## Stage 28 — Out-of-breath pause
GDD: §4.4
- [x] When its stamina runs out, an NPC stops and bends forward, head down, twice (`tired` clip),
      then follows at walk speed.
- [x] Regenerate the villager models; tests.
Notes:
- **Clip** (`blender_scripts/generate_characters.py`): `tired_pose` bends by
  `b = 0.5 − 0.5·cos(4πt)` (two bows, upright at both ends): spine −35°, chest −10°, head −25°,
  hands towards the knees, knees give a little, body sinks 3 cm. 48 frames (2.04 s imported),
  keyed with `loop=False` (`VILLAGER_ONE_SHOT`); `tired` is in `VILLAGER_CLIPS` but not in
  `NpcAppearance.CLIPS` (the looping list), so it plays once.
- **Pause** (`src/npcs/npc.gd`): the step that empties the bar (`winded` becomes true) sets
  `_catching_breath = catch_breath_seconds` (2 s); `is_catching_breath()`. While it lasts the NPC
  keeps its path and target and turns towards it, but has no horizontal speed and the stuck timer
  is paused. `stop()` clears it. Stamina refills during the pause (winded → not sprinting).
- `NpcAppearance.update_clip()` restarts `tired` when the pause begins (checked before speed).
- Tests: `test_npc_stamina.gd::test_out_of_breath_pause`; `test_models.gd` checks the clip via
  `characters.json`.


## Stage 29 — The Saci's whistle
GDD: §4.1, §8.4 C
- [x] `make audio` synthesizes `saci_whistle_*` (breathy, gliding, vibrato); `Effects` bus.
- [x] The Saci's noise action is its whistle: knock → whistle (input `whistle`, source `&"whistle"`),
      the whistle plays on the Saci; listeners, guard post and Zulmira's signs use the new type.
- [x] HUD hint, GDD and tests.
Notes:
- **Sounds** (`tools/generate_audio.py`, `lip_whistle` + `saci_whistle(kind)`): an almost pure tone
  (tiny 2nd/3rd harmonics, 4.8–6.2 Hz wobble) under a band-passed breath that follows its pitch
  (~12 dB below the tone) and a faint airy hiss. `saci_whistle_0` one long fall 2.5 → 1.5 kHz (1.5 s),
  `_1` a quick rise then a long fall (1.4 s), `_2` two short calls and a falling one (1.3 s).
  Seeds 601–603; the other files are unchanged by the rerun.
- **Bus**: `Effects` (→ Master) in `default_bus_layout.tres`, for the Saci's sounds (and stones next).
- **Saci** (`src/player/saci_controller.gd`): `make_noise()`/`knock_*` → `whistle()` /
  `whistle_noise_radius` 10, `whistle_noise_intensity` 0.8, `whistle_cooldown` 1.6 s (≈ one whistle),
  `whistle_duration` 0.3 s lock; source type `SaciController.WHISTLE_NOISE` = `&"whistle"`. `_ready`
  creates `WhistleVoice` (`AudioStreamPlayer3D`, 0.9 m up, Effects bus, unit 8 m, max 40 m), which plays
  a random variant at pitch 0.95–1.05. Input action renamed `make_noise` → `whistle` (same Q / RB).
- `&"knock"` is gone everywhere: `NpcPerception.suspicious_sounds`, `GuardHearingZone.alert_source_types`,
  `FolkSignWatcher.MISCHIEF_WAKE_CAUSES`, `EventFeed.SACI_NOISES` use `&"whistle"`. `HUD_HINTS`:
  "[Q] Assobiar". Not listened to in a windowed run yet.
- Tests: `test_audio` (whistle files, Effects bus), `test_sound_sleep` (the whistle plays), renames in
  `test_ui`, `test_input`, `test_smoke`, `test_npc`, `test_scenario`, `test_economy_security`.


## Stage 30 — Stone throw distraction
GDD: §4.5, §8.4
- [x] Input `throw_stone`: hold to aim (dotted arc + landing ring along the camera), release to throw;
      unlimited stones with a cooldown; the carry slot is not used.
- [x] The stone lands with a clack (`stone_hit_*`) and emits `&"stone_impact"` where it falls.
- [x] Awake NPCs who hear it walk there at once, look around, and return to the routine if they did
      not see the Saci.
- [x] HUD hint, GDD and tests.
Notes:
- **Input** `throw_stone`: R, gamepad right trigger (axis 5, label "RT"). `SaciController._physics_process`
  feeds `StoneThrower.update_input(held)` each frame (press → `begin_aim`, release → `release`).
- **`StoneThrower`** (`src/player/stone_thrower.gd`, created by `SaciController._ready`, `saci.stone_thrower`):
  direction = camera yaw (`CameraRig.yaw`), elevation from the camera pitch (`elevation_for`: third
  person maps pitch -70..-20 linearly to a flat-ground landing distance `distance_range` 4..15 m and
  solves the low-arc elevation for it (`elevation_for_distance`; the old pitch → 8..45° mapping
  saturated: half the camera travel moved the ring ~2 m); first person = pitch + 12°, clamped -10..45°), `throw_speed`
  12 m/s (≈ 15 m at 45°), launch 0.9 m up and 0.25 m ahead. `predict_path` (static, 0.04 s steps, 3 s)
  + `find_landing` (ray per segment, layer 1) → `aim_point`. Visuals are top-level children: `AimDots`
  (MultiMesh, every other path point, max 40) and `AimRing` (torus, flat on the hit normal), unshaded
  warm yellow. `cooldown` 3 s; `throw_now()` spawns the stone as a sibling of the Saci and turns the body
  (`SaciController.face_direction`). No Blender stone prop: the stone is a squashed `SphereMesh` built in code.
- **`ThrownStone`** (`src/player/thrown_stone.gd`, `RigidBody3D`): layer 0, mask 1 (NPCs/Saci don't stop
  it), radius 6 cm, no damping (so it lands on the ring; with the default damping it fell ~1 m short),
  contact monitor; first `body_entered` → `land()`: `noise_emitted(point, 14, 0.7, &"stone_impact")` +
  `HitSound` (Effects bus, `stone_hit_0/1.wav`, pitch 0.9–1.1). Freed after 6 s.
- **Audio**: `generate_audio.py` `clack` + `stone_hit` (impact, smaller bounce, gritty roll), seeds 701–702.
- **NPCs**: `&"stone_impact"` added to `NpcPerception.suspicious_sounds`. `NPCBrain.distraction_sounds`
  (`[&"stone_impact"]`): `_on_noise_heard` calls `investigate(origin)` straight away (no ALERT pause),
  except while searching for the Saci (then it moves the search as any noise). Then the usual
  `investigate_minutes` (20) and `resume_routine()`; night forest limit as usual. Not in
  `GuardHearingZone`. Sleepers react through `SleepComponent` like to any noise.
- **Saci**: `State.THROW` (appended) for `throw_duration` 0.4 s after a throw (movement not locked);
  new one-shot `throw` clip (10 frames, overarm with the right hand) in `generate_characters.py`;
  `SaciAnimator` restarts it on entering THROW. Villager glbs were rebuilt byte-identical.
- **HUD**: `HUD_HINTS` now has four keys: "[Q] Assobiar   [R] Jogar pedra   [Ctrl] Andar furtivo   [V] Trocar
  câmera". The noise ring already ignores noises far from the Saci, so impacts don't show on it.
- Windowed check (screenshots): arc and ring were too faint, so the dots went to 0.07 m radius and the ring to 0.42–0.6 m. Throw feel not play-tested yet.
- Tests: `tests/test_stone_throw.gd`; `test_input` (`throw_stone`, "RT").


## Stage 31 — Hide items anywhere; guards return them
GDD: §4.3
- [x] Input `drop_item`: the Saci drops the carried item where it stands (hidden, not stashed); it can
      take it again without repeating the theft effects.
- [x] Guards who see a dropped item carry it to its owner, who gets it back at its place; the owner
      takes back his own item when he sees it.
- [x] Owners hold their tools in hand (hand attachment); event feed line; GDD and tests.
Notes:
- **Drop**: input `drop_item` G / d-pad down (`UiText` now labels the d-pad "↑↓←→").
  `SaciController.drop_item()` → `CarryComponent.drop()` (`item_dropped` signal) and
  `ItemSpawner.spawn_dropped(item, point, yaw)`, `drop_distance` 0.5 m ahead of the body, snapped to
  layer 1 below; short INTERACT lock. `StealableItem.dropped`, `claimed_by` (one fetcher at a time,
  `is_free_for`), group `StealableItem.ITEM_GROUP` (`&"stealable_items"`, added in `_ready`;
  `Interactable` already owns `GROUP`). The item stays in `WorldState.missing_items`, not `stolen_items`.
- `CarryComponent.pick_up` emits `item_stolen` only when the item is not already missing, so taking a
  hidden item again doesn't repeat security / rumour / folk-sign effects.
- **Return path**: `WorldState.return_item(id, by, owner)` → `EventBus.item_returned(id, by, owner)`
  (not `item_replaced`, whose feed line credits Otto). Listeners: `ItemSpawner` (frees hidden copies,
  respawns at the anchor; it does the same on `item_replaced`, so a forged replacement never leaves two
  copies), `ContinuousNoiseEmitter` (refresh), `ReplacementForge` (drops a pending order), `EventFeed`
  (`MSG_ITEM_RETURNED` "%s achou e devolveu a %s: %s." / `MSG_ITEM_FOUND` "%s achou de volta: %s.").
- **Seeing items**: `NpcPerception.item_spotted(stealable)`, scanned every `item_scan_seconds` 0.25 s while
  enabled: dropped items in the vision cone with line of sight within `item_view_distance_day` 6 m /
  `_night` 3 m (twilight: the mean), filtered by `item_filter` = `NPCBrain.cares_about` (guards: all;
  villagers: own items; not one claimed by another NPC).
- **`NPCBrain.State.RETURN_ITEM`** (appended; not a routine state, pursuit NONE): `fetch_item()` walks to
  it; on arrival the item is taken (`get_carried_item()`, model in the right hand) and, for its owner,
  handed over at once; a guard walks to the owner (`find_npc`), re-aiming every
  `return_retarget_seconds` 1 s, and hands it over within `hand_over_distance` 1.8 m (asleep or not),
  then `resume_routine()`. Noises and guard alerts are ignored meanwhile; seeing the Saci → `chase()`
  drops it on the ground (`_drop_carried`). If the Saci took it first, the fetcher resumes its routine.
  `return_timeout_minutes` 120 counts a stuck return as delivered (or abandons the fetch).
- **Hands**: `NpcAppearance.hold_model(scene, hand, offset)` / `hold_item(item)` / `release_hand()` /
  `is_holding()` (a `BoneAttachment3D` `Held_hand_R` on `hand.R` / `hand.L`). Bento now holds the axe
  while cutting (`_take_item` / `_finish_block`). Orientation in the hand not checked in a window yet.
- **HUD**: carry label adds "   [G] Largar aqui" while carrying (`HUD_DROP_HINT`).
- Tests: `tests/test_hidden_items.gd`; `test_ui` carry label, `test_input` (`drop_item`, "↓").


## Stage 32 — Joselino the fisherman
GDD: §4.3, §5, §6.12
- [x] Tent near the village, fishing rod (stealable) and bucket props, `fish` and `irritated` clips.
- [x] Joselino: day or night variant routine rolled each day; fishes at the lake with rod and bucket.
- [x] Without his rod he wanders the village irritated (grumbling) until it is returned; Otto never
      forges a rod.
- [x] Strings, GDD and tests.
Notes:
- **Tent** (`generate_buildings.py::build_fisher_tent`, 10 buildings now): A-frame canvas (the `_roof`,
  double-sided, open north front), poles/flaps/guy ropes (walls), ground sheet, bedroll, gear crate, fire
  ring and a two-post rod rack (floor). Interior set by hand (InteriorZone hides the canvas around the
  Saci). Spots `bed` (yaw 180: head at the back), `rack`, `idle`, `bucket`, `fire`. `LAYOUT` puts it at
  (-17.5, 0, 26), yaw 90 (front west, towards the lake). `_bake_navigation` keeps `fisher_tent_roof_col`
  in the bake like the cave's, so NPCs walk round the canvas; the bed is off the navmesh (lie_down
  teleports, get_up snaps out). New materials `canvas`, `bamboo`, `fishing_line`, `fish` (common.py).
- **Props** (`generate_props.py`): `fishing_rod` (stealable; 2.2 m along +X, grip at x -0.87,
  `ROD_LENGTH`) and `fish_bucket` (no collision). Item `assets/data/items/fishing_rod.tres` (relevance 3,
  `replaceable = false`), `game.tscn/Items/FishingRod` on `fisher_tent_spot_rack` (lies along world X,
  across the rack posts).
- **Shore markers**: `FISHING_SPOTS` in `build_main_world.gd` → `LakeFishingSpot` (-27.5, 0, 18) yaw 180
  and `LakeFishingSpot2` (-21.5, 0, 23.2) yaw 90; their -Z looks over the water.
- **Clips** (`generate_characters.py`): `fish` (96 frames, loop: both hands on the rod, a tug at t
  0.7–0.85) and `irritated` (48 frames, one-shot: head shake, raised fist, hand on hip). Other glbs
  byte-identical.
- **Data**: `joselino.tres` (home `fisher_tent`, light sleeper 4 h, straw hat/beard/satchel),
  `joselino_routine.tres` (day: fish 4–11 spot 1, fire 11, plaza 13, fish 15 spot 2, tavern 18:30,
  sleep 21) and `joselino_night_routine.tres` (fire 3, sleep 7–15, plaza 15, tent 17, fish 19 spot 2
  and 23 spot 1). `src/npcs/villagers/joselino.tscn` (+ `FisherGear`), `game.tscn/NPCs/Joselino`.
  Strings `NPC_JOSELINO`, `ROLE_FISHER`, `ITEM_FISHING_ROD`, `MSG_MISSING_FISHING_ROD`.
- **Agendas**: `NpcProfile.night_routine` + `night_routine_chance` (0.4), `get_routines()`.
  `NPCBrain.get_routine()` → `uses_night_routine(day)`: an RNG seeded by `"<id>:<day>"`, so a day
  always rolls the same; `forced_night_routine` (-1 roll, 0 day, 1 night) for tests. The switch happens
  at midnight through the usual `_routine_changed` replan (he may get up at 0:00 to fish).
- **Fishing**: `RoutineBlock.Action.FISH` (appended = 9; a WORK action). `NPCBrain.TOOL_ACTIONS`
  (CUT_WOOD, FISH) take the block's item on the way (`_uses_tool`); on arrival `is_fishing()` faces the
  marker's -Z and retries `_take_item` (a rod just respawned by a return lands a frame later).
  `NpcAppearance` plays `fish` for it. Grips: `work_offsets` / `carry_offsets` per item id
  (`grip_transform`), switched each `update_clip` (`_update_grips`): the rod points ~25° up over the water
  while fishing and upright like a pole while carried — tuned from bone positions in the clips; the
  axe keeps the identity grip. `get_held_visual()`.
- **Bucket** (`src/npcs/fisher_gear.gd`, `FisherGear`, child of Joselino; set up on the Npc's `ready`):
  `Place.SHORE` (top-level `Bucket` 0.55 m right of his feet) while fishing, `TENT` (at
  `fisher_tent_spot_bucket`) while sleeping/idle at a `fisher_tent_*` marker, else `HAND` (left hand).
- **Lost rod**: `RoutineDecision.Reason.ITEM_MISSING_WANDER` when the missing required item is not
  `replaceable` (`is_wander_search()`); no smithy, so no `replacement_requested` and Otto never forges
  it. `NPCBrain._start_wander_search()`: SEARCH_ITEM with `_wandering` (`is_wandering()`), notices the
  item, walks to random points within `wander_radius` 22 m of `PlazaMarker` (not in the forest), pauses
  `wander_pause_minutes` 4 at each and emits `search_paused` → `NpcAppearance.play_irritated()`.
  `NpcVoice.Mode.GRUMBLE` (low babble, -4 dB, every 2–5 s, even alone). Ends on `item_returned` /
  `item_replaced` of that item (`_on_item_back` → `resume_routine`) or when the block ends. He takes it
  back himself if he spots it (Stage 31 owner recovery).
- Windowed check (screenshots): tent by the lake, rod over the water while fishing, rod upright and bucket in hand while walking, irritated pose all look right.
- Tests: `tests/test_fisherman.gd`; lists in `test_data` (routines of both agendas, fishing markers),
  `test_models`, `test_main_world` (both agendas walkable), `test_items`, `test_npc`, `test_scenario`.

## Stage 33 — Main menu
GDD: §1, §2, §8.2 `src/ui/`
- [x] Start screen as the main scene: title, Novo Jogo, História, Sair.
- [x] História: the Saci legend (who he is, origin, pranks) and the game's premise, in pt-BR.
- [x] New game resets the singletons before loading `game.tscn`.
- [x] Strings and tests.
Notes:
- `src/ui/main_menu.tscn` (root `Control` + `MainMenu`, `src/ui/main_menu.gd`) is now
  `run/main_scene`; tests and the visual tour still load `scenes/game.tscn` directly. Controls are
  built in code (`_build`), labels reuse `Hud.style_label`.
- Backdrop: dusk gradient plus a `SubViewportContainer` (own 3D world) with `saci.glb` playing
  `idle` through `CharacterAnimator` + `SaciAnimator.LOOPING`, swinging gently on `SaciPivot`.
- Story panel: `STORY_KEYS` in reading order (`STORY_*_HEADING` + paragraphs), one autowrapped
  label each in a `ScrollContainer`; Voltar or `menu_back` (Esc / gamepad B) closes it; the right stick
  (`look_up`/`look_down`) scrolls. Focus goes to the first button of each view (keyboard/gamepad).
  Text written from web sources on the legend (Yaci-Yaterê, carapuça, redemoinho, peneira e
  garrafa, crinas trançadas, Dia do Saci 31/10) — paraphrased, not quoted.
- `MainMenu.reset_world()` (static): `TimeManager` / `WorldState` / `WeatherManager.reset()` —
  the clock ticks while the menu is open. `start_new_game()` then `change_scene_to_file`.
  There is no pause menu or way back to the menu from the game yet.
- Strings: `MENU_SUBTITLE`, `MENU_NEW_GAME`, `MENU_STORY`, `MENU_QUIT`, `MENU_BACK`,
  `STORY_TITLE`, `STORY_*`.
- Windowed check (1280×720 screenshots): menu and story panel look right.
- Gamepad: Godot's default `ui_accept` has no pad button, so project.godot overrides it with
  Enter / Kp Enter / Space + **A**. B stays out of `ui_cancel` (B is also sneak, and `ui_cancel`
  frees the mouse in `camera_rig.gd`), hence the separate `menu_back` action.
- Tests: `tests/test_main_menu.gd` (incl. real A/B presses through the viewport; it puts
  `InputDevice` back to keyboard afterwards, or the HUD key-label tests see pad labels).

## Stage 34 — Pause menu
GDD: §8.2 `src/ui/`
- [x] `pause` (Esc / gamepad Start) pauses the game tree and shows Continuar / Voltar ao menu inicial.
- [x] Back to the main menu unpauses and loads the start screen (Novo Jogo resets the singletons).
- [x] Keyboard, mouse and gamepad (A confirms, B / Esc / Start resumes).
- [x] Strings and tests.
Notes:
- `src/ui/pause_menu.tscn` (`PauseMenu`, `src/ui/pause_menu.gd`): CanvasLayer 30,
  `PROCESS_MODE_ALWAYS`, instanced in `game.tscn` after `DebugOverlay`. `open()` sets
  `get_tree().paused` (autoloads inherit, so the clock, sounds and NPCs stop) and frees the mouse;
  `resume()` recaptures it; `go_to_main_menu()` unpauses, then `change_scene_to_file`.
- Esc is in `pause`, `menu_back` and `ui_cancel`: the camera rig still frees the mouse on
  `ui_cancel`, harmless since the pause menu shows it anyway.
- `MainMenu.style_button()` (static) is the shared button look; normal buttons got a faint border
  so they read over the dimmed game.
- Windowed check: pause over the game, back to the menu, Novo Jogo starts a fresh unpaused run.
- Tests: `tests/test_pause_menu.gd`; `pause` added to `test_input.gd` GAMEPLAY_ACTIONS.

## Stage 35 — Everyone returns hidden items
GDD: §4.3
- [x] Any NPC (villager or guard) who sees a dropped item carries it to its owner.
- [x] An owner who finds its own item, or is handed it, carries it back to its place instead of it
      reappearing there.
- [x] GDD and tests.
Notes:
- `NPCBrain.cares_about()` now accepts any dropped item not claimed by another NPC (was: guards all,
  villagers their own); `is_free_for` still keeps it to one fetcher. Feed lines unchanged
  (`MSG_ITEM_RETURNED` already names whoever returned it).
- Owner path: on pickup, `_carry_to_place()` looks up the item's anchor
  (`ItemSpawner.anchor_marker_of` → `MarkerLookup.find(spawner, …)`, searched from the spawner's
  scene root), sets `_return_place` and walks there; the next `arrived` calls `_hand_over()`. No
  anchor marker found → handed over at once (old behaviour). Chase still drops it
  (`_drop_carried`), and `return_timeout_minutes` still counts a stuck walk as delivered.
- Hand-over: next to the owner the finder calls `_give_to_owner()` → `owner.brain.receive_item(item,
  by)`: the owner leaves its block, holds the item and runs `_carry_to_place()`. `_returned_by` keeps
  the finder, so `item_returned` (and the feed line) credits it when the item reaches its place.
  `receive_item` refuses (item returned at once) when the owner is asleep, in SLEEP, CHASE or already
  RETURN_ITEM.
- Tests (`test_hidden_items.gd`): Joaquim now cares; `test_owner_carries_its_item_back_to_its_place`
  (`_spawner(anchor_marker)` adds the marker), `test_villager_carries_the_item_to_its_owner`, `test_sleeping_owner_gets_it_back_at_once`;
  the guard test now follows Tadeu carrying the eggs home.

## Stage 36 — Doors wake the household; max-alert guard duties
GDD: §4.1, §4.3, §8.4 C
- [x] A door is heard inside only by the people of its building (outdoors as before; the guard
      post unchanged); deep sleepers still sleep through it.
- [x] A resident woken by its own door gets up, checks the door and goes back to bed.
- [x] Max alert: one Capital Guard searches the forest by day (07–18) for hidden items, away from
      the cave; the other guard and Tiago's patrols walk a new route round the houses.
- [x] Feed line, GDD and tests.
Notes:
- **Building noises**: `EventBus.building_noise_emitted(origin, radius, intensity, type, building_id)`
  (`noise_emitted` unchanged). `InteractiveDoor.building_id` comes from its ancestor `Building`
  (`find_building_id`); doors outside a building still use `noise_emitted`. `SoundSystem.propagate` /
  `build_event` take an optional `building_id` → `NoiseEvent.building_id` (empty = outdoors).
- **Who hears it**: `SleepComponent.can_hear` (building noise only when `building_id ==
  home_building`, set from `profile.home_building`); `NpcPerception.can_hear` via
  `building_provider` = `NPCBrain.current_building()` (the building of the reached routine spot;
  empty while walking, on routes, the forest search, the wander search or cutting wood): inside
  another building a door is not heard, outdoors it is. `GuardHearingZone` ignores `building_id`.
- **Door check**: `SleepComponent.last_wake_origin`; `NPCBrain._on_woke_up` with a cause in
  `DOOR_SOUNDS` → `check_door(origin)` = INVESTIGATE with `_checking_door` for `door_check_minutes`
  (5) after arriving, then `resume_routine()` (back to bed; rest quality keeps the penalty). Other
  causes (the whistle) still leave the sleeper alert in bed. `is_checking_door()`.
- **House rounds**: `HOUSE_ROUND_POINTS` in `build_main_world.gd` → `RouteMarkers/HouseRoundsRoute/
  HousePoint<i>` (15 points, behind/beside the houses; markers only, navmesh unchanged — `make
  world` rerun).
- **Patrol swap**: `RoutineBlock.max_alert_marker`; `RoutineDecision.decide` uses it for a PATROL
  (block or PATROL fallback) while `security_alert_level == CAPITAL_GUARDS`. Tiago's 08:00, 15:00 and
  17:00 blocks have it. `NPCBrain._routine_changed()` also replans when `is_max_alert()` flips.
  `RoutineResource.get_marker_names()` includes it (so walkability tests cover the route).
- **Forest search**: `RoutineBlock.Action.SEARCH_FOREST` (appended = 10, a work action; no
  `target_marker` needed, `validate()` allows that). `NPCBrain.routine_override` replaces the
  profile's routine. `_start_forest_search()` (WORK + `_forest_searching`, `is_searching_forest()`)
  walks to `pick_forest_point()` (`VillageClearing.random_forest_point(min, max)`, 3–18 m past the
  edge, ≥ `cave_avoid_radius` 15 m from `cave_spot_drop_zone`), pauses `forest_search_pause_minutes`
  (4) and repeats. Spotting items reuses Stage 31/35 (`item_spotted` → `fetch_item`); afterwards
  `resume_routine()` goes back to the forest. The cave stash is plain models, never spotted.
  `EventBus.forest_search_started(npc_id)` once per block → `MSG_GUARD_FOREST_SEARCH` feed line.
- **Data**: `capital_guard_forest_routine.tres` (00 rounds, 07 SEARCH_FOREST, 18 rounds);
  `capital_guard_routine.tres` now walks `HouseRoundsRoute`. `SecuritySystem.forest_routine` (wired in
  `game.tscn`) + `forest_searcher_count` (1): the first guards get the override; `guard_marker` is now
  `HouseRoundsRoute`.
- Not checked in a window yet (door check walk, guard in the trees, house rounds).
- Tests: `tests/test_household_doors.gd`, `tests/test_max_alert.gd`; `test_economy_security` (guards'
  duties), `test_data` (marker list).

## Stage 37 — Door sounds
GDD: §4.1
- [x] `make audio` synthesizes `door_creak_0/1`, `door_close`, `door_force`.
- [x] Doors play them when opened, closed and forced (quieter and slower when sneaking).
- [x] GDD and tests.
Notes:
- **Sounds** (`tools/generate_audio.py`, seeds 801–802, 811–812; other files byte-identical):
  `creak()` is a stick-slip click train whose rate wanders (`rate0` → `rate1`) through four wood
  resonances (~0.6 / 1.1 / 2.3 / 3.4 kHz) plus a faint rub; `door_creak_0` one long rising creak
  (0.85 s), `_1` a short groan, a catch and a squeal (1 s). `door_close`: short creak, `thump()` and
  the latch (`clack`). `door_force`: a heavy thump and a rattling latch.
- **Playback**: `InteractiveDoor.sound` (`DoorSound`, `AudioStreamPlayer3D` at mid-doorway, Effects
  bus, unit 6 m, max 35 m) built in `_build`; `play_sound(path, sneaking)` from `open`/`close`/`force`
  (`OPEN_SOUNDS` random, `CLOSE_SOUND`, `FORCE_SOUND`); sneaking = `sneak_volume_db` -9 dB and
  `sneak_pitch_scale` 0.8; ±5 % pitch. Silent outside the tree. NPCs never open doors, so only the
  Saci's doors sound.
- Not listened to in a windowed run yet.
- Tests: `test_audio` (files load), `test_sound_sleep` (the tavern door creaks, sneaky close thumps quietly).

## Stage 38 — Closer camera; the cave campfire
GDD: §3, §6.1, §8.4 B
- [x] Third-person camera closer to the Saci: 2.5 m (was 4.0), pitch -30° (was -45°), range
      -60°…-10° (was -70°…-20°).
- [x] A campfire in the cave the Saci lights or puts out with `interact`; ambience only.
- [x] `make audio` synthesizes `campfire_crackle` (loop), `campfire_light`, `campfire_out`.
- [x] GDD, strings and tests.
Notes:
- **Camera**: `CameraRig.third_person_distance` / `third_person_pitch` / `third_person_pitch_range`
  and `saci.tscn` `SpringArm3D.spring_length`. The stone throw maps the pitch range's ends onto its
  distance range (`StoneThrower.elevation_for`), so near and far throws still cover 4–15 m. Inside
  the cave, facing into the chamber, the front rock (`cave_walls_ns`, always visible) now covers
  the lower part of the view more than before; unchanged by design.
- **Torch**: new exports `follows_day_night` (false = burns at any hour until doused) and
  `in_village_round` (false = not in `Torch.GROUP`, so `WorldState.get_doused_torches()` and Tiago's
  relighting round never see it). Defaults keep the village torches as before.
- **Campfire** (`src/world/campfire.gd`, `Interactable`): `CaveCampfire` in `game.tscn` places itself
  at `cave_spot_fire` (`MarkerLookup.place_at`, like `CaveDropZone`); builds a 1.1 m trigger sphere,
  a `Torch` (not exposed, `flame_scale` 1.8, range 8 m, energy 2.0, flicker 0.35), a looping
  `Crackle` player and a `FireSound` one-shot (whoosh / hiss), all on the Effects bus. `lit`
  (starts true), `set_lit`, `is_lit`, `lit_changed(lit)`. Prompts `PROMPT_LIGHT_FIRE` /
  `PROMPT_PUT_OUT_FIRE`. Emits no NPC noise. No save system: it starts lit each game.
- **Sounds** (`tools/generate_audio.py`, seeds 901–903; other files byte-identical): `roar()` low-passed
  breathing noise, `crackle()` short tick runs, `pop()` = `clack`; the crackle loop is 6 s.
- Checked in a window: lit chamber warm and readable; out = dark; prompts switch.
- Tests: `tests/test_campfire.gd`; `test_audio` (files load, crackle loops), `test_player` (camera).


## Stage 39 — Character definition foundation
GDD: §5, §8.3. Shared tech for Stages 40–41; the shapes stay as they are (polished-cartoon pass,
~3.5 heads, mitten hands, every bone, clip, slot, accessory name and joint height kept).
- [x] `rigging.SkinnedBuilder.bind_blend(bone, parent, joint, radius)`: newly added vertices
      within `radius` of `joint` get smoothstep weights split between `parent` and `bone` (the
      rest 100% `bone`); `bind()` stays. A `tube(m, points, radii, mat, segments)` helper lofts one
      continuous limb through its joints (shoulder→elbow→wrist, hip→knee→ankle, neck), replacing
      the sphere + two cylinders per joint.
- [x] Resolution constants `SEG_HEAD` (~24×12), `SEG_TORSO` (16), `SEG_LIMB` (10), `SEG_SMALL` (8)
      at the top of `generate_characters.py`, replacing the literal `segments=`/`rings=` values.
- [x] Real UVs on patterned character slots (box projection at `CHARACTER_TILE_METRES` ≈ 0.25;
      eyes and other flat slots keep one texel) and new subtle patterns in `common.py`: `cloth`
      (shirt, pants, cloth_white), `knit` (wool cap, shawl), `leather_grain` (shoes, leather),
      `hair_strands`, `skin` (faint, no normal map). Albedo stays near-white so `_tint` still works.
- [x] Optional: `src/world/character_look.gd` adds a soft rim light and per-slot roughness to
      character materials (villagers via `NpcAppearance._tint`, and the Saci); keep it only if
      it reads well in the tour shots, otherwise note why it was dropped.
- [x] Budgets in `tests/test_models.gd`: body 1400 → 4500, accessory 300 → 900 vertices; new test:
      no character vertex has more than 2 bone weights and every vertex's weights sum to 1.
- [x] `make assets`, `make test`, `make tour`: no joint seams or spiking vertices in walk/run/work,
      tint still correct per NPC.
Notes:
- **Skinning** (`blender_scripts/rigging.py`): `chain_weights(bones, joints, radius)` /
  `SkinnedBuilder.bind_chain(...)` weight every still-unweighted vertex along a bone chain:
  `bones[0]` before `joints[0]`, `bones[k]` between joints, smoothstep-blended within `radius` of the
  nearest joint's plane (joint = (point, axis)); at most 2 bones per vertex, weights sum to 1.
  `joint_axes(points)` gives each polyline point's bisector. `bind()` (rigid) is unchanged.
- **Chains** (`Body.torso_chain/arm_chain/leg_chain`): torso hips→spine→chest→neck (radii 0.05,
  0.07, 0.02), arm chest→upper_arm→forearm→hand, leg hips→thigh→shin→foot. `bind_torso(b, sk)` binds
  anything worn on the trunk: **every accessory that was bound to hips/spine/chest now uses it**, so
  clothes bend with the body. The shoulder ball stays rigid on `chest` (splitting it made lumps when
  the arm swung forward); the arm `tube` starts inside it and blends.
- **Shapes**: `tube(m, points, radii, mat)` = one continuous limb along a polyline, `TUBE_STEPS` (3)
  bands per segment, per-segment materials (male sleeve: shirt above the elbow, skin below). `loft`
  takes one material per band: the male trousers + shirt are one surface from the hips to the neck
  (women keep a separate skirt). Neck = 3-point tube chest→neck→head. Resolution constants
  `SEG_HEAD/RINGS_HEAD` 24/12, `SEG_TORSO/RINGS_TORSO` 16/6, `SEG_LIMB/RINGS_LIMB` 10/5,
  `SEG_SMALL/RINGS_SMALL` 8/4 (`ellipsoid` default), `SEG_TINY` 6. The Saci's builder is untouched
  (Stage 41) apart from `loft`'s new default (16 segments) and the textures.
- **Textures**: `common.CHARACTER_PATTERN` (merged into `MATERIAL_PATTERN` only by
  `generate_characters.py`, so props/buildings sharing `leather` are byte-identical): `skin` (skin,
  saci_skin; no normal map), `hair_strands` (hair), `cloth` (shirt, pants, accent, cloth_white,
  apron_white, saci_shorts), `knit` (accent_knit, saci_cap), `leather_grain` (shoes, leather). Each
  averages brightness 1, so the Godot tint keeps its colour. `SkinnedBuilder.to_object` keeps
  box-projected UVs at `rigging.CHARACTER_TILE_METRES` (0.25 m) for patterned materials, one texel for
  plain ones (eyes, brass, beads, metal). New material **`accent_knit`** (wool cap), tinted with
  `accent_color` (`NpcAppearance._tint`).
- **Godot**: `CharacterLook.polish(model)` (`src/world/character_look.gd`) turns on a soft rim
  (0.25, tint 0.5) and sets roughness/metallic per material (glossy eyes, shiny brass and metal);
  called by `NpcAppearance.apply` after `_tint` and by `SaciController._ready`. Kept: it reads well
  by day and does not glow at night.
- Imported vertices: bodies 2572–2772, Saci 1885, largest accessory 528 (budgets 4500 / 900): room
  for Stage 40. `test_models::test_character_skin_weights` checks ≤2 bones and normalised weights;
  its "some vertices blend" check skips the Saci until Stage 41.
- Previews without Godot: import the glb in Blender, multiply the slot textures by a colour and
  render Cycles CPU at 24 samples (about 5 s a frame); the tour shots are too far for joints.
- Known, unrelated to this stage (same on the previous commit): the tour lineup puts Zulmira on the
  bakery roof in `01c_villager_clips`, and the tour's "Bento asleep at 21:30" and "whistle next to
  Bento's bed wakes him" checks FAIL.

## Stage 40 — Villager faces, hands, clothes and hair
GDD: §5 (cast), §8.3. Every `Body` joint height and `KIND_SHAPE` proportion stays the same.
- [x] Face (`build_head`): an eye-white ellipsoid with a round iris/pupil disc and a catchlight, a skin
      upper eyelid, curved tapered brows, a curved mouth with a lower-lip bulge, a rounder nose with
      nostril wings, ears with an inner hollow.
- [x] Hair: clumped locks along the hairline and a fringe (sideburns on men, longer locks to the nape
      on women), `hair_strands` texture.
- [x] Hands (`build_hand`): mitten with a knuckle bulge, two-part thumb, wrist cuff line; no new bones;
      `NpcAppearance.grip_for` still holds the axe and the lantern (tour `01e_joaquim_working`).
- [x] Clothes: shirt collar, sleeve cuffs, button placket; trouser hems, side pockets, brass belt
      buckle; flared skirt hem with a ruffle and a waistband; boots with a dark sole and laces. New
      fixed materials `button`, `sole`.
- [x] All 26 accessories keep their names and anchors, move to the segment constants and get trims
      (stitched hat bands, apron pocket and ties, vest buttons, goggle-lens glints).
- [x] Tests pass; tour shots `01b`–`01e`, `02b` regenerated and checked.
Notes:
- **Face** (`build_head`, all in `generate_characters.py`): `build_eye(m, ex, ez, face_y, hz, r, lid,
  lid_drop, lid_tilt)` = eye-white icosphere, `eye_dark` iris disc, `eye_white` catchlight (same
  offset on both eyes: light from the upper left) and an open skin **dome** as the upper lid
  (`lid_drop` lowers it, `lid_tilt` adds an outer-corner wedge; both meant for the Saci).
  `build_ear(..., hollow)` adds a darker inset; `build_nose` adds nostril wings and two `skin_shade`
  nostrils. Brows and mouth are tapered round `tube`s; a skin lower-lip bulge sits under the mouth.
- **Hair** (`build_hair`): cap + 9 locks round the back rim + 4 fringe locks at the hairline
  (+0.68–0.72 r) + sideburns (men) or 7 nape locks (women). Locks use `LOCK` (6×3 segments) to stay
  in budget.
- **Hands**: knuckle bulge across the back, two-part thumb; `hand_center` and the bones are
  unchanged, so grips are too.
- **Clothes**: `build_shirt_details` (collar band + two collar points, 3 `button`s down the front),
  sleeve cuff (men above the elbow, women at the wrist; arm-chain blended), men's trouser hems,
  slanted pocket seams (`strap` in `pants`) and a brass buckle; `ruffle(...)` = wavy closed band at
  the skirt hem; `build_boot` adds a protruding `sole` and three lace bars.
- **Accessories**: straw-hat band knot with tails, goggle-lens glints, round beads, round vest
  buttons, apron patch pocket + back bow and tails. Names and anchors unchanged.
- **Materials**: fixed `button`, `sole`; tinted **`skin_shade`** (`NpcAppearance._tint`: skin colour
  `darkened(SKIN_SHADE_DARKEN)` = 0.3). `CharacterLook` roughness for `skin_shade` and `button`.
- **Deviation**: skin no longer has a texture pattern (one texel, as before Stage 39): its faint
  mottling was not worth the UV-seam vertex splits over the head, hands and limbs.
  `BODY_VERTEX_BUDGET` raised 4500 → **5500**: imported bodies are 4460 (male) to 4926
  (female_stout); largest accessory 684 (budget 900). The Saci is 1421 before Stage 41.
- Blender preview: `skin_shade` shows white there unless the preview script tints it.

## Stage 41 — Saci definition pass
GDD: §1, §2 pillar 1, §8.4 B. Keep every `SACI_*` height and bone, the `cap`/`cap_tip` bones, the
pipe bowl position (`PipeSmoke`) and the `CarryBone` offset.
- [x] Face: eyes like the villagers' with a cheekier eyelid tilt; a curved smile with teeth and a
      tongue hint; ears with an inner hollow; smoother nose.
- [x] Carapuça: lofted cone with soft fold rings and a slight wobble, a turned-up brim band and a
      seam line, `knit`/felt texture.
- [x] Pipe: bowl with a rim and charred inside, stem with a mouthpiece ring.
- [x] Body: arms and the leg as blended `tube`s; shorts with a waistband, drawstring knot and frayed
      hem; toe bumps on the foot; skin and shorts textured.
- [x] `test_saci_foot_stays_on_the_ground` and `test_player` (carry height, first-person hiding,
      smoke) pass unchanged; tour `01f`, `01g`, `10_carrying_bread` regenerated and checked.
Notes:
- **Builder** split into `build_saci_body` (shorts, torso, neck, arms, leg, foot), `build_saci_head`
  (face, pipe) and `build_saci_cap`. Every `SACI_*` height, bone and the bowl position are unchanged.
- **Skinning**: the potbelly + chest are one loft on the torso chain hips→spine→chest→neck (radii
  0.03/0.04/0.015); neck = 3-point tube chest→neck→head; arms and the one leg are `tube`s on
  `bind_chain` (shoulder balls stay rigid on `chest`, like the villagers'). The shorts and hands stay
  rigid (`hips`, `hand.*`). `test_character_skin_weights` now also requires blended Saci vertices.
- **Face**: `build_eye(..., r * 1.14, "saci_skin", lid_drop=0.05, lid_tilt=-x)` gives the same eyes as
  the villagers, bigger, with lids slanting down towards the nose (sly). Grin = a tapered open
  `eye_dark` tube along the old smile arc, an upper row of teeth (`eye_white` tube) and a tongue
  (`saci_tongue`). Ears with `saci_skin_shade` hollows; nostrils in the same material.
- **Carapuça**: a brim band (cylinder + flat ellipsoid top) on `cap`, then one 13-point `tube` from the
  base through `SACI_CAP_MID` to the tip (the tip arcs up a little before drooping), radius × fold
  ripple (7 half-waves fading towards the tip) and a slight x wobble; blended `cap`/`cap_tip` at the
  mid joint. The seam is a `strap` at +X (the path stays in the x = 0 plane, so +X is always across
  it; a cross product with Y flipped where the tip turns back and made a fin). Knit normal strength
  was cut to 0.5 (1.6 looked like a waffle).
- **Pipe**: black mouthpiece, stem flaring towards the bowl, bowl with a rim, charred top and a round
  heel. **Shorts**: drawstring knot and tails (`cloth_white`), `ruffle` frayed hem (17 waves).
  **Foot**: four toe bumps (big toe first) at the front.
- New fixed materials `saci_skin_shade`, `saci_tongue` (`CharacterLook` roughness for both).
- Imported Saci: 3534 vertices (budget 5500).
- `10_carrying_bread` shows a wall in front of the camera; the same on the commit before Stage 39
  (camera framing since Stage 38, not the model). The carry position is covered by `test_player`.

## Stage 42 — Overarm throw animation
GDD: §4.5. Extra stage (user request): the Saci winds up with the hand high behind the head and
throws with the whole body.
- [x] `throw_aim` / `throw_aim_hop` loops: cocked pose while `throw_stone` is held (standing / hopping).
- [x] `throw` (12 frames) starts from the cocked pose: chest and spine lead, the arm comes over the
      top, releases forward and follows through across the body, then settles.
- [x] While aiming (third person) the body turns towards the aim direction.
- [x] `test_stone_throw::test_throw_gesture` covers the new clip choice and clips.
Notes:
- **Poses** (`generate_characters.py`): key poses `SACI_THROW_COCKED`, `_OVER`, `_RELEASE`, `_FOLLOW`.
  Arm keys are given as directions (`_saci_arm_towards(side, elbow_dir, wrist_dir)`, chest frame:
  +X right, +Y forward, +Z up) and blended with `_blend_poses` (quaternion slerp), because Euler
  blends between such different arm poses swing the arm the wrong way. The big head leaves no room
  for a straight-up arm: the cocked arm is a raised elbow out to the side with the forearm up and back.
- **Animator**: `SaciAnimator.choose_clip(..., aiming)`; INTERACT/THROW/JUMP still win, carrying keeps
  the carry clips. `throw_aim_hop` scales with speed like `hop`.
- **Controller**: `throw_duration` 0.5 s (the clip length). The stone still spawns at the release.

## Stage 43 — How each item is held
GDD: §4.3, §5, §8.3, §8.4 B. Extra stage (user request): every item is held the way it is really
carried, by the NPCs and by the Saci. Two hands in front of the chest: `fruit_crate`, `fruit_scale`.
One hand by the handle: `lumberjack_axe`, `smith_hammer`, `fishing_rod`, `guard_lantern`, the three
baskets, `cachaca_jug` (loop handle). One hand, in the palm: `bread` (and the stone of Stage 44).
- [x] `ItemData.hold` (`TWO_HANDS`, `HANDLE`, `PALM`), `grip_point` (model space) and
      `grip_rotation_degrees`, filled in every `assets/data/items/*.tres`.
- [x] `ItemGrip` (`src/world/item_grip.gd`): hand and chest transforms shared by NPCs and the Saci.
- [x] Villager clips `carry_idle` / `carry_walk` (both forearms forward under the load);
      `NpcAppearance` holds two-handed items at the chest and plays those clips while it does.
- [x] Saci: one-hand items in the right hand (`HandBone`/`HandAnchor`), two-handed items at the chest
      anchor with the `carry_*` clips; one-hand items use the normal clips.
- [x] Tests (items, player, npc, models) and tour shots checked.
Notes:
- **Data**: `ItemData.Hold` (`TWO_HANDS`, `HANDLE`, `PALM`; default PALM), `grip_point` (model space:
  handle end, basket handle top, jug loop; the bottom centre for two-handed items) and
  `grip_rotation_degrees` (Euler, Godot YXZ). Hand bone space (both rigs, arm hanging): +Y along the
  hand to the fingers (down), +Z forward (thumb), +X outward for the right hand.
- **`ItemGrip`** (`src/world/item_grip.gd`): `hand_transform(item)` puts the grip point at
  `FIST_OFFSET` (0.05 m past the wrist); `anchor_transform(item)` puts it on a two-handed carry
  anchor; `transform_for(item)` picks one. `NpcAppearance.grip_transform` now delegates to it.
- **Values**: baskets/bread (0, 90, 180) hang under the fist with the handle along the thumb; lantern
  (-180, 0, 0) upside-down basis = hangs upright; jug (0, -90, 180) hangs by its loop, body forward;
  axe (0, 90, 110) head forward ~20° up, held 0.5 m up the handle; hammer (-65, 180, 90) head forward
  ~25° down, held near the handle end (-0.15; the handle cylinder grows from x = -0.2); rod: the old
  carry grip (-30, 0, -90); scale tilted 25° forward (-25, 0, 0) so its beam clears the Saci's face.
- **Villagers**: new clips `carry_idle` (72 frames) / `carry_walk` (18; the walk's legs, arms locked,
  less chest twist) in `VILLAGER_CLIPS`, from `_carry_arms` (upper arm 34° forward, 9° in; forearm
  62°). The fists meet ~0.36 m ahead of the chest bone, ~5 cm above it; `NpcAppearance.CHEST_CARRY_OFFSETS`
  (per body, stout ones 2–3 cm further out) puts the item's grip point there. `hold_item` attaches
  two-handed items to `chest` but files them under `RIGHT_HAND`, so every `release_hand()` caller is
  unchanged. `update_clip`: while `is_carrying_two_handed()` (after sleep/tired) it plays `carry_walk`
  (walk speed, even when sprinting) or `carry_idle`. `_update_grips` now only runs when the work state
  flips.
- **Work grips**: `work_offsets` keeps the rod and adds the axe (0, 90, 70 at 0.1 m up the handle: the
  handle runs out of the fist along the thumb, so the chop raises it over the head). Before, the axe
  hung from the hand by its butt, head down.
- **Saci**: `HandBone` (`hand.R`) / `HandAnchor` in `saci.tscn`; `CarryComponent.hand_anchor`,
  `anchor_for(item)`, `holds_with_both_hands()`. `SaciAnimator` plays the `carry_*` clips only for
  two-handed items; `get_body_meshes` skips both anchors. The Saci glb is byte-identical.
- Previews: a throwaway windowed script (in `.godot/scratch/`, not committed) posed each body with
  each item; the tour's `10_carrying_bread` still shows a wall (since Stage 38).
- Tests: `tests/test_item_grips.gd`; `test_player` carry check uses the crate now.

## Stage 44 — Stones lie in the world; the Saci must hold one to throw
GDD: §4.5, §4.3, §8.4 B. Extra stage (user request). Stones are no longer unlimited.
- [x] `stone` prop + `assets/data/items/stone.tres` (PALM, right hand); `ItemData.theft` (false: no
      theft effects, not depositable in the cave, NPCs ignore it) and `throwable`.
- [x] `StoneSpots` (`src/world/stone_spots.gd`) in the main world: authored spots along the forest edge
      and trails and outside each house; empty spots refill after `respawn_hours` (24 game hours).
- [x] Aiming needs a held stone; the throw takes it out of the slot; the landed stone becomes a
      pickup again; dropping (G) a stone just lays it down.
- [x] HUD: "[R] Jogar" on the carry label while holding a stone, not in the general hints; GDD §4.5.
- [x] Tests (`test_stone_throw`, `test_ui`).
Notes:
- **Stone**: prop `stone` (`generate_props.py`, a lumpy `blob` ~14 × 12 × 10 cm, centre `STONE_CENTER_Z`
  0.045 m up; the other props rebuilt byte-identical) and `assets/data/items/stone.tres` (PALM, grip
  at its centre, `ITEM_STONE` "Pedra", no owner). `ItemData.theft` (default true) and `throwable`.
- **Not loot**: `CarryComponent.pick_up` emits `item_stolen` only for theft items; `CaveDropZone.try_deposit`
  refuses non-theft items (the stone stays in hand); `NPCBrain.cares_about` ignores them. Stones are
  never `dropped`, so `NpcPerception.find_dropped_item` skips them early. `test_ui` skips non-theft
  items when it requires a `MSG_MISSING_*` key.
- **`StoneSpots`** (`src/world/stone_spots.gd`, node `Stones` in `scenes/game.tscn`, group
  `&"stone_spots"`, `StoneSpots.find_in(tree)`): `spots` is a `PackedVector3Array` of 30 world points
  (16 by the houses, 14 in the forest: the edge and the way to the cave, one at the cave mouth), not
  Marker3D children (`main_world.tscn` is generated by `make world`; this keeps them in the authored
  game scene). `_ready` puts a stone (a `StealableItem`, `show_glint = false`) at each and snaps the
  spots to layer 1 after one physics frame. `spawn_loose(point, yaw)`, `get_stones()`,
  `has_stone_at_spot(i)`; on `TimeManager.hour_changed`, `check_respawns()` refills a spot emptied
  `respawn_hours` (24) ago unless a stone lies within `clear_radius` (1 m).
- **Throw**: `StoneThrower.has_stone()`; `begin_aim` and `throw_now` need one; the aim is cancelled
  when the stone leaves the hand; `throw_now` calls the new `CarryComponent.take_out()` (no signal).
  Cooldown kept at 3 s (GDD); a candidate to lower now that each throw costs a stone.
  `ThrownStone` uses the stone model (offset by `MODEL_CENTER`); after landing it `settle()`s when it
  sleeps or `settle_seconds` (1.5 s) later: a loose stone at the ground below (`settled(stone)`
  signal); freed if there is no StoneSpots, if it never lands within `lifetime` (6 s) or falls below
  y = -10. A stone on a roof stays there (spots refill anyway).
- **Drop**: `SaciController.drop_item` lays a non-theft item down through `StoneSpots.spawn_loose`
  (not a hidden item).
- **HUD**: `HUD_HINTS` lost "[R] Jogar pedra" (3 keys now); the carry label shows `HUD_THROW_HINT`
  "[%s] Jogar" before the drop hint while holding a throwable item.
- **Tour**: new steps after `11_cave_stash` pick up the stone by the fruit stand, aim (the tour turns
  `input_enabled` on and presses `throw_stone`: the controller reads the button every frame and
  would release a direct `begin_aim` at once), shot `12_stone_aim`, throw, and check the landed stone.
- Tests: `tests/test_stones.gd` (not loot, aim needs a stone, settle and pick up again, laid down on
  drop, refill after a day, every game spot on the ground and clear of trunks and walls);
  `test_stone_throw` picks a stone up first; `test_ui` carry label; `test_models` stone prop.
- Not play-tested by hand: whether such small stones are easy enough to find without a glint.
