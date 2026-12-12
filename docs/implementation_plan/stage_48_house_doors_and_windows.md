# Stage 48 — Doors and windows
GDD: §3 (windows and doors), §8.3. Shared rules (stages 47–50, house detail pass; extra stages by user request — the houses look
crude at the Stage 38 close camera next to the redrawn forest and characters):
- Collision goes through the simple proxy builder `Building.col` (Stage 47); purely decorative
  detail is visual only. Anything ≥ 0.15 m proud below 2 m height gets a proxy box. The navmesh
  bakes from static colliders, so NPC paths must stay unchanged.
- Details on east/west walls go to `walls_ew` (hidden in 3rd person with it), north/south ones to
  `walls_ns`, eaves/rafters to `roof`.
- Never move spots, openings, footprints, wall heights or furniture top heights.
- Delete extracted textures no `.glb` references any more. Triangle budget test per building.
- [x] `door_panel.glb`: vertical planks, Z-brace ledges, iron strap hinges on the hinge side, ring
      pull and latch; `InteractiveDoor` shows it scaled to the panel size instead of the
      `BoxMesh` (collision box unchanged), tinted per building (`door_color` in buildings.json).
- [x] Windows: two open board-and-batten shutters flat against the outer wall in the trim colour,
      inner sill, frame with a top cornice; nothing inside the opening (peeking unchanged).
- [x] Tests.
Notes:
- **Door panel** (`generate_props.py` `door_panel`, no collision, listed with the decor props):
  1.0 × 2.08 m, origin at the bottom centre, hinge edge −x, outer face +y (Godot −Z = the door's
  outward side). Six upright `door_wood` planks over a thinner core (joints read as grooves),
  Z-brace (two ledges and a diagonal rising away from the hinges) on the inner face, two tapered
  `metal` strap hinges with knuckles and nail heads plus a ring pull and keyhole plate outside, a
  thumb latch with keeper and lift handle inside. 552 triangles (test budget 1500).
  `door_wood` (palette near-white, new pattern `planks_vertical` = `planks` transposed) is the
  only tinted material.
- **`InteractiveDoor`**: `PANEL_SCENE`, `DOOR_MODEL_SIZE` (must match `DOOR_PANEL_WIDTH/_HEIGHT`),
  `TINTED_MATERIAL`; new export `panel_color` (default the old `PANEL_COLOR`). `_build` instances
  the model as the Panel's `Mesh` child, shifted down half the panel height and scaled
  (x, y) to `_panel_size()`; the `door_wood` surfaces get a surface-override duplicate with
  `albedo_color = panel_color`, cached per colour in a static dictionary. The collider box is
  unchanged. `build_main_world.gd` `_add_door` takes the building's `door_color`.
- **`door_color`** (sRGB hex) per house in `BUILDING_STYLE`, written to `buildings.json`
  (lumberjack/farm/smithy natural woods, bakery green, fruit stand brick red, guard post red,
  healer blue, tavern oxblood). Buildings without doors (cave, tent) have none.
- **Windows** (`generate_buildings.py`, in the wall's own builder, visual only, all < 0.1 m
  proud so no proxies): `_frame` adds a two-step cornice over the window lintel;
  `_window_dressing` adds an inner sill (across the wall at the opening bottom, 6 cm into the
  room, with ears; top 2.5 cm above `WINDOW_BOTTOM`) and an apron, both `furniture`; and two
  `_shutter`s in the trim colour hinged at the frame's outer edges: upright boards with 6 mm gaps,
  two battens, `iron_strap` straps and pintles (new palette material: dark iron, `plaster_wall`
  pattern so its rust patches and normal map satisfy the wall normal-map test). `_wall_obstacles`
  lists frames, sills and corner dressing (trim posts, log ends, quoins) along the wall; a shutter
  is `min(width / 2, free gap − 3 cm)` wide (two windows split the wall between them) and is
  skipped below `SHUTTER_MIN_WIDTH` 0.2 m. Today every window gets both shutters (the bakery's two
  north windows share the 0.7 m between their frames: 0.27 m leaves there).
- **Cost**: houses 3.0k–12.7k triangles (tavern 12696, smithy 11304, bakery 11252); `_col`,
  `_roof_col` and the navmesh (8145 polygons) unchanged. Tour: 60 fps at the border walk;
  window peeking and door checks pass; the two Bento checks still fail as before (Stage 45/47).
- Tests: `test_models::test_door_panel_model`, `test_buildings_have_door_colors`,
  `test_windows_have_shutters_and_clear_openings` (both shutters beside every house window, no
  wall vertex inside any opening), `test_doors::test_panel_shows_the_tinted_door_model`.
- Regenerating the props also rewrites some tree/bush `.glb`s byte-for-byte differently
  (bush_a/b, tree_araucaria, tree_ipe, tree_ipe_pink) without any script change; they were
  restored from git, not committed.
