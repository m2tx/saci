# Stage 34 — Pause menu
GDD: §8.2 `src/ui/`
- [x] `pause` (Esc / gamepad Start) pauses the game tree and shows Continuar / Voltar ao menu inicial.
- [x] Back to the main menu unpauses and loads the start screen (Novo Jogo resets the singletons).
- [x] Keyboard, mouse and gamepad (A confirms, B / Esc / Start resumes).
- [x] Strings and tests.
Notes:
- `src/ui/pause_menu.tscn` (`PauseMenu`, `src/ui/pause_menu.gd`): CanvasLayer 30,
  `PROCESS_MODE_ALWAYS`, instanced in `game.tscn` after `DebugOverlay`. `open()` sets
  `get_tree().paused` (autoloads inherit, so the clock, sounds and NPCs stop) and frees the mouse;
  `resume()` recaptures it; `go_to_main_menu()` unpauses, then `change_scene_to_file`.
- Esc is in `pause`, `menu_back` and `ui_cancel`: the camera rig still frees the mouse on
  `ui_cancel`, harmless since the pause menu shows it anyway.
- `MainMenu.style_button()` (static) is the shared button look; normal buttons got a faint border
  so they read over the dimmed game.
- Windowed check: pause over the game, back to the menu, Novo Jogo starts a fresh unpaused run.
- Tests: `tests/test_pause_menu.gd`; `pause` added to `test_input.gd` GAMEPLAY_ACTIONS.
