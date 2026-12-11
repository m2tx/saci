# Stage 8 — UI & Portuguese text
GDD: §8.2 `src/ui/`, §7
- [x] Minimal HUD: clock + day phase, carried item, noise ring indicator, firewood level, alert level.
- [x] Interaction prompts ("Abrir porta", "Pegar machado", "Fazer barulho"...) via `tr()`.
- [x] Event messages (e.g. "O machado de Seu Bento sumiu!", "Guardas da Capital chegaram").
- [x] Debug overlay (F3): time skip, NPC states, sleep depth.
- [x] Test: every key used in code exists in `strings.csv`; no hard-coded player-facing strings.
Notes:
- `game.tscn` now instances `src/ui/hud.tscn` as `Hud` (CanvasLayer 5) and
  `src/ui/debug_overlay.tscn` as `DebugOverlay` (CanvasLayer 20). Both scenes are a root with
  a script; the controls are built in code (`Hud._build`), so there is no UI text in any .tscn.
- `UiText` (`src/ui/ui_text.gd`, static): key tables `PHASE_KEYS` / `ALERT_KEYS` /
  `FIREWOOD_KEYS` (arrays indexed by the enum values), `clock_text`, `item_name`,
  `item_name_in_sentence` (first letter lower-cased), `npc_name(id, context)` (a live NPC's
  profile first, so `capital_guard_0` → "Guarda da Capital"), `action_key_label(action)` (key
  from the InputMap, e.g. "E"), `prompt_text(interactable)` → `"[E] Abrir porta"`.
- Prompts: `Interactable.get_prompt_args()` (new, default `[]`) fills `%s` in the prompt key;
  `StealableItem` passes the item name, so `PROMPT_PICK_UP` = "Pegar %s" → "Pegar machado do
  lenhador". "Fazer barulho" is in the always-on hints line (`HUD_HINTS`: Q / Ctrl / V).
- `Hud` (`src/ui/hud.gd`): `refresh()` every frame reads TimeManager, WorldState and the Saci
  (group `player`): `clock_label`, `firewood_label` + `firewood_bar` (coloured by pile state),
  `alert_label`, `carry_label`, `stance_label` ("Furtivo"), `prompt_label`, `hints_label`,
  `game_over_label` (visible while `WorldState.is_cave_exposed()`, `MSG_GAME_OVER_CAVE`; the
  run does not end, Stage 9 decides). `Hud.style_label()` is the shared outline style.
- `NoiseRing` (`src/ui/noise_ring.gd`): flashes for `SoundSystem.noise_processed` whose origin is
  within 2.5 m of the Saci (its steps, knocks and doors), ring radius ∝ noise radius (16 m =
  edge), brightness/width ∝ intensity, fades in 1 s; a quieter noise does not replace a louder
  ring still visible.
- `EventFeed` (`src/ui/event_feed.gd`, inside the HUD): up to 5 lines, 6 s each, no
  immediate repeats. Messages: `item_missing_noticed` (`MSG_MISSING_<ITEM_ID>`, generic
  `MSG_ITEM_MISSING` fallback), `item_deposited`, `item_replaced`, `rumor_spread`,
  `folk_sign_noticed`, Capital Guards arrive/leave, alert → HEIGHTENED / back to NORMAL,
  `cave_threatened`, `cave_exposed`, `player_spotted`, `player_caught`, `guard_alerted`,
  `npc_woke_up` (only knock/door causes), bad-night outcomes (`npc_rest_evaluated` DELAYED /
  FAILED), firewood below 40 / empty, `wood_cut`. Adding an item means adding its
  `MSG_MISSING_<ID>` row (the test checks it).
- `DebugOverlay` (`src/ui/debug_overlay.gd`): new input actions `toggle_debug` F3,
  `debug_skip_hour` F4 (+1 game hour), `debug_pause` F5, `debug_speed` F6 (60 / 6 / 1 real s per
  game hour). Clock keys only work while it is open. Shows clock, firewood, forest, alert,
  attention, guards, missing/stashed items and one line per NPC (state, target marker, sleep
  depth, rest quality, BLOCKED). English on purpose (developer tool) and exempt from the strings
  test. `SecuritySystem` joined group `security_system` (`SecuritySystem.GROUP`) for it.
- `tests/test_ui.gd`: the key test scans string literals in `src/**/*.gd` that look like keys
  (`UPPER_SNAKE` with an underscore), `*_key = "..."` in `assets/data/**/*.tres` and the
  per-item missing keys, and checks each is in `strings.csv` and translates at runtime; it also
  validates the csv (2 columns, no duplicates, no empty texts). The hard-coded test fails on
  any literal in `src/**/*.gd` with two words or an accented letter (outside lines with
  `push_warning(` / `push_error(` / `print(` / `errors.append(` / `assert(`), and on
  `text = "..."` in any .tscn. Keep developer messages on those lines or in the exempt overlay.
- CSV rows with commas must be quoted (the Stage 8 rows were written with Python's csv module).
- A screenshot from a real window (1280×720) looked right: status top-left, messages top centre,
  noise ring bottom-left, prompt/hints bottom centre, carried item bottom-right.
