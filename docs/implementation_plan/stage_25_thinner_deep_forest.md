# Stage 25 — Thinner deep forest
GDD: §3
- [x] Lower the thicket density (spacing, bushes); the map border stays closed.
- [x] Rebuild the world; tests and tour screenshots.
Notes:
- `tools/build_main_world.gd`: `THICKET_SPACING` (3.2, 1.2) → (3.4, 2.2), `THICKET_OUTSIDE_SPACING`
  1.5 → 2.4, new `THICKET_BUSH_CHANCE` 0.4 (was a literal 0.6). `main_world_thicket.scn` went from
  1.58 to 1.07 MB. The border is still closed by the `WorldBoundary` wall and the tour's "border"
  check passes. The existing thicket test thresholds (wall gap < 1.6 m, > 500 trunks, wall twice
  as dense as the forest) still hold, so they are unchanged.
- The tour (`make tour`) got two shots: `01h_woodpile` (day view of the shelter and piles) and
  `01i_item_glint` (a twinkle held at its peak over the smithy hammer). It saves screenshots only to a
  folder that exists, and `TOUR_OUT` outside the project did not get files in this environment.
- The smithy hammer moved onto the inner half of the workbench (offset z -0.65 → -0.5): the bench
  pokes through the smithy wall.
