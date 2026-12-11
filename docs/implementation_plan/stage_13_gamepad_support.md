# Stage 13 — Gamepad support
GDD: §3 (camera), §8.4 B (player)
- [x] Every gameplay action also has a gamepad binding (SDL standard layout): left stick moves,
      A jumps, X interacts, LT/B sneak, Y toggles the camera, RB knocks, Back toggles debug.
- [x] The right stick turns the camera (new `look_*` actions), in both camera modes.
- [x] `InputDevice` autoload tracks the last device used (`device_changed`); HUD hints and prompts
      show gamepad button labels ("X", "LB"...) when it is the gamepad, key names otherwise.
- [x] Tests: bindings exist, labels follow the device, the right stick turns the camera.
Notes:
- **Bindings** (`project.godot`, device −1, SDL standard layout): left stick axes 0/1 on
  `move_*` (deadzone 0.25), A `jump`, X `interact`, LT (axis 4) and B `sneak`, Y `toggle_camera`,
  RB `make_noise`, Back `toggle_debug`; new `look_left/right/up/down` on right stick axes 2/3
  (deadzone 0.2). Start is already in Godot's built-in `ui_cancel` (releases the mouse).
  Analog movement needed no change: `simulate` already scales speed by the stick length.
- **Camera** (`camera_rig.gd`): `apply_look(yaw_deg, pitch_deg)` is shared by mouse and stick;
  `_process` feeds `apply_stick(Input.get_vector(look_*), delta)` × `stick_sensitivity`
  (150°/s); `stick_enabled` turns it off. The stick works whether or not the mouse is captured.
- **`InputDevice`** autoload (`src/autoload/input_device.gd`): `using_gamepad` from `_input`
  (joypad buttons; axes past 0.5; keys, mouse buttons, mouse motion > 2 px switch back),
  `device_changed(using_gamepad)` only on change; `notice_event()` / `set_using_gamepad()` for tests.
- **Labels** (`UiText.action_key_label`): Xbox names ("A", "X", "LB", "LT"...) from the action's
  first joypad event when `InputDevice.using_gamepad`, key names otherwise
  (`UiText.action_button_label` gives the gamepad label alone). Not translated, like key names.
  The HUD rebuilds hints and the prompt every frame, so it follows the device with no signal.
- Tests: `tests/test_input.gd`.
