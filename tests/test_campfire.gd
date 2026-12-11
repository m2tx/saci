## Stage 38: the cave campfire the Saci lights and puts out (ambience only).
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _physics_frames(count: int) -> void:
	for i: int in count:
		await _tree().physics_frame


func _restore() -> void:
	WeatherManager.reset()
	TimeManager.reset()
	WorldState.reset()


func _new_fire() -> Campfire:
	var fire: Campfire = Campfire.new()
	fire.anchor_marker = &""
	_tree().root.add_child(fire)
	return fire


func test_campfire_toggles_with_interact() -> void:
	await wait_frames(1)
	_restore()
	var fire: Campfire = _new_fire()
	check(fire.is_lit(), "starts lit")
	check(fire.torch.lit and fire.torch.light.visible and fire.torch.flame.emitting, "flame and light burn")
	check(fire.crackle.playing, "crackles while lit")
	check_eq(fire.get_prompt_key(), "PROMPT_PUT_OUT_FIRE", "offers to put it out")
	check(fire.collision_layer == Interactable.LAYER_INTERACTABLES, "on the interactables layer")
	var changes: Array[bool] = []
	fire.lit_changed.connect(func(value: bool) -> void: changes.append(value))

	fire.interact(null)
	check(not fire.is_lit() and not fire.torch.lit and not fire.torch.light.visible, "put out")
	check(not fire.crackle.playing, "silent when out")
	check(fire.sound.playing, "hiss on putting out")
	check_eq(fire.get_prompt_key(), "PROMPT_LIGHT_FIRE", "offers to light it")

	fire.interact(null)
	check(fire.is_lit() and fire.torch.lit and fire.crackle.playing, "lit again")
	check_eq(changes, [false, true] as Array[bool], "lit_changed on each toggle")
	check(tr("PROMPT_LIGHT_FIRE") != "PROMPT_LIGHT_FIRE", "prompt translated")
	fire.queue_free()
	await wait_frames(1)


func test_campfire_ignores_daylight_rain_and_the_guard() -> void:
	await wait_frames(1)
	_restore()
	var fire: Campfire = _new_fire()
	TimeManager.skip_to_hour(12.0)
	check(fire.torch.lit, "burns at noon")
	WeatherManager.start_rain(1.0)
	check(fire.torch.lit and not fire.torch.doused, "rain cannot reach it")
	check(not fire.torch.is_in_group(Torch.GROUP), "not in the guard's torch round")
	fire.set_lit(false)
	check(WorldState.get_doused_torches().is_empty(), "the guard never comes to relight it")
	TimeManager.skip_to_hour(20.0)
	check(not fire.torch.lit, "stays out at night until the Saci lights it")
	fire.queue_free()
	await wait_frames(1)
	_restore()


func test_cave_campfire_in_the_game() -> void:
	WorldState.reset()
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	await wait_frames(3)
	var fire: Campfire = game.get_node(^"CaveCampfire")
	var spot: Node3D = game.find_child("cave_spot_fire", true, false)
	check(spot != null and fire.global_position.distance_to(spot.global_position) < 0.01, "at the ring of stones")
	check(fire.is_lit(), "burning when the game starts")
	var saci: SaciController = game.get_node(^"Saci")
	saci.input_enabled = false
	saci.global_position = spot.global_position + Vector3(0.8, 0.1, 0.0)
	await _physics_frames(4)
	check(saci.get_interaction_target() == fire, "the fire is the interaction target")
	check(saci.try_interact(), "interaction succeeds")
	check(not fire.is_lit(), "the Saci puts it out")
	game.queue_free()
	await wait_frames(1)
	_restore()
