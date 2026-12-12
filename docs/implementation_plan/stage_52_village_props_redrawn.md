# Stage 52 — Village props redrawn
GDD: §6.11, §8.3. Extra stage by user request: the Stage 18 village props (`generate_props.py`)
are still box-level art next to the redrawn forest, characters and houses.
- Same footprints, heights and **colliders** as Stage 18: navmesh and
  `test_village_props_clear_of_doors_and_spots` unchanged; `VILLAGE_PROPS` placements untouched.
- `torch_post` keeps `TORCH_FLAME_HEIGHT` 2.3 (mirrored in `build_main_world.gd`); the woodpile
  shelter keeps `WOODPILE_DECK_HEIGHT` and its post layout.
- Every piece a closed solid; delete extracted textures no `.glb` references any more; triangle
  budget per prop.
- [ ] Barrels: stave segments with grooves and a real bulge, iron hoops with rivets, plank lid
      with a rim; `barrel_stack` rests the lying barrel on wooden chocks.
- [ ] Crates: separate planks with gaps, frame battens, a diagonal brace per face, nail heads;
      `crate_stack` slightly offset and rotated.
- [ ] Hay bale: rounded edges, ragged straw tufts at the ends, two twine loops. Sack pile: lumpy
      sacks with gathered, tied necks and a little spilled grain.
- [ ] Water trough: plank trough on two trestle legs (or a hollowed log), water surface and a
      darker wet rim. Cart: spoked wheels with rim and hub, slatted side rails, shafts with a
      crossbar resting on a prop stick, sacks and a coil of rope.
- [ ] Torch post: hewn post with iron bands, stone footing, forged bowl on twisted supports with
      charcoal. Woodpile shelter: round log posts with knee braces, purlins under the thatch.
- [ ] Tests: `test_models` per-prop triangle budget for these props (≤ 3000 each, cart ≤ 5000);
      colliders unchanged.
Notes:
