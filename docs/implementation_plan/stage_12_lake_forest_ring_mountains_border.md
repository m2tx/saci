# Stage 12 — Lake, forest ring, distant mountains & map border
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
