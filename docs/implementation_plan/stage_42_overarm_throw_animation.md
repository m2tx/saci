# Stage 42 — Overarm throw animation
GDD: §4.5. Extra stage (user request): the Saci winds up with the hand high behind the head and
throws with the whole body.
- [x] `throw_aim` / `throw_aim_hop` loops: cocked pose while `throw_stone` is held (standing / hopping).
- [x] `throw` (12 frames) starts from the cocked pose: chest and spine lead, the arm comes over the
      top, releases forward and follows through across the body, then settles.
- [x] While aiming (third person) the body turns towards the aim direction.
- [x] `test_stone_throw::test_throw_gesture` covers the new clip choice and clips.
Notes:
- **Poses** (`generate_characters.py`): key poses `SACI_THROW_COCKED`, `_OVER`, `_RELEASE`, `_FOLLOW`.
  Arm keys are given as directions (`_saci_arm_towards(side, elbow_dir, wrist_dir)`, chest frame:
  +X right, +Y forward, +Z up) and blended with `_blend_poses` (quaternion slerp), because Euler
  blends between such different arm poses swing the arm the wrong way. The big head leaves no room
  for a straight-up arm: the cocked arm is a raised elbow out to the side with the forearm up and back.
- **Animator**: `SaciAnimator.choose_clip(..., aiming)`; INTERACT/THROW/JUMP still win, carrying keeps
  the carry clips. `throw_aim_hop` scales with speed like `hop`.
- **Controller**: `throw_duration` 0.5 s (the clip length). The stone still spawns at the release.
