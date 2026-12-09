## Smoke test: project configuration from Stage 0.
extends "res://tests/test_case.gd"

const REQUIRED_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sneak", &"jump", &"interact", &"toggle_camera", &"make_noise",
]
const LAYER_NAMES: Array[String] = [
	"world_static", "player", "npcs", "interactables", "triggers",
]


func test_renderer_is_forward_plus() -> void:
	check_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"forward_plus", "renderer")


func test_collision_layer_names() -> void:
	for i: int in LAYER_NAMES.size():
		check_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % (i + 1)),
			LAYER_NAMES[i], "collision layer %d" % (i + 1))


func test_input_actions_exist() -> void:
	for action: StringName in REQUIRED_ACTIONS:
		check(InputMap.has_action(action), "missing input action %s" % action)
		if InputMap.has_action(action):
			check(not InputMap.action_get_events(action).is_empty(),
				"input action %s has no events" % action)


func test_portuguese_translation_loaded() -> void:
	TranslationServer.set_locale("pt_BR")
	check_eq(TranslationServer.translate(&"GAME_TITLE"), &"Saci: Sabotagem no Vilarejo",
		"GAME_TITLE translation")
