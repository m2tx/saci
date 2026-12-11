# Stage 2 — Singletons & data
GDD: §2, §4.2, §4.3, §5, §8.4 A, §8.4 D (RoutineResource), §8.6 step 2
- [x] `EventBus` (`noise_emitted`, `item_stolen`, `item_deposited`, `firewood_changed`,
      `alert_level_changed`, `npc_woke_up`, ...).
- [x] `TimeManager`: configurable scale (default 1 real min = 1 game hour), `hour_changed`,
      `day_phase_changed` (DAWN/DAY/DUSK/NIGHT), day counter, pause/time-skip for debugging.
- [x] `WorldState`: `firewood_stock` (0–100, cut threshold 40), `forest_edge_progress`,
      `security_alert_level` (0–2), `stolen_items`; signals on change.
- [x] `ItemData` resource (id, display-name key, relevance weight, owner NPC id) + `.tres` for each item.
- [x] `RoutineResource` / `RoutineBlock` (`start_hour`, `target_marker`, `action_state`,
      `required_item_id`) + `.tres` for the 9 NPCs from GDD §5 (sleep hours and depth profile per NPC).
- [x] `NpcProfile` resource (id, display-name key, time_to_deep_sleep, tiredness factor).
- [x] Tests: time phases, firewood clamping/thresholds, alert level transitions, all 9 routines load.
Notes:
- Autoloads (`src/autoload/`, registered in project.godot): `EventBus`, `TimeManager`,
  `WorldState`. They exist in headless `--script` test runs too, but are not in the tree yet
  during `_initialize`, so never gate logic on `is_inside_tree()`.
- `EventBus` signals: `noise_emitted(origin, radius, intensity, source_type)`, `item_stolen(id)`
  (picked up), `item_deposited(id)` (in cave), `item_missing_noticed(id, npc_id)`,
  `firewood_changed(stock, previous)`, `forest_edge_changed(progress)`, `cave_exposed()`,
  `alert_level_changed(level, previous)`, `npc_woke_up(npc_id, cause)`,
  `player_spotted(npc_id, position)`. Add new cross-system signals here.
- `TimeManager`: game minutes in `total_minutes`; starts day 1 06:00. Signals `hour_changed`,
  `day_phase_changed` (DAWN 5–7, DAY 7–17, DUSK 17–19, NIGHT 19–5), `day_changed`,
  `time_advanced(game_minutes)` (use it for sleep accumulation / consumption).
  `advance_minutes()` emits every crossed hour, so `skip_to_hour()` never skips routine blocks.
  `real_seconds_per_game_hour` (default 60) and `paused` for debugging.
- `WorldState`: setters clamp and emit on EventBus; `reset()` restores a new game and emits.
  Enums `AlertLevel {NORMAL, HEIGHTENED, CAPITAL_GUARDS}`, `FirewoodLevel {LOW <40, MEDIUM, FULL >=70}`.
  Helpers: `consume_firewood`, `add_firewood`, `needs_firewood`, `advance_forest_edge`,
  `is_cave_exposed` (>= 1.0), `raise_alert`/`lower_alert`, `deposit_item`, `is_item_stolen`.
  Escalation rules by item relevance are Stage 7.
- Resources: `ItemData` (`src/world/item_data.gd`), `RoutineBlock`, `RoutineResource`,
  `NpcProfile` (`src/npcs/`). Data in `assets/data/{items,routines,npcs}/*.tres`; edit them in
  the editor (they were generated once, no generator is kept).
- NPC ids: bento, joaquim, tiago, clara, otto, zulmira, tadeu, bia, ze. Load
  `assets/data/npcs/<id>.tres` (NpcProfile → routine, home_building, sleep profile, color).
- Item ids: lumberjack_axe (relevance 7), guard_lantern (5), fruit_scale (3), fruit_crate (2),
  bread (1); each points to its prop .glb in `model`.
- `RoutineBlock.Action`: SLEEP, IDLE, WORK, PATROL, GATHER, DELIVER, SOCIALIZE, CUT_WOOD.
  Blocks are sorted; the last one wraps past midnight. Bento's 07:00 CUT_WOOD block has
  `condition = FIREWOOD_LOW`, `required_item_id = lumberjack_axe` and a fallback to IDLE at
  `lumberjack_house_spot_chopping_block` (GDD §8.4 D).
- Routine targets are building spot markers from Stage 1 (`<building>_spot_<label>`) plus four
  world markers that **Stage 3 must create** with these exact node names: `ForestCutMarker`,
  `ForestEdgeHerbsMarker`, `PlazaMarker`, `VillagePatrolRoute` (parent of patrol points).
  `tests/test_data.gd` checks every routine marker is one of these.
- Bakery got a second bed (`bakery_spot_bed_helper`) for Bia. Tiago has no bed: he sleeps
  (light, `time_to_deep_sleep_hours = 8`) at `guard_post_spot_seat`.
- Display names, roles, items and day phases are in `strings.csv` (`NPC_*`, `ROLE_*`, `ITEM_*`, `PHASE_*`).
