## Stage 36: a door is heard inside only by the people of its building; a resident woken
## by it gets up, checks the door and goes back to bed (GDD §4.1).
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const NO_EMITTERS: Array[Node] = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _door_noise(building_id: StringName) -> NoiseEvent:
	return SoundSystem.build_event(Vector3(3, 0, 0), 12.0, 0.6, &"door_open", Vector3.ZERO,
		NO_EMITTERS, building_id)


func _sleeper(home: StringName, minutes_asleep: float) -> SleepComponent:
	var sleep: SleepComponent = SleepComponent.new()
	sleep.time_to_deep_sleep_hours = 4.0
	sleep.home_building = home
	sleep.begin_rest()
	sleep.advance(minutes_asleep)
	return sleep


func test_only_the_household_wakes_at_its_door() -> void:
	var resident: SleepComponent = _sleeper(&"smithy", 0.0)
	var neighbour: SleepComponent = _sleeper(&"bakery", 0.0)
	var noise: NoiseEvent = _door_noise(&"smithy")
	check(noise.perceived > SleepComponent.LIGHT_SLEEP_MIN, "the door is loud enough to wake")
	neighbour.hear_noise(noise)
	check(neighbour.asleep, "a neighbour in another building sleeps on")
	resident.hear_noise(noise)
	check(not resident.asleep, "the resident wakes at its own door")
	check(resident.last_wake_origin.is_equal_approx(noise.origin), "it knows where the noise came from")
	var outdoor: SleepComponent = _sleeper(&"bakery", 0.0)
	outdoor.hear_noise(_door_noise(&""))
	check(not outdoor.asleep, "a noise outdoors still reaches every bed")
	var deep: SleepComponent = _sleeper(&"smithy", 600.0)
	deep.hear_noise(noise)
	check(deep.asleep, "a deep sleeper does not wake at its own door")
	for sleep: SleepComponent in [resident, neighbour, outdoor, deep]:
		sleep.free()


func test_awake_hearing_inside_another_building() -> void:
	var perception: NpcPerception = NpcPerception.new()
	var heard: Array = []
	perception.noise_heard.connect(func(noise: NoiseEvent) -> void: heard.append(noise.building_id))
	var inside: Array[String] = [""]  # lambdas capture locals by value
	perception.building_provider = func() -> String: return inside[0]
	perception.hear_noise(_door_noise(&"smithy"))
	check_eq(heard, [&"smithy"], "outdoors, a door is heard")
	inside[0] = "bakery"
	perception.hear_noise(_door_noise(&"smithy"))
	check_eq(heard.size(), 1, "inside another building it is not")
	inside[0] = "smithy"
	perception.hear_noise(_door_noise(&"smithy"))
	check_eq(heard.size(), 2, "inside the same building it is")
	perception.free()


func test_woken_resident_checks_the_door_and_goes_back_to_bed() -> void:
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
	check_eq(otto.brain.state, NPCBrain.State.SLEEP, "Otto sleeps at 06:00")
	var door: InteractiveDoor = game.get_node(^"World/Buildings/Smithy/Doors/InteractiveDoor_0")
	check_eq(door.building_id, &"smithy", "the door knows its building")
	var tiago: GuardHearingZone = game.get_node(^"Sound/GuardHearingZone")
	game.get_node(^"NPCs/Tiago/NPCBrain").responds_to_guard_alerts = false
	tiago.enabled = true

	# Deep in his sleep: the door does not wake him.
	otto.sleep.advance(otto.sleep.time_to_deep_sleep_hours * 60.0 * 2.0)
	check(otto.sleep.is_deep_sleep(), "Otto is in deep sleep")
	door.open()
	check(otto.sleep.asleep, "a deep sleeper ignores his door")
	check(tiago.alert_mode, "the guard post still hears the smithy door")
	door.close()
	await wait_frames(1)

	# Freshly asleep: he wakes, gets up and goes to the door.
	otto.sleep.wake_up(&"test")
	otto.sleep.fall_asleep()
	var quality: float = otto.sleep.rest_quality
	door.open()
	check(not otto.sleep.asleep, "a light sleeper wakes at his door")
	check(otto.brain.is_checking_door(), "Otto gets up to check the door")
	check(not otto.lying, "out of bed")
	check(otto.sleep.rest_quality < quality, "the awakening costs rest")
	otto.global_position = otto.floor_point(otto.brain.investigate_point)
	for i: int in 30:
		await _tree().physics_frame
		if otto.brain._arrived:
			break
	TimeManager.advance_minutes(otto.brain.door_check_minutes + 0.5)
	check(not otto.brain.is_checking_door(), "the check is over")
	check(otto.brain.state in [NPCBrain.State.WALK_TO, NPCBrain.State.SLEEP], "back to bed")
	check_eq(otto.brain.target_marker, &"smithy_spot_bed", "heading to his bed")
	game.queue_free()
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
