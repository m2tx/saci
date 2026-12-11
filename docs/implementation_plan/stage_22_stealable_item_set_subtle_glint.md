# Stage 22 — Stealable item set + subtle glint
GDD: §2, §4.3, §5
- [x] One item per villager: add smith_hammer (Otto), herb_basket (Zulmira), egg_basket (Tadeu),
      cachaca_jug (Zé), errand_basket (Bia) — models, ItemData, strings, spots.
- [x] Missing hammer: anvil silent, no forging.
- [x] `ItemGlint`: small sparkle every few seconds, only when the Saci is within ~7 m.
- [x] GDD item table; tests.
Notes:
- **Models** (`generate_props.py`, no collision): `smith_hammer`, `herb_basket`, `egg_basket`,
  `cachaca_jug`, `errand_basket` (shared `_basket` helper). Only `generate_props.py` was run; the
  old props came out byte-identical.
- **Items** (`assets/data/items/*.tres`, `ITEM_*` + `MSG_MISSING_*` keys) are placed in
  `scenes/game.tscn` under `Items` on existing spots, with offsets onto table/bench tops:
  hammer `smithy_spot_workbench`, herbs `healer_house_spot_herb_shelf` (on the table), eggs
  `farm_spot_sacks` (on the table), jug `tavern_spot_bar` (counter), errand basket
  `bakery_spot_work_table`. `ItemData.load_by_id(id)`.
- **Noticing**: `NPCBrain.notice_owned_missing_at(marker)` runs on arrival at a routine
  destination: an owner notices its missing items whose anchor (`ItemSpawner.anchor_marker_of`,
  group `item_spawners`) is in the same building (`NPCBrain.building_of`: text before `_spot_`).
  `notice_missing` sends `item_missing_noticed` once per item until `item_replaced`. The scenario
  now expects Bento to notice the empty axe rack at 05:30 on day 2.
- **Hammer**: `ContinuousNoiseEmitter.required_item_id` (AnvilNoise = `smith_hammer`) keeps it
  inactive while missing. `ReplacementForge.tool_item_id`: without it only the hammer itself is
  forged, at `improvised_factor` 0.5; Otto orders it when anyone notices it missing.
- **Glint** (`src/world/item_glint.gd`, child `Glint` of every StealableItem, fitted above the
  model's AABB): three additive billboard quads (star), `flash_at` = half-sine for
  `flash_seconds` 0.45 every `period` 3 s (random phase), shown only while the Saci is within
  `glint_distance` 7 m. Not checked in a windowed run yet.
- Tests: `tests/test_items.gd`, `test_models` stealable list, `test_scenario` notice.
