## Stage 26: NPCs run on stamina (no forest slowdown); villagers soon give up a lost Saci,
## guards search the area at random first.
extends "res://tests/test_case.gd"

const NPC_SCENE: String = "res://src/npcs/npc.tscn"


func _npc(profile_id: String) -> Npc:
	var npc: Npc = (load(NPC_SCENE) as PackedScene).instantiate()
	npc.profile = load("res://assets/data/npcs/%s.tres" % profile_id)
	return npc


func _clearing() -> VillageClearing:
	var clearing: VillageClearing = VillageClearing.new()
	clearing.polygon = PackedVector2Array([
		Vector2(-10, -10), Vector2(10, -10), Vector2(10, 10), Vector2(-10, 10),
	])
	return clearing


func test_stamina_runs_out_and_refills() -> void:
	await wait_frames(1)
	var clearing: VillageClearing = _clearing()
	_tree().root.add_child(clearing)
	var npc: Npc = _npc("joaquim")
	_tree().root.add_child(npc)
	npc.global_position = Vector3(0, 0, 0)
	var max_stamina: float = npc.get_max_stamina()
	check_eq(npc.stamina, max_stamina, "starts rested")
	npc.moving = true
	npc.running = true
	check_eq(npc.get_move_speed(), npc.run_speed, "runs on a full bar")
	npc.global_position = Vector3(0, 0, -20)
	check(npc.is_in_forest(), "in the forest")
	check_eq(npc.get_move_speed(), npc.run_speed, "no slowdown among the trees")
	for step: int in ceili(max_stamina / 0.1) + 1:
		npc.update_stamina(0.1)
	check(npc.winded, "out of breath after %.1f s of running" % max_stamina)
	check_eq(npc.get_move_speed(), npc.walk_speed, "keeps following at walk speed")
	check(not npc.is_sprinting(), "not sprinting while winded")
	npc.update_stamina(1.0)
	check(npc.stamina > 0.0 and npc.winded, "recovers while walking, still winded")
	for step: int in ceili(max_stamina / npc.stamina_recovery_rate) + 1:
		npc.update_stamina(1.0)
	check(not npc.winded, "full bar: runs again")
	check_eq(npc.get_move_speed(), npc.run_speed, "back to run speed")
	npc.running = false
	check_eq(npc.get_move_speed(), npc.walk_speed, "walks when not running")
	npc.free()
	clearing.free()


func test_out_of_breath_pause() -> void:
	await wait_frames(1)
	var npc: Npc = _npc("joaquim")
	_tree().root.add_child(npc)
	npc.set_physics_process(false)
	npc.appearance.set_process(false)
	check(not npc.is_catching_breath(), "rested: no pause")
	npc.moving = true
	npc.running = true
	for step: int in ceili(npc.get_max_stamina() / 0.1) + 1:
		npc.update_stamina(0.1)
	check(npc.winded and npc.is_catching_breath(), "empty bar: stops to catch breath")
	npc.velocity = Vector3(npc.run_speed, 0.0, 0.0)
	npc.appearance.update_clip()
	check_eq(npc.appearance.get_current_clip(), &"tired", "bends over (tired clip)")
	var player: AnimationPlayer = npc.appearance.animator.player
	check(not player.get_animation(&"tired").loop_mode, "tired plays once")
	check(absf(player.get_animation(&"tired").length - npc.catch_breath_seconds) < 0.1,
		"the pause lasts as long as the two bows")
	npc._physics_process(npc.catch_breath_seconds * 0.5)
	check(npc.is_catching_breath(), "still bent over halfway")
	npc._physics_process(npc.catch_breath_seconds * 0.5 + 0.01)
	check(not npc.is_catching_breath(), "pause over")
	check(npc.winded, "still winded afterwards")
	check_eq(npc.get_move_speed(), npc.walk_speed, "then follows walking")
	npc.appearance.update_clip()
	check(npc.appearance.get_current_clip() != &"tired", "back to walking clips")
	for step: int in ceili(npc.get_max_stamina() / npc.stamina_recovery_rate) + 1:
		npc.update_stamina(1.0)
	npc.running = true
	for step: int in ceili(npc.get_max_stamina() / 0.1) + 1:
		npc.update_stamina(0.1)
	check(npc.is_catching_breath(), "pauses again the next time it runs out")
	npc.stop()
	check(not npc.is_catching_breath(), "stop() ends the pause")
	npc.free()


