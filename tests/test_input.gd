## Stage 13: gamepad bindings, last-used device tracking, button labels and right-stick look.
extends "res://tests/test_case.gd"

const SACI_SCENE: String = "res://src/player/saci.tscn"
const GAMEPLAY_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right", &"sneak", &"jump",
	&"interact", &"toggle_camera", &"whistle", &"throw_stone", &"drop_item", &"pause",
]
const LOOK_ACTIONS: Array[StringName] = [&"look_left", &"look_right", &"look_up", &"look_down"]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _has_event(action: StringName, type: String) -> bool:
	return InputMap.action_get_events(action).any(func(event: InputEvent) -> bool:
		return event.is_class(type))


func test_every_action_has_a_gamepad_binding() -> void:
	for action: StringName in GAMEPLAY_ACTIONS + LOOK_ACTIONS:
		check(InputMap.has_action(action), "%s exists" % action)
		check(_has_event(action, "InputEventJoypadButton") or _has_event(action, "InputEventJoypadMotion"),
			"%s has a gamepad binding" % action)
	for action: StringName in GAMEPLAY_ACTIONS:
		check(_has_event(action, "InputEventKey"), "%s keeps its key" % action)
	check(_has_event(&"move_left", "InputEventJoypadMotion"), "left stick moves")
	check(_has_event(&"look_right", "InputEventJoypadMotion"), "right stick looks")


func test_labels_follow_the_last_device() -> void:
	var before: bool = InputDevice.using_gamepad
	InputDevice.set_using_gamepad(false)
	check_eq(UiText.action_key_label(&"interact"), "E", "keyboard: interact key")
	InputDevice.set_using_gamepad(true)
	check_eq(UiText.action_key_label(&"interact"), "X", "gamepad: interact button")
	check_eq(UiText.action_key_label(&"jump"), "A", "gamepad: jump button")
	check_eq(UiText.action_key_label(&"whistle"), "RB", "gamepad: whistle button")
	check_eq(UiText.action_key_label(&"throw_stone"), "RT", "gamepad: throw trigger")
	check_eq(UiText.action_key_label(&"drop_item"), "↓", "gamepad: drop on the d-pad")
	check_eq(UiText.action_key_label(&"sneak"), "LT", "gamepad: sneak trigger")
	check_eq(UiText.action_key_label(&"toggle_camera"), "Y", "gamepad: camera button")
	var door: InteractiveDoor = InteractiveDoor.new()
	check_eq(UiText.prompt_text(door), "[X] Abrir porta", "gamepad door prompt")
	door.free()
	InputDevice.set_using_gamepad(before)


func test_device_changes_from_events() -> void:
	var before: bool = InputDevice.using_gamepad
	InputDevice.set_using_gamepad(false)
	var changes: Array[bool] = []
	var record: Callable = func(gamepad: bool) -> void: changes.append(gamepad)
	InputDevice.device_changed.connect(record)

	var drift: InputEventJoypadMotion = InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_LEFT_X
	drift.axis_value = 0.1
	InputDevice.notice_event(drift)
	check(not InputDevice.using_gamepad, "stick drift is ignored")
	var button: InputEventJoypadButton = InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = true
	InputDevice.notice_event(button)
	InputDevice.notice_event(button)
	check(InputDevice.using_gamepad, "a button press switches to the gamepad")
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	InputDevice.notice_event(key)
	check(not InputDevice.using_gamepad, "a key switches back")
	var stick: InputEventJoypadMotion = InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = -0.9
	InputDevice.notice_event(stick)

	InputDevice.device_changed.disconnect(record)
	check_eq(changes, [true, false, true] as Array[bool], "device_changed once per real change")
	InputDevice.set_using_gamepad(before)


func test_right_stick_turns_the_camera() -> void:
	await wait_frames(1)
	var saci: SaciController = (load(SACI_SCENE) as PackedScene).instantiate()
	saci.spawn_marker = &""
	_tree().root.add_child(saci)
	var rig: CameraRig = saci.camera_rig
	rig.set_process(false)

	var yaw_before: float = rig.yaw.rotation.y
	Input.action_press(&"look_right", 1.0)
	rig._process(0.1)
	Input.action_release(&"look_right")
	check(rig.yaw.rotation.y < yaw_before - 0.1, "stick right turns the view right")

	var pitch_before: float = rig.pitch_degrees
	Input.action_press(&"look_up", 1.0)
	rig._process(0.1)
	Input.action_release(&"look_up")
	check(rig.pitch_degrees > pitch_before + 5.0, "stick up looks up")

	for i: int in 50:
		rig.apply_stick(Vector2(0.0, 1.0), 0.1)
	check_eq(rig.pitch_degrees, rig.third_person_pitch_range.x, "pitch stays clamped")
	saci.queue_free()
	await wait_frames(1)
