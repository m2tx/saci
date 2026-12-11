## Stage 5: doors, sound propagation and masking, sleep depth and rest, guard hearing.
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const BUILDINGS_JSON: String = "res://assets/models/buildings/buildings.json"
const BENTO: String = "res://assets/data/npcs/bento.tres"
const NO_EMITTERS: Array[Node] = []


func test_sleep_depth_curve() -> void:
	var sleep: SleepComponent = SleepComponent.new()
	sleep.time_to_deep_sleep_hours = 4.0
	check_eq(sleep.sleep_depth, 0.0, "awake depth is 0")
	sleep.begin_rest()
	check(sleep.asleep, "asleep after begin_rest")
	check(is_equal_approx(sleep.sleep_depth, SleepComponent.LIGHT_SLEEP_MIN), "starts in light sleep")
	sleep.advance(60.0)
	check(is_equal_approx(sleep.sleep_depth, 0.25), "1 h of 4 → 0.25")
	check(not sleep.is_deep_sleep(), "0.25 is light sleep")
	sleep.advance(60.0)
	check(is_equal_approx(sleep.sleep_depth, 0.5), "2 h of 4 → 0.5")
	check(sleep.is_deep_sleep(), "0.5 is deep sleep")
	sleep.advance(300.0)
	check_eq(sleep.sleep_depth, 1.0, "clamped at 1")
	sleep.tiredness_factor = 2.0
	check(is_equal_approx(sleep.depth_for(1.0), 0.5), "tiredness 2 doubles the depth")
	sleep.profile = load(BENTO)
	check_eq(sleep.time_to_deep_sleep_hours, 2.5, "profile sets time to deep sleep")
	check_eq(sleep.tiredness_factor, 1.0, "profile sets tiredness")
	sleep.end_rest()
	check(not sleep.asleep and sleep.sleep_depth == 0.0, "awake after end_rest")
	sleep.free()


func test_light_sleeper_wakes_deep_sleeper_does_not() -> void:
	var door: float = 4.0
	var loud: NoiseEvent = _event(door, 12.0, 0.6, &"door_open")
	var sneaky: NoiseEvent = _event(door, 12.0 * 0.6, 0.6, &"door_open")
	check(is_equal_approx(loud.perceived, 0.4), "door at 4 m of 12 m → 0.4")
	check(sneaky.perceived < loud.perceived, "sneaky door is quieter")

	var light: SleepComponent = _sleeper(4.0, 30.0)
	light.npc_id = &"bia"
	var woken: Array = []
	var record: Callable = func(npc_id: StringName, cause: StringName) -> void: woken.append([npc_id, cause])
	EventBus.npc_woke_up.connect(record)
	light.hear_noise(loud)
	EventBus.npc_woke_up.disconnect(record)
	check(not light.asleep, "light sleeper wakes at the door")
	check(is_equal_approx(light.rest_quality, 0.8), "waking costs rest quality")
	check_eq(woken, [[&"bia", &"door_open"]], "npc_woke_up on the EventBus")
	light.hear_noise(loud)
	check_eq(light.awakenings, 1, "an awake NPC is not woken twice")

	var deep: SleepComponent = _sleeper(4.0, 180.0)
	deep.hear_noise(loud)
	check(deep.asleep, "deep sleeper ignores the door")
	check_eq(deep.rest_quality, 1.0, "no penalty when not woken")

	var middle: SleepComponent = _sleeper(4.0, 72.0)  # depth 0.3
	middle.hear_noise(sneaky)
	check(middle.asleep, "sneaking past a 0.3 sleeper")
	middle.hear_noise(loud)
	check(not middle.asleep, "a loud door still wakes them")
	for sleep: SleepComponent in [light, deep, middle]:
		sleep.free()


func test_woken_sleeper_dozes_off_and_rest_is_evaluated() -> void:
	var sleep: SleepComponent = _sleeper(3.0, 10.0)
	var whistle: NoiseEvent = _event(2.0, 10.0, 0.8, &"whistle")
	sleep.hear_noise(whistle)
	check(not sleep.asleep and sleep.resting, "awake but still resting")
	sleep.advance(sleep.fall_asleep_delay_minutes - 1.0)
	check(not sleep.asleep, "not asleep before the delay")
	sleep.advance(1.0)
	check(sleep.asleep, "dozes off again after the delay")
	check(is_equal_approx(sleep.sleep_depth, SleepComponent.LIGHT_SLEEP_MIN), "depth curve restarts")
	check_eq(sleep.evaluate_rest(), SleepComponent.DayOutcome.NORMAL, "one awakening: normal day")
	check_eq(sleep.get_routine_delay_hours(), 0.0, "no delay")

	sleep.begin_rest()
	check_eq(sleep.rest_quality, 1.0, "new night resets rest quality")
	for i: int in 3:
		sleep.hear_noise(whistle)
		sleep.advance(sleep.fall_asleep_delay_minutes)
	check(is_equal_approx(sleep.rest_quality, 0.4), "three awakenings → 0.4")
	check_eq(sleep.evaluate_rest(), SleepComponent.DayOutcome.DELAYED, "rest < 0.5 delays the routine")
	check(sleep.get_routine_delay_hours() > 0.0, "delay hours")

	sleep.begin_rest()
	for i: int in 5:
		sleep.hear_noise(whistle)
		sleep.advance(sleep.fall_asleep_delay_minutes)
	check_eq(sleep.evaluate_rest(), SleepComponent.DayOutcome.FAILED, "sleepless night fails the routine")
	sleep.free()


