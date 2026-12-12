# Stage 50 — Exterior details
GDD: §3 (map), §6, §8.3. Shared rules (stages 47–50, house detail pass; extra stages by user request — the houses look
crude at the Stage 38 close camera next to the redrawn forest and characters):
- Collision goes through the simple proxy builder `Building.col` (Stage 47); purely decorative
  detail is visual only. Anything ≥ 0.15 m proud below 2 m height gets a proxy box. The navmesh
  bakes from static colliders, so NPC paths must stay unchanged.
- Details on east/west walls go to `walls_ew` (hidden in 3rd person with it), north/south ones to
  `walls_ns`, eaves/rafters to `roof`.
- Never move spots, openings, footprints, wall heights or furniture top heights.
- Delete extracted textures no `.glb` references any more. Triangle budget test per building.
- [ ] Flower pots/boxes on window sills, benches beside some doors (proxy collision, clear of
      doors, roads, the patrol and noise/stone spots), decorative wall lanterns, iconic hanging
      trade signs without text (bread, horseshoe, mug, leaf), farm clothesline, rain barrels.
- [ ] Navmesh and door-reach tests unchanged; budget test updated.
Notes:
