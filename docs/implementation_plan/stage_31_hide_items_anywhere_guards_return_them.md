# Stage 31 — Hide items anywhere; guards return them
GDD: §4.3
- [x] Input `drop_item`: the Saci drops the carried item where it stands (hidden, not stashed); it can
      take it again without repeating the theft effects.
- [x] Guards who see a dropped item carry it to its owner, who gets it back at its place; the owner
      takes back his own item when he sees it.
- [x] Owners hold their tools in hand (hand attachment); event feed line; GDD and tests.
Notes:
- **Drop**: input `drop_item` G / d-pad down (`UiText` now labels the d-pad "↑↓←→").
  `SaciController.drop_item()` → `CarryComponent.drop()` (`item_dropped` signal) and
  `ItemSpawner.spawn_dropped(item, point, yaw)`, `drop_distance` 0.5 m ahead of the body, snapped to
  layer 1 below; short INTERACT lock. `StealableItem.dropped`, `claimed_by` (one fetcher at a time,
  `is_free_for`), group `StealableItem.ITEM_GROUP` (`&"stealable_items"`, added in `_ready`;
  `Interactable` already owns `GROUP`). The item stays in `WorldState.missing_items`, not `stolen_items`.
- `CarryComponent.pick_up` emits `item_stolen` only when the item is not already missing, so taking a
  hidden item again doesn't repeat security / rumour / folk-sign effects.
- **Return path**: `WorldState.return_item(id, by, owner)` → `EventBus.item_returned(id, by, owner)`
  (not `item_replaced`, whose feed line credits Otto). Listeners: `ItemSpawner` (frees hidden copies,
  respawns at the anchor; it does the same on `item_replaced`, so a forged replacement never leaves two
  copies), `ContinuousNoiseEmitter` (refresh), `ReplacementForge` (drops a pending order), `EventFeed`
  (`MSG_ITEM_RETURNED` "%s achou e devolveu a %s: %s." / `MSG_ITEM_FOUND` "%s achou de volta: %s.").
- **Seeing items**: `NpcPerception.item_spotted(stealable)`, scanned every `item_scan_seconds` 0.25 s while
  enabled: dropped items in the vision cone with line of sight within `item_view_distance_day` 6 m /
  `_night` 3 m (twilight: the mean), filtered by `item_filter` = `NPCBrain.cares_about` (guards: all;
  villagers: own items; not one claimed by another NPC).
- **`NPCBrain.State.RETURN_ITEM`** (appended; not a routine state, pursuit NONE): `fetch_item()` walks to
  it; on arrival the item is taken (`get_carried_item()`, model in the right hand) and, for its owner,
  handed over at once; a guard walks to the owner (`find_npc`), re-aiming every
  `return_retarget_seconds` 1 s, and hands it over within `hand_over_distance` 1.8 m (asleep or not),
  then `resume_routine()`. Noises and guard alerts are ignored meanwhile; seeing the Saci → `chase()`
  drops it on the ground (`_drop_carried`). If the Saci took it first, the fetcher resumes its routine.
  `return_timeout_minutes` 120 counts a stuck return as delivered (or abandons the fetch).
- **Hands**: `NpcAppearance.hold_model(scene, hand, offset)` / `hold_item(item)` / `release_hand()` /
  `is_holding()` (a `BoneAttachment3D` `Held_hand_R` on `hand.R` / `hand.L`). Bento now holds the axe
  while cutting (`_take_item` / `_finish_block`). Orientation in the hand not checked in a window yet.
- **HUD**: carry label adds "   [G] Largar aqui" while carrying (`HUD_DROP_HINT`).
- Tests: `tests/test_hidden_items.gd`; `test_ui` carry label, `test_input` (`drop_item`, "↓").
