# Stage 30 — Stone throw distraction
GDD: §4.5, §8.4
- [x] Input `throw_stone`: hold to aim (dotted arc + landing ring along the camera), release to throw;
      unlimited stones with a cooldown; the carry slot is not used.
- [x] The stone lands with a clack (`stone_hit_*`) and emits `&"stone_impact"` where it falls.
- [x] Awake NPCs who hear it walk there at once, look around, and return to the routine if they did
      not see the Saci.
- [x] HUD hint, GDD and tests.
Notes:
- **Input** `throw_stone`: R, gamepad right trigger (axis 5, label "RT"). `SaciController._physics_process`
  feeds `StoneThrower.update_input(held)` each frame (press → `begin_aim`, release → `release`).
- **`StoneThrower`** (`src/player/stone_thrower.gd`, created by `SaciController._ready`, `saci.stone_thrower`):
  direction = camera yaw (`CameraRig.yaw`), elevation from the camera pitch (`elevation_for`: third
  person maps pitch -70..-20 linearly to a flat-ground landing distance `distance_range` 4..15 m and
  solves the low-arc elevation for it (`elevation_for_distance`; the old pitch → 8..45° mapping
  saturated: half the camera travel moved the ring ~2 m); first person = pitch + 12°, clamped -10..45°), `throw_speed`
  12 m/s (≈ 15 m at 45°), launch 0.9 m up and 0.25 m ahead. `predict_path` (static, 0.04 s steps, 3 s)
  + `find_landing` (ray per segment, layer 1) → `aim_point`. Visuals are top-level children: `AimDots`
  (MultiMesh, every other path point, max 40) and `AimRing` (torus, flat on the hit normal), unshaded
  warm yellow. `cooldown` 3 s; `throw_now()` spawns the stone as a sibling of the Saci and turns the body
  (`SaciController.face_direction`). No Blender stone prop: the stone is a squashed `SphereMesh` built in code.
- **`ThrownStone`** (`src/player/thrown_stone.gd`, `RigidBody3D`): layer 0, mask 1 (NPCs/Saci don't stop
  it), radius 6 cm, no damping (so it lands on the ring; with the default damping it fell ~1 m short),
  contact monitor; first `body_entered` → `land()`: `noise_emitted(point, 14, 0.7, &"stone_impact")` +
  `HitSound` (Effects bus, `stone_hit_0/1.wav`, pitch 0.9–1.1). Freed after 6 s.
- **Audio**: `generate_audio.py` `clack` + `stone_hit` (impact, smaller bounce, gritty roll), seeds 701–702.
- **NPCs**: `&"stone_impact"` added to `NpcPerception.suspicious_sounds`. `NPCBrain.distraction_sounds`
  (`[&"stone_impact"]`): `_on_noise_heard` calls `investigate(origin)` straight away (no ALERT pause),
  except while searching for the Saci (then it moves the search as any noise). Then the usual
  `investigate_minutes` (20) and `resume_routine()`; night forest limit as usual. Not in
  `GuardHearingZone`. Sleepers react through `SleepComponent` like to any noise.
- **Saci**: `State.THROW` (appended) for `throw_duration` 0.4 s after a throw (movement not locked);
  new one-shot `throw` clip (10 frames, overarm with the right hand) in `generate_characters.py`;
  `SaciAnimator` restarts it on entering THROW. Villager glbs were rebuilt byte-identical.
- **HUD**: `HUD_HINTS` now has four keys: "[Q] Assobiar   [R] Jogar pedra   [Ctrl] Andar furtivo   [V] Trocar
  câmera". The noise ring already ignores noises far from the Saci, so impacts don't show on it.
- Windowed check (screenshots): arc and ring were too faint, so the dots went to 0.07 m radius and the ring to 0.42–0.6 m. Throw feel not play-tested yet.
- Tests: `tests/test_stone_throw.gd`; `test_input` (`throw_stone`, "RT").
