## Stage 30: the Saci throws stones (Stage 44: one he holds); where one lands it clacks and draws awake villagers,
## who look around and return to their routine when they do not find the Saci.
extends "res://tests/test_case.gd"

const SACI_SCENE: String = "res://src/player/saci.tscn"
const NPC_SCENE: String = "res://src/npcs/npc.tscn"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ground() -> StaticBody3D:
	var ground: StaticBody3D = StaticBody3D.new()
	ground.collision_layer = 1
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	return ground


func test_path_prediction_and_range() -> void:
	var gravity: float = 9.8
	var path: PackedVector3Array = StoneThrower.predict_path(Vector3.ZERO, Vector3(10, 0, 0), gravity, 0.1, 1.0)
	check_eq(path.size(), 11, "one point per step, both ends")
	check(path[0].is_equal_approx(Vector3.ZERO), "starts at the origin")
	check(path[10].is_equal_approx(Vector3(10, -4.9, 0)), "falls under gravity (%s)" % path[10])
	var flat: Vector3 = StoneThrower.velocity_for(Vector3(0, 0, -1), 45.0, 12.0)
	check(is_equal_approx(flat.length(), 12.0), "launch speed kept")
	check(is_equal_approx(flat.y, -flat.z), "45° elevation")
	var thrower: StoneThrower = StoneThrower.new()
	var range_45: float = thrower.throw_speed * thrower.throw_speed / gravity
	check(range_45 > 13.0 and range_45 < 17.0, "about 15 m at most (%.1f m)" % range_45)
	var third: Vector2 = Vector2(-70.0, -20.0)
	# Third person: the landing distance on flat ground is linear in the camera pitch.
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var pitches: Array[float] = [-70.0, -45.0, -20.0]
	var expected: Array[float] = [4.0, 9.5, 15.0]
	for i: int in pitches.size():
		var elevation: float = thrower.elevation_for(pitches[i], false, third)
		var velocity: Vector3 = StoneThrower.velocity_for(Vector3(0, 0, -1), elevation, thrower.throw_speed)
		var points: PackedVector3Array = StoneThrower.predict_path(Vector3.ZERO, velocity, g, 0.005, 3.0)
		var landed: float = -1.0
		for point: Vector3 in points:
			if point.y <= -StoneThrower.LAUNCH_HEIGHT:
				landed = -point.z
				break
		check(absf(landed - expected[i]) < 0.3,
				"pitch %.0f° lands %.1f m away (%.2f m)" % [pitches[i], expected[i], landed])
	check(thrower.elevation_for(0.0, true, third) > 0.0, "first person throws a little above the gaze")
	check(thrower.elevation_for(80.0, true, third) <= thrower.elevation_range.y, "never steeper than the farthest throw")
	thrower.free()


func test_stone_lands_with_a_noise_where_it_falls() -> void:
	await wait_frames(1)
	var ground: StaticBody3D = _ground()
	_tree().root.add_child(ground)
	var saci: SaciController = (load(SACI_SCENE) as PackedScene).instantiate()
	saci.spawn_marker = &""
	saci.input_enabled = false
	_tree().root.add_child(saci)
	saci.global_position = Vector3.ZERO
	await wait_frames(2)
	var thrower: StoneThrower = saci.stone_thrower
	check(thrower != null, "the Saci has a stone thrower")
	saci.carry.pick_up(ItemData.load_by_id(&"stone"))
	check(thrower.begin_aim(), "aims")
	await _tree().physics_frame
	thrower.refresh_aim()
	var predicted: Vector3 = thrower.aim_point
	var flat_distance: float = Vector2(predicted.x, predicted.z).length()
	check(flat_distance > 3.0 and flat_distance < 17.0, "landing ring a throw away (%.1f m)" % flat_distance)
	check(absf(predicted.y) < 0.05, "the ring lies on the ground (%.2f)" % predicted.y)
	check(thrower.get_node(^"AimRing").visible, "the ring shows while aiming")

	var noises: Array = []
	var record: Callable = func(origin: Vector3, radius: float, _i: float, type: StringName) -> void:
		noises.append([origin, radius, type])
	EventBus.noise_emitted.connect(record)
	var stone: ThrownStone = thrower.release()
	check(stone != null, "release throws")
	check(not thrower.get_node(^"AimRing").visible, "the ring hides after the throw")
	check(not thrower.is_ready(), "cooldown after a throw")
	check(not thrower.begin_aim(), "cannot aim again while cooling down")
	check(thrower.throw_now() == null, "cannot throw while cooling down")
	for frame: int in 240:
		await _tree().physics_frame
		if stone.has_landed:
			break
	EventBus.noise_emitted.disconnect(record)
	check(stone.has_landed, "the stone landed")
	check_eq(noises.size(), 1, "one noise, at the first touch")
	if noises.size() == 1:
		check_eq(noises[0][2], ThrownStone.IMPACT_NOISE, "stone_impact")
		var miss: float = Vector2(noises[0][0].x - predicted.x, noises[0][0].z - predicted.z).length()
		check(miss < 1.0, "lands where the ring showed (%.2f m off)" % miss)
		check(Vector2(noises[0][0].x, noises[0][0].z).length() > 3.0, "far from the Saci")
	check(stone.get_node(^"HitSound").playing, "the clack is heard")
	saci.queue_free()
	ground.queue_free()
	if is_instance_valid(stone):
		stone.queue_free()
	await wait_frames(1)


