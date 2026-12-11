# Stage 18 — Village props and fire torches
GDD: §2, §6.10, §6.11, §8.3
- [x] New low-poly props with collision: barrels, crates, hay bale, water trough, cart, sacks.
- [x] Place them around the village (tavern, farm, smithy, market) clear of roads, doors and routes.
- [x] Street lamps become fire torches (`torch_post` prop + runtime `Torch` node: flickering
      light and flame); tavern lamp posts become torch posts. No electricity in the village.
- [x] Tests: props in the models list, torches on at dusk/night, off by day.
Notes:
- **Props** (`generate_props.py`, static with box/cylinder colliders): `barrel`, `barrel_stack`,
  `crate`, `crate_stack`, `hay_bale`, `water_trough`, `cart`, `sack_pile`, `torch_post`. New
  materials `sack`, `water`. `torch_post`'s bowl top is `TORCH_FLAME_HEIGHT` = 2.3 m (mirrored
  in `build_main_world.gd`).
- **Placement**: `VILLAGE_PROPS` in `tools/build_main_world.gd` (`[name, position, yaw,
  optional y offset]`) → `MainWorld/VillageProps/<Name>_<n>`. Their `_col` bodies are layer 1,
  so they are in the navmesh. `test_village_props_clear_of_doors_and_spots` keeps each prop
  1.8 m from every door, building spot and route marker; the routine walkability test still passes.
- **Torches**: `src/world/torch.gd` (`class_name Torch`, group `torches`) builds an OmniLight3D
  (noise flicker), a GPUParticles3D flame and an emissive ember at runtime. `lit = dusk/night
  and not doused`; `douse()`/`relight()` and `doused_changed` are ready for Stage 19; `exposed`
  marks torches rain can reach (all of them for now). It turns off shadow casting on its parent's
  meshes (the post's bowl would shadow the ground under the flame).
- `MainWorld/StreetTorches/TorchPost<i>/Torch`: the six `TORCH_POSTS` plus the two
  `TAVERN_TORCHES` by the tavern door. The tavern model lost its baked lamp posts and the old
  `StreetLamps`/tavern `NightLight`s are gone; only the guard post lantern is still a `NightLight`.
- Tests: `test_main_world::test_street_torches`, `test_village_props_clear_of_doors_and_spots`,
  `test_day_night_lighting` (lantern only), `test_models` `STATIC_PROPS`.
