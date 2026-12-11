# Stage 37 — Door sounds
GDD: §4.1
- [x] `make audio` synthesizes `door_creak_0/1`, `door_close`, `door_force`.
- [x] Doors play them when opened, closed and forced (quieter and slower when sneaking).
- [x] GDD and tests.
Notes:
- **Sounds** (`tools/generate_audio.py`, seeds 801–802, 811–812; other files byte-identical):
  `creak()` is a stick-slip click train whose rate wanders (`rate0` → `rate1`) through four wood
  resonances (~0.6 / 1.1 / 2.3 / 3.4 kHz) plus a faint rub; `door_creak_0` one long rising creak
  (0.85 s), `_1` a short groan, a catch and a squeal (1 s). `door_close`: short creak, `thump()` and
  the latch (`clack`). `door_force`: a heavy thump and a rattling latch.
- **Playback**: `InteractiveDoor.sound` (`DoorSound`, `AudioStreamPlayer3D` at mid-doorway, Effects
  bus, unit 6 m, max 35 m) built in `_build`; `play_sound(path, sneaking)` from `open`/`close`/`force`
  (`OPEN_SOUNDS` random, `CLOSE_SOUND`, `FORCE_SOUND`); sneaking = `sneak_volume_db` -9 dB and
  `sneak_pitch_scale` 0.8; ±5 % pitch. Silent outside the tree. NPCs never open doors, so only the
  Saci's doors sound.
- Not listened to in a windowed run yet.
- Tests: `test_audio` (files load), `test_sound_sleep` (the tavern door creaks, sneaky close thumps quietly).
