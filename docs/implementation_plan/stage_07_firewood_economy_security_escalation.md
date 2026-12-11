# Stage 7 — Firewood economy & security escalation
GDD: §2 pillar 4, §4.2, §4.3
- [x] Bakery oven consumes firewood daily; lumberjack restocks after cutting.
- [x] `FirewoodDepot` swaps full/medium/low visuals from `firewood_changed`.
- [x] Cutting raises `forest_edge_progress` and removes edge trees; at threshold the cave is exposed (fail/warning state).
- [x] `SecuritySystem`: sum relevance of stolen items → alert levels; level 2 spawns Capital Guards for a limited period, then decays.
- [x] Bia spreads rumors (raises attention); Zulmira notices folk signs (flavor + small alert).
- [x] Tests: consumption over N days, threshold → cut, relevance → alert level, guard timeout.
Notes:
- New nodes in `game.tscn`: `FirewoodDepot` (Node3D) and `Systems/{FirewoodEconomy, SecuritySystem}`.
  Bia's scene adds a `RumorSpreader` child, Zulmira's a `FolkSignWatcher` child.
- `FirewoodEconomy` (`src/systems/firewood_economy.gd`): the oven burns
  `oven_daily_consumption = 15` units over a 3 h shift (`oven_hours` 4–7), **only while Dona
  Clara is in WORK at `bakery_spot_oven`** (found in group `npcs` by `baker_npc_id`), so a Clara
  kept awake (work blocked) burns nothing. With no baker in the tree, or for a single
  `time_advanced` longer than `max_live_minutes = 60` (big skips, NPCs do not simulate those),
  it burns by the schedule (`scheduled_minutes_between`). Fractions carry in `burn_carry`.
  From a new game (70, day 1 06:00) the stock is 65 / 50 / 35 at 07:00 on days 1–3, so Bento
  cuts on **day 3**. On `EventBus.wood_cut(npc_id, hours)`: +8 firewood and +0.05 forest
  progress per hour, applied right away (no carrying to the depot). Bento's 07–12 cut = 5 h =
  +40 units and +0.25 progress (≈ 10 of the 38 edge trees), so the 4th full cut exposes the cave.
- Cave threat: `WorldState.CAVE_WARNING_PROGRESS = 0.75` → `EventBus.cave_threatened(progress)`
  once (`is_cave_threatened()`); 1.0 → `EventBus.cave_exposed` (the fail state). **Nothing
  happens on exposure yet beyond the signal**: Stage 8 shows the warning / game-over message,
  Stage 9 decides whether the run ends.
- `FirewoodDepot` (`src/world/firewood_depot.gd`): one `Pile<i>` at each
  `firewood_depot_spot_pile_<i>` with `Full`/`Medium`/`Low` model children;
  `state_for_stock()` → FULL ≥ 70, MEDIUM ≥ 40, LOW > 0, EMPTY at 0 (all hidden). Hidden models
  are `PROCESS_MODE_DISABLED`, so their collision goes away. The piles collide (layer 1) but sit
  behind the depot's check spot, off the NPC paths; the navmesh is unchanged.
- `SecuritySystem` (`src/systems/security_system.gd`, Node3D) owns `attention` (float, not in
  WorldState; `reset()` clears it) and writes `WorldState.security_alert_level`.
  Attention sources: `item_stolen` → + `ItemData.relevance` (every pickup, so re-stealing a
  forged axe counts again), `rumor_spread` → + relevance × 0.5, `folk_sign_noticed` → +1,
  `player_caught` → +2 (this is the catching consequence for now; the Saci keeps its item).
  Levels: ≥ 5 HEIGHTENED, ≥ 10 CAPITAL_GUARDS. Decay 2 per game day (paused while guards are
  here). At 10 it spawns `guard_count = 2` `src/npcs/capital_guard.tscn` (an Npc with
  `assets/data/npcs/capital_guard.tres`, one 24 h PATROL block on `VillagePatrolRoute`, no sleep)
  as its children, spread over the patrol points, ids `capital_guard_0/1`, for
  `guard_duration_hours = 24`; then frees them, sets attention to 5 (HEIGHTENED) and decay
  resumes. Level 2 does not stack or extend while they are here. Examples: axe alone (7) →
  HEIGHTENED; axe + Bia's rumor (10.5) → Capital Guards. Signals:
  `security_attention_changed`, `capital_guards_arrived(count)`, `capital_guards_left`.
- HEIGHTENED effect: `NpcPerception.get_view_distance` × `alert_factor = 1.25` while the level
  is ≥ HEIGHTENED (all NPCs, guards included). `view_distance_for` is unchanged.
- `RumorSpreader` (`src/npcs/rumor_spreader.gd`): learns each `item_stolen` (one pending rumor
  per item) and tells all pending rumors when Bia is IDLE in a SOCIALIZE block (plaza 10–12 and
  17–19, tavern 19–21:30) → `EventBus.rumor_spread(item_id, npc_id)`.
- `FolkSignWatcher` (`src/npcs/folk_sign_watcher.gd`): signs `vanished_object` (any
  `item_stolen`) and `night_whistle` (`npc_woke_up` with cause `knock`, her own included).
  While Zulmira is awake she recognises the oldest pending sign, at most one per 12 game hours →
  `EventBus.folk_sign_noticed(npc_id, sign)`. Text keys in `SIGN_TEXT_KEYS`
  (`FOLK_SIGN_VANISHED_OBJECT`, `FOLK_SIGN_NIGHT_WHISTLE`) are in `strings.csv` for Stage 8, as
  are `NPC_CAPITAL_GUARD` / `ROLE_CAPITAL_GUARD`.
- `tests/test_economy_security.gd`. Nodes added to the root in a test need `await wait_frames(1)`
  first, or `_ready` does not run (the tree is not live during the runner's first synchronous
  tests).
