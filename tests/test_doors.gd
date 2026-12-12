## Door physics: an opened door must let the Saci through; a closed one must block him.
extends "res://tests/test_case.gd"

const SACI_MASK: int = 1 | 4 | 8  # world_static, npcs, interactables (saci.tscn)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _physics_frames(count: int) -> void:
	for i: int in count:
		await _tree().physics_frame


## A floor, a door at the origin (local -Z = outward) and a Saci-sized body outside it.
func _setup() -> Dictionary:
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var floor_box: BoxShape3D = BoxShape3D.new()
	floor_box.size = Vector3(20.0, 0.2, 20.0)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0.0, -0.1, 0.0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	# Interior floor slab: 5 cm step at the threshold, like the generated buildings.
	var slab: CollisionShape3D = CollisionShape3D.new()
	var slab_box: BoxShape3D = BoxShape3D.new()
	slab_box.size = Vector3(4.0, 0.05, 4.0)
	slab.shape = slab_box
	slab.position = Vector3(0.0, 0.025, 2.0)
	floor_body.add_child(slab)
	var door: InteractiveDoor = InteractiveDoor.new()
	root.add_child(door)
	var body: CharacterBody3D = CharacterBody3D.new()
	body.collision_layer = 1 << 1
	body.collision_mask = SACI_MASK
	var capsule_shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.2
	capsule_shape.shape = capsule
	capsule_shape.position = Vector3(0.0, 0.6, 0.0)
	body.add_child(capsule_shape)
	body.position = Vector3(0.0, 0.02, -1.5)
	root.add_child(body)
	return {"root": root, "door": door, "body": body}


## Walks `body` along +Z for `seconds` of physics time.
func _walk(body: CharacterBody3D, seconds: float) -> void:
	var frames: int = int(seconds * Engine.physics_ticks_per_second)
	for i: int in frames:
		body.velocity = Vector3(0.0, -1.0, 2.0)
		body.move_and_slide()
		await _tree().physics_frame


func test_opened_door_collider_follows_the_panel() -> void:
	var setup: Dictionary = _setup()
	var door: InteractiveDoor = setup.door
	await _physics_frames(2)
	door.open(false, -1.0)
	await _physics_frames(int((door.get_duration(false) + 0.3) * Engine.physics_ticks_per_second))
	var server: Transform3D = PhysicsServer3D.body_get_state(door.panel.get_rid(),
		PhysicsServer3D.BODY_STATE_TRANSFORM)
	check(server.origin.is_equal_approx(door.panel.global_transform.origin)
		and server.basis.is_equal_approx(door.panel.global_basis),
		"physics transform of the open panel matches the visual one (server %s, node %s)"
			% [server.origin, door.panel.global_transform.origin])
	check(absf(server.origin.z) > 0.4, "open panel swung out of the doorway (z = %.2f)" % server.origin.z)
	door.close()
	await _physics_frames(int((door.get_duration(false) + 0.3) * Engine.physics_ticks_per_second))
	server = PhysicsServer3D.body_get_state(door.panel.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
	check(absf(server.origin.z) < 0.01 and absf(server.origin.x) < 0.01, "closed panel back across the doorway")
	(setup.root as Node).queue_free()
	await _physics_frames(1)


func test_saci_walks_through_an_opened_door() -> void:
	var setup: Dictionary = _setup()
	var door: InteractiveDoor = setup.door
	var body: CharacterBody3D = setup.body
	await _physics_frames(2)
	door.open(false, -1.0)
	await _physics_frames(int((door.get_duration(false) + 0.3) * Engine.physics_ticks_per_second))
	await _walk(body, 2.0)
	check(body.global_position.z > 1.0, "Saci passes the opened door (z = %.2f)" % body.global_position.z)
	(setup.root as Node).queue_free()
	await _physics_frames(1)


func test_closed_door_blocks_the_saci() -> void:
	var setup: Dictionary = _setup()
	var body: CharacterBody3D = setup.body
	await _physics_frames(2)
	await _walk(body, 2.0)
	check(body.global_position.z < 0.0, "closed door blocks (z = %.2f)" % body.global_position.z)
	(setup.root as Node).queue_free()
	await _physics_frames(1)


func test_door_opened_inward_lets_the_saci_through() -> void:
	var setup: Dictionary = _setup()
	var door: InteractiveDoor = setup.door
	var body: CharacterBody3D = setup.body
	await _physics_frames(2)
	door.open(false, 1.0)  # swings the other way
	await _physics_frames(int((door.get_duration(false) + 0.3) * Engine.physics_ticks_per_second))
	await _walk(body, 2.0)
	check(body.global_position.z > 1.0, "Saci passes a door opened outward (z = %.2f)" % body.global_position.z)
	(setup.root as Node).queue_free()
	await _physics_frames(1)


## Stage 48: the panel shows the board-door model scaled to the panel and tinted with the
## door's colour; the collider stays the plain box.
func test_panel_shows_the_tinted_door_model() -> void:
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var door: InteractiveDoor = InteractiveDoor.new()
	door.width = 1.4
	door.panel_color = Color.html("#2f5d43")
	root.add_child(door)
	var size: Vector3 = door._panel_size()
	var box: BoxShape3D = (door.panel.get_node(^"CollisionShape3D") as CollisionShape3D).shape as BoxShape3D
	check(box.size.is_equal_approx(size), "collider is the panel box (%s)" % box.size)
	var model: Node3D = door.panel.get_node_or_null(^"Mesh") as Node3D
	check(model != null and not (model is MeshInstance3D and (model as MeshInstance3D).mesh is BoxMesh),
		"panel shows the door model")
	if model != null:
		check(model.scale.is_equal_approx(Vector3(size.x / InteractiveDoor.DOOR_MODEL_SIZE.x,
			size.y / InteractiveDoor.DOOR_MODEL_SIZE.y, 1.0)), "model scaled to the panel (%s)" % model.scale)
		var tinted: int = 0
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance: MeshInstance3D = node
			for surface: int in mesh_instance.mesh.get_surface_count():
				var material: StandardMaterial3D = mesh_instance.get_surface_override_material(surface)
				if material != null and material.albedo_color.is_equal_approx(door.panel_color):
					tinted += 1
		check(tinted > 0, "planks tinted with the door colour")
	root.queue_free()
	await _physics_frames(1)
