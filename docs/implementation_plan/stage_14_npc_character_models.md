# Stage 14 — NPC character models
GDD: §5 (cast), §8.3, §8.6 step 1
- [x] `blender_scripts/generate_characters.py`: rigged, animated `villager_male.glb` and
      `villager_female.glb` (clips idle, walk, run, sleep, work, alert), recolourable material
      slots (skin, hair, shirt, pants, shoes, accent) and trade accessories (`acc_*`).
- [x] `NpcProfile` describes each NPC's look (body, colours, accessories); all 10 profiles filled.
- [x] `NpcAppearance` replaces the whitebox capsule and plays the clip matching the NPC's state;
      `CharacterAnimator` (shared with the Saci) crossfades and loops clips.
- [x] Tests: model bones/clips/slots/accessories; moving NPC walks, lying NPC sleeps.
Notes:
- **Generator** (`blender_scripts/generate_characters.py`, run by `make assets`): `Body(kind)`
  holds joint heights (female = male × 0.955, narrower shoulders, skirt instead of trousers,
  no thigh mesh); `build_villager_body` builds rigid low-poly parts (`loft` elliptical tubes,
  limbs, spheres) and binds each to one bone. Accessories are separate skinned meshes, one
  builder each in `ACCESSORY_BUILDERS`; male body: straw_hat, flannel_hat, guard_cap,
  capital_helmet, beard, leather_apron, vest; female: apron, headscarf, straw_hat. Clips are
  pose functions of t ∈ 0..1 (`VILLAGER_CLIP_SPECS`), sampled into keys; walk/run clip speeds
  match `Npc.walk_speed`/`run_speed` (`NpcAppearance.walk_clip_speed`/`run_clip_speed`).
- **`blender_scripts/rigging.py`** (not a generator): `build_armature`, `SkinnedBuilder`
  (`bind(bone)` weights every still-unweighted vertex: bmesh reuses freed vertex slots, so
  new vertices are *not* always last; an index-range bind left vertices on the exporter's
  `neutral_bone` and they spiked when animated), `add_clip` (one action + NLA track per clip,
  every bone keyed; poses are degrees in armature axes relative to rest, `root_offset` moves
  the hips). `common.export_glb(path, animations=True)` exports actions as glTF animations
  (static models now pass `export_animations=False`: byte-identical output).
- **Import settings** (`assets/models/characters/*.glb.import`, keep them when regenerating):
  `animation/import_rest_as_RESET=true` (the importer drops constant tracks; bones a clip does
  not move fall back to RESET instead of keeping the last clip's pose), `meshes/generate_lods`
  and `meshes/create_shadow_meshes` off (their vertex merging ignores bone weights and joins
  neighbouring rigid parts).
- Material slots `skin, hair, shirt, pants, shoes, accent` have near-white textures; Godot
  tints a per-NPC duplicate (`albedo_color`). Fixed materials: `eye_dark`, `straw`, `leather`,
  `metal`, `apron_white`.
- **`NpcProfile`**: `body`, `skin_color`, `hair_color`, `pants_color`, `shoes_color`,
  `accent_color`, `accessories`; `color` is the shirt. All 10 profiles filled.
- **`NpcAppearance`** (`src/npcs/npc_appearance.gd`, `Visual/Appearance` in `npc.tscn`, replaces
  the capsule): `apply(profile, npc)`, `update_clip()` each frame — lying/asleep → sleep;
  moving → walk/run (speed-scaled); WORK → work; ALERT/INVESTIGATE/CHASE → alert; else idle.
  **`CharacterAnimator`** (`src/world/character_animator.gd`): loops given clips, `play` crossfades,
  `restart` for one-shots, `find_player(model)`.
- `Npc.lie_down` now lays the body face up (rotation x = +90°, yaw + 180°: head still towards
  the spot's −Z) and slides it `LYING_CENTER_OFFSET` (0.85 m) so the middle of the body, not the
  feet, is on the spot. The two crosswise beds' spots got a yaw (bakery `bed_helper` 90°,
  tavern `bed` −90°) so those sleepers lie along their beds.
- Tests: `test_models::test_character_models`, `test_npc::test_npc_appearance_follows_profile`,
  clip checks in `test_game_scene_npcs_run_routines`. Tour shots `01b_villagers`,
  `01c_villager_clips`, `01d_villager_clips_close`, `01e_joaquim_working`, `02b_otto_sleeping`.