func test_rest_is_evaluated_at_dawn() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	var sleep: SleepComponent = SleepComponent.new()
	sleep.npc_id = &"clara"
	_tree().root.add_child(sleep)
	var outcomes: Array = []
	sleep.rest_evaluated.connect(func(quality: float, outcome: int) -> void: outcomes.append([quality, outcome]))
	TimeManager.skip_to_hour(20.0)
	sleep.begin_rest()
	TimeManager.skip_to_hour(21.0)
	check(is_equal_approx(sleep.sleep_depth, sleep.depth_for(1.0)), "TimeManager drives the depth")
	sleep.wake_up(&"whistle")
	sleep.wake_up(&"whistle")  # already awake: ignored
	TimeManager.skip_to_hour(5.0)
	check_eq(outcomes.size(), 1, "evaluated once at dawn")
	if outcomes.size() == 1:
		check(is_equal_approx(outcomes[0][0], 0.8), "dawn sees the rest quality")
		check_eq(outcomes[0][1], SleepComponent.DayOutcome.NORMAL, "normal day")
	sleep.queue_free()
	TimeManager.reset()
	await wait_frames(1)


func test_continuous_emitters_mask_noise() -> void:
	await wait_frames(1)
	var anvil: ContinuousNoiseEmitter = ContinuousNoiseEmitter.new()
	anvil.radius = 15.0
	anvil.masking_strength = 0.5
	anvil.active_periods = [Vector2(8, 12), Vector2(13, 18)] as Array[Vector2]
	anvil.follow_schedule = false
	_tree().root.add_child(anvil)
	check(anvil.is_scheduled_at(9.0), "anvil rings in the morning")
	check(not anvil.is_scheduled_at(12.5), "lunch break")
	check(not anvil.is_scheduled_at(20.0), "quiet at night")
	var tavern: ContinuousNoiseEmitter = ContinuousNoiseEmitter.new()
	tavern.active_periods = [Vector2(17, 3)] as Array[Vector2]
	check(tavern.is_scheduled_at(23.0) and tavern.is_scheduled_at(2.0), "tavern open past midnight")
	check(not tavern.is_scheduled_at(10.0), "tavern closed in the morning")
	tavern.free()

	var emitters: Array[Node] = [anvil]
	var origin: Vector3 = Vector3(3, 0, 0)
	var listener: Vector3 = Vector3(5, 0, 0)
	var quiet: NoiseEvent = SoundSystem.build_event(origin, 12.0, 0.6, &"door_open", listener, emitters)
	check_eq(quiet.masking, 0.0, "inactive emitter does not mask")
	anvil.set_active(true)
	var masked: NoiseEvent = SoundSystem.build_event(origin, 12.0, 0.6, &"door_open", listener, emitters)
	check(is_equal_approx(masked.masking, 0.4), "masking falls off from the emitter (3 m of 15 m)")
	check(is_equal_approx(masked.perceived, quiet.perceived - 0.4), "masking subtracted from the perceived noise")
	var far: NoiseEvent = SoundSystem.build_event(Vector3(40, 0, 0), 12.0, 0.6, &"door_open", Vector3(42, 0, 0), emitters)
	check_eq(far.masking, 0.0, "no masking out of the emitter's radius")

	# Through the EventBus: the same whistle wakes a light sleeper only when the anvil is quiet.
	var sleep: SleepComponent = _sleeper(4.0, 60.0)  # depth 0.25
	sleep.position = listener
	_tree().root.add_child(sleep)
	EventBus.noise_emitted.emit(origin, 10.0, 0.6, &"whistle")  # 0.48 − 0.4 = 0.08
	check(sleep.asleep, "anvil masks the whistle")
	anvil.set_active(false)
	EventBus.noise_emitted.emit(origin, 10.0, 0.6, &"whistle")
	check(not sleep.asleep, "without the anvil the whistle wakes the sleeper")
	anvil.queue_free()
	sleep.queue_free()
	await wait_frames(1)


