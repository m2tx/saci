## Stage 4: carry slot, cave drop zone, interior visibility, windows, camera and the game scene.
extends "res://tests/test_case.gd"

const SACI_SCENE: String = "res://src/player/saci.tscn"
const GAME_SCENE: String = "res://scenes/game.tscn"
const AXE: String = "res://assets/data/items/lumberjack_axe.tres"
const BREAD: String = "res://assets/data/items/bread.tres"
const ONLY_SHADOWS: int = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
const SHADOWS_ON: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func test_carry_holds_one_item_at_a_time() -> void:
	WorldState.reset()
	var stolen: Array[StringName] = []
	var record: Callable = func(id: StringName) -> void: stolen.append(id)
	EventBus.item_stolen.connect(record)
	var carry: CarryComponent = CarryComponent.new()
	check(carry.pick_up(load(AXE)), "picks up the axe")
	check(not carry.pick_up(load(BREAD)), "refuses a second item")
	check_eq(carry.held_item.id, &"lumberjack_axe", "still holds the axe")
	var deposited: ItemData = carry.deposit()
	check_eq(deposited.id, &"lumberjack_axe", "deposit returns the axe")
	check(WorldState.is_item_stolen(&"lumberjack_axe"), "axe recorded as stolen")
	check(carry.pick_up(load(BREAD)), "slot free again after deposit")
	EventBus.item_stolen.disconnect(record)
	check_eq(stolen, [&"lumberjack_axe", &"bread"] as Array[StringName], "item_stolen per pickup")
	carry.deposit()
	carry.free()
	WorldState.reset()


func test_cave_drop_zone_registers_items() -> void:
	WorldState.reset()
	var zone: CaveDropZone = CaveDropZone.new()
	var carry: CarryComponent = CarryComponent.new()
	check(not zone.try_deposit(carry), "nothing to deposit with empty hands")
	carry.pick_up(load(AXE))
	check(zone.try_deposit(carry), "deposits the carried item")
	check(not carry.is_carrying(), "hands are empty after deposit")
	check(WorldState.is_item_stolen(&"lumberjack_axe"), "WorldState.stolen_items has the axe")
	check_eq(zone.stored_count, 1, "stash count")
	check_eq(zone.get_child_count(), 1, "deposited item is displayed")
	check_eq(zone.collision_layer, 1 << 4, "drop zone on triggers layer")
	zone.free()
	carry.free()
	WorldState.reset()


func test_interior_zone_toggles_shadow_modes() -> void:
	for building_id: String in ["bakery", "cave"]:
		var building: Building = (load("res://src/world/buildings/%s.tscn" % building_id) as PackedScene).instantiate()
		var zone: InteriorZone = building.get_interior_zone()
		var walls_ns: MeshInstance3D = building.get_part("walls_ns")
		zone.update_visibility(true, false)
		for mesh: MeshInstance3D in building.get_hideable_meshes():
			check_eq(mesh.cast_shadow, ONLY_SHADOWS, "%s: %s hidden inside in 3rd person" % [building_id, mesh.name])
		check_eq(walls_ns.cast_shadow, SHADOWS_ON, "%s: north/south walls stay visible" % building_id)
		zone.update_visibility(true, true)
		for mesh: MeshInstance3D in building.get_hideable_meshes():
			check_eq(mesh.cast_shadow, SHADOWS_ON, "%s: %s visible in 1st person" % [building_id, mesh.name])
		zone.update_visibility(true, false)
		zone.update_visibility(false, false)
		for mesh: MeshInstance3D in building.get_hideable_meshes():
			check_eq(mesh.cast_shadow, SHADOWS_ON, "%s: %s restored on exit" % [building_id, mesh.name])
		building.free()


func test_window_areas_look_into_buildings() -> void:
	var building: Building = (load("res://src/world/buildings/bakery.tscn") as PackedScene).instantiate()
	var windows: Array[Node] = building.get_node(^"Windows").get_children()
	check_eq(windows.size(), 5, "bakery has one WindowArea per window")
	for window: Node in windows:
		check(window is WindowArea, "%s is a WindowArea" % window.name)
		var area: Node3D = window as Node3D
		var to_center: Vector3 = Vector3(0, area.position.y, 0) - area.position
		check((-area.basis.z).dot(to_center) > 0.0, "%s looks into the building" % window.name)
		check_eq((window as Area3D).collision_layer, 1 << 3, "%s on interactables layer" % window.name)
	building.free()


