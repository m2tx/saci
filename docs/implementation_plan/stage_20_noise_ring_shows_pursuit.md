# Stage 20 — Noise ring shows pursuit
GDD: §4.1, §8.4 D
- [x] `NPCBrain.Pursuit` (NONE / SEARCHING / CHASING) and `get_pursuit()`.
- [x] HUD noise ring: amber dot and outer ring while someone searches for the Saci, pulsing red
      while someone chases it; unchanged otherwise.
- [x] Tests: ring colours, brain pursuit through chase → lost sight → routine.
Notes:
- SEARCHING = the INVESTIGATE that `_update_chase` starts after `lose_sight_seconds`
  (`_searching_for_player`). A noise heard while searching keeps it SEARCHING; any other
  investigate (guard alert, plain noise) or `resume_routine()` clears it.
- `Hud.get_pursuit()` takes the strongest value over `Npc.GROUP` each `refresh()` and sets
  `NoiseRing.pursuit`; colours are `NoiseRing.searching_color` / `chasing_color`
  (`chase_pulse_rate` 2 Hz). No text, so no new strings.
- Tests: `test_ui::test_hud_shows_world_state`, `test_npc::test_game_scene_npcs_run_routines`.
