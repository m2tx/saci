## Stage 3: main world layout, markers, lighting, forest edge and navigation.
extends "res://tests/test_case.gd"

const WORLD_PATH: String = "res://scenes/main_world.tscn"
const NPC_IDS: Array[StringName] = [
	&"bento", &"joaquim", &"tiago", &"clara", &"otto", &"zulmira", &"tadeu", &"bia", &"ze",
]
const BUILDING_NODES: Array[String] = [
	"Cave", "FirewoodDepot", "LumberjackHouse", "Bakery", "FruitStand",
	"GuardPost", "Smithy", "HealerHouse", "Farm", "Tavern",
]
const TimeManagerScript: GDScript = preload("res://src/autoload/time_manager.gd")
## A routine target counts as reachable if the navmesh gets this close to it
## (targets such as beds sit on furniture, off the navmesh).
const REACH_TOLERANCE: float = 1.6
const GUARD_HEARING_NEAR: float = 20.0
const GUARD_HEARING_FAR: float = 30.0


func test_buildings_and_interior_zones() -> void:
	var world: Node = _load_world()
	for building_name: String in BUILDING_NODES:
		var building: Node = world.get_node_or_null("Buildings/" + building_name)
		check(building is Building, "%s: is a Building" % building_name)
		if not building is Building:
			continue
		var zone: InteriorZone = (building as Building).get_interior_zone()
		check(zone != null, "%s: has InteriorZone" % building_name)
		if zone != null:
			check_eq(zone.collision_layer, 1 << 4, "%s: zone on triggers layer" % building_name)
			check_eq(zone.collision_mask, 1 << 1, "%s: zone watches player layer" % building_name)
			var shape: CollisionShape3D = zone.get_node_or_null(^"CollisionShape3D")
			check(shape != null and shape.shape is BoxShape3D, "%s: zone box" % building_name)
		check_eq((building as Building).get_hideable_meshes().size(), 2,
			"%s: roof + walls_ew hideable" % building_name)
	world.free()


func test_routine_markers_exist_in_world() -> void:
	var world: Node = _load_world()
	for id: StringName in NPC_IDS:
		var profile: NpcProfile = load("res://assets/data/npcs/%s.tres" % id)
		for marker: StringName in profile.routine.get_marker_names():
			check(world.find_child(marker, true, false) is Node3D, "%s: marker %s" % [id, marker])
	check(world.find_child("SaciSpawn", true, false) is Marker3D, "SaciSpawn exists")
	var route: Node = world.find_child("VillagePatrolRoute", true, false)
	check(route != null and route.get_child_count() >= 3, "patrol route has points")
	world.free()


func test_npc_routines_are_walkable() -> void:
	var world: Node = _load_world()
	var region: NavigationRegion3D = world.get_node(^"Navigation")
	check(region.navigation_mesh != null and region.navigation_mesh.get_polygon_count() > 0,
		"navmesh is baked")
	var map: RID = _create_nav_map(region.navigation_mesh)
	await _wait_for_region_sync(map, _marker_position(world, &"PlazaMarker"))
	for id: StringName in NPC_IDS:
		var profile: NpcProfile = load("res://assets/data/npcs/%s.tres" % id)
		var bed: Vector3 = _marker_position(world, _sleep_marker(profile.routine))
		for marker: StringName in profile.routine.get_marker_names():
			var node: Node = world.find_child(marker, true, false)
			var targets: Array[Node3D] = []
			if node != null and node.get_child_count() > 0 and node is not Building:
				for child: Node in node.get_children():
					if child is Marker3D:
						targets.append(child)
			if targets.is_empty() and node is Node3D:
				targets.append(node)
			for target: Node3D in targets:
				_check_reachable(map, bed, _global_position(target), "%s: %s -> %s" % [id, _sleep_marker(profile.routine), target.name])
	_check_reachable(map, _marker_position(world, &"SaciSpawn"),
		_marker_position(world, &"PlazaMarker"), "Saci: cave -> plaza")
	for region_rid: RID in NavigationServer3D.map_get_regions(map):
		NavigationServer3D.free_rid(region_rid)
	NavigationServer3D.free_rid(map)
	world.free()


func test_guard_post_hears_some_doors_only() -> void:
	var world: Node = _load_world()
	var guard: Vector3 = _marker_position(world, &"guard_post_spot_hearing_center")
	var near: int = 0
	var far: int = 0
	for door: Node in world.find_children("*_door_*", "Node3D", true, false):
		if door.name.begins_with("guard_post"):
			continue
		var distance: float = _global_position(door).distance_to(guard)
		near += 1 if distance <= GUARD_HEARING_NEAR else 0
		far += 1 if distance >= GUARD_HEARING_FAR else 0
	check(near >= 2, "at least two doors near the guard post (got %d)" % near)
	check(far >= 2, "at least two doors far from the guard post (got %d)" % far)
	var lumberjack_door: Node = world.find_child("lumberjack_house_door_0", true, false)
	check(_global_position(lumberjack_door).distance_to(guard) >= GUARD_HEARING_FAR,
		"lumberjack house is out of the guard's hearing")
	world.free()


