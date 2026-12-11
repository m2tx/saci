# Stage 35 — Everyone returns hidden items
GDD: §4.3
- [x] Any NPC (villager or guard) who sees a dropped item carries it to its owner.
- [x] An owner who finds its own item, or is handed it, carries it back to its place instead of it
      reappearing there.
- [x] GDD and tests.
Notes:
- `NPCBrain.cares_about()` now accepts any dropped item not claimed by another NPC (was: guards all,
  villagers their own); `is_free_for` still keeps it to one fetcher. Feed lines unchanged
  (`MSG_ITEM_RETURNED` already names whoever returned it).
- Owner path: on pickup, `_carry_to_place()` looks up the item's anchor
  (`ItemSpawner.anchor_marker_of` → `MarkerLookup.find(spawner, …)`, searched from the spawner's
  scene root), sets `_return_place` and walks there; the next `arrived` calls `_hand_over()`. No
  anchor marker found → handed over at once (old behaviour). Chase still drops it
  (`_drop_carried`), and `return_timeout_minutes` still counts a stuck walk as delivered.
- Hand-over: next to the owner the finder calls `_give_to_owner()` → `owner.brain.receive_item(item,
  by)`: the owner leaves its block, holds the item and runs `_carry_to_place()`. `_returned_by` keeps
  the finder, so `item_returned` (and the feed line) credits it when the item reaches its place.
  `receive_item` refuses (item returned at once) when the owner is asleep, in SLEEP, CHASE or already
  RETURN_ITEM.
- Tests (`test_hidden_items.gd`): Joaquim now cares; `test_owner_carries_its_item_back_to_its_place`
  (`_spawner(anchor_marker)` adds the marker), `test_villager_carries_the_item_to_its_owner`, `test_sleeping_owner_gets_it_back_at_once`;
  the guard test now follows Tadeu carrying the eggs home.
