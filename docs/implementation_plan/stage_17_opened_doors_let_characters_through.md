# Stage 17 — Opened doors let characters through
GDD: §4.1, §8.4 C, §8.5
- [x] Reproduce: an opened door still blocked the Saci (test first).
- [x] Fix the door swing so the Panel's collider and mesh follow the opening.
- [x] Tests: collider matches the swing, the Saci walks through an opened door (both swing
      directions, over the 5 cm threshold step), a closed door still blocks.
Notes:
- **Cause**: `InteractiveDoor` tweened a `Hinge` Node3D and the `Panel` (AnimatableBody3D) was
  its child. An AnimatableBody3D with `sync_to_physics` only takes its *own* transform changes
  and writes the physics state back to the node, so a rotating parent left both the collider
  and the mesh across the doorway.
- **Fix**: no more `Hinge` node. The Panel is a direct child of the door, and the tweened
  `angle_degrees` property sets `panel.transform` as a rotation around the hinge
  (x = -width/2). `InteractiveDoor.hinge` is gone; `panel` is still exposed.
- NPCs still ignore layer 4 and walk through doors (unchanged).
- Tests: `tests/test_doors.gd`.
