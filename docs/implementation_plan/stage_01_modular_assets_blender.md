# Stage 1 — Modular assets (Blender)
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
