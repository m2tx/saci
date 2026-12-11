# Stage 10 — Forest & texture pass
GDD: §3 (map), §4.2 (forest edge), §6.1 (cave in the forest)
- [x] No road to the cave: the forest trail is gone; the lumberjack's footpath ends at the forest
      edge and the cave sits deep in the trees with only a small entrance clearing.
- [x] Tree variety and detail: broadleaf, yellow and pink ipê, araucária, embaúba and palm trees
      (roots, branches, irregular leaf clumps, fronds), plus bushes and ferns as undergrowth.
- [x] Every model material is textured with colour variation; ground and roads use noise textures.
Notes:
- **Textures** (`blender_scripts/common.py`): `material()` generates a tiling 256² albedo per
  palette key with numpy (bundled with Blender), packs it, and the glTF export embeds it as JPEG.
  The pattern comes from `MATERIAL_PATTERN` (planks, bricks, stones, rock, tiles, thatch, bark,
  leaves, plaster, plain); per-plank/brick/tile brightness and tint jitter gives colour variation.
  Texture seeds are `crc32(name)`, so output is deterministic. `MeshBuilder.to_object` box-projects
  UVs in metres (`TEXTURE_TILE_METRES` = 1.5), so no model needs hand-made UVs.
  Palette colours are linear and converted to sRGB once when written into the image.
- New `MeshBuilder` helpers: `blob` (noise-displaced icosphere), `limb` (tapered cylinder between
  two points), `frond` (double-sided drooping leaf strip).
- New props: `tree_broadleaf` (`tree.glb` stays as an alias), `tree_ipe`, `tree_ipe_pink`,
  `tree_araucaria`, `tree_embauba`, `tree_palm` (all with a 0.3 m trunk `_col` at the origin), and
  `bush_a`, `bush_b`, `fern` with **no collision** (navmesh unchanged). The glb count is now 31.
- **World** (`tools/build_main_world.gd`): `TREE_SCENES` / `UNDERGROWTH_SCENES` are weighted
  dictionaries; forest = 260 trees with 2.8–4.5 m spacing, 260 undergrowth plants, edge slots pick
  random variants (`ForestEdge` still only needs the `Tree`/`Stump` children). `TRAIL_X` became
  `CAVE_APPROACH_X`: it only sets the edge cut order and the footpath. `_in_cave_area` keeps trees
  out of the cave footprint and the clearing in front of the entrance (`CAVE_CLEARING_*`).
  Ground planes use `_ground_material` (world-triplanar `NoiseTexture2D` with a 3-colour ramp).
- Tests: `test_models` covers the new props, the decor props without collision and that sample
  models have albedo textures; `test_main_world::test_cave_is_hidden_in_the_forest` checks no road
  passes the forest edge, ≥ 4 tree kinds, trees around the cave and the undergrowth.
