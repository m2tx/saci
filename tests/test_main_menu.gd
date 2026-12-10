## Stage 33: the start screen (New Game, Story, Quit) and the Saci story panel.
extends "res://tests/test_case.gd"

const MENU_SCENE: String = "res://src/ui/main_menu.tscn"


func _spawn_menu() -> MainMenu:
	TranslationServer.set_locale("pt_BR")
	var menu: MainMenu = (load(MENU_SCENE) as PackedScene).instantiate() as MainMenu
	(Engine.get_main_loop() as SceneTree).root.add_child(menu)
	return menu


func test_menu_is_the_main_scene() -> void:
	check_eq(ProjectSettings.get_setting("application/run/main_scene"), MENU_SCENE, "main scene")
	check(ResourceLoader.exists(MainMenu.GAME_SCENE), "game scene exists")


func test_menu_buttons() -> void:
	var menu: MainMenu = _spawn_menu()
	await wait_frames(2)
	check(menu.menu_box.visible, "menu visible on start")
	check(not menu.story_panel.visible, "story hidden on start")
	check_eq(menu.new_game_button.text, "Novo Jogo", "new game text")
	check_eq(menu.story_button.text, "História", "story text")
	check_eq(menu.quit_button.text, "Sair", "quit text")
	check(menu.new_game_button.has_focus(), "new game has focus for keyboard/gamepad")
	check(menu.saci_pivot.get_node_or_null(^"Model") != null, "Saci model in the backdrop")
	menu.queue_free()
	await wait_frames(1)


func test_story_opens_and_closes() -> void:
	var menu: MainMenu = _spawn_menu()
	await wait_frames(1)
	menu.story_button.pressed.emit()
	check(menu.is_story_open(), "story opens")
	check(not menu.menu_box.visible, "buttons hidden behind the story")
	check(menu.back_button.has_focus(), "back has focus")
	var text_box: Node = menu.story_scroll.get_node(^"Text")
	check_eq(text_box.get_child_count(), MainMenu.STORY_KEYS.size(), "one label per story key")
	for key: String in MainMenu.STORY_KEYS:
		check(tr_key(key) != key, "story key %s translates" % key)
	menu.back_button.pressed.emit()
	check(not menu.is_story_open(), "back closes the story")
	check(menu.menu_box.visible, "buttons back")

	menu.show_story()
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"menu_back"
	cancel.pressed = true
	menu._unhandled_input(cancel)
	check(not menu.is_story_open(), "menu_back closes the story")
	menu.queue_free()
	await wait_frames(1)


## Real gamepad presses through the viewport: A activates the focused button, B goes back.
func test_gamepad_buttons_work() -> void:
	check(_has_joypad_button(&"ui_accept", JOY_BUTTON_A), "ui_accept has gamepad A")
	check(_has_joypad_button(&"menu_back", JOY_BUTTON_B), "menu_back has gamepad B")
	var menu: MainMenu = _spawn_menu()
	await wait_frames(1)
	menu.story_button.grab_focus()
	await _press_joypad(JOY_BUTTON_A)
	check(menu.is_story_open(), "gamepad A on Historia opens the story")
	await _press_joypad(JOY_BUTTON_B)
	check(not menu.is_story_open(), "gamepad B closes the story")
	InputDevice.set_using_gamepad(false)  # the presses switched the HUD labels to the pad
	menu.queue_free()
	await wait_frames(1)


func _has_joypad_button(action: StringName, button: JoyButton) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false


func _press_joypad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await wait_frames(2)


func test_reset_world_restores_start() -> void:
	TimeManager.reset()
	var start_minutes: float = TimeManager.total_minutes
	TimeManager.advance_minutes(300.0)
	WorldState.set_firewood_stock(3)
	MainMenu.reset_world()
	check_eq(TimeManager.total_minutes, start_minutes, "clock back at the start")
	check_eq(WorldState.firewood_stock, WorldState.FIREWOOD_START, "firewood back at the start")


func tr_key(key: String) -> String:
	return TranslationServer.translate(StringName(key))
