## Pause menu (Stage 34): `pause` (Esc / gamepad Start) stops the whole game tree and shows
## Continue and Back to the main menu over a dimmed screen. This layer keeps running while the
## tree is paused. Built in code like the HUD: every text goes through tr().
class_name PauseMenu
extends CanvasLayer

const MAIN_MENU_SCENE: String = "res://src/ui/main_menu.tscn"

## Emitted when the menu opens (true) or closes (false).
signal pause_toggled(paused: bool)

var root: Control
var resume_button: Button
var main_menu_button: Button


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	root.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		if event.is_action_pressed(&"pause") or event.is_action_pressed(&"menu_back"):
			resume()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"pause"):
		open()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return root.visible


func open() -> void:
	if is_open():
		return
	root.visible = true
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resume_button.grab_focus()
	pause_toggled.emit(true)


func resume() -> void:
	if not is_open():
		return
	root.visible = false
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	pause_toggled.emit(false)


## Leaves the run: unpauses (the main menu must not start paused) and loads the start screen,
## which resets the singletons when a new game starts.
func go_to_main_menu() -> void:
	root.visible = false
	get_tree().paused = false
	pause_toggled.emit(false)
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _build() -> void:
	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.02, 0.65)
	root.add_child(dim)

	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -170
	box.offset_right = 170
	box.offset_top = -150
	box.offset_bottom = 150
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override(&"separation", 14)
	root.add_child(box)

	var title: Label = Label.new()
	title.name = "Title"
	Hud.style_label(title, 44)
	title.text = tr("PAUSE_TITLE")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override(&"font_color", MainMenu.PAPER)
	box.add_child(title)

	resume_button = _button(box, "Resume", "PAUSE_RESUME")
	resume_button.pressed.connect(resume)
	main_menu_button = _button(box, "MainMenu", "PAUSE_MAIN_MENU")
	main_menu_button.pressed.connect(go_to_main_menu)

	var warning: Label = Label.new()
	warning.name = "Warning"
	Hud.style_label(warning, 15)
	warning.text = tr("PAUSE_PROGRESS_WARNING")
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.modulate = Color(1, 1, 1, 0.7)
	box.add_child(warning)


func _button(parent: Control, button_name: String, key: String) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.text = tr(key)
	MainMenu.style_button(button)
	button.size_flags_horizontal = Control.SIZE_FILL
	parent.add_child(button)
	return button
