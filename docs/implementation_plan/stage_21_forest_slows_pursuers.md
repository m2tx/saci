# Stage 21 — Forest slows pursuers; at night they stay out
GDD: §3, §4, §5
- [x] `VillageClearing` node (meadow polygon) with `is_in_forest`, `forest_depth`, `edge_point_towards`.
- [x] NPCs move slower in the forest (run ×0.6, walk ×0.8).
- [x] At night villagers stop chases/investigations at the forest edge; guards go in only a few metres
      (`NpcProfile.night_forest_reach`).
- [x] GDD note and tests.
Notes:
- **`VillageClearing`** (`src/world/village_clearing.gd`, group `village_clearing`,
  `VillageClearing.find(node)`): `MainWorld/VillageClearing`, its `polygon` is the builder's
  `VILLAGE_CLEARING`. Everything outside it is forest (the forest-edge band and Zulmira's herb
  marker too). `forest_depth` > 0 in the forest; `edge_point_towards` = closest outline point,
  `EDGE_INSET` (1 m) on the meadow side. Without a clearing (bare test scenes) nothing is forest.
- **Speed**: (removed in Stage 26, replaced by stamina) `Npc.get_move_speed()` × `forest_run_factor`
  0.6 / `forest_walk_factor` 0.8 while `Npc.is_in_forest()`.
- **Night** (`TimeManager.is_night()`, NIGHT phase only): `NPCBrain.forest_forbids(point)` =
  `forest_depth(point) > profile.night_forest_reach` (0 villagers, 8 m Tiago and the capital
  guard). A chase whose target is forbidden becomes an INVESTIGATE at the edge point (pursuit
  SEARCHING, `investigate_minutes` looking at the trees, then the routine). `investigate()` clamps
  any forbidden point to the edge (noises, guard alerts). Seeing the Saci in forbidden forest
  only turns the NPC to face it (no chase, no `player_spotted`). Routine moves are not clamped.
- `make world` rewrites every wrapper/scene `unique_id` (churn only).
- Tests: `tests/test_forest_escape.gd`.
