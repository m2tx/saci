## Stage 21: the forest slows pursuers, and at night villagers stay out of it.
extends "res://tests/test_case.gd"

const NPC_SCENE: String = "res://src/npcs/npc.tscn"


func _clearing() -> VillageClearing:
	var clearing: VillageClearing = VillageClearing.new()
	clearing.polygon = PackedVector2Array([
		Vector2(-10, -10), Vector2(10, -10), Vector2(10, 10), Vector2(-10, 10),
	])
	return clearing


func _npc(profile_id: String) -> Npc:
	var npc: Npc = (load(NPC_SCENE) as PackedScene).instantiate()
	npc.profile = load("res://assets/data/npcs/%s.tres" % profile_id)
	return npc


func test_clearing_geometry() -> void:
	var clearing: VillageClearing = _clearing()
	check(not clearing.is_in_forest(Vector3(0, 0, 0)), "meadow centre")
	check(clearing.is_in_forest(Vector3(0, 0, -15)), "north of the outline")
	check(is_equal_approx(clearing.forest_depth(Vector3(0, 0, -15)), 5.0), "5 m into the forest")
	check(is_equal_approx(clearing.forest_depth(Vector3(0, 0, -7)), -3.0), "3 m inside the meadow")
	var edge: Vector3 = clearing.edge_point_towards(Vector3(2, 0, -25))
	check(edge.is_equal_approx(Vector3(2, 0, -10 + VillageClearing.EDGE_INSET)), "edge point %s" % edge)
	check_eq(clearing.edge_point_towards(Vector3(1, 0, 1)), Vector3(1, 0, 1), "meadow points unchanged")
	var empty: VillageClearing = VillageClearing.new()
	check(not empty.is_in_forest(Vector3(0, 0, -50)), "no outline: never forest")
	empty.free()
	clearing.free()


func test_forest_slows_npcs() -> void:
	await wait_frames(1)
	var clearing: VillageClearing = _clearing()
	_tree().root.add_child(clearing)
	var npc: Npc = _npc("joaquim")
	_tree().root.add_child(npc)
	npc.global_position = Vector3(0, 0, 0)
	npc.running = false
	check_eq(npc.get_move_speed(), npc.walk_speed, "walks at full speed on the meadow")
	npc.running = true
	check_eq(npc.get_move_speed(), npc.run_speed, "runs at full speed on the meadow")
	npc.global_position = Vector3(0, 0, -20)
	check(npc.is_in_forest(), "in the forest")
	check(is_equal_approx(npc.get_move_speed(), npc.run_speed * npc.forest_run_factor), "runs slower")
	check(npc.get_move_speed() < 3.0, "slower than the Saci walks")
	npc.running = false
	check(is_equal_approx(npc.get_move_speed(), npc.walk_speed * npc.forest_walk_factor), "walks slower")
	npc.free()
	clearing.free()


func test_night_keeps_villagers_out_of_the_forest() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	var clearing: VillageClearing = _clearing()
	_tree().root.add_child(clearing)
	var joaquim: Npc = _npc("joaquim")
	var tiago: Npc = _npc("tiago")
	_tree().root.add_child(joaquim)
	_tree().root.add_child(tiago)
	joaquim.global_position = Vector3(0, 0, -5)
	var saci: Node3D = Node3D.new()
	saci.add_to_group(NpcPerception.PLAYER_GROUP)
	_tree().root.add_child(saci)
	saci.global_position = Vector3(0, 0, -15)  # 5 m into the forest

	TimeManager.skip_to_hour(10.0)
	check(not joaquim.brain.forest_forbids(saci.global_position), "by day the forest is no refuge")
	joaquim.brain.chase(saci)
	joaquim.brain._update_chase(0.016)
	check_eq(joaquim.brain.state, NPCBrain.State.CHASE, "day chase goes on into the trees")

	TimeManager.skip_to_hour(23.0)
	check(joaquim.brain.forest_forbids(saci.global_position), "villager stays out at night")
	check(not tiago.brain.forest_forbids(saci.global_position), "the guard goes a few metres in")
	check(tiago.brain.forest_forbids(Vector3(0, 0, -25)), "but not deep")
	joaquim.brain._update_chase(0.016)
	check_eq(joaquim.brain.state, NPCBrain.State.INVESTIGATE, "night chase stops")
	check(joaquim.brain.investigate_point.is_equal_approx(Vector3(0, 0, -10 + VillageClearing.EDGE_INSET)),
		"at the forest edge: %s" % joaquim.brain.investigate_point)
	check_eq(joaquim.brain.get_pursuit(), NPCBrain.Pursuit.SEARCHING, "still looking into the trees")

	joaquim.brain.investigate(Vector3(4, 0, -30))
	check(joaquim.brain.investigate_point.is_equal_approx(Vector3(4, 0, -10 + VillageClearing.EDGE_INSET)),
		"night noise in the forest: checked from the edge")
	joaquim.brain.investigate(Vector3(4, 0, 4))
	check_eq(joaquim.brain.investigate_point, Vector3(4, 0, 4), "meadow noise: goes there")

	for node: Node in [joaquim, tiago, saci, clearing]:
		node.free()
	TimeManager.reset()


func test_game_world_has_the_clearing() -> void:
	var world: Node = (load("res://scenes/main_world.tscn") as PackedScene).instantiate()
	var clearing: VillageClearing = world.get_node_or_null(^"VillageClearing") as VillageClearing
	check(clearing != null, "MainWorld/VillageClearing")
	if clearing != null:
		check(not clearing.is_in_forest(Vector3(0, 0, 0)), "plaza on the meadow")
		check(clearing.is_in_forest(Vector3(-10, 0, -60)), "cave forest is forest")
		check(not clearing.is_in_forest((world.find_child("PlazaMarker", true, false) as Node3D).position),
			"plaza marker on the meadow")
	world.free()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