func test_throw_gesture() -> void:
	check_eq(SaciAnimator.choose_clip(SaciController.State.THROW, 0.0, 0.0, false, false), &"throw", "throw clip")
	var characters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/characters/characters.json"))
	check(&"throw" in characters.saci.clips or "throw" in characters.saci.clips, "the Saci model has a throw clip")
	check(not ("throw" in characters.saci.looping), "throw plays once")
	var idle: SaciController.State = SaciController.State.IDLE
	var walk: SaciController.State = SaciController.State.WALK
	check_eq(SaciAnimator.choose_clip(idle, 0.0, 0.0, false, false, true), &"throw_aim", "cocked while aiming")
	check_eq(SaciAnimator.choose_clip(walk, 2.0, 0.0, false, false, true), &"throw_aim_hop", "hops cocked while aiming")
	check_eq(SaciAnimator.choose_clip(walk, 2.0, 0.0, true, false, true), &"carry_hop", "a carried item keeps both hands")
	check_eq(SaciAnimator.choose_clip(SaciController.State.JUMP, 0.0, -2.0, false, false, true), &"fall", "airborne wins over the aim")
	for clip: String in ["throw_aim", "throw_aim_hop"]:
		check(clip in characters.saci.clips, "the Saci model has %s" % clip)
		check(clip in characters.saci.looping, "%s loops" % clip)


func test_villagers_walk_to_the_stone_and_go_back() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var npc: Npc = (load(NPC_SCENE) as PackedScene).instantiate()
	npc.profile = load("res://assets/data/npcs/joaquim.tres")
	_tree().root.add_child(npc)
	var brain: NPCBrain = npc.brain
	brain.started = true
	brain.replan()
	check(brain.is_in_routine(), "in the routine")
	var point: Vector3 = npc.global_position + Vector3(6, 0, 0)
	npc.perception.hear_noise(SoundSystem.build_event(point, 14.0, 0.7, ThrownStone.IMPACT_NOISE, npc.perception.global_position, [] as Array[Node]))
	check_eq(brain.state, NPCBrain.State.INVESTIGATE, "walks there at once (no alert pause)")
	check(brain.investigate_point.is_equal_approx(point), "towards the stone")
	check_eq(brain.get_pursuit(), NPCBrain.Pursuit.NONE, "a stone is not a pursuit")
	brain._on_arrived()
	brain._on_time_advanced(brain.investigate_minutes - 1.0)
	check_eq(brain.state, NPCBrain.State.INVESTIGATE, "still looking around")
	brain._on_time_advanced(1.5)
	check(brain.is_in_routine(), "nobody there: back to the routine")

	# Out of earshot: no reaction.
	var far: Vector3 = npc.global_position + Vector3(40, 0, 0)
	npc.perception.hear_noise(SoundSystem.build_event(far, 14.0, 0.7, ThrownStone.IMPACT_NOISE, npc.perception.global_position, [] as Array[Node]))
	check(brain.is_in_routine(), "a stone 40 m away goes unheard")
	npc.free()
	TimeManager.reset()
