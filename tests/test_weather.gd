## Stage 19: rare rain, doused torches, the rain's stealth bonus and the guard relighting.
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const TIAGO_ROUTINE: String = "res://assets/data/routines/tiago_routine.tres"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _restore() -> void:
	WeatherManager.random_weather = false
	WeatherManager.rain_chance_per_day = WeatherManager.DEFAULT_RAIN_CHANCE
	WeatherManager.reset()
	TimeManager.reset()
	WorldState.reset()


func test_rain_is_rare_and_seeded() -> void:
	await wait_frames(1)  # autoloads ready
	TimeManager.reset()
	WeatherManager.random_weather = true
	WeatherManager.set_seed(1234)
	var rainy: int = 0
	for i: int in 1000:
		if WeatherManager._roll_day(0):
			rainy += 1
			check(WeatherManager.rain_end_minutes - WeatherManager.rain_start_minutes >= 2 * 60.0,
				"a shower lasts at least two hours")
	check(rainy > 30 and rainy < 140, "about 8 %% of the days rain (%d / 1000)" % rainy)
	WeatherManager.rain_chance_per_day = 0.0
	var none: bool = true
	for i: int in 200:
		none = none and not WeatherManager._roll_day(0)
	check(none, "no rain at 0 %")
	WeatherManager.random_weather = false
	WeatherManager.rain_chance_per_day = 1.0
	check(not WeatherManager._roll_day(0), "random weather off: never rolls rain")
	WeatherManager.random_weather = true
	WeatherManager.reset()
	check(WeatherManager.rain_start_minutes >= TimeManager.total_minutes + 60.0,
		"a new game never starts in the rain")
	_restore()


func test_rain_follows_the_clock() -> void:
	await wait_frames(1)  # autoloads ready
	_restore()
	TimeManager.paused = true
	var changes: Array = []
	var record: Callable = func(weather: int) -> void: changes.append(weather)
	WeatherManager.weather_changed.connect(record)
	WeatherManager.rain_start_minutes = TimeManager.total_minutes + 60.0
	WeatherManager.rain_end_minutes = TimeManager.total_minutes + 180.0
	TimeManager.advance_minutes(30.0)
	check(not WeatherManager.is_raining(), "dry before the shower")
	TimeManager.advance_minutes(30.0)
	check(WeatherManager.is_raining(), "rains from the scheduled hour")
	TimeManager.advance_minutes(120.0)
	check(not WeatherManager.is_raining(), "stops after it")
	check_eq(changes, [WeatherManager.Weather.RAIN, WeatherManager.Weather.CLEAR], "weather_changed")
	WeatherManager.start_rain(1.0)
	check(WeatherManager.is_raining(), "start_rain")
	WeatherManager.stop_rain()
	check(not WeatherManager.is_raining(), "stop_rain")
	WeatherManager.weather_changed.disconnect(record)
	_restore()


func test_rain_douses_torches_until_relit() -> void:
	await wait_frames(1)  # autoloads ready
	_restore()
	var outdoor: Torch = Torch.new()
	var sheltered: Torch = Torch.new()
	sheltered.exposed = false
	_tree().root.add_child(outdoor)
	_tree().root.add_child(sheltered)
	WeatherManager.start_rain(2.0)  # by day
	check(outdoor.doused and not sheltered.doused, "rain douses only exposed torches")
	WeatherManager.stop_rain()
	outdoor.update_for_phase(TimeManager.DayPhase.DUSK)
	sheltered.update_for_phase(TimeManager.DayPhase.DUSK)
	check(not outdoor.lit, "a doused torch stays dark at dusk after the rain")
	check(sheltered.lit, "a sheltered torch burns")
	check(WorldState.needs_torch_relight(), "the guard is needed")
	check_eq(WorldState.get_doused_torches(), [outdoor] as Array[Node3D], "doused torches")
	WeatherManager.start_rain(1.0)
	check(not WorldState.needs_torch_relight(), "no relighting in the rain")
	WeatherManager.stop_rain()
	check(outdoor.relight() and outdoor.lit, "relit")
	check(not WorldState.needs_torch_relight(), "nothing left to relight")
	# A torch created while it rains starts doused.
	WeatherManager.start_rain(1.0)
	var late: Torch = Torch.new()
	_tree().root.add_child(late)
	check(late.doused, "torch made in the rain is doused")
	for torch: Torch in [outdoor, sheltered, late]:
		torch.queue_free()
	await wait_frames(1)
	_restore()


