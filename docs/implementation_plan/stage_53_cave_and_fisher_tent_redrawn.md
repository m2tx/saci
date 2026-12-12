# Stage 53 — Cave and fisherman's tent redrawn
GDD: §6.1, §6.12, §8.3. Extra stage by user request: the cave (mountain, mouth, chamber) and
Joselino's tent are still whitebox art (boxes, spheres, flat walls) next to the redrawn houses,
props, forest and characters. The tent stays an A-frame canvas tent.
- Same spots (`cave_spot_*`, `fisher_tent_spot_*`), chamber, mouth, mountain outline, interior
  boxes and tent size. **Colliders unchanged**: both now collide through `Building.col` /
  `Building.roof_col` with their pre-Stage 53 shapes, so the navmesh does not move; all new detail
  is visual only.
- Delete extracted textures no `.glb` references any more; triangle budget per model.
- [x] Chamber: flat-topped rock stash shelf (with a clay pot), rock ledge with the Saci's spare cap,
      pipe, gourd and trinkets; straw bed on big leaves with a red cloth pillow; hearth of rough
      stones, ash, charred crossed logs and charcoal (the campfire flame sits on the logs);
      firewood stack; pebbles; smooth, recessed rock walls; crooked stalactites with companions,
      stalagmite stubs, roots hanging from the ceiling.
- [x] Mouth and rock face: an arch of stones bedded round the opening and on the jambs, vines
      hanging beside and above it, moss along the face's crest, packed dirt in front and in the
      passage, dry leaves blown in.
- [x] Mountain: smaller half-sunk boulders along the foot, scree under the buttresses, mossy rock
      outcrops on the slopes, shrubs and three small trees on the high ground.
- [x] Tent: sagging canvas with a hem, a seam, patches and leather rope tabs; back panel; hewn
      poles lashed at the top; door flaps rolled up and tied; sagging guy ropes to notched pegs;
      woven straw mat; bedroll with a blue blanket and straw pillow; plank crate with a coiled
      rope; net with cork floats; lantern hanging from the ridge.
- [x] Camp: hearth like the cave's, iron pot, log seat, forked and lashed rod rack, fish drying on a
      line between forked sticks.
- [x] Tests: `test_cave_and_tent_detail` (triangle budgets, collider triangles and AABBs pinned);
      tour shots of the tent outside and inside.
Notes:
- **Code** (`blender_scripts/generate_buildings.py`): new section "rock and camp details (Stage 53)"
  before the cave: `_outline_point`, `_rock_slab` (irregular flat-topped prism with a bevelled top
  that dips ≤ 3 cm below its z1, so things set on z1 rest on it), `_patch`, `_lathe`, `_cord_ring`,
  `_fire_pit` (nothing above z + 0.22), `_pebbles`, `_dry_leaves`, `_vine`, `_plank_crate`, `_coil`.
  Cave: `_build_mountain` sends the heightfield and the 18 Stage 12 boulders through
  `Tee(b.roof, b.roof_col)`, then calls `_mountain_foot`, `_mountain_cover` (outcrops on faces with
  normal z < 0.97, shrubs and `_cliff_tree`s on the `leaves_dark` faces) and `_mouth_frame`; the
  ceiling goes through the same Tee. `_build_chamber_walls` puts the two `_rock_ring`s only in
  `b.col` and draws `_rock_wall`s over them: the inner face, smooth shaded and cut into bands, is
  set back 0–0.46 m by `_wall_recess` (never forwards, none at the jambs), so nothing drawn stands
  in front of the collider. Stalactite cones are col-only, `_stalactite` draws them. `_cave_floor`
  holds the floor, shelf, ledge, bed, hearth and loose rocks (each old shape in `b.col`).
  `build_cave` sets `proxy_walls = True`. Tent: `_tent_collision` replays the Stage 32 shapes
  into `col` / `roof_col` only; `_tent_canvas` (`_canvas_point`, `_closed_sheet`: a sheet with
  thickness and a closed rim), `_tent_frame`, `_tent_peg`, `_tent_inside`, `_tent_camp`.
- **Layers**: tent ridge pole, its lashings and the lantern's cord are on the `_roof` (hidden with
  the canvas: inside in 3rd person the ridge crossed the whole view); uprights `walls_ns`; flaps,
  ropes, pegs `walls_ew`; everything else `floor_interior`. Cave vines, moss, frame stones, outcrops
  and trees are on the `_roof` (hidden with the mountain inside); roots and stalactites on
  `walls_ew`. `walls_ns` keeps only normal-mapped materials (`test_building_walls_have_identity`).
- **Colliders** (pinned in `CAMP_COLLIDERS`): `cave_col` 1340, `cave_roof_col` 3567,
  `fisher_tent_col` 720, `fisher_tent_roof_col` 10 triangles, AABBs as before. `make world` changed
  nothing but `unique_id`s (navmesh `.res` byte-identical, 8192 polygons); its output was restored.
- **Triangles**: cave ~23.5k (`CAVE_TRIANGLE_BUDGET` 30000), tent ~6.3k (`TENT_TRIANGLE_BUDGET` 8000).
- **Materials** (`common.py`): `ash`, `charcoal`, `canvas_dark`. New extracted textures for the
  materials now used; deleted the unreferenced `fisher_tent_bed_sheet` / `fisher_tent_fabric`
  extracts. Reimports add new default keys to existing `.import` files (newer Godot); left out.
- **Visual-only obstacles**: the small things (firewood stack, pot, stalagmite stubs, log seat,
  drying line) have no collider, as the plan required; they stand by walls or off the spots and
  paths. The mouth's frame stones stand ≤ ~0.15 m proud of the face.
- Tour: new shots `05c_fisher_tent` and `05d_fisher_tent_inside` with checks (canvas visible
  outside, hidden inside). Only the two known Bento checks fail (Stage 45/47).
