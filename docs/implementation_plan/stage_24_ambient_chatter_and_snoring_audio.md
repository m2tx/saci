# Stage 24 — Ambient, chatter and snoring audio
GDD: §3, §4.1
- [x] `tools/generate_audio.py` + `make audio`: synthesized forest, village, animal, babble, snore
      and axe sounds in `assets/audio/`.
- [x] `AmbientAudio`: forest ↔ village crossfade by forest depth, day/night variants, animal one-shots.
- [x] `NpcVoice`: chatter when idle near another awake NPC, snoring while asleep.
- [x] Tests.
Notes:
- **Generator** (`tools/generate_audio.py`, stdlib only, seeded, ~4 s): 22.05 kHz mono 16-bit.
  Building blocks: RBJ `biquad`, harmonic `tone` with glides, envelopes; formant-vowel
  `babble`; loops wrap their events round the end (`mix(..., wrap=True)`) and crossfade their
  noise beds (`seamless_bed`), and carry a WAV `smpl` loop chunk, so Godot's default import
  (`edit/loop_mode=0`, detect) loops them. Committed with their `.import` files (~4.4 MB).
- **Buses**: `default_bus_layout.tres` adds `Ambient` and `Voices` (→ Master).
- **`AmbientAudio`** (`src/systems/ambient_audio.gd`) lives in `game.tscn` at `Sound/AmbientAudio`
  (not in the world builder, which keeps `make world` out of this stage). Four always-playing loops
  weighted by `target_weights(depth, hour, raining)`: forest = smoothstep(`forest_fade` -14..16 m of
  `VillageClearing.forest_depth`), village = 1 − smoothstep(`village_fade` -6..24 m), night crossfade
  18–19 h / 5–6 h (`night_amount`), rain leaves `rain_bird_share` 0.3 of the day birds. The weights
  ease at `follow_speed`. The listener is the Saci (or the camera). Animal calls (`AudioStreamPlayer3D`, 10–25 m
  away, 4–8 m up) every 5–14 s when the forest weight is above 0.3: owl at night, a monkey roar sometimes deep in
  the forest, birds otherwise.
- **`NpcVoice`** (`src/npcs/npc_voice.gd`, an `AudioStreamPlayer3D` that `Npc._ready` creates as `Voice`;
  `Npc.voice`): `mode_for(state, asleep, has_neighbour)` → SNORE (asleep, volume from
  `sleep_depth`), CHAT (IDLE/WORK/WALK_TO/SEARCH_ITEM with another calm awake NPC within 4 m;
  babble every 3–8 s; `female*` bodies use the high voices; per-NPC pitch) or SILENT. Its child
  `Effects` plays `axe_chop` when the brain emits a chop. None of these sounds go through `noise_emitted`.
- Headless tests run on the dummy audio driver. Not listened to in a windowed run yet.
- Tests: `tests/test_audio.gd`.
