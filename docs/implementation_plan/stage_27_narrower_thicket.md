# Stage 27 — Narrower thicket
GDD: §3
- [x] Halve the dense band inside the map border; the border stays closed.
- [x] Keep the walkable forest as dense over its larger area; the cave mouth stays hidden.
- [x] Rebuild the world; tests and tour.
Notes:
- `tools/build_main_world.gd`: `THICKET_INSIDE` 18 → 9 m (the 3.4 → 2.2 m trunk gradient now spans
  the last 9 m; the walkable forest, undergrowth and navmesh bake area grow by 9 m on each side).
  `FOREST_TREE_COUNT` 430 → 560 and `UNDERGROWTH_COUNT` 440 → 570 keep the density (~0.019 trees/m²).
  `main_world_thicket.scn` 1.07 → 0.97 MB; the navmesh grew (more forest to walk).
- With the new scatter only 5 trees stood near the cave mouth (test wants ≥ 8): the first
  `CAVE_COVER_TREES` (12) forest trees are now placed within `CAVE_COVER_RADIUS` (14 m) of the cave
  clearing, so the cave stays hidden regardless of the seed.
- Thicket test thresholds unchanged and passing; the tour's border check passes (the Saci stops
  ~8 m before the wall).
