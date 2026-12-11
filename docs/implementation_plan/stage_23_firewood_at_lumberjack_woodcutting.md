# Stage 23 — Firewood seen at the lumberjack's house; visible woodcutting
GDD: §4.2, §5 (Bento), §6.2, §6.3
- [x] Remove the firewood_depot building; firewood piles stand at the lumberjack's house.
- [x] HUD and event feed no longer show the firewood level (debug overlay keeps it).
- [x] Bento cuts the next standing edge tree at the forest entrance (work clip, chop noise).
- [x] GDD and tests.
Notes:
- **Depot gone**: `build_firewood_depot` and its glb/textures/wrapper are deleted; 9 buildings now.
  `FirewoodDepot` (class kept, still `game.tscn/FirewoodDepot`) uses markers
  `LumberjackWoodpile0..2`.
- **Woodpile**: new static prop `woodpile_shelter` (`generate_props.py`: deck on sleeper logs,
  `WOODPILE_DECK_HEIGHT` 0.32, four posts, lean-to thatch roof; collision = deck + posts).
  `tools/build_main_world.gd::_build_woodpile` → `MainWorld/LumberjackWoodpile` at
  `WOODPILE_POSITION` (-20.15, 0, -12.3), against the house's east wall (no window there), with
  `Shelter` and the three pile markers on the deck (yaw 90, logs along the wall). The deck is in
  the navmesh bake, so NPCs go round it. Bento's 16:00 check is `LumberjackWoodpileCheck`
  (world marker east of it).
- **UI**: HUD firewood label/bar, `UiText.firewood_state_name`, the event-feed firewood lines and
  keys `HUD_FIREWOOD`, `FIREWOOD_*`, `MSG_FIREWOOD_*` are removed. The debug overlay keeps the number.
- **Woodcutting**: on a CUT_WOOD block `NPCBrain` targets `ForestEdge.get_next_standing_slot()`
  (`ForestEdge.GROUP`; `_cut_target` overrides the marker, `ForestCutMarker` is the fallback),
  faces it on arrival and plays the work clip. Every `chop_minutes` (3) of cutting it emits
  `&"axe_chop"` (14 m, 0.45): not suspicious to awake NPCs, but it can wake a light sleeper in
  range. The block's required item is hidden on its rack while he works
  (`ItemSpawner.set_held_by_owner` → `StealableItem.held_by_owner`: invisible, not monitorable) and
  put back in `_finish_block()` (also when an interruption replans). Trees still fall when the
  block ends (economy on `wood_cut`). He has no axe model in hand.
- Tests: `tests/test_woodcutting.gd`; depot/HUD/feed/marker updates in `test_ui`, `test_data`,
  `test_models`, `test_main_world`, `test_economy_security`.
