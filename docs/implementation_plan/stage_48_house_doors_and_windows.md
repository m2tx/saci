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
- [ ] `door_panel.glb`: vertical planks, Z-brace ledges, iron strap hinges on the hinge side, ring
      pull and latch; `InteractiveDoor` shows it scaled to the panel size instead of the
      `BoxMesh` (collision box unchanged), tinted per building (`door_color` in buildings.json).
- [ ] Windows: two open board-and-batten shutters flat against the outer wall in the trim colour,
      inner sill, frame with a top cornice; nothing inside the opening (peeking unchanged).
- [ ] Tests.
Notes:
