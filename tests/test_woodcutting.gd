## Stage 23: the firewood is read at the lumberjack's house; Bento visibly fells edge trees.
extends "res://tests/test_case.gd"

const AXE: StringName = &"lumberjack_axe"


func test_woodpile_stands_at_the_lumberjack_house() -> void:
	var world: Node3D = (load("res://scenes/main_world.tscn") as PackedScene).instantiate()
	check(world.find_child("FirewoodDepot", true, false) == null, "no firewood depot building")
	var house: Node3D = world.get_node(^"Buildings/LumberjackHouse")
	for i: int in 3:
		var marker: Node3D = world.find_child("LumberjackWoodpile%d" % i, true, false)
		check(marker != null, "pile marker %d" % i)
		if marker != null:
			var offset: Vector3 = world.get_node(^"LumberjackWoodpile").position + marker.position - house.position
			check(Vector2(offset.x, offset.z).length() < 6.0, "pile %d beside the house (%s)" % [i, offset])
	check(world.get_node_or_null(^"LumberjackWoodpile/Shelter") != null, "under a shelter")
	check(world.find_child("LumberjackWoodpileCheck", true, false) != null, "Bento's check spot")
	world.free()


func test_bento_fells_the_next_edge_tree() -> void:
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var edge: ForestEdge = ForestEdge.new()
	for i: int in 2:
		var slot: Node3D = Node3D.new()
		slot.name = "EdgeTree%02d" % i
		var tree: Node3D = Node3D.new()
		tree.name = "Tree"
		slot.add_child(tree)
		var stump: Node3D = Node3D.new()
		stump.name = "Stump"
		slot.add_child(stump)
		slot.position = Vector3(i * 3.0, 0, -30)
		edge.add_child(slot)
	root.add_child(edge)
	var spawner: ItemSpawner = ItemSpawner.new()
	var axe: StealableItem = StealableItem.new()
	axe.item = ItemData.load_by_id(AXE)
	spawner.add_child(axe)
	root.add_child(spawner)
	var bento: Npc = (load("res://src/npcs/npc.tscn") as PackedScene).instantiate()
	bento.profile = load("res://assets/data/npcs/bento.tres")
	root.add_child(bento)
	var chops: Array = []
	var on_noise: Callable = func(_origin: Vector3, _radius: float, _intensity: float, type: StringName) -> void:
		if type == &"axe_chop":
			chops.append(type)
	EventBus.noise_emitted.connect(on_noise)

	edge.apply_progress(0.5)
	check_eq(edge.get_next_standing_slot(), edge.get_child(1), "first slot already cut")
	edge.apply_progress(0.0)
	WorldState.firewood_stock = 20
	TimeManager.skip_to_hour(7.5)
	bento.brain.started = true
	bento.brain.replan()
	check_eq(bento.brain.decision.action, RoutineBlock.Action.CUT_WOOD, "low stock: cuts")
	check_eq(bento.brain.get_target_node(), edge.get_child(0), "heads to the next standing edge tree")
	check(axe.held_by_owner and not axe.visible, "takes the axe from its rack")
	check(not axe.monitorable, "the axe in his hand is out of the Saci's reach")

	bento.brain._on_arrived()
	check(bento.brain.is_cutting_wood(), "cutting at the tree")
	for minute: int in ceili(bento.brain.chop_minutes * 4.0) + 1:
		TimeManager.advance_minutes(1.0)
	check(chops.size() >= 4, "axe blows are heard (%d)" % chops.size())

	TimeManager.skip_to_hour(12.0)
	EventBus.noise_emitted.disconnect(on_noise)
	check(not axe.held_by_owner and axe.visible, "axe back on the rack after the block")
	check(bento.brain.get_target_node() != edge.get_child(0), "no longer at the tree")
	root.free()
	WorldState.reset()
	TimeManager.reset()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
