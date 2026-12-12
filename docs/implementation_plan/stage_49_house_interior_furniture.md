# Stage 49 — Interior furniture
GDD: §6 (building contents), §8.3. Shared rules (stages 47–50, house detail pass; extra stages by user request — the houses look
crude at the Stage 38 close camera next to the redrawn forest and characters):
- Collision goes through the simple proxy builder `Building.col` (Stage 47); purely decorative
  detail is visual only. Anything ≥ 0.15 m proud below 2 m height gets a proxy box. The navmesh
  bakes from static colliders, so NPC paths must stay unchanged.
- Details on east/west walls go to `walls_ew` (hidden in 3rd person with it), north/south ones to
  `walls_ns`, eaves/rafters to `roof`.
- Never move spots, openings, footprints, wall heights or furniture top heights.
- Delete extracted textures no `.glb` references any more. Triangle budget test per building.
- [ ] Beds (legs, headboard, mattress, pillow, blanket), tables (thick top, apron, turned legs),
      three-legged stools, shelves with boards and jars; same heights and spots.
- [ ] Trade pieces: bakery clay dome oven, smithy forge with hood and bellows, healer cauldron on a
      tripod over stones, tavern bar with panelled front and bottles; hanging pans, rugs, oratório.
- [ ] Collision only through proxy boxes; budget test updated.
Notes:
