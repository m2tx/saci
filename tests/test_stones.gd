## Stage 44: stones lie in the forest and outside the houses; the Saci must hold one to throw,
## and a thrown stone can be picked up again where it came to rest. Stones are not loot.
extends "res://tests/test_case.gd"

const SACI_SCENE: String = "res://src/player/saci.tscn"
const NPC_SCENE: String = "res://src/npcs/npc.tscn"
const GAME_SCENE: String = "res://scenes/game.tscn"
const STONE: StringName = &"stone"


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


func _saci() -> SaciController:
	var saci: SaciController = (load(SACI_SCENE) as PackedScene).instantiate()
	saci.spawn_marker = &""
	saci.input_enabled = false
	_tree().root.add_child(saci)
	saci.global_position = Vector3.ZERO
	return saci


func _spots(points: PackedVector3Array) -> StoneSpots:
	var spots: StoneSpots = StoneSpots.new()
	spots.name = "Stones"
	spots.spots = points
	_tree().root.add_child(spots)
	return spots


func test_a_stone_is_not_loot() -> void:
	WorldState.reset()
	var stone: ItemData = ItemData.load_by_id(STONE)
	check(stone != null and stone.throwable and not stone.theft, "a throwable stone, no theft")
	check_eq(stone.hold, ItemData.Hold.PALM, "held in the palm")
	check(tr(stone.display_name_key) == "Pedra", "named in pt-BR")
	var stolen: Array = []
	var record: Callable = func(item_id: StringName) -> void: stolen.append(item_id)
	EventBus.item_stolen.connect(record)
	var carry: CarryComponent = CarryComponent.new()
	check(carry.pick_up(stone), "picked up like any item")
	EventBus.item_stolen.disconnect(record)
	check(stolen.is_empty(), "no theft signal")
	check(not WorldState.is_item_missing(STONE), "nobody misses it")
	check(carry.holds_throwable(), "something to throw")
	var zone: CaveDropZone = CaveDropZone.new()
	zone.anchor_marker = &""
	check(not zone.try_deposit(carry), "the cave stash takes no stones")
	check(carry.is_carrying(), "still in hand")
	check_eq(carry.take_out(), stone, "taken out of the hand")
	check(not carry.is_carrying(), "hand empty")
	zone.free()
	carry.free()

	await wait_frames(1)
	var guard: Npc = (load(NPC_SCENE) as PackedScene).instantiate()
	guard.profile = load("res://assets/data/npcs/tiago.tres")
	_tree().root.add_child(guard)
	guard.set_physics_process(false)
	guard.brain.set_physics_process(false)
	guard.perception.set_physics_process(false)
	var lying: StealableItem = StealableItem.new()
	lying.item = stone
	lying.dropped = true
	_tree().root.add_child(lying)
	check(not guard.brain.cares_about(lying), "a guard does not fetch stones")
	check(lying.glint != null, "a dropped StealableItem still glints by default")
	var plain: StealableItem = StealableItem.new()
	plain.item = stone
	plain.show_glint = false
	_tree().root.add_child(plain)
	check(plain.glint == null, "stones lie without a glint")
	lying.queue_free()
	plain.queue_free()
	guard.queue_free()
	await wait_frames(1)
	WorldState.reset()


func test_aiming_needs_a_stone_in_hand() -> void:
	await wait_frames(1)
	WorldState.reset()
	var ground: StaticBody3D = _ground()
	_tree().root.add_child(ground)
	var spots: StoneSpots = _spots(PackedVector3Array())
	var saci: SaciController = _saci()
	await wait_frames(2)
	var thrower: StoneThrower = saci.stone_thrower
	check(not thrower.begin_aim(), "nothing to throw with empty hands")
	check(thrower.throw_now() == null, "no throw with empty hands")
	saci.carry.pick_up(ItemData.load_by_id(&"fruit_crate"))
	check(not thrower.begin_aim(), "nor with the crate")
	saci.carry.drop()
	saci.carry.pick_up(ItemData.load_by_id(STONE))
	check_eq(saci.carry.held_visual.get_parent(), saci.carry.hand_anchor, "the stone is in the throwing hand")
	check(thrower.begin_aim(), "aims with a stone")
	var animator: SaciAnimator = saci.get_node(^"Animator")
	animator.update(0.016)
	check_eq(animator.get_current_clip(), &"throw_aim", "cocked with the stone")
	var thrown: ThrownStone = thrower.release()
	check(thrown != null, "throws it")
	check(not saci.carry.is_carrying(), "the stone left the hand")

	var settled: Array = []
	thrown.settled.connect(func(stone: StealableItem) -> void: settled.append(stone))
	for frame: int in 400:
		await _tree().physics_frame
		if not settled.is_empty():
			break
	check_eq(settled.size(), 1, "the stone came to rest")
	if settled.size() == 1 and settled[0] != null:
		var lying: StealableItem = settled[0]
		check(lying in spots.get_stones(), "lies there as a stone to pick up")
		check(Vector2(lying.global_position.x, lying.global_position.z).length() > 3.0, "where it flew to")
		check(absf(lying.global_position.y) < 0.05, "on the ground (%.2f)" % lying.global_position.y)
		check(lying.can_interact(saci), "the Saci can take it again")
		lying.interact(saci)
		check(saci.carry.holds_throwable(), "back in hand")

	# Aiming stops when the stone leaves the hand.
	await wait_frames(1)
	thrower._cooldown_timer = 0.0
	check(thrower.begin_aim(), "aims again")
	saci.drop_item()
	for i: int in 2:
		await _tree().physics_frame
	check(not thrower.aiming, "no stone, no aim")
	check(spots.get_stones().size() == 1, "the stone was laid down")
	check(not spots.get_stones()[0].dropped, "a laid-down stone is no hidden item")
	saci.queue_free()
	spots.queue_free()
	ground.queue_free()
	await wait_frames(1)
	WorldState.reset()


func test_spots_refill_after_a_day() -> void:
	await wait_frames(1)
	TimeManager.reset()
	var ground: StaticBody3D = _ground()
	_tree().root.add_child(ground)
	var spots: StoneSpots = _spots(PackedVector3Array([Vector3(2, 0.3, 0), Vector3(-2, 0.3, 0)]))
	for i: int in 3:
		await _tree().physics_frame
	check_eq(spots.get_stones().size(), 2, "a stone at each spot")
	check(absf(spots.get_stones()[0].global_position.y) < 0.01, "snapped to the ground")
	for stone: StealableItem in spots.get_stones():
		stone.queue_free()
	await wait_frames(1)
	check(not spots.has_stone_at_spot(0), "spot emptied")
	# A loose stone close to the second spot keeps it from refilling.
	spots.spawn_loose(Vector3(-2.4, 0, 0))
	TimeManager.advance_minutes(23.0 * 60.0)
	spots.check_respawns()
	check(not spots.has_stone_at_spot(0), "not before a day")
	TimeManager.advance_minutes(2.0 * 60.0)
	spots.check_respawns()
	check(spots.has_stone_at_spot(0), "refilled after a day")
	check(not spots.has_stone_at_spot(1), "a stone already lies there")
	spots.queue_free()
	ground.queue_free()
	await wait_frames(1)
	TimeManager.reset()


func test_stones_lie_around_the_village_and_forest() -> void:
	WorldState.reset()
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	for i: int in 4:
		await _tree().physics_frame
	var spots: StoneSpots = game.get_node(^"Stones")
	check(spots.spots.size() >= 25, "plenty of spots (%d)" % spots.spots.size())
	var forest: int = 0
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var probe: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = 0.35
	probe.shape = sphere
	probe.collision_mask = 1
	for index: int in spots.spots.size():
		var point: Vector3 = spots.spots[index]
		check(spots.has_stone_at_spot(index), "spot %d has a stone" % index)
		check(absf(point.y) < 0.6, "spot %d on the ground (%s)" % [index, point])
		probe.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.5)
		check(space.intersect_shape(probe, 1).is_empty(), "spot %d is clear to reach (%s)" % [index, point])
		if point.z < -30.0:
			forest += 1
	check(forest >= 10 and spots.spots.size() - forest >= 12, "in the forest (%d) and by the houses" % forest)
	game.queue_free()
	await wait_frames(2)
	WorldState.reset()
