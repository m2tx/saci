# Stage 26 — NPC stamina; guards search at random
GDD: §4.4
- [x] Remove the forest slowdown; NPCs run on stamina and walk while winded until it refills.
- [x] Guards (`NpcProfile.is_guard`) get more stamina (`NpcProfile.stamina_seconds`).
- [x] After losing the Saci (pursuit SEARCHING): villagers look briefly and resume the routine;
      guards walk between random points around where it was lost, then give up.
- [x] GDD note and tests.
Notes:
- **Stamina** (`src/npcs/npc.gd`): `stamina` (real seconds, full = `profile.stamina_seconds`: 5 for
  villagers, 12 for Tiago and the capital guard) drains while `moving and is_sprinting()` and refills
  at `stamina_recovery_rate` 0.5/s otherwise. Empty → `winded`, which clears only on a full bar.
  `is_sprinting()` = `running and not winded`; `get_move_speed()` = run (3.8) if sprinting, else walk
  (2.2), anywhere. Routines never run, so only chases use stamina. `NpcAppearance` plays run/walk by
  `is_sprinting()`. `is_in_forest()` stays (unused by speed now).
- **Search** (`src/npcs/npc_brain.gd`): `start_player_search(point)` (used by both chase-ending
  branches of `_update_chase`) = an INVESTIGATE with `_searching_for_player`, `_search_center` and
  `_search_minutes`. Villagers: `resume_routine()` `player_search_minutes` (8) after arriving.
  Guards: every `guard_search_pause_minutes` (3) after arriving, `pick_search_point()` (uniform in a
  `guard_search_radius` 10 m disc, `floor_point`-snapped, night forest clamped to the edge by
  `_walk_to_investigate`), walked not run; after `guard_search_minutes` (45) total, the routine. A
  noise while searching moves the search there (timer kept). Plain noise/guard-alert investigations
  still use `investigate_minutes`.
- Tests: `tests/test_npc_stamina.gd`; `test_forest_escape.gd` lost its slowdown test.
