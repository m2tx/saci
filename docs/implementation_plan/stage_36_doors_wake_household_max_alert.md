# Stage 36 — Doors wake the household; max-alert guard duties
GDD: §4.1, §4.3, §8.4 C
- [x] A door is heard inside only by the people of its building (outdoors as before; the guard
      post unchanged); deep sleepers still sleep through it.
- [x] A resident woken by its own door gets up, checks the door and goes back to bed.
- [x] Max alert: one Capital Guard searches the forest by day (07–18) for hidden items, away from
      the cave; the other guard and Tiago's patrols walk a new route round the houses.
- [x] Feed line, GDD and tests.
Notes:
- **Building noises**: `EventBus.building_noise_emitted(origin, radius, intensity, type, building_id)`
  (`noise_emitted` unchanged). `InteractiveDoor.building_id` comes from its ancestor `Building`
  (`find_building_id`); doors outside a building still use `noise_emitted`. `SoundSystem.propagate` /
  `build_event` take an optional `building_id` → `NoiseEvent.building_id` (empty = outdoors).
- **Who hears it**: `SleepComponent.can_hear` (building noise only when `building_id ==
  home_building`, set from `profile.home_building`); `NpcPerception.can_hear` via
  `building_provider` = `NPCBrain.current_building()` (the building of the reached routine spot;
  empty while walking, on routes, the forest search, the wander search or cutting wood): inside
  another building a door is not heard, outdoors it is. `GuardHearingZone` ignores `building_id`.
- **Door check**: `SleepComponent.last_wake_origin`; `NPCBrain._on_woke_up` with a cause in
  `DOOR_SOUNDS` → `check_door(origin)` = INVESTIGATE with `_checking_door` for `door_check_minutes`
  (5) after arriving, then `resume_routine()` (back to bed; rest quality keeps the penalty). Other
  causes (the whistle) still leave the sleeper alert in bed. `is_checking_door()`.
- **House rounds**: `HOUSE_ROUND_POINTS` in `build_main_world.gd` → `RouteMarkers/HouseRoundsRoute/
  HousePoint<i>` (15 points, behind/beside the houses; markers only, navmesh unchanged — `make
  world` rerun).
- **Patrol swap**: `RoutineBlock.max_alert_marker`; `RoutineDecision.decide` uses it for a PATROL
  (block or PATROL fallback) while `security_alert_level == CAPITAL_GUARDS`. Tiago's 08:00, 15:00 and
  17:00 blocks have it. `NPCBrain._routine_changed()` also replans when `is_max_alert()` flips.
  `RoutineResource.get_marker_names()` includes it (so walkability tests cover the route).
- **Forest search**: `RoutineBlock.Action.SEARCH_FOREST` (appended = 10, a work action; no
  `target_marker` needed, `validate()` allows that). `NPCBrain.routine_override` replaces the
  profile's routine. `_start_forest_search()` (WORK + `_forest_searching`, `is_searching_forest()`)
  walks to `pick_forest_point()` (`VillageClearing.random_forest_point(min, max)`, 3–18 m past the
  edge, ≥ `cave_avoid_radius` 15 m from `cave_spot_drop_zone`), pauses `forest_search_pause_minutes`
  (4) and repeats. Spotting items reuses Stage 31/35 (`item_spotted` → `fetch_item`); afterwards
  `resume_routine()` goes back to the forest. The cave stash is plain models, never spotted.
  `EventBus.forest_search_started(npc_id)` once per block → `MSG_GUARD_FOREST_SEARCH` feed line.
- **Data**: `capital_guard_forest_routine.tres` (00 rounds, 07 SEARCH_FOREST, 18 rounds);
  `capital_guard_routine.tres` now walks `HouseRoundsRoute`. `SecuritySystem.forest_routine` (wired in
  `game.tscn`) + `forest_searcher_count` (1): the first guards get the override; `guard_marker` is now
  `HouseRoundsRoute`.
- Not checked in a window yet (door check walk, guard in the trees, house rounds).
- Tests: `tests/test_household_doors.gd`, `tests/test_max_alert.gd`; `test_economy_security` (guards'
  duties), `test_data` (marker list).
