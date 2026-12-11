# Stage 33 — Main menu
GDD: §1, §2, §8.2 `src/ui/`
- [x] Start screen as the main scene: title, Novo Jogo, História, Sair.
- [x] História: the Saci legend (who he is, origin, pranks) and the game's premise, in pt-BR.
- [x] New game resets the singletons before loading `game.tscn`.
- [x] Strings and tests.
Notes:
- `src/ui/main_menu.tscn` (root `Control` + `MainMenu`, `src/ui/main_menu.gd`) is now
  `run/main_scene`; tests and the visual tour still load `scenes/game.tscn` directly. Controls are
  built in code (`_build`), labels reuse `Hud.style_label`.
- Backdrop: dusk gradient plus a `SubViewportContainer` (own 3D world) with `saci.glb` playing
  `idle` through `CharacterAnimator` + `SaciAnimator.LOOPING`, swinging gently on `SaciPivot`.
- Story panel: `STORY_KEYS` in reading order (`STORY_*_HEADING` + paragraphs), one autowrapped
  label each in a `ScrollContainer`; Voltar or `menu_back` (Esc / gamepad B) closes it; the right stick
  (`look_up`/`look_down`) scrolls. Focus goes to the first button of each view (keyboard/gamepad).
  Text written from web sources on the legend (Yaci-Yaterê, carapuça, redemoinho, peneira e
  garrafa, crinas trançadas, Dia do Saci 31/10) — paraphrased, not quoted.
- `MainMenu.reset_world()` (static): `TimeManager` / `WorldState` / `WeatherManager.reset()` —
  the clock ticks while the menu is open. `start_new_game()` then `change_scene_to_file`.
  There is no pause menu or way back to the menu from the game yet.
- Strings: `MENU_SUBTITLE`, `MENU_NEW_GAME`, `MENU_STORY`, `MENU_QUIT`, `MENU_BACK`,
  `STORY_TITLE`, `STORY_*`.
- Windowed check (1280×720 screenshots): menu and story panel look right.
- Gamepad: Godot's default `ui_accept` has no pad button, so project.godot overrides it with
  Enter / Kp Enter / Space + **A**. B stays out of `ui_cancel` (B is also sneak, and `ui_cancel`
  frees the mouse in `camera_rig.gd`), hence the separate `menu_back` action.
- Tests: `tests/test_main_menu.gd` (incl. real A/B presses through the viewport; it puts
  `InputDevice` back to keyboard afterwards, or the HUD key-label tests see pad labels).