func test_guards_have_more_stamina() -> void:
	var villager: NpcProfile = load("res://assets/data/npcs/joaquim.tres")
	for id: String in ["tiago", "capital_guard"]:
		var guard: NpcProfile = load("res://assets/data/npcs/%s.tres" % id)
		check(guard.is_guard, "%s is a guard" % id)
		check(guard.stamina_seconds > villager.stamina_seconds, "%s runs longer" % id)
	check(not villager.is_guard, "villagers are not guards")


func test_villager_gives_up_soon() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var npc: Npc = _npc("joaquim")
	_tree().root.add_child(npc)
	var brain: NPCBrain = npc.brain
	brain.started = true
	brain.start_player_search(Vector3(3, 0, 3))
	check_eq(brain.get_pursuit(), NPCBrain.Pursuit.SEARCHING, "searching where it lost the Saci")
	brain._on_arrived()
	brain._on_time_advanced(brain.player_search_minutes - 1.0)
	check_eq(brain.get_pursuit(), NPCBrain.Pursuit.SEARCHING, "still looking around")
	brain._on_time_advanced(1.5)
	check_eq(brain.get_pursuit(), NPCBrain.Pursuit.NONE, "gave up")
	check(brain.is_in_routine(), "back to the routine")
	npc.free()
	TimeManager.reset()


func test_guard_searches_at_random() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var npc: Npc = _npc("tiago")
	_tree().root.add_child(npc)
	var brain: NPCBrain = npc.brain
	brain.started = true
	var center: Vector3 = Vector3(2, 0, 2)
	brain.start_player_search(center)
	brain._on_arrived()
	var points: Array[Vector3] = []
	var elapsed: float = 0.0
	while elapsed < brain.guard_search_minutes - 2.0:
		brain._on_time_advanced(1.0)
		elapsed += 1.0
		check_eq(brain.get_pursuit(), NPCBrain.Pursuit.SEARCHING, "still searching at %.0f min" % elapsed)
		if not brain._arrived:
			points.append(brain.investigate_point)
			brain._on_arrived()
	check(points.size() >= 3, "walked to several random points (%d)" % points.size())
	var distinct: bool = false
	for point: Vector3 in points:
		var flat: Vector2 = Vector2(point.x - center.x, point.z - center.z)
		check(flat.length() <= brain.guard_search_radius + 0.01, "point %s within the radius" % point)
		if not point.is_equal_approx(points[0]):
			distinct = true
	check(distinct, "the points vary")
	check(elapsed > brain.player_search_minutes, "searches longer than a villager")
	brain._on_time_advanced(3.0)
	check_eq(brain.get_pursuit(), NPCBrain.Pursuit.NONE, "gives up after the search")
	npc.free()
	TimeManager.reset()


func test_guard_night_search_stays_near_the_edge() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(23.0)
	var clearing: VillageClearing = _clearing()
	_tree().root.add_child(clearing)
	var npc: Npc = _npc("tiago")
	_tree().root.add_child(npc)
	var brain: NPCBrain = npc.brain
	brain.started = true
	brain.guard_search_radius = 20.0
	brain.start_player_search(Vector3(0, 0, -16))
	brain._on_arrived()
	for minute: int in int(brain.guard_search_minutes) - 2:
		brain._on_time_advanced(1.0)
		if not brain._arrived:
			var depth: float = clearing.forest_depth(brain.investigate_point)
			check(depth <= npc.profile.night_forest_reach + 0.01, "random point %.1f m deep" % depth)
			brain._on_arrived()
	npc.free()
	clearing.free()
	TimeManager.reset()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
