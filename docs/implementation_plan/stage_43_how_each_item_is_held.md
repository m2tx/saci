# Stage 43 — How each item is held
GDD: §4.3, §5, §8.3, §8.4 B. Extra stage (user request): every item is held the way it is really
carried, by the NPCs and by the Saci. Two hands in front of the chest: `fruit_crate`, `fruit_scale`.
One hand by the handle: `lumberjack_axe`, `smith_hammer`, `fishing_rod`, `guard_lantern`, the three
baskets, `cachaca_jug` (loop handle). One hand, in the palm: `bread` (and the stone of Stage 44).
- [x] `ItemData.hold` (`TWO_HANDS`, `HANDLE`, `PALM`), `grip_point` (model space) and
      `grip_rotation_degrees`, filled in every `assets/data/items/*.tres`.
- [x] `ItemGrip` (`src/world/item_grip.gd`): hand and chest transforms shared by NPCs and the Saci.
- [x] Villager clips `carry_idle` / `carry_walk` (both forearms forward under the load);
      `NpcAppearance` holds two-handed items at the chest and plays those clips while it does.
- [x] Saci: one-hand items in the right hand (`HandBone`/`HandAnchor`), two-handed items at the chest
      anchor with the `carry_*` clips; one-hand items use the normal clips.
- [x] Tests (items, player, npc, models) and tour shots checked.
Notes:
- **Data**: `ItemData.Hold` (`TWO_HANDS`, `HANDLE`, `PALM`; default PALM), `grip_point` (model space:
  handle end, basket handle top, jug loop; the bottom centre for two-handed items) and
  `grip_rotation_degrees` (Euler, Godot YXZ). Hand bone space (both rigs, arm hanging): +Y along the
  hand to the fingers (down), +Z forward (thumb), +X outward for the right hand.
- **`ItemGrip`** (`src/world/item_grip.gd`): `hand_transform(item)` puts the grip point at
  `FIST_OFFSET` (0.05 m past the wrist); `anchor_transform(item)` puts it on a two-handed carry
  anchor; `transform_for(item)` picks one. `NpcAppearance.grip_transform` now delegates to it.
- **Values**: baskets/bread (0, 90, 180) hang under the fist with the handle along the thumb; lantern
  (-180, 0, 0) upside-down basis = hangs upright; jug (0, -90, 180) hangs by its loop, body forward;
  axe (0, 90, 110) head forward ~20° up, held 0.5 m up the handle; hammer (-65, 180, 90) head forward
  ~25° down, held near the handle end (-0.15; the handle cylinder grows from x = -0.2); rod: the old
  carry grip (-30, 0, -90); scale tilted 25° forward (-25, 0, 0) so its beam clears the Saci's face.
- **Villagers**: new clips `carry_idle` (72 frames) / `carry_walk` (18; the walk's legs, arms locked,
  less chest twist) in `VILLAGER_CLIPS`, from `_carry_arms` (upper arm 34° forward, 9° in; forearm
  62°). The fists meet ~0.36 m ahead of the chest bone, ~5 cm above it; `NpcAppearance.CHEST_CARRY_OFFSETS`
  (per body, stout ones 2–3 cm further out) puts the item's grip point there. `hold_item` attaches
  two-handed items to `chest` but files them under `RIGHT_HAND`, so every `release_hand()` caller is
  unchanged. `update_clip`: while `is_carrying_two_handed()` (after sleep/tired) it plays `carry_walk`
  (walk speed, even when sprinting) or `carry_idle`. `_update_grips` now only runs when the work state
  flips.
- **Work grips**: `work_offsets` keeps the rod and adds the axe (0, 90, 70 at 0.1 m up the handle: the
  handle runs out of the fist along the thumb, so the chop raises it over the head). Before, the axe
  hung from the hand by its butt, head down.
- **Saci**: `HandBone` (`hand.R`) / `HandAnchor` in `saci.tscn`; `CarryComponent.hand_anchor`,
  `anchor_for(item)`, `holds_with_both_hands()`. `SaciAnimator` plays the `carry_*` clips only for
  two-handed items; `get_body_meshes` skips both anchors. The Saci glb is byte-identical.
- Previews: a throwaway windowed script (in `.godot/scratch/`, not committed) posed each body with
  each item; the tour's `10_carrying_bread` still shows a wall (since Stage 38).
- Tests: `tests/test_item_grips.gd`; `test_player` carry check uses the crate now.
