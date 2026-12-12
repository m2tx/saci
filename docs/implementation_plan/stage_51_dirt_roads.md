# Stage 51 — Dirt roads with irregular edges
GDD: §3 (map), §6.11. Extra stage by user request: the street, plaza, farm road and footpath are
flat rectangles (`PlaneMesh` in `_build_ground`, `tools/build_main_world.gd`); they should read as
trodden dirt with an irregular outline.
- Same centre lines and mean widths as the old planes, so torch posts (z ±3.2; the farm road one at
  x 24.6), doors, routine spots and the patrol keep their relation to the road. Roads stay visual
  only (no collider): the navmesh must not change.
- Deterministic: noise from `FastNoiseLite` seeded with `FOREST_SEED`.
- [ ] Roads built from **centre lines** with a noisy width instead of rectangles: street
      (x −40…40, z 0, mean width 5), farm road (x 27, z 1…23, mean width 3), footpath
      (x `CAVE_APPROACH_X`, z −14 to the forest edge, mean width 1.6, small lateral wobble) and
      the plaza as a noisy blob round (−2, 1), about 14×10. Width varies with low-frequency noise
      (±15 %) plus fine jitter (vertices every ~0.5 m); the street's ends taper into the grass.
- [ ] Outlines united with `Geometry2D.merge_polygons` (no overlapping planes, no z-fighting) and
      meshed with `_polygon_mesh` at y 0.02 as `Roads/<Name>` nodes, with `_ground_material` dirt.
- [ ] **Soft edge**: a ~0.8 m feather ring (outline grown with `offset_polygon`, triangulated with
      `triangulate_delaunay`, triangles kept by centroid between the inner and outer outline) whose
      vertex alpha goes 1 → 0, same dirt texture with alpha transparency, so the dirt fades into
      the grass instead of ending on a hard line.
- [ ] Darker **wheel ruts** along the street and farm road (two thin noisy strips), short worn
      trails from each front door to the nearest road (door positions from buildings.json +
      `LAYOUT`) and a few bare-earth patches near the plaza edge. Visual only.
- [ ] Tests: `test_cave_is_hidden_in_the_forest` reads each road's mesh AABB instead of
      `PlaneMesh.size`; new test that the roads are not rectangles (outline vertex count, width
      variance along the street) and that no torch post stands on the street's dirt; navmesh
      polygon count unchanged.
Notes:
