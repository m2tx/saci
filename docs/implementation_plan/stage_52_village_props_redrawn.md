# Stage 52 — Village props redrawn
GDD: §6.11, §8.3. Extra stage by user request: the Stage 18 village props (`generate_props.py`)
are still box-level art next to the redrawn forest, characters and houses.
- Same footprints, heights and **colliders** as Stage 18: navmesh and
  `test_village_props_clear_of_doors_and_spots` unchanged; `VILLAGE_PROPS` placements untouched.
- `torch_post` keeps `TORCH_FLAME_HEIGHT` 2.3 (mirrored in `build_main_world.gd`); the woodpile
  shelter keeps `WOODPILE_DECK_HEIGHT` and its post layout.
- Every piece a closed solid; delete extracted textures no `.glb` references any more; triangle
  budget per prop.
- [x] Barrels: stave segments with grooves and a real bulge, iron hoops with rivets, plank lid
      with a rim; `barrel_stack` rests the lying barrel on wooden chocks.
- [x] Crates: separate planks with gaps, frame battens, a diagonal brace per face, nail heads;
      `crate_stack` slightly offset and rotated.
- [x] Hay bale: rounded edges, ragged straw tufts at the ends, two twine loops. Sack pile: lumpy
      sacks with gathered, tied necks and a little spilled grain.
- [x] Water trough: plank trough on two trestle legs (or a hollowed log), water surface and a
      darker wet rim. Cart: spoked wheels with rim and hub, slatted side rails, shafts with a
      crossbar resting on a prop stick, sacks and a coil of rope.
- [x] Torch post: hewn post with iron bands, stone footing, forged bowl on twisted supports with
      charcoal. Woodpile shelter: round log posts with knee braces, purlins under the thatch.
- [x] Tests: `test_models` per-prop triangle budget for these props (≤ 3000 each, cart ≤ 5000);
      colliders unchanged.
Notes:
- All in `blender_scripts/generate_props.py`, "village clutter" section. New helpers:
  `_transformed(m, build, matrix)` (runs a builder and moves only the vertices it added: rotated
  crates, the lying barrel, wheels, tilted sack necks), `_place`, `_lathe` (solid of revolution,
  or a closed section with `loop=True`), `_hoop`, `_ring_solid` (capped solid through vertex
  rings), `_nail`, `_rounded_section`, `_hewn_post`, `_twisted_bar`; `_stave_barrel`, `_chock`,
  `_crate`/`_crate_face`, `_sack`, `_wheel`. The module now imports `bmesh` and `mathutils`.
- Barrel: 14 staves (flat-faced, 7 mm grooves over a darker `floor_wood` core), bulge radius
  0.255 → 0.3, four `iron_strap` hoops whose vertices sit on the stave edges (offset hoops sank
  between staves and looked dashed), rivets, three-plank lid 6 cm below the rims.
  `barrel_stack` uses a lighter barrel (11 staves, 3 hoops, 2 rivets) to stay under 3000; the
  lying barrel rests across both rims with four wedge chocks.
- Crate: corner posts, three gapped planks per face over a dark core, proud top/bottom battens,
  a diagonal brace (alternating), nail heads, gapped lid; `crate_stack` crates turned −3°, 5°,
  11° (inside the unchanged collider within ~1.5 cm).
- Hay bale: rounded-section loft with chamfered ends, 34 straw tufts per cut end, stray straws,
  two `leather` twine loops. Sack pile: noisy `blob` sacks, gathered necks with ruffled tops,
  cord ties and loose ends, spilled grain (`bread`). Trough: plank trough on two splayed
  trestles, iron end straps, water 8 cm below the rim, dark (`bark`) wet band, `mud` patch.
  Cart: 10-spoke wheels with felloe, iron tyre and banded hub; plank bed on two beams; slatted
  rails; shafts + crossbar on a forked prop stick; two sacks and a rope coil (`branch` helix).
  Torch post: hewn 8-facet post, three bands, stone footing (blobs), forged thin-walled bowl
  with rim at `TORCH_FLAME_HEIGHT`, four twisted supports, ash bed and charcoal lumps. Woodpile
  shelter: round log posts, log plates, three rafters, four purlins under the thatch, knee
  braces; deck, roof slab and `WOODPILE_DECK_HEIGHT` unchanged.
- Colliders: the `col.*` calls are untouched; `test_village_prop_budget_and_colliders` pins each
  collider's triangle count and AABB. Navmesh not rebuilt (nothing it parses changed).
- Triangles: barrel 1624, barrel_stack 2870, crate 744, crate_stack 2232, hay_bale 1164,
  sack_pile 1244, water_trough 488, cart 2848, torch_post 1408, woodpile_shelter 576.
- Textures: deleted the now unreferenced `barrel_metal`, `barrel_stack_metal`, `cart_metal`,
  `torch_post_metal` and `torch_post_bark` extracts; new extracts for `iron_strap`,
  `floor_wood`, `bark`, `rock_dark`, `mud`, `leather`, `bread`, `fence` where now used.
- Running `generate_props.py` also rewrites a few tree/bush `.glb`s with different bytes (not
  byte-stable); those were restored. Reimports add new default keys to `.import` files (newer
  Godot); those were left out of the commit.

