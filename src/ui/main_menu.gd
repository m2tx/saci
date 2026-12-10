## Start screen (Stage 33): the game title over a dusk forest backdrop with the Saci model
## hopping in place, and the buttons New Game, Story and Quit. Story opens a scrolling panel
## that presents the Saci legend and what this game is about. Built in code like the HUD:
## every text goes through tr().
class_name MainMenu
extends Control

const GAME_SCENE: String = "res://scenes/game.tscn"
const SACI_MODEL: String = "res://assets/models/characters/saci.glb"
## The story panel, in reading order: a heading key starts a section, the rest are paragraphs.
const STORY_HEADINGS: Array[String] = [
	"STORY_WHO_HEADING", "STORY_ORIGIN_HEADING", "STORY_PRANKS_HEADING", "STORY_GAME_HEADING",
]
const STORY_KEYS: Array[String] = [
	"STORY_WHO_HEADING", "STORY_WHO_1", "STORY_WHO_2",
	"STORY_ORIGIN_HEADING", "STORY_ORIGIN_1", "STORY_ORIGIN_2", "STORY_ORIGIN_3",
	"STORY_PRANKS_HEADING", "STORY_PRANKS_1", "STORY_PRANKS_2",
	"STORY_GAME_HEADING", "STORY_GAME_1", "STORY_GAME_2", "STORY_GAME_3", "STORY_GAME_4",
]
## Turntable speed of the Saci model (radians per second) and how far it swings each way.
const TURN_SPEED: float = 0.35
const TURN_RANGE: float = 0.6
## Gamepad A confirms through ui_accept (project.godot adds it). Back is its own action
## (Esc / gamepad B): B is also sneak, so it is kept out of ui_cancel, which frees the mouse in game.
## Pixels per second the story scrolls with the gamepad's right stick.
const STICK_SCROLL_SPEED: float = 700.0
const ACCENT: Color = Color(0.95, 0.3, 0.22)
const PAPER: Color = Color(0.98, 0.94, 0.84)

## Emitted just before the game scene replaces the menu.
signal new_game_started

var menu_box: VBoxContainer
var new_game_button: Button
var story_button: Button
var quit_button: Button
var story_panel: PanelContainer
var story_scroll: ScrollContainer
var back_button: Button
var saci_pivot: Node3D
var _turn_time: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_menu()


func _process(delta: float) -> void:
	_turn_time += delta
	if saci_pivot != null:
		saci_pivot.rotation.y = sin(_turn_time * TURN_SPEED) * TURN_RANGE
	if is_story_open():
		var stick: float = Input.get_axis(&"look_up", &"look_down")
		if absf(stick) > 0.0:
			story_scroll.scroll_vertical += int(stick * STICK_SCROLL_SPEED * delta)


func _unhandled_input(event: InputEvent) -> void:
	if is_story_open() and event.is_action_pressed(&"menu_back"):
		show_menu()
		get_viewport().set_input_as_handled()


func is_story_open() -> bool:
	return story_panel != null and story_panel.visible


func show_menu() -> void:
	story_panel.visible = false
	menu_box.visible = true
	if is_inside_tree():
		new_game_button.grab_focus()


func show_story() -> void:
	menu_box.visible = false
	story_panel.visible = true
	story_scroll.scroll_vertical = 0
	if is_inside_tree():
		back_button.grab_focus()


## Puts the global singletons back at the start of a run: the clock ran while the menu
## was open, and a previous run may have changed the world.
static func reset_world() -> void:
	TimeManager.reset()
	WorldState.reset()
	WeatherManager.reset()


func start_new_game() -> void:
	reset_world()
	new_game_started.emit()
	get_tree().change_scene_to_file(GAME_SCENE)


func _build() -> void:
	var background: TextureRect = TextureRect.new()
	background.name = "Background"
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(0.16, 0.1, 0.2))
	gradient.set_color(1, Color(0.03, 0.09, 0.05))
	gradient.add_point(0.55, Color(0.35, 0.17, 0.12))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	background.texture = texture
	add_child(background)

	add_child(_build_saci_view())

	menu_box = VBoxContainer.new()
	menu_box.name = "Menu"
	menu_box.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	menu_box.offset_left = 72
	menu_box.offset_right = 640
	menu_box.alignment = BoxContainer.ALIGNMENT_CENTER
	menu_box.add_theme_constant_override(&"separation", 14)
	add_child(menu_box)

	var title: Label = _label(menu_box, "Title", 54)
	title.text = tr("GAME_TITLE")
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_color_override(&"font_color", PAPER)
	title.add_theme_constant_override(&"outline_size", 10)
	var subtitle: Label = _label(menu_box, "Subtitle", 20)
	subtitle.text = tr("MENU_SUBTITLE")
	subtitle.modulate = Color(1, 1, 1, 0.8)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 28)
	menu_box.add_child(spacer)

	new_game_button = _button(menu_box, "NewGame", "MENU_NEW_GAME")
	new_game_button.pressed.connect(start_new_game)
	story_button = _button(menu_box, "Story", "MENU_STORY")
	story_button.pressed.connect(show_story)
	quit_button = _button(menu_box, "Quit", "MENU_QUIT")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	quit_button.visible = not OS.has_feature("web")

	add_child(_build_story_panel())


