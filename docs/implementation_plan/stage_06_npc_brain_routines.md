# Stage 6 — NPC brain & routines
GDD: §5, §8.4 D
- [x] `NPCBrain` FSM: SLEEP, WALK_TO, WORK, IDLE, ALERT, INVESTIGATE, SEARCH_ITEM, CHASE.
- [x] Executes `RoutineResource` blocks by `TimeManager` hour, uses NavigationAgent3D.
- [x] Perception: vision cone + hearing; spotting the Saci → chase/raise alert.
- [x] Seu Bento: 07:00 checks firewood < 40 and axe → cuts at `ForestCutMarker`; axe missing → SEARCH_ITEM at the smithy.
- [x] Mestre Otto forges a replacement axe after a delay.
- [x] 9 NPC scenes (whitebox capsules, distinct colors) placed and running.
- [x] Tests: routine block selection by hour, Bento's decision tree, low rest_quality skips work.
Notes:
- Scenes: `src/npcs/npc.tscn` (base) and `src/npcs/villagers/<id>.tscn` (9 inherited scenes that
  set `profile`; Otto adds `ReplacementForge`, Tiago sets `NPCBrain.responds_to_guard_alerts`).
  Instanced in `game.tscn` under `NPCs/<Id>` (Bento, Joaquim, Tiago, Clara, Otto, Zulmira, Tadeu,
  Bia, Ze). `Items` now has the `ItemSpawner` script.
- `Npc` (`src/npcs/npc.gd`, CharacterBody3D, group `npcs`, layer 3, mask 1, capsule r 0.22 so it
  never scrapes walls the r 0.3 navmesh hugs). Children: `Visual/{Body,Face,Perception}`,
  `SleepComponent`, `NavigationAgent3D`, `NPCBrain`. API: `navigate_to(point, run)`, `stop()`,
  `teleport_to(point)` (stops moving), `floor_point(point)`, `lie_down(spot)` / `get_up()`,
  `face_point()`, `get_facing()`, signal `arrived`. Walk 2.2 m/s, run 3.8. If no progress for 4 s
  it warps to the next path point (max 5 times, then counts as arrived): the healer house's back
  door step snags NPCs once in a while. `is_navigation_ready()` waits until the map has synced the
  region (closest-point probe ≠ ZERO); brains start only then.
- `NPCBrain` (`src/npcs/npc_brain.gd`): `Npc._ready` calls `brain.setup(npc)` (children are ready
  before parents). On start it **snaps** each NPC to its current block's target (sleepers lie in
  bed) instead of walking from home. Each `TimeManager.time_advanced` it replans when the block
  changes (or the work block flag flips), only in routine states. Interruptions: ALERT (woken in
  bed → stays alert until it dozes off; heard a noise awake → 5 game min, then INVESTIGATE the
  origin for 20 game min), CHASE (Saci seen for 0.5 s; lose sight 3 s → INVESTIGATE last seen
  point; within 1 m → `EventBus.player_caught`, 5 s cooldown). **Catching the Saci has no
  consequence yet** (Stage 7/9 decides: drop the item? alert?). PATROL blocks cycle the children of
  `VillagePatrolRoute` (10 game min at each). Tiago investigates `EventBus.guard_alerted` and the
  `GuardHearingZone` is enabled only while he is awake.
- `RoutineDecision` (`src/npcs/routine_decision.gd`) is the pure decision tree: work blocked
  (bad night) → IDLE at the bed marker (TIRED); condition false → fallback; required item
  `WorldState.is_item_missing` → SEARCH_ITEM at `smithy_spot_anvil`, then the fallback after 30 game
  min. On arrival the NPC emits `item_missing_noticed` and `replacement_requested`.
- Bad nights: `NPCBrain.compute_blocked_until(routine, outcome, now, delay_hours)` on
  `SleepComponent.rest_evaluated` (dawn). DELAYED → work starts at first work block + 2 h; FAILED
  → no work until the next SLEEP block. Non-work blocks (meals, tavern, sleep) still happen.
- Woodcutting: when a CUT_WOOD decision ends with ≥ 1 game hour at the forest, the brain emits
  `EventBus.wood_cut(npc_id, hours)` and that night's tiredness is × 1.5 (deep sleep sooner).
  **Stage 7 must connect `wood_cut`** to restock firewood and advance `forest_edge_progress`.
- WorldState now has `missing_items` (filled on `EventBus.item_stolen`, i.e. picked up),
  `is_item_missing`, `restore_item` (→ `EventBus.item_replaced`). `stolen_items` still only holds
  stashed items (Stage 7 relevance).
- `ReplacementForge` (on Otto): `request(item_id)` (only for missing items, no duplicates), works
  off `forge_hours = 4` of Otto's WORK time at `smithy_*` markers, then `WorldState.restore_item`.
  `ItemSpawner` re-creates the StealableItem at its original anchor on `item_replaced`.
- `NpcPerception`: cone 110°, 14 m day / 10 m dawn-dusk / 6 m night, × 0.6 against a sneaking Saci,
  line of sight blocked by layer 1. Awake hearing: perceived > 0.15 of door_*, knock, landing,
  footstep (a sneaking Saci's footsteps max out at 0.14, so they are never heard). Disabled while asleep.
- New EventBus signals: `replacement_requested`, `item_replaced`, `wood_cut`, `player_caught`,
  `npc_state_changed(npc_id, state)` (for the Stage 8 debug overlay).
- NPCs still walk through closed doors (doors are layer 4, NPC mask is 1); nobody locks doors.
- `tests/test_npc.gd`; the game-scene test pauses the clock and drives it with
  `TimeManager.skip_to_hour` / `advance_minutes`. To skip a walk in tests set `global_position`
  directly (`teleport_to` cancels the move, so `arrived` never fires). Stage 5's guard test now
  turns Tiago's guard duty off (he sleeps at 06:00). Stage 4's camera test waits real time for
  the tween (it was frame-count based and flaky).
