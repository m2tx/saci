# Stage 28 — Out-of-breath pause
GDD: §4.4
- [x] When its stamina runs out, an NPC stops and bends forward, head down, twice (`tired` clip),
      then follows at walk speed.
- [x] Regenerate the villager models; tests.
Notes:
- **Clip** (`blender_scripts/generate_characters.py`): `tired_pose` bends by
  `b = 0.5 − 0.5·cos(4πt)` (two bows, upright at both ends): spine −35°, chest −10°, head −25°,
  hands towards the knees, knees give a little, body sinks 3 cm. 48 frames (2.04 s imported),
  keyed with `loop=False` (`VILLAGER_ONE_SHOT`); `tired` is in `VILLAGER_CLIPS` but not in
  `NpcAppearance.CLIPS` (the looping list), so it plays once.
- **Pause** (`src/npcs/npc.gd`): the step that empties the bar (`winded` becomes true) sets
  `_catching_breath = catch_breath_seconds` (2 s); `is_catching_breath()`. While it lasts the NPC
  keeps its path and target and turns towards it, but has no horizontal speed and the stuck timer
  is paused. `stop()` clears it. Stamina refills during the pause (winded → not sprinting).
- `NpcAppearance.update_clip()` restarts `tired` when the pause begins (checked before speed).
- Tests: `test_npc_stamina.gd::test_out_of_breath_pause`; `test_models.gd` checks the clip via
  `characters.json`.