func test_door_states_and_sneak_noise() -> void:
	await wait_frames(1)
	var door: InteractiveDoor = InteractiveDoor.new()
	_tree().root.add_child(door)
	var noises: Array = []
	var record: Callable = func(_origin: Vector3, radius: float, _intensity: float, type: StringName) -> void:
		noises.append([type, radius])
	EventBus.noise_emitted.connect(record)
	check_eq(door.collision_layer, 1 << 3, "door area on interactables layer")
	check_eq(door.panel.collision_layer, 1 << 3, "panel blocks on interactables, not world_static")
	check_eq(door.get_prompt_key(), "PROMPT_OPEN_DOOR", "closed prompt")
	check(door.open(false), "opens")
	check_eq(door.get_prompt_key(), "PROMPT_CLOSE_DOOR", "open prompt")
	check(not door.open(false), "already open")
	check(door.close(false), "closes")
	check(door.open(true), "opens sneaking")
	check_eq(noises.size(), 3, "every open/close is heard")
	if noises.size() == 3:
		check_eq(noises[0], [&"door_open", 12.0], "full door radius")
		check_eq(noises[1][0], &"door_close", "closing noise")
		check(is_equal_approx(noises[2][1], 12.0 * 0.6), "sneaking cuts the radius by 40 %")
	check(door.get_duration(true) > door.get_duration(false), "sneaking takes longer")

	door.close(true)
	check(door.lock(), "locks when closed")
	check_eq(door.get_prompt_key(), "PROMPT_FORCE_DOOR", "locked prompt")
	check(not door.open(false), "locked door does not open")
	noises.clear()
	check(not door.force() and not door.force(), "lock holds for two attempts")
	check(door.force(), "third attempt breaks it")
	check_eq(door.state, InteractiveDoor.State.CLOSED, "forced door is closed, not locked")
	check_eq(noises.size(), 3, "every forcing attempt is loud")
	if noises.size() == 3:
		check_eq(noises[0][0], &"door_force", "forcing noise type")
	EventBus.noise_emitted.disconnect(record)
	door.queue_free()
	await wait_frames(1)


func test_guard_hearing_zone_alerts_on_near_doors() -> void:
	await wait_frames(1)
	var zone: GuardHearingZone = GuardHearingZone.new()
	zone.anchor_marker = &""
	_tree().root.add_child(zone)
	check_eq(zone.collision_layer, 1 << 4, "hearing zone on triggers layer")
	var alerts: Array = []
	var record: Callable = func(_origin: Vector3, type: StringName) -> void: alerts.append(type)
	EventBus.guard_alerted.connect(record)
	zone.hear_noise(_event(30.0, 12.0, 0.6, &"door_open"))
	check(not zone.alert_mode, "a door 30 m away is not heard")
	zone.hear_noise(_event(2.0, 6.0, 0.4, &"footstep"))
	check(not zone.alert_mode, "footsteps never alert the post")
	zone.hear_noise(_event(18.0, 12.0 * 0.6, 0.6, &"door_open"))
	check(not zone.alert_mode, "a sneaky door 18 m away is not heard")
	zone.hear_noise(_event(18.0, 12.0, 0.6, &"door_open"))
	check(zone.alert_mode, "a door 18 m away alerts the post")
	check_eq(alerts, [&"door_open"], "guard_alerted on the EventBus")
	zone.advance(zone.alert_minutes - 1.0)
	check(zone.alert_mode, "still alert")
	zone.advance(1.0)
	check(not zone.alert_mode, "alert wears off")
	zone.enabled = false
	zone.hear_noise(_event(5.0, 12.0, 0.6, &"door_open"))
	check(not zone.alert_mode, "off duty: nothing heard")
	EventBus.guard_alerted.disconnect(record)
	zone.queue_free()
	await wait_frames(1)


