# Stage 50 — Exterior details
GDD: §3 (map), §6, §8.3. Shared rules (stages 47–50, house detail pass; extra stages by user request — the houses look
crude at the Stage 38 close camera next to the redrawn forest and characters):
- Collision goes through the simple proxy builder `Building.col` (Stage 47); purely decorative
  detail is visual only. Anything ≥ 0.15 m proud below 2 m height gets a proxy box. The navmesh
  bakes from static colliders, so NPC paths must stay unchanged.
- Details on east/west walls go to `walls_ew` (hidden in 3rd person with it), north/south ones to
  `walls_ns`, eaves/rafters to `roof`.
- Never move spots, openings, footprints, wall heights or furniture top heights.
- Delete extracted textures no `.glb` references any more. Triangle budget test per building.
- [x] Flower pots/boxes on window sills, benches beside some doors (proxy collision, clear of
      doors, roads, the patrol and noise/stone spots), decorative wall lanterns, iconic hanging
      trade signs without text (bread, horseshoe, mug, leaf), farm clothesline, rain barrels.
- [x] Navmesh and door-reach tests unchanged; budget test updated.
Notes:
- **Helpers** (`generate_buildings.py`, "exterior details" section): `shell` records each wall's
  outer face in `Building.wall_faces`; `_at(side, a, o, z)` places a point `a` along the wall and
  `o` outward from that face, `_wall_box` a box the same way. `_detail_builders(side)`: east/west
  details go to `walls_ew`; on north/south walls relief-textured parts go to `walls_ns` and
  plain-coloured ones (flowers, lantern glass) to `floor_interior` (just as visible), because
  `test_building_walls_have_identity` wants a normal map on every `walls_ns` material. No new
  palette materials: only existing ones (the new extracted `.jpg`s are those materials' textures
  in each house's `.glb`; nothing went unreferenced).
- **Pieces**: `flower_box(side, c, width, flowers)` (planter on two iron brackets under a window
  sill, z 0.62–0.8, 0.27 m proud with its front board; leaf clumps and flowers whose tops stay
  below 0.89, so `test_windows_have_shutters_and_clear_openings` and peeking are unchanged;
  proxy box z 0.45–0.8); `wall_bench(side, a0, a1)` (two seat boards, slab legs, cleats,
  stretcher; proxy box); `rain_barrel(x, y)` (bellied staves, three hoops, water at the rim, on a
  flat stone; proxy box 0.66 m square); `wall_lantern(side, a)` (bottom at 2.02 m, visual only);
  `trade_sign(side, a, icon, board)` (iron arm at 2.46 m with brace and chains, framed board
  2.0–2.36 m across the wall, painted `board`, icon `_icon_bread`/`_horseshoe`/`_mug`/`_leaf`
  in relief on both faces; visual only); `clothesline(x0, x1, y, laundry)` (T-posts with braces
  and footings, two sagging lines, pegged laundry; one proxy box round it all).
- **Placement** (Blender-local): lumberjack bench under the front window, lantern beside the
  door, rain barrel at the back; bakery flower boxes under both front windows, bread sign
  (red board) west of the canopy, lantern east of it; smithy bench and horseshoe sign between
  the workshop front and the window, lantern west of the front, rain barrel at the back;
  healer flower boxes under the front, east and west windows, leaf sign (white board) east of
  the canopy, lantern by the back door, rain barrel at the back east corner; farm clothesline in
  the yard's north-east corner (x 9–12.4, y 3.2), rain barrel by the west wall; tavern flower
  boxes under both front windows, mug sign (blue board) west of the canopy, lantern by the back
  door. Guard post and fruit stand got nothing (no free wall: lantern box, awning). In world
  terms every collider is ≥ 1.2 m from doors, stone spots, patrol/house-round points and village
  props and off the roads; the tavern flower boxes stand 0.4 m from the door torch posts (that
  gap closes; the doorway between the torches stays open).
- **Collision / navmesh**: `_col` now 268–792 triangles (tavern 792, budget 800 kept); navmesh
  8192 polygons (was 8145). Of `make world`'s output only the navmesh `.res` and the navmesh
  `vertices`/`polygons` lines of `main_world.tscn` were kept; wrappers, thicket and the sky
  floats / `unique_id`s were restored. Navmesh, routine-walkability and door tests unchanged
  and passing.
- **Cost**: houses 3.4k–18.9k triangles (tavern 18916, bakery 14884, smithy 13808);
  `HOUSE_TRIANGLE_BUDGET` raised to 20000. Tour: 60 fps at the border walk, tavern peeking
  passes; only the two known Bento checks fail (Stage 45/47).
