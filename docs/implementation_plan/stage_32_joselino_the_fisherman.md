# Stage 32 — Joselino the fisherman
GDD: §4.3, §5, §6.12
- [x] Tent near the village, fishing rod (stealable) and bucket props, `fish` and `irritated` clips.
- [x] Joselino: day or night variant routine rolled each day; fishes at the lake with rod and bucket.
- [x] Without his rod he wanders the village irritated (grumbling) until it is returned; Otto never
      forges a rod.
- [x] Strings, GDD and tests.
Notes:
- **Tent** (`generate_buildings.py::build_fisher_tent`, 10 buildings now): A-frame canvas (the `_roof`,
  double-sided, open north front), poles/flaps/guy ropes (walls), ground sheet, bedroll, gear crate, fire
  ring and a two-post rod rack (floor). Interior set by hand (InteriorZone hides the canvas around the
  Saci). Spots `bed` (yaw 180: head at the back), `rack`, `idle`, `bucket`, `fire`. `LAYOUT` puts it at
  (-17.5, 0, 26), yaw 90 (front west, towards the lake). `_bake_navigation` keeps `fisher_tent_roof_col`
  in the bake like the cave's, so NPCs walk round the canvas; the bed is off the navmesh (lie_down
  teleports, get_up snaps out). New materials `canvas`, `bamboo`, `fishing_line`, `fish` (common.py).
- **Props** (`generate_props.py`): `fishing_rod` (stealable; 2.2 m along +X, grip at x -0.87,
  `ROD_LENGTH`) and `fish_bucket` (no collision). Item `assets/data/items/fishing_rod.tres` (relevance 3,
  `replaceable = false`), `game.tscn/Items/FishingRod` on `fisher_tent_spot_rack` (lies along world X,
  across the rack posts).
- **Shore markers**: `FISHING_SPOTS` in `build_main_world.gd` → `LakeFishingSpot` (-27.5, 0, 18) yaw 180
  and `LakeFishingSpot2` (-21.5, 0, 23.2) yaw 90; their -Z looks over the water.
- **Clips** (`generate_characters.py`): `fish` (96 frames, loop: both hands on the rod, a tug at t
  0.7–0.85) and `irritated` (48 frames, one-shot: head shake, raised fist, hand on hip). Other glbs
  byte-identical.
- **Data**: `joselino.tres` (home `fisher_tent`, light sleeper 4 h, straw hat/beard/satchel),
  `joselino_routine.tres` (day: fish 4–11 spot 1, fire 11, plaza 13, fish 15 spot 2, tavern 18:30,
  sleep 21) and `joselino_night_routine.tres` (fire 3, sleep 7–15, plaza 15, tent 17, fish 19 spot 2
  and 23 spot 1). `src/npcs/villagers/joselino.tscn` (+ `FisherGear`), `game.tscn/NPCs/Joselino`.
  Strings `NPC_JOSELINO`, `ROLE_FISHER`, `ITEM_FISHING_ROD`, `MSG_MISSING_FISHING_ROD`.
- **Agendas**: `NpcProfile.night_routine` + `night_routine_chance` (0.4), `get_routines()`.
  `NPCBrain.get_routine()` → `uses_night_routine(day)`: an RNG seeded by `"<id>:<day>"`, so a day
  always rolls the same; `forced_night_routine` (-1 roll, 0 day, 1 night) for tests. The switch happens
  at midnight through the usual `_routine_changed` replan (he may get up at 0:00 to fish).
- **Fishing**: `RoutineBlock.Action.FISH` (appended = 9; a WORK action). `NPCBrain.TOOL_ACTIONS`
  (CUT_WOOD, FISH) take the block's item on the way (`_uses_tool`); on arrival `is_fishing()` faces the
  marker's -Z and retries `_take_item` (a rod just respawned by a return lands a frame later).
  `NpcAppearance` plays `fish` for it. Grips: `work_offsets` / `carry_offsets` per item id
  (`grip_transform`), switched each `update_clip` (`_update_grips`): the rod points ~25° up over the water
  while fishing and upright like a pole while carried — tuned from bone positions in the clips; the
  axe keeps the identity grip. `get_held_visual()`.
- **Bucket** (`src/npcs/fisher_gear.gd`, `FisherGear`, child of Joselino; set up on the Npc's `ready`):
  `Place.SHORE` (top-level `Bucket` 0.55 m right of his feet) while fishing, `TENT` (at
  `fisher_tent_spot_bucket`) while sleeping/idle at a `fisher_tent_*` marker, else `HAND` (left hand).
- **Lost rod**: `RoutineDecision.Reason.ITEM_MISSING_WANDER` when the missing required item is not
  `replaceable` (`is_wander_search()`); no smithy, so no `replacement_requested` and Otto never forges
  it. `NPCBrain._start_wander_search()`: SEARCH_ITEM with `_wandering` (`is_wandering()`), notices the
  item, walks to random points within `wander_radius` 22 m of `PlazaMarker` (not in the forest), pauses
  `wander_pause_minutes` 4 at each and emits `search_paused` → `NpcAppearance.play_irritated()`.
  `NpcVoice.Mode.GRUMBLE` (low babble, -4 dB, every 2–5 s, even alone). Ends on `item_returned` /
  `item_replaced` of that item (`_on_item_back` → `resume_routine`) or when the block ends. He takes it
  back himself if he spots it (Stage 31 owner recovery).
- Windowed check (screenshots): tent by the lake, rod over the water while fishing, rod upright and bucket in hand while walking, irritated pose all look right.
- Tests: `tests/test_fisherman.gd`; lists in `test_data` (routines of both agendas, fishing markers),
  `test_models`, `test_main_world` (both agendas walkable), `test_items`, `test_npc`, `test_scenario`.
