# Stage 3 — Main world & navigation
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
