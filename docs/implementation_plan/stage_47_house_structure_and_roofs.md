# Stage 47 — House structure and roofs
GDD: §3 (map), §8.3 (buildings). Shared rules (stages 47–50, house detail pass; extra stages by user request — the houses look
crude at the Stage 38 close camera next to the redrawn forest and characters):
- Collision goes through the simple proxy builder `Building.col` (Stage 47); purely decorative
  detail is visual only. Anything ≥ 0.15 m proud below 2 m height gets a proxy box. The navmesh
  bakes from static colliders, so NPC paths must stay unchanged.
- Details on east/west walls go to `walls_ew` (hidden in 3rd person with it), north/south ones to
  `walls_ns`, eaves/rafters to `roof`.
- Never move spots, openings, footprints, wall heights or furniture top heights.
- Delete extracted textures no `.glb` references any more. Triangle budget test per building.
- [ ] `Building.col` collision proxy: `<name>_col` built from simple boxes (walls, floor,
      furniture), `<name>_roof_col` from the plain roof prism.
- [ ] Gable roofs redrawn (same footprint, overhang and rise): slabs with thickness and a flat
      ceiling, fascia/verge boards, rafter ends under the eaves, ridge cap; tile roofs with
      capa-canal courses, thatch with a thick rounded eave and fringe; gable tympanum with a vent.
- [ ] Walls: top beam (frechal), crossed log ends at the lumberjack's corners, quoins on the
      smithy; chimneys with a corbel band and cap.
- [ ] Door canopies on brackets (no posts) over the bakery, healer and tavern front doors; flush
      stone thresholds at doors; fruit stand awning with a scalloped, striped edge.
- [ ] Tests: building triangle budget, simple `_roof_col`, bounded `_col`.
Notes:
