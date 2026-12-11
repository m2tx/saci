# Stage 19 — Rare rain; doused torches relit by the guard
GDD: §5 (Tiago), §6.11, §8.4 A
- [x] `WeatherManager` autoload: small daily chance of a few hours of rain (seedable).
- [x] Rain visuals (particles, clouds, darker light) and a mild stealth bonus (noise masking,
      shorter NPC sight).
- [x] Rain douses the outdoor torches; they stay out until Tiago relights them at the end of
      the next afternoon (routine block `LIGHT_TORCHES`, `TorchRoute`).
- [x] GDD and strings updated; tests for weather, torches and the guard routine.
Notes:
- **`WeatherManager`** (`src/autoload/weather_manager.gd`, after `TimeManager`): rolls each
  day's shower at midnight (`rain_chance_per_day` 0.08, 2–5 h, start 00–22h; the first day
  never rains in the first game hour) and switches on `hour_changed`. `start_rain(hours)` /
  `stop_rain()` for debugging and tests, `set_seed()`. `random_weather = false` turns the
  rolls off: **`tests/run_tests.gd` does that** so random showers never change NPC senses
  mid-test.
- **Stealth**: `SoundSystem.masking_at` starts from `WeatherManager.get_noise_masking()` (0.15
  while raining; the strongest masking wins, as with emitters); `NpcPerception.get_view_distance`
  multiplies by `get_view_factor()` (0.8).
- **Visuals**: `MainWorld/RainEffect` (`src/world/rain_effect.gd`): GPUParticles3D streaks
  that follow the camera, plus a follow-camera heightfield collider so drops stop on roofs and
  the ground. `DayNightCycle.rain_amount` eases over `RAIN_FADE_SECONDS` (6 real s) and dims
  the sun/moon (×0.3) and ambient (×0.75), greys the ambient, thickens the fog (0.025) and drives
  the sky shader's new `rain` uniform and `cloud_coverage` (→ 1). No rain sound yet (no audio
  assets in the project).
- **Torches**: an exposed `Torch` douses itself when `weather_changed` says RAIN (by day too,
  and at `_ready` if it is already raining). `WorldState.get_doused_torches()` /
  `needs_torch_relight()` (doused torches and not raining).
- **Guard**: `RoutineBlock.Action.LIGHT_TORCHES` (8) and `Condition.TORCHES_DOUSED` (2), both
  added at the end of their enums because routines store integers. Tiago's routine has a 17:00
  block → `TorchRoute` (fallback: PATROL `VillagePatrolRoute`, as before). The condition is
  only checked when the block starts (or on a replan after an interruption), so rain that stops
  after 17:00 waits for the next day. `NPCBrain`: on the torch route it starts at the first point
  with a doused torch in `torch_reach` (3 m), relights it on arrival (never in the rain), waits
  `light_torch_minutes` (3) and walks to the next doused one; when none are left it replans
  (→ patrol).
- `TorchRoute` (`RouteMarkers/TorchRoute/TorchPoint<i>`, generated): one point
  `TORCH_ROUTE_OFFSET` (1.2 m) from each torch, towards the plaza, sorted west → east.
- HUD: the clock shows "· Chuva" while it rains (`HUD_CLOCK_WEATHER`, `WEATHER_RAIN`).
- Tests: `tests/test_weather.gd` (rolls, clock, dousing, stealth, routine decision, Tiago relighting
  every torch in the game scene), `test_ui` clock text.