func test_forest_edge_follows_progress() -> void:
	var world: Node = _load_world()
	var edge: Node = world.get_node(^"ForestEdge")
	var total: int = edge.call(&"get_slot_count")
	check(total >= 10, "forest edge has trees (got %d)" % total)
	edge.call(&"apply_progress", 0.0)
	check_eq(edge.call(&"get_cut_count"), 0, "no trees cut at 0")
	edge.call(&"apply_progress", 0.5)
	check_eq(edge.call(&"get_cut_count"), roundi(total * 0.5), "half cut at 0.5")
	var first: Node3D = edge.get_child(0).get_node(^"Tree")
	check(not first.visible and first.process_mode == Node.PROCESS_MODE_DISABLED,
		"cut tree is hidden and its collision disabled")
	edge.call(&"apply_progress", 1.0)
	check_eq(edge.call(&"get_cut_count"), total, "all cut at 1.0")
	world.free()


func test_cave_is_hidden_in_the_forest() -> void:
	var world: Node = _load_world()
	var forest_south_z: float = -30.0
	for road: Node in world.get_node(^"Roads").get_children():
		var plane: MeshInstance3D = road as MeshInstance3D
		var north_end: float = plane.position.z - (plane.mesh as PlaneMesh).size.y / 2.0
		check(north_end >= forest_south_z - 0.01, "%s stops at the forest edge" % plane.name)
	var cave: Node3D = world.get_node(^"Buildings/Cave")
	# The approach just outside the mouth (the mountain faces -Z in its own space).
	var approach: Vector3 = _global_position(cave.find_child("cave_entrance_0", true, false)) \
		+ _global_transform(cave).basis * Vector3(0, 0, -5)
	var outline: PackedVector2Array = _cave_outline(cave)
	var kinds: Dictionary = {}
	var near_mouth: int = 0
	var on_mountain: int = 0
	for tree: Node in world.get_node(^"Forest").get_children():
		kinds[(tree as Node3D).scene_file_path] = true
		var p: Vector3 = _global_position(tree)
		if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), outline):
			on_mountain += 1
		elif p.distance_to(approach) < 16.0:
			near_mouth += 1
	check(kinds.size() >= 4, "forest mixes tree kinds (got %d)" % kinds.size())
	check(near_mouth >= 8, "the cave mouth is hidden among trees (got %d within 16 m)" % near_mouth)
	check_eq(on_mountain, 0, "no forest tree grows inside the cave mountain")
	check(world.get_node(^"Undergrowth").get_child_count() > 0, "forest has undergrowth")
	world.free()


func test_day_night_lighting() -> void:
	var world: Node = _load_world()
	var cycle: Node = world.get_node(^"DayNightCycle")
	var sun: DirectionalLight3D = world.get_node(^"Sun")
	cycle.call(&"apply_hour", 12.0)
	var noon_energy: float = sun.light_energy
	check(cycle.get(&"daylight") > 0.95, "full daylight at noon")
	cycle.call(&"apply_hour", 0.0)
	check_eq(cycle.get(&"daylight"), 0.0, "no daylight at midnight")
	check(sun.light_energy < noon_energy * 0.25, "moonlight is dim")
	_check_sky_path(world, cycle, sun)
	var lights: Array[Node] = world.find_children("NightLight*", "OmniLight3D", true, false)
	check(lights.size() >= 5, "street, tavern and guard lights exist (got %d)" % lights.size())
	for light: Node in lights:
		light.call(&"update_for_phase", TimeManagerScript.DayPhase.DAY)
		check(not (light as OmniLight3D).visible, "%s off by day" % light.name)
		light.call(&"update_for_phase", TimeManagerScript.DayPhase.NIGHT)
		check((light as OmniLight3D).visible, "%s on at night" % light.name)
	world.free()


# --- helpers ------------------------------------------------------------------------