func test_sneaking_reduces_noise() -> void:
	var saci: SaciController = (load(SACI_SCENE) as PackedScene).instantiate()
	check_eq(saci.get_noise_radius(10.0, false), 10.0, "walking noise radius")
	check(saci.get_noise_radius(10.0, true) < 5.0, "sneaking noise radius is smaller")
	check_eq(saci.collision_layer, 1 << 1, "Saci on player layer")
	saci.free()


func test_camera_rig_switches_modes() -> void:
	await wait_frames(1)
	var saci: SaciController = (load(SACI_SCENE) as PackedScene).instantiate()
	saci.spawn_marker = &""
	_tree().root.add_child(saci)
	var rig: CameraRig = saci.camera_rig
	var modes: Array[bool] = []
	saci.camera_mode_changed.connect(func(first_person: bool) -> void: modes.append(first_person))
	check(not rig.is_first_person(), "starts in third person")
	check_eq(rig.spring_arm.spring_length, rig.third_person_distance, "third-person arm length")
	rig.set_mode(CameraRig.Mode.FIRST_PERSON, false)
	check(saci.is_first_person(), "first person")
	check_eq(rig.spring_arm.spring_length, 0.0, "camera at the eyes")
	check_eq(saci.get_node(^"Visual/Body").cast_shadow, ONLY_SHADOWS, "body hidden in first person")
	rig.set_mode(CameraRig.Mode.THIRD_PERSON)
	# The tween runs in real time; headless frames can be much shorter than 1/60 s.
	await _tree().create_timer(0.4).timeout
	check(is_equal_approx(rig.spring_arm.spring_length, rig.third_person_distance), "tween back to third person")
	check_eq(modes, [true, false] as Array[bool], "camera_mode_changed relayed by the Saci")
	saci.queue_free()
	await wait_frames(1)


func test_game_scene_wires_player_items_and_cave() -> void:
	WorldState.reset()
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	await wait_frames(3)
	var saci: SaciController = game.get_node(^"Saci")
	var spawn: Node3D = game.find_child("SaciSpawn", true, false)
	check(saci.global_position.distance_to(spawn.global_position) < 0.5, "Saci spawns in the cave")
	check(saci.camera_rig.camera.current, "Saci camera is current")
	var axe: StealableItem = game.get_node(^"Items/LumberjackAxe")
	var rack: Node3D = game.find_child("lumberjack_house_spot_axe_rack", true, false)
	check(axe.global_position.distance_to(rack.global_position) < 0.01, "axe placed on its rack")
	var bread: StealableItem = game.get_node(^"Items/Bread")
	var counter_top: Vector3 = game.find_child("bakery_spot_counter", true, false).global_position
	check(bread.global_position.y > 0.9 and bread.global_position.distance_to(counter_top) < 1.3,
		"bread sits on the counter")

	# Walk-free pickup: move next to the axe and interact through the real physics query.
	saci.input_enabled = false
	saci.global_position = rack.global_position + Vector3(0.6, -0.85, 0.0)
	# Area overlaps update on physics ticks, not render frames.
	await _physics_frames(4)
	check(saci.get_interaction_target() == axe, "axe is the interaction target")
	check(saci.try_interact(), "interaction succeeds")
	check(saci.carry.is_carrying(), "Saci carries the axe")
	await wait_frames(1)
	check(not is_instance_valid(axe), "world item removed after pickup")

	# Entering the bakery in third person hides its roof and east/west walls.
	var bakery: Building = game.get_node(^"World/Buildings/Bakery")
	saci.global_position = bakery.global_position + Vector3(0, 0.1, 0)
	await _physics_frames(4)
	check_eq((bakery.get_part("roof") as MeshInstance3D).cast_shadow, ONLY_SHADOWS, "bakery roof hidden inside")
	saci.camera_rig.set_mode(CameraRig.Mode.FIRST_PERSON, false)
	check_eq((bakery.get_part("roof") as MeshInstance3D).cast_shadow, SHADOWS_ON, "roof back in first person")
	saci.camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, false)

	# Walking into the cave stash deposits the axe.
	var drop_zone: CaveDropZone = game.get_node(^"CaveDropZone")
	saci.global_position = drop_zone.global_position + Vector3(0, 0.1, 0)
	await _physics_frames(4)
	check((bakery.get_part("roof") as MeshInstance3D).cast_shadow == SHADOWS_ON, "roof restored on exit")
	check(not saci.carry.is_carrying(), "axe left in the cave")
	check(WorldState.is_item_stolen(&"lumberjack_axe"), "axe recorded in WorldState")
	game.queue_free()
	await wait_frames(1)
	WorldState.reset()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _physics_frames(count: int) -> void:
	for i: int in count:
		await _tree().physics_frame
