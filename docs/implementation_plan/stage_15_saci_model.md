# Stage 15 — Saci model
GDD: §1, §2 pillar 1, §8.4 B
- [x] `saci.glb`: one-legged Saci with red cap, pipe and shorts, rigged, clips idle, hop,
      sneak_idle, sneak_hop, jump, fall, land, interact, carry_idle, carry_hop.
- [x] `saci.tscn` uses it; the carried item sits in his hands; first person hides every mesh.
- [x] `SaciAnimator` plays the clip matching the controller state and carry.
- [x] Tests: model bones/clips/slots; animator picks the right clip; first-person hiding.
Notes:
- **Model** (`generate_saci` in `blender_scripts/generate_characters.py`): 1.09 m to the top of the
  head (1.4 m with the cap), one leg under the middle of the body (bones `thigh`, `shin`, `foot`
  without side suffix), cap on bones `cap` + `cap_tip` (the tip sways in every clip). Fixed
  materials `saci_skin`, `saci_cap`, `saci_shorts`, `saci_pipe` (+ `eye_white`, `eye_dark`): the
  Saci is not tinted, so his slots have their own names instead of the villagers' `skin`/`cap`.
  Clips: idle, hop (12 frames = one 1.2 m hop), sneak_idle, sneak_hop (two 0.9 m hops a second),
  jump/land/interact (one-shot), fall, carry_idle, carry_hop. `characters.json` lists `looping`.
  `saci.glb.import` has the same three settings as the villagers (RESET, no LODs, no shadow meshes).
- **Scene** (`src/player/saci.tscn`): `Visual/Model` is the glb; `CarryAnchor` is under
  `Visual/Model/Armature/Skeleton3D/CarryBone` (BoneAttachment3D on `chest`, offset 0.27 m in
  front), so the item is held in both hands in the carry pose and follows the hop. Deviation
  from the stage plan: the anchor rides the chest, not `hand.R` (two-handed carry reads better
  and fits every item size).
- **`SaciAnimator`** (`src/player/saci_animator.gd`, `Animator` node): `choose_clip(state, speed,
  vertical_speed, carrying, landing)` (static, tested) and `update(delta)`: INTERACT → interact,
  JUMP → jump/fall by vertical speed, SNEAK → sneak_hop/sneak_idle, WALK → hop, IDLE → idle or
  `land` for `land_seconds` after touching down; carrying swaps idle/hop/sneak for the carry clips.
  Hop speed scale = ground speed / `hop_clip_speed` (2.4 m/s).
- `SaciController.get_body_meshes()` = every mesh under `Visual` except the carried item; first
  person hides those (shadows only), so the item stays visible in the hands.
- Foot contact: `_saci_leg` sets the hips' height from the leg angles (a bent leg is shorter
  by thigh·(1−cos) + shin·(1−cos)), so crouched poses keep the foot on the ground; hops pass
  `lift`. Never hand-tune `root_offset` in a grounded Saci pose.
  `test_models::test_saci_foot_stays_on_the_ground` checks the ankle in every clip.
- Known gap: footstep noise still fires every `footstep_distance` (0.9 m), not on each hop's
  landing.
- Tests: `test_models::test_character_models` (Saci included), `test_player::test_saci_animator_picks_clips`,
  `test_camera_rig_switches_modes` checks every body mesh. Tour shots `01f_saci`, `01g_saci_sneaking`.
