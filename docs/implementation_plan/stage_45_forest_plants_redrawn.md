# Stage 45 — Forest plants, canopies and trunks redrawn
GDD: §3 (map), §4.2 (forest edge). Extra stage (user request): the forest models (Stage 10) look
crude at the Stage 38 close camera. Stylized solid volumes, no alpha leaf cards.
- [x] `MeshBuilder`: per-primitive smooth shading, `branch` (continuous tube along a polyline),
      `leaf_clump` (lit top / shaded underside), `leaf` (folded double-sided leaf), fronds with
      leaflets; other props stay byte-identical.
- [x] Trees redrawn (same names and trunk collider): smooth flared trunks, curved buttress roots,
      two-level branching, crowns of many layered clumps; araucária cups, embaúba palmate
      leaves, palm fronds with leaflets.
- [x] Undergrowth redrawn (`bush_a`, `bush_b`, `fern`) plus new `plant_taioba`, `plant_banana`,
      `grass_tuft` in the forest and thicket mix.
- [x] Triangle budget test for forest plants (trees ≤ 3000, undergrowth ≤ 1000).
Notes:
- **`MeshBuilder`** (`blender_scripts/common.py`): `cylinder`/`sphere` take `smooth` (default off, so
  every other prop rebuilt byte-identical). `branch(points, radii, mat, segments, wobble, seed)`: one
  smooth tube along a polyline (parallel-transported rings, flat caps). `leaf_clump(center, radius,
  tones, ...)`: smooth noisy icosphere whose faces take the shade / mid / sun material of `tones` by
  their height on the undisplaced sphere (wavy bands; a per-face-normal rule gave a triangle
  checkerboard). `leaf(base, yaw, pitch, length, width, mat, droop, fold, steps, shape)` with shapes
  `lance`, `heart`, `blade`; `pinnate(...)` = thin `frond` midrib + paired `leaf` leaflets.
  `polyhedron` now returns its faces.
- **Palette**: `tree_bark` (new `bark_ridged` pattern: furrows, lichen accent, normal 4.5), `moss`,
  `leaves_shade`, `leaves_sun`, `leaves_ipe_dark`, `leaves_ipe_pink_dark`, `needles`, `leaves_broad`,
  `banana_leaf`, `banana_stem`, `grass_tuft`, `flower_white`. `bark` itself is unchanged (stumps
  inside buildings, the shelter and the torch still use it); tree colliders still name `bark`.
- **Trees** (`generate_props.py`): `_trunk` (flared foot from 0.1 m under the ground, gentle S-curve,
  returns centre-line points/radii), `_along`, `_roots` (curved, tapering into the ground), `_bough`
  (bowed branch), `_moss`. Crowns: broadleaf 4 big + 6 small clumps on two-level branching; ipês an
  open vase crown with flower clumps and a little green under; araucária 21 needle cups on
  whorls; embaúba 5 branches × 3 palmate leaves (7 lobes each); palm ridged trunk, 10 pinnate fronds
  and 3 dry hanging ones. `tree_stump` uses the same flared bark and roots. Heights unchanged.
- **Undergrowth**: `bush_a`, `bush_b` (with flowers), `fern` (11 pinnate fronds + fiddlehead), new
  `plant_taioba`, `plant_banana`, `grass_tuft` (no collision), weighted into `UNDERGROWTH_SCENES`
  (also used beside thicket trees). `assets/models/props` now holds 42 glbs.
- **Cost**: trees 1480–2680 triangles (were 440–1290), undergrowth 180–900, 4–6 materials per tree.
  The tour's forest-border walk still runs at 60 fps. Stale extracted textures of the old materials
  were deleted.
- Tests: `test_models::test_forest_plant_budget`; the new plants in `DECOR_PROPS`; `fern` and
  `plant_taioba` in the textured-material sample.
- Pre-existing, not from this stage: the tour's "Bento asleep at 21:30" and "whistle next to Bento's
  bed" checks fail on the previous commit too.
