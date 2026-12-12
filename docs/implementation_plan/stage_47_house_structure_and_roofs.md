# Stage 47 — House structure and roofs
GDD: §3 (map), §8.3 (buildings). Shared rules (stages 47–50, house detail pass; extra stages by user request — the houses look
crude at the Stage 38 close camera next to the redrawn forest and characters):
- Collision goes through the simple proxy builder `Building.col` (Stage 47); purely decorative
  detail is visual only. Anything ≥ 0.15 m proud below 2 m height gets a proxy box. The navmesh
  bakes from static colliders, so NPC paths must stay unchanged.
- Details on east/west walls go to `walls_ew` (hidden in 3rd person with it), north/south ones to
  `walls_ns`, eaves/rafters to `roof`.
- Never move spots, openings, footprints, wall heights or furniture top heights.
- Delete extracted textures no `.glb` references any more. Triangle budget test per building.
- [x] `Building.col` collision proxy: `<name>_col` built from simple boxes (walls, floor,
      furniture), `<name>_roof_col` from the plain roof prism.
- [x] Gable roofs redrawn (same footprint, overhang and rise): slabs with thickness and a flat
      ceiling, fascia/verge boards, rafter ends under the eaves, ridge cap; tile roofs with
      capa-canal courses, thatch with a thick rounded eave and fringe; gable tympanum with a vent.
- [x] Walls: top beam (frechal), crossed log ends at the lumberjack's corners, quoins on the
      smithy; chimneys with a corbel band and cap.
- [x] Door canopies on brackets (no posts) over the bakery, healer and tavern front doors; flush
      stone thresholds at doors; fruit stand awning with a scalloped, striped edge.
- [x] Tests: building triangle budget, simple `_roof_col`, bounded `_col`.
Notes:
- **Collision proxies** (`generate_buildings.py`): `Building.col` gets every wall slab from `_wall`
  (and the lumberjack's log-corner boxes); `finish()` builds `<name>_col` from it **plus the whole
  `floor_interior` mesh** (furniture is still box-built, so it collides as before; Stage 49 should
  route detailed furniture through `col` boxes instead). `Building.roof_col` gets the old closed
  prism from `gable_roof`, the `chimney` shafts and the fruit stand `awning` box. Buildings that
  never call `shell` (cave, fisher tent) keep colliding with their visible walls/roof
  (`proxy_walls` false, empty `roof_col`). `MeshBuilder.to_mesh` makes unlinked mesh data for the
  proxies; `merged_collision` accepts meshes or objects. Houses now collide with 268–768 triangles
  (were 604–1392); roof colliders unchanged (8 or 20). Navmesh: 8145 polygons, as before.
- **`gable_roof`** (same signature + `gable_mat`, defaults to the wall material, `wall_wood` for
  logs): plank ceiling box at the wall top with `int(w / 1.8)` cross beams under it (seen in first
  person; part of `_roof`, hidden in third person), gable walls (`extrude` of the triangle at the
  outer wall plane) with a slatted vent, two slabs (`quad_box`, lining-board underside) whose
  underside passes through the wall-top line so eaves drop `slope × overhang` below it, rafter ends
  every ~0.6 m, purlin ends under the verges, fascia and verge boards (`_wood_trim`: painted trim
  on plaster walls, `fence` wood elsewhere). Tiles: `tile_rows` lays `half_tube` caps (closed
  half-round, tapered, overlapping courses of 0.5 m every 0.3 m) with `TILE_CAPS` materials
  (`tile_cap`/`tile_cap_aged`, `tile_cap_dark`/`tile_cap_moss`; pattern `plaster_wall`, so they
  have normal maps) and a ridge of bigger caps. Thatch (`ROOF_THICKNESS` 0.26): `_thatch_edges`
  rolled eave + ragged fringe, rolled verges, two course lips; ridge roll with six bark bindings.
- **Walls**: `_top_beam` (frechal, 0.14 m, 5 cm proud) on every outer face; style keys
  `log_corners` (lumberjack: crossed log ends with end-grain discs, 0.2 m proud, collision box per
  corner), `quoins` (smithy: `stone_dressed`, long/short alternating), `canopy` + `canopy_roof`
  (bakery, healer, tavern north doors: `_door_canopy` shed roof 0.75 m deep at 2.48 m, joists and
  mão-francesa brackets, tiled or thatch-rolled; in `walls_ns`, no collision). `Building.chimney`
  (corbel band, cap slab, tiled hat on two piers, soot mouth) replaces the bakery/smithy boxes at
  the same place and top. Doors get a flush stone threshold (in `floor_interior`, top at 0.05).
  `Building.awning` (fruit stand): 16 red/cream stripes with a slight sag, scalloped valance, rod.
- **Common**: `MeshBuilder.beam` (oriented bar) and `extrude` (prism from a planar polygon);
  palette `tile_cap*`, `fabric_cream`, `stone_dressed`. Every piece is a closed solid so
  `recalc_face_normals` orients it.
- **Cost**: houses 2.7k–11.4k triangles (were 0.6k–1.4k); test
  `test_models::test_building_detail_budget` (≤ 15000 visual, `_col` ≤ 1400, `_roof_col` ≤ 20).
  Tour still 60 fps at the border walk. Deleted the stale `tavern_metal_albedo.jpg` (Stage 11).
- The tour's "Bento asleep at 21:30" / "whistle next to Bento's bed" checks still fail as before
  (pre-existing, Stage 45 notes). The canopies are visual only, so the third-person camera arm
  (layer 1) can pass through them next to a front door.