## A SubViewport with its own 3D world: the Saci idling in warm light.
func _build_saci_view() -> SubViewportContainer:
	var container: SubViewportContainer = SubViewportContainer.new()
	container.name = "SaciView"
	container.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	container.anchor_left = 0.45
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport: SubViewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	container.add_child(viewport)

	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.45, 0.4, 0.55)
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)

	var camera: Camera3D = Camera3D.new()
	camera.fov = 32.0
	camera.position = Vector3(0.0, 0.7, 3.5)
	camera.rotation.x = -0.06
	viewport.add_child(camera)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.78, 0.55)
	sun.light_energy = 1.4
	sun.rotation = Vector3(-0.7, 0.6, 0.0)
	viewport.add_child(sun)
	var rim: OmniLight3D = OmniLight3D.new()
	rim.light_color = ACCENT
	rim.light_energy = 2.0
	rim.omni_range = 4.0
	rim.position = Vector3(-1.2, 1.4, -1.0)
	viewport.add_child(rim)

	saci_pivot = Node3D.new()
	saci_pivot.name = "SaciPivot"
	viewport.add_child(saci_pivot)
	var scene: PackedScene = load(SACI_MODEL) as PackedScene
	if scene != null:
		var model: Node3D = scene.instantiate() as Node3D
		model.name = "Model"
		model.rotation.y = PI
		saci_pivot.add_child(model)
		var player: AnimationPlayer = CharacterAnimator.find_player(model)
		if player != null:
			CharacterAnimator.new(player, SaciAnimator.LOOPING).play(&"idle", 0.0)
	return container


func _build_story_panel() -> PanelContainer:
	story_panel = PanelContainer.new()
	story_panel.name = "StoryPanel"
	story_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	story_panel.anchor_left = 0.06
	story_panel.anchor_right = 0.62
	story_panel.anchor_top = 0.06
	story_panel.anchor_bottom = 0.94
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.04, 0.88)
	style.border_color = ACCENT
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	story_panel.add_theme_stylebox_override(&"panel", style)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	story_panel.add_child(column)
	var title: Label = _label(column, "StoryTitle", 34)
	title.text = tr("STORY_TITLE")
	title.add_theme_color_override(&"font_color", PAPER)

	story_scroll = ScrollContainer.new()
	story_scroll.name = "Scroll"
	story_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	story_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(story_scroll)
	var text_box: VBoxContainer = VBoxContainer.new()
	text_box.name = "Text"
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override(&"separation", 10)
	story_scroll.add_child(text_box)
	for key: String in STORY_KEYS:
		var heading: bool = STORY_HEADINGS.has(key)
		var label: Label = _label(text_box, key.to_pascal_case(), 24 if heading else 18)
		label.text = tr(key)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if heading:
			label.add_theme_color_override(&"font_color", ACCENT.lightened(0.25))
			label.add_theme_constant_override(&"outline_size", 4)
		else:
			label.add_theme_color_override(&"font_color", PAPER)
			label.add_theme_constant_override(&"outline_size", 0)

	back_button = _button(column, "Back", "MENU_BACK")
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_button.pressed.connect(show_menu)
	return story_panel


func _label(parent: Control, label_name: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.name = label_name
	Hud.style_label(label, font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, button_name: String, key: String) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.text = tr(key)
	style_button(button)
	parent.add_child(button)
	return button


## The menu button look (dark plate, red hover, light focus frame), shared with the pause menu.
static func style_button(button: Button) -> void:
	button.custom_minimum_size = Vector2(260, 52)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override(&"font_size", 24)
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.07, 0.05, 0.7)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 20
	normal.content_margin_right = 20
	normal.border_color = Color(PAPER, 0.3)
	normal.set_border_width_all(1)
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(ACCENT, 0.85)
	hover.border_color = Color(ACCENT, 0.85)
	var focus: StyleBoxFlat = hover.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = PAPER
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override(&"normal", normal)
	button.add_theme_stylebox_override(&"hover", hover)
	button.add_theme_stylebox_override(&"pressed", hover)
	button.add_theme_stylebox_override(&"focus", focus)
