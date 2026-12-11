## Stage 46: an awake resident that sees its own house's door open walks there and shuts it;
## asleep it does nothing.
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _door(root: Node3D, building: StringName, at: Vector3) -> InteractiveDoor:
	var door: InteractiveDoor = InteractiveDoor.new()
	door.building_id = building
	door.position = at
	root.add_child(door)
	return door


func test_perception_spots_only_its_own_open_door() -> void:
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var perception: NpcPerception = NpcPerception.new()
	perception.home_building = &"smithy"
	perception.position = Vector3(0, 1.6, 0)  # looking down -Z
	root.add_child(perception)
	var own: InteractiveDoor = _door(root, &"smithy", Vector3(0, 0, -4))
	var other: InteractiveDoor = _door(root, &"bakery", Vector3(1, 0, -3))
	var behind: InteractiveDoor = _door(root, &"smithy", Vector3(0, 0, 4))
	await wait_frames(2)
	check(perception.find_open_home_door() == null, "closed doors are not noticed")
	other.open()
	behind.open()
	check(perception.find_open_home_door() == null, "another house's door, or one behind, is not")
	own.open()
	check(perception.find_open_home_door() == own, "its own open door in view is noticed")
	perception.home_building = &""
	check(perception.find_open_home_door() == null, "no home, no door")
	root.queue_free()
	await wait_frames(1)


func test_awake_resident_shuts_its_open_door() -> void:
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	var otto: Npc = game.get_node(^"NPCs/Otto")
	for i: int in 120:
		await _tree().physics_frame
		if otto.brain.started:
			break
	var door: InteractiveDoor = game.get_node(^"World/Buildings/Smithy/Doors/InteractiveDoor_0")

	# Asleep (06:00): an open door means nothing to him.
	check_eq(otto.brain.state, NPCBrain.State.SLEEP, "Otto sleeps at 06:00")
	otto.sleep.advance(otto.sleep.time_to_deep_sleep_hours * 60.0 * 2.0)  # the creak won't wake him
	game.get_node(^"NPCs/Tiago/NPCBrain").responds_to_guard_alerts = false
	door.open()
	check(otto.sleep.asleep, "Otto sleeps through the creak")
	otto.brain._on_door_spotted(door)
	check(not otto.brain.is_closing_door(), "a sleeper does not get up to shut the door")
	check(door.is_open(), "the door stays open")

	# Awake (09:00, at the anvil): he walks to the door and shuts it.
	TimeManager.skip_to_hour(9.0)
	await wait_frames(1)
	check(not otto.sleep.asleep, "Otto is awake at 09:00")
	var noises: Array[StringName] = []
	var on_noise: Callable = func(_o: Vector3, _r: float, _i: float, type: StringName, _b: StringName) -> void:
		noises.append(type)
	EventBus.building_noise_emitted.connect(on_noise)
	otto.brain._on_door_spotted(door)
	check(otto.brain.is_closing_door(), "he goes to shut his door")
	otto.global_position = otto.brain.door_stand_point(door)
	for i: int in 60:
		await _tree().physics_frame
		if not otto.brain.is_closing_door():
			break
	check_eq(door.state, InteractiveDoor.State.CLOSED, "the door is shut")
	check_eq(noises, [NPCBrain.DOOR_SHUT_SOUND], "shut calmly, with a sound nobody finds suspicious")
	check(not NPCBrain.DOOR_SHUT_SOUND in otto.perception.suspicious_sounds, "door_shut is not suspicious")
	check(otto.brain.is_in_routine(), "back to his routine")
	EventBus.building_noise_emitted.disconnect(on_noise)
	game.queue_free()
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
