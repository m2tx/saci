# Stage 29 — The Saci's whistle
GDD: §4.1, §8.4 C
- [x] `make audio` synthesizes `saci_whistle_*` (breathy, gliding, vibrato); `Effects` bus.
- [x] The Saci's noise action is its whistle: knock → whistle (input `whistle`, source `&"whistle"`),
      the whistle plays on the Saci; listeners, guard post and Zulmira's signs use the new type.
- [x] HUD hint, GDD and tests.
Notes:
- **Sounds** (`tools/generate_audio.py`, `lip_whistle` + `saci_whistle(kind)`): an almost pure tone
  (tiny 2nd/3rd harmonics, 4.8–6.2 Hz wobble) under a band-passed breath that follows its pitch
  (~12 dB below the tone) and a faint airy hiss. `saci_whistle_0` one long fall 2.5 → 1.5 kHz (1.5 s),
  `_1` a quick rise then a long fall (1.4 s), `_2` two short calls and a falling one (1.3 s).
  Seeds 601–603; the other files are unchanged by the rerun.
- **Bus**: `Effects` (→ Master) in `default_bus_layout.tres`, for the Saci's sounds (and stones next).
- **Saci** (`src/player/saci_controller.gd`): `make_noise()`/`knock_*` → `whistle()` /
  `whistle_noise_radius` 10, `whistle_noise_intensity` 0.8, `whistle_cooldown` 1.6 s (≈ one whistle),
  `whistle_duration` 0.3 s lock; source type `SaciController.WHISTLE_NOISE` = `&"whistle"`. `_ready`
  creates `WhistleVoice` (`AudioStreamPlayer3D`, 0.9 m up, Effects bus, unit 8 m, max 40 m), which plays
  a random variant at pitch 0.95–1.05. Input action renamed `make_noise` → `whistle` (same Q / RB).
- `&"knock"` is gone everywhere: `NpcPerception.suspicious_sounds`, `GuardHearingZone.alert_source_types`,
  `FolkSignWatcher.MISCHIEF_WAKE_CAUSES`, `EventFeed.SACI_NOISES` use `&"whistle"`. `HUD_HINTS`:
  "[Q] Assobiar". Not listened to in a windowed run yet.
- Tests: `test_audio` (whistle files, Effects bus), `test_sound_sleep` (the whistle plays), renames in
  `test_ui`, `test_input`, `test_smoke`, `test_npc`, `test_scenario`, `test_economy_security`.
