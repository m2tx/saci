## Stage 36: at max alert one Capital Guard searches the forest by day for hidden items;
## the other guard and Vigia Tiago walk the rounds around the houses (GDD §4.3).
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const TIAGO_ROUTINE: String = "res://assets/data/routines/tiago_routine.tres"
const FOREST_ROUTINE: String = "res://assets/data/routines/capital_guard_forest_routine.tres"
const EGGS: String = "res://assets/data/items/egg_basket.tres"
const ROUNDS: StringName = &"HouseRoundsRoute"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func test_patrols_take_the_house_rounds_at_max_alert() -> void:
	WorldState.reset()
	var tiago: RoutineResource = load(TIAGO_ROUTINE)
	var morning: RoutineBlock = tiago.get_block_at(9.0)
	var dusk: RoutineBlock = tiago.get_block_at(17.5)
	var seat: StringName = tiago.get_sleep_marker()
	check_eq(RoutineDecision.decide(morning, WorldState, false, seat).marker, &"VillagePatrolRoute",
		"normal patrol on a calm day")
	WorldState.security_alert_level = WorldState.AlertLevel.HEIGHTENED
	check_eq(RoutineDecision.decide(morning, WorldState, false, seat).marker, &"VillagePatrolRoute",
		"heightened is not max alert")
	WorldState.security_alert_level = WorldState.AlertLevel.CAPITAL_GUARDS
	check_eq(RoutineDecision.decide(morning, WorldState, false, seat).marker, ROUNDS,
		"round the houses at max alert")
	var torches: RoutineDecision = RoutineDecision.decide(dusk, WorldState, false, seat)
	check_eq(torches.action, RoutineBlock.Action.PATROL, "no doused torch: patrol fallback")
	check_eq(torches.marker, ROUNDS, "the fallback patrol also goes round the houses")
	check_eq(RoutineDecision.decide(tiago.get_block_at(20.0), WorldState, false, seat).marker, seat,
		"the night watch stays at the post")
	WorldState.reset()


func test_forest_routine_data() -> void:
	var routine: RoutineResource = load(FOREST_ROUTINE)
	check(routine.validate().size() == 1 and "no SLEEP block" in routine.validate()[0],
		"forest routine is valid apart from having no sleep (guards don't sleep)")
	check_eq(routine.get_block_at(10.0).action_state, RoutineBlock.Action.SEARCH_FOREST, "forest by day")
	check_eq(routine.get_block_at(20.0).target_marker, ROUNDS, "house rounds in the evening")
	check_eq(routine.get_block_at(3.0).target_marker, ROUNDS, "house rounds at night")
	check(RoutineDecision.is_work(RoutineBlock.Action.SEARCH_FOREST), "searching the forest is work")


func test_capital_guards_search_the_forest_and_walk_the_rounds() -> void:
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	var tiago: Npc = game.get_node(^"NPCs/Tiago")
	var security: SecuritySystem = game.get_node(^"Systems/SecuritySystem")
	for i: int in 120:
		await _tree().physics_frame
		if tiago.brain.started:
			break
	TimeManager.skip_to_hour(9.0)
	check_eq(tiago.brain.target_marker, &"VillagePatrolRoute", "Tiago patrols the street")

	var searches: Array[StringName] = []
	var record: Callable = func(npc_id: StringName) -> void: searches.append(npc_id)
	EventBus.forest_search_started.connect(record)
	security.add_attention(security.capital_guards_threshold)
	for i: int in 60:
		await _tree().physics_frame
		if security.guards.all(func(guard: Npc) -> bool: return guard.brain.started):
			break
	var searcher: Npc = security.guards[0]
	var rounds_guard: Npc = security.guards[1]
	check(searcher.brain.is_searching_forest(), "the first guard searches the forest")
	check_eq(searches, [searcher.npc_id], "forest_search_started once")
	check_eq(rounds_guard.brain.target_marker, ROUNDS, "the second guard walks round the houses")
	TimeManager.advance_minutes(1.0)
	check_eq(tiago.brain.target_marker, ROUNDS, "Tiago switches to the house rounds")

	var clearing: VillageClearing = VillageClearing.find(game)
	var cave: Node3D = game.find_child("cave_spot_drop_zone", true, false)
	check(clearing.is_in_forest(searcher.global_position), "the searcher starts in the forest")
	for i: int in 12:
		var point: Vector3 = searcher.brain.pick_forest_point()
		check(clearing.forest_depth(point) > 0.0, "search point in the forest (depth %.1f)" % clearing.forest_depth(point))
		var to_cave: float = Vector2(point.x, point.z).distance_to(Vector2(cave.global_position.x, cave.global_position.z))
		check(to_cave >= searcher.brain.cave_avoid_radius, "search point away from the cave (%.1f m)" % to_cave)
	TimeManager.advance_minutes(searcher.brain.forest_search_pause_minutes + 1.0)

	# An item hidden in the forest in front of the searcher is taken back.
	var spawner: ItemSpawner = game.get_node(^"Items")
	game.get_node(^"Items/EggBasket").queue_free()
	WorldState.mark_item_missing(&"egg_basket")
	await wait_frames(1)
	searcher.global_position = searcher.floor_point(searcher.global_position)
	searcher.stop()
	var ahead: Vector3 = searcher.floor_point(searcher.global_position + searcher.get_facing() * 2.0)
	spawner.spawn_dropped(load(EGGS), ahead)
	for i: int in 30:
		await _tree().physics_frame
		if searcher.brain.is_returning_item():
			break
	check(searcher.brain.is_returning_item(), "the searcher picks up a hidden item")
	searcher.brain.resume_routine()
	check(searcher.brain.is_searching_forest(), "then goes on searching")
	check_eq(searches.size(), 1, "no second announcement in the same block")
	EventBus.forest_search_started.disconnect(record)

	TimeManager.skip_to_hour(19.0)
	check(not searcher.brain.is_searching_forest(), "no forest search in the evening")
	check_eq(searcher.brain.target_marker, ROUNDS, "the searcher walks the house rounds at night")
	security.dismiss_capital_guards()
	await wait_frames(1)
	TimeManager.skip_to_hour(9.0)
	check_eq(tiago.brain.target_marker, &"VillagePatrolRoute", "Tiago is back on the street after they leave")
	game.queue_free()
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