## Stage 11: sun arc east → west, moon by night with phases, shader sky driven by the cycle.
func _check_sky_path(world: Node, cycle: Node, sun: DirectionalLight3D) -> void:
	var moon: DirectionalLight3D = world.get_node(^"Moon")
	# A directional light shines along -Z, so +Z points to the sun or moon.
	cycle.call(&"apply_hour", 12.0, 1)
	check(sun.basis.z.y > 0.8, "sun is high at noon")
	check(not moon.visible, "moon light off by day")
	cycle.call(&"apply_hour", 7.0, 1)
	check(sun.basis.z.x > 0.5 and sun.basis.z.y > 0.0, "morning sun in the east")
	cycle.call(&"apply_hour", 17.0, 1)
	check(sun.basis.z.x < -0.5 and sun.basis.z.y > 0.0, "afternoon sun in the west")
	cycle.call(&"apply_hour", 0.0, 2)
	check(sun.basis.z.y < 0.0 and not sun.visible, "sun below the horizon at midnight")
	check(moon.visible and moon.basis.z.y > 0.5, "moon is up at midnight")
	check(moon.shadow_enabled and moon.light_energy > 0.0, "moon casts shadows at night")
	var full_energy: float = moon.light_energy
	check(cycle.get(&"moon_illumination") > 0.9, "near full moon on the second night")
	cycle.call(&"apply_hour", 0.0, 6)
	check(cycle.get(&"moon_illumination") < 0.1, "near new moon on the sixth night")
	check(moon.light_energy < full_energy * 0.5, "new moon is darker than full moon")
	var env: Environment = (world.get_node(^"WorldEnvironment") as WorldEnvironment).environment
	var sky_material: ShaderMaterial = env.sky.sky_material as ShaderMaterial
	check(sky_material != null and sky_material.shader != null, "sky uses the village sky shader")
	if sky_material != null:
		check_eq(sky_material.get_shader_parameter(&"daylight"), 0.0, "sky shader gets night daylight")
		cycle.call(&"apply_hour", 12.0, 1)
		check(float(sky_material.get_shader_parameter(&"daylight")) > 0.95, "sky shader gets noon daylight")



func _load_world() -> Node:
	var scene: PackedScene = load(WORLD_PATH) as PackedScene
	check(scene != null, "cannot load %s (run make world)" % WORLD_PATH)
	return scene.instantiate()


func _sleep_marker(routine: RoutineResource) -> StringName:
	for block: RoutineBlock in routine.blocks:
		if block.action_state == RoutineBlock.Action.SLEEP:
			return block.target_marker
	return &""


func _marker_position(world: Node, marker: StringName) -> Vector3:
	var node: Node3D = world.find_child(marker, true, false) as Node3D
	check(node != null, "missing marker %s" % marker)
	return _global_position(node) if node != null else Vector3.ZERO


## The world is not inside the tree in tests, so compose transforms by hand.
func _global_position(node: Node) -> Vector3:
	return _global_transform(node).origin


## Like Node3D.global_transform, for a world that is not in the scene tree.
func _global_transform(node: Node) -> Transform3D:
	var xform: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != null:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


func _create_nav_map(navmesh: NavigationMesh) -> RID:
	var map: RID = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, navmesh.cell_size)
	NavigationServer3D.map_set_cell_height(map, navmesh.cell_height)
	NavigationServer3D.map_set_active(map, true)
	var region: RID = NavigationServer3D.region_create()
	NavigationServer3D.region_set_navigation_mesh(region, navmesh)
	NavigationServer3D.region_set_map(region, map)
	return map


## Region data reaches the map a few frames after the map's first sync.
func _wait_for_region_sync(map: RID, probe: Vector3) -> void:
	for i: int in 120:
		if NavigationServer3D.map_get_iteration_id(map) > 0 \
				and _flat_distance(NavigationServer3D.map_get_closest_point(map, probe), probe) < 1.0:
			return
		await wait_frames(1)
	check(false, "navigation map never synchronized the region")


## Markers may sit on furniture (bed, counter); NPCs stand on the floor beside them.
func _check_reachable(map: RID, from: Vector3, to: Vector3, label: String) -> void:
	from.y = 0.05
	to.y = 0.05
	var start: Vector3 = NavigationServer3D.map_get_closest_point(map, from)
	var goal: Vector3 = NavigationServer3D.map_get_closest_point(map, to)
	check(_flat_distance(start, from) <= REACH_TOLERANCE, "%s: start off navmesh" % label)
	check(_flat_distance(goal, to) <= REACH_TOLERANCE, "%s: target off navmesh" % label)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, goal, true)
	check(not path.is_empty() and path[-1].distance_to(goal) < 0.5, "%s: no path" % label)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


## The cave mountain's base outline (buildings.json, building-local x/z) in world x/z.
func _cave_outline(cave: Node3D) -> PackedVector2Array:
	var metadata: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://assets/models/buildings/buildings.json"))
	var result: PackedVector2Array = PackedVector2Array()
	for point: Array in metadata["cave"]["outline"]:
		var world_point: Vector3 = _global_transform(cave) * Vector3(point[0], 0.0, point[1])
		result.append(Vector2(world_point.x, world_point.z))
	return result