func test_rain_hides_the_saci_a_little() -> void:
	await wait_frames(1)  # autoloads ready
	_restore()
	var emitters: Array[Node] = []
	check_eq(SoundSystem.masking_at(Vector3.ZERO, Vector3(3, 0, 0), emitters), 0.0, "no masking when dry")
	var perception: NpcPerception = NpcPerception.new()
	var dry_view: float = perception.get_view_distance(false)
	WeatherManager.start_rain(1.0)
	check(is_equal_approx(SoundSystem.masking_at(Vector3.ZERO, Vector3(3, 0, 0), emitters),
		WeatherManager.RAIN_NOISE_MASKING), "rain masks noises")
	var noise: NoiseEvent = SoundSystem.build_event(Vector3.ZERO, 10.0, 0.6, &"step", Vector3(5, 0, 0), emitters)
	check(is_equal_approx(noise.perceived, 0.3 - WeatherManager.RAIN_NOISE_MASKING), "perceived loudness drops")
	check(is_equal_approx(perception.get_view_distance(false), dry_view * WeatherManager.RAIN_VIEW_FACTOR),
		"NPCs see less far in the rain")
	perception.free()
	_restore()


func test_guard_routine_relights_after_rain() -> void:
	await wait_frames(1)  # autoloads ready
	_restore()
	var routine: RoutineResource = load(TIAGO_ROUTINE) as RoutineResource
	check(routine.validate().is_empty(), "Tiago's routine is valid: %s" % [routine.validate()])
	var block: RoutineBlock = routine.get_block_at(17.5)
	check_eq(block.action_state, RoutineBlock.Action.LIGHT_TORCHES, "end of the afternoon: torch round")
	check_eq(block.target_marker, &"TorchRoute", "along the torch route")
	var torch: Torch = Torch.new()
	_tree().root.add_child(torch)
	var decision: RoutineDecision = RoutineDecision.decide(block, WorldState, false, &"guard_post_spot_seat")
	check_eq(decision.action, RoutineBlock.Action.PATROL, "no doused torch: usual patrol")
	torch.douse()
	decision = RoutineDecision.decide(block, WorldState, false, &"guard_post_spot_seat")
	check_eq(decision.action, RoutineBlock.Action.LIGHT_TORCHES, "doused torches: relight them")
	WeatherManager.start_rain(1.0)
	decision = RoutineDecision.decide(block, WorldState, false, &"guard_post_spot_seat")
	check_eq(decision.action, RoutineBlock.Action.PATROL, "still raining: patrol instead")
	torch.queue_free()
	await wait_frames(1)
	_restore()


func test_tiago_relights_the_village_torches() -> void:
	await wait_frames(1)  # autoloads ready
	_restore()
	TimeManager.paused = true
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	var tiago: Npc = game.get_node(^"NPCs/Tiago")
	for i: int in 120:
		await _tree().physics_frame
		if tiago.brain.started:
			break
	var torches: Array[Node] = _tree().get_nodes_in_group(Torch.GROUP)
	check(torches.size() >= 8, "village torches in the game (%d)" % torches.size())
	# A night shower puts them out; the next afternoon is dry.
	TimeManager.skip_to_hour(10.0)
	WeatherManager.start_rain(2.0)
	TimeManager.advance_minutes(150.0)
	check(not WeatherManager.is_raining(), "the shower is over")
	check_eq(WorldState.get_doused_torches().size(), torches.size(), "every torch is doused")
	TimeManager.skip_to_hour(17.0)
	check_eq(tiago.brain.decision.action, RoutineBlock.Action.LIGHT_TORCHES, "Tiago goes to relight them")
	check_eq(tiago.brain.target_marker, &"TorchRoute", "along the torch route")
	# Skip each walk: drop him at his destination and let him work there.
	for round: int in 30:
		if WorldState.get_doused_torches().is_empty():
			break
		var target: Node3D = tiago.brain.get_target_node()
		tiago.global_position = tiago.floor_point(target.global_position)
		for i: int in 30:
			await _tree().physics_frame
			if tiago.brain.state == NPCBrain.State.WORK:
				break
		TimeManager.advance_minutes(tiago.brain.light_torch_minutes)
	check(WorldState.get_doused_torches().is_empty(), "every torch relit (%d left)" % WorldState.get_doused_torches().size())
	check_eq(tiago.brain.decision.action, RoutineBlock.Action.PATROL, "then back to the patrol")
	TimeManager.skip_to_hour(19.5)
	for node: Node in torches:
		check((node as Torch).lit, "%s burns at night" % node.get_path())
	game.queue_free()
	await wait_frames(1)
	_restore()
