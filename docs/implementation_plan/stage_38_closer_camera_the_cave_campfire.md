# Stage 38 — Closer camera; the cave campfire
GDD: §3, §6.1, §8.4 B
- [x] Third-person camera closer to the Saci: 2.5 m (was 4.0), pitch -30° (was -45°), range
      -60°…-10° (was -70°…-20°).
- [x] A campfire in the cave the Saci lights or puts out with `interact`; ambience only.
- [x] `make audio` synthesizes `campfire_crackle` (loop), `campfire_light`, `campfire_out`.
- [x] GDD, strings and tests.
Notes:
- **Camera**: `CameraRig.third_person_distance` / `third_person_pitch` / `third_person_pitch_range`
  and `saci.tscn` `SpringArm3D.spring_length`. The stone throw maps the pitch range's ends onto its
  distance range (`StoneThrower.elevation_for`), so near and far throws still cover 4–15 m. Inside
  the cave, facing into the chamber, the front rock (`cave_walls_ns`, always visible) now covers
  the lower part of the view more than before; unchanged by design.
- **Torch**: new exports `follows_day_night` (false = burns at any hour until doused) and
  `in_village_round` (false = not in `Torch.GROUP`, so `WorldState.get_doused_torches()` and Tiago's
  relighting round never see it). Defaults keep the village torches as before.
- **Campfire** (`src/world/campfire.gd`, `Interactable`): `CaveCampfire` in `game.tscn` places itself
  at `cave_spot_fire` (`MarkerLookup.place_at`, like `CaveDropZone`); builds a 1.1 m trigger sphere,
  a `Torch` (not exposed, `flame_scale` 1.8, range 8 m, energy 2.0, flicker 0.35), a looping
  `Crackle` player and a `FireSound` one-shot (whoosh / hiss), all on the Effects bus. `lit`
  (starts true), `set_lit`, `is_lit`, `lit_changed(lit)`. Prompts `PROMPT_LIGHT_FIRE` /
  `PROMPT_PUT_OUT_FIRE`. Emits no NPC noise. No save system: it starts lit each game.
- **Sounds** (`tools/generate_audio.py`, seeds 901–903; other files byte-identical): `roar()` low-passed
  breathing noise, `crackle()` short tick runs, `pop()` = `clack`; the crackle loop is 6 s.
- Checked in a window: lit chamber warm and readable; out = dark; prompts switch.
- Tests: `tests/test_campfire.gd`; `test_audio` (files load, crackle loops), `test_player` (camera).
