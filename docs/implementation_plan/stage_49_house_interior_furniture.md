# Stage 49 — Interior furniture
GDD: §6 (building contents), §8.3. Shared rules (stages 47–50, house detail pass; extra stages by user request — the houses look
crude at the Stage 38 close camera next to the redrawn forest and characters):
- Collision goes through the simple proxy builder `Building.col` (Stage 47); purely decorative
  detail is visual only. Anything ≥ 0.15 m proud below 2 m height gets a proxy box. The navmesh
  bakes from static colliders, so NPC paths must stay unchanged.
- Details on east/west walls go to `walls_ew` (hidden in 3rd person with it), north/south ones to
  `walls_ns`, eaves/rafters to `roof`.
- Never move spots, openings, footprints, wall heights or furniture top heights.
- Delete extracted textures no `.glb` references any more. Triangle budget test per building.
- [x] Beds (legs, headboard, mattress, pillow, blanket), tables (thick top, apron, turned legs),
      three-legged stools, shelves with boards and jars; same heights and spots.
- [x] Trade pieces: bakery clay dome oven, smithy forge with hood and bellows, healer cauldron on a
      tripod over stones, tavern bar with panelled front and bottles; hanging pans, rugs, oratório.
- [x] Collision only through proxy boxes; budget test updated.
Notes:
- **Collision** (`generate_buildings.py`): houses built with `shell` now collide only through
  `Building.col`; `finish()` no longer merges the `floor_interior` mesh. `Building.solid` (a
  `Tee` forwarding every `MeshBuilder` call to `floor` and `col`) draws pieces that collide
  exactly as drawn: floor slab, thresholds, half walls, bread on the counter, fruit stall,
  crates, farm yard, herb beds, chopping block, sacks, bar stock, lantern. Every redrawn piece
  adds the **exact old primitive** to `col` itself (same box/cylinder/sphere, same segments), so
  `_col` is unchanged (268–768 triangles) and the navmesh bakes the same 8145 polygons (the
  `.res` is byte-identical). Cave and tent still collide with their visible meshes. New
  colliding furniture would change the navmesh: Stage 49 added none (a draft's extra farm
  stools were dropped for that reason).
- **Helpers** (all inside their old footprint and under their old top): `bed(x, y, along_y,
  head, blanket)` (legs, posts, headboard at the `head` end = the spot's pillow end, footboard,
  rails, slats, `canvas` mattress, blanket draped over the sides, sheet fold, pillow; top 0.56);
  `table` (top 0.71–0.79, aprons, turned legs of three 6-sided sections, stretchers); `stool`
  (8-sided seat, three splayed legs, rungs); `bench`; `workbench(lo, hi, tools)` (smithy: hammer,
  tongs, vise); `shelf(lo, hi, open_dir, levels, goods)` (back, sides, boards; `goods(f, z,
  span, centre)` fills each board but the top: `_loaves`, `_herb_jars`, `_tavern_bottles`);
  `counter(lo, hi, front, panel_mat)` (plinth, carcass, top overhanging 5 cm, rails, stiles and
  raised fields: bakery counter, tavern bar in `trim_blue`); `clay_oven` (brick plinth with ash
  slot, `clay_oven` dome, arched brick mouth with a glow, iron door, flue to the ceiling under the
  roof chimney); `forge` (hearth with a `stone_dressed` rim round the coal bed, brick hood on two
  back piers into a flue to the ceiling, leather bellows on the hearth's west strip); `anvil`
  (stump, foot, waist, face, heel, horn); `cauldron` (stones, embers, firewood, `bark` tripod,
  chain, pot, rim, brew, bail); static `bottle`, `jar`; `rug` (striped, fringed, 12 mm, visual
  only); `pans` and `oratorio` mount on an east/west inner wall into `walls_ew` (hidden with it;
  0.13 m deep, no proxy).
- **Placement**: pans in the lumberjack and bakery (east walls); oratórios in the healer's and
  farm's (above the bed's head) and the fruit stand's back room; rugs beside the lumberjack's and
  farm's beds, in the healer's house and under a tavern table; mugs and candles on the tavern
  tables, bottles and mugs on the bar. Blankets: `blanket_blue` or `fabric` (red).
- **Palette**: `clay_oven` (pattern `plaster_wall`), `blanket_blue` (`cloth`), `glass_green`,
  `glass_amber`.
- **Cost**: houses 3.4k–17.8k triangles (tavern 17788: roof 9.6k, floor 5.6k; smithy 13.0k;
  bakery 13.7k). `HOUSE_TRIANGLE_BUDGET` raised to 18000, so **Stage 50 must make room in the
  tavern** (or raise it again). `HOUSE_COLLISION_BUDGET` tightened to 800 so detailed meshes
  cannot slip into `_col`. Tour: 60 fps at the border walk; only the two known Bento checks fail.
- `make world` only churned `unique_id`s and sky floats in the wrappers and `main_world.tscn`;
  those were restored, not committed (the models are instanced, so nothing else changes).