func test_game_scene_doors_emitters_and_guard_reach() -> void:
	WorldState.reset()
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	await wait_frames(3)
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_JSON))
	var expected_doors: int = 0
	for id: String in metadata:
		for opening: Dictionary in metadata[id]["openings"]:
			if opening["kind"] == "door":
				expected_doors += 1
				var door_index: String = String(opening["node"]).get_slice("_door_", 1)
				var door: InteractiveDoor = game.get_node_or_null(
					"World/Buildings/%s/Doors/InteractiveDoor_%s" % [id.to_pascal_case(), door_index])
				check(door != null, "%s has a door" % opening["node"])
				if door != null:
					var marker: Node3D = game.find_child(String(opening["node"]), true, false)
					check(door.global_position.distance_to(marker.global_position) < 0.05, "%s in its doorway" % door.name)
					check((-door.global_basis.z).dot(marker.global_basis.z * -1.0) > 0.99, "%s faces outward" % door.name)
	var doors: Array[Node] = game.find_children("InteractiveDoor_*", "Area3D", true, false)
	check_eq(doors.size(), expected_doors, "one InteractiveDoor per door opening")

	var guard: GuardHearingZone = game.get_node(^"Sound/GuardHearingZone")
	# Tiago sleeps at 06:00 and the post is deaf then; keep it listening for this test.
	game.get_node(^"NPCs/Tiago/NPCBrain").responds_to_guard_alerts = false
	guard.enabled = true
	var center: Node3D = game.find_child("guard_post_spot_hearing_center", true, false)
	check(guard.global_position.distance_to(center.global_position) < 0.01, "guard zone at the post")
	var anvil: ContinuousNoiseEmitter = game.get_node(^"Sound/AnvilNoise")
	var anvil_spot: Node3D = game.find_child("smithy_spot_anvil", true, false)
	check(anvil.global_position.distance_to(anvil_spot.global_position) < 0.01, "anvil emitter at the anvil")
	check(game.get_node(^"Sound/TavernNoise").active_periods.size() == 1, "tavern emitter scheduled")

	# GDD §7: doors near the post are risky, far ones are not.
	var no_emitters: Array[Node] = []
	for door_name: String in ["tavern_door_0", "tavern_door_1", "farm_door_0", "smithy_door_0"]:
		var origin: Vector3 = game.find_child(door_name, true, false).global_position
		var noise: NoiseEvent = SoundSystem.build_event(origin, 12.0, 0.6, &"door_open", guard.global_position, no_emitters)
		check(guard.perceive(noise) > guard.alert_threshold, "guard hears %s" % door_name)
	for door_name: String in ["bakery_door_0", "farm_door_1", "fruit_stand_door_0", "lumberjack_house_door_0", "healer_house_door_0"]:
		var origin: Vector3 = game.find_child(door_name, true, false).global_position
		var noise: NoiseEvent = SoundSystem.build_event(origin, 12.0, 0.6, &"door_open", guard.global_position, no_emitters)
		check(guard.perceive(noise) <= guard.alert_threshold, "guard does not hear %s" % door_name)

	# The Saci opens the tavern door through the real interaction query and is heard.
	var saci: SaciController = game.get_node(^"Saci")
	saci.input_enabled = false
	var tavern_door: InteractiveDoor = game.get_node(^"World/Buildings/Tavern/Doors/InteractiveDoor_0")
	saci.global_position = tavern_door.to_global(Vector3(0.0, 0.1, -0.8))
	await _physics_frames(4)
	check(saci.get_interaction_target() == tavern_door, "tavern door is the interaction target")
	check(saci.try_interact(), "Saci opens the door")
	check(tavern_door.is_open(), "door open")
	check_eq(saci.state, SaciController.State.INTERACT, "Saci busy opening")
	check(guard.alert_mode, "guard post heard the tavern door")
	check(tavern_door.sound != null and tavern_door.sound.playing, "the door creaks open")
	check(tavern_door.sound.stream.resource_path in InteractiveDoor.OPEN_SOUNDS, "a creak is playing")
	check_eq(tavern_door.sound.bus, &"Effects", "door sounds on the Effects bus")
	check(tavern_door.close(true), "the Saci eases the door shut")
	check_eq(tavern_door.sound.stream.resource_path, InteractiveDoor.CLOSE_SOUND, "the door thumps shut")
	check_eq(tavern_door.sound.volume_db, tavern_door.sneak_volume_db, "sneaking is quieter")

	var whistles: Array = []
	var record: Callable = func(_o: Vector3, _r: float, _i: float, type: StringName) -> void: whistles.append(type)
	EventBus.noise_emitted.connect(record)
	check(saci.whistle(), "Saci whistles")
	check(not saci.whistle(), "the whistle has a cooldown")
	EventBus.noise_emitted.disconnect(record)
	check_eq(whistles, [&"whistle"], "whistle noise emitted once")
	check(saci.whistle_voice != null and saci.whistle_voice.playing, "the whistle is heard")
	check_eq(saci.whistle_voice.bus, &"Effects", "whistle on the Effects bus")
	game.queue_free()
	await wait_frames(1)
	WorldState.reset()


func _sleeper(time_to_deep: float, minutes_asleep: float) -> SleepComponent:
	var sleep: SleepComponent = SleepComponent.new()
	sleep.time_to_deep_sleep_hours = time_to_deep
	sleep.begin_rest()
	sleep.advance(minutes_asleep)
	return sleep


func _event(distance: float, radius: float, intensity: float, type: StringName) -> NoiseEvent:
	return SoundSystem.build_event(Vector3(distance, 0, 0), radius, intensity, type, Vector3.ZERO, NO_EMITTERS)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _physics_frames(count: int) -> void:
	for i: int in count:
		await _tree().physics_frame
