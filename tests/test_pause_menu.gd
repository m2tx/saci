## Stage 34: the pause menu (Esc / Start) stops the game and can go back to the main menu.
extends "res://tests/test_case.gd"

const PAUSE_SCENE: String = "res://src/ui/pause_menu.tscn"
const GAME_SCENE: String = "res://scenes/game.tscn"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _spawn() -> PauseMenu:
	TranslationServer.set_locale("pt_BR")
	var menu: PauseMenu = (load(PAUSE_SCENE) as PackedScene).instantiate() as PauseMenu
	_tree().root.add_child(menu)
	return menu


func _free(menu: PauseMenu) -> void:
	_tree().paused = false
	InputDevice.set_using_gamepad(false)  # pad presses switch the HUD key labels
	menu.queue_free()
	await wait_frames(1)


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await wait_frames(2)


func _action(action: StringName, pressed: bool = true) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = pressed
	return event


func _joypad(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func test_pause_action_bindings() -> void:
	var keys: bool = false
	var start: bool = false
	for event: InputEvent in InputMap.action_get_events(&"pause"):
		keys = keys or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE)
		start = start or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START)
	check(keys, "Esc pauses")
	check(start, "gamepad Start pauses")


func test_game_scene_has_the_pause_menu() -> void:
	var state: SceneState = (load(GAME_SCENE) as PackedScene).get_state()
	var found: bool = false
	for i: int in state.get_node_count():
		found = found or state.get_node_name(i) == &"PauseMenu"
	check(found, "game.tscn has PauseMenu")
	check(ResourceLoader.exists(PauseMenu.MAIN_MENU_SCENE), "main menu scene exists")


func test_pause_and_resume() -> void:
	var menu: PauseMenu = _spawn()
	await wait_frames(1)
	check(not menu.is_open(), "closed at start")
	check_eq(menu.process_mode, Node.PROCESS_MODE_ALWAYS, "runs while paused")
	check_eq(menu.resume_button.text, "Continuar", "resume text")
	check_eq(menu.main_menu_button.text, "Voltar ao menu inicial", "main menu text")
	check(menu.main_menu_button.pressed.is_connected(menu.go_to_main_menu), "main menu button wired")

	await _send(_action(&"pause"))
	check(menu.is_open(), "pause opens the menu")
	check(_tree().paused, "tree paused")
	check(menu.resume_button.has_focus(), "resume focused for keyboard/gamepad")
	var minutes: float = TimeManager.total_minutes
	await wait_frames(5)
	check_eq(TimeManager.total_minutes, minutes, "the clock stops while paused")

	await _send(_action(&"pause"))
	check(not menu.is_open(), "pause again resumes")
	check(not _tree().paused, "tree running again")
	await _free(menu)


func test_gamepad_resume_and_back() -> void:
	var menu: PauseMenu = _spawn()
	await wait_frames(1)
	await _send(_joypad(JOY_BUTTON_START, true))
	await _send(_joypad(JOY_BUTTON_START, false))
	check(menu.is_open(), "Start opens")
	await _send(_joypad(JOY_BUTTON_A, true))
	await _send(_joypad(JOY_BUTTON_A, false))
	check(not menu.is_open(), "A on Continuar resumes")
	check(not _tree().paused, "unpaused by A")

	menu.open()
	await _send(_joypad(JOY_BUTTON_B, true))
	await _send(_joypad(JOY_BUTTON_B, false))
	check(not menu.is_open(), "B resumes")
	await _free(menu)
