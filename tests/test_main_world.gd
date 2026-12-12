## Stage 3: main world layout, markers, lighting, forest edge and navigation.
extends "res://tests/test_case.gd"

const WORLD_PATH: String = "res://scenes/main_world.tscn"
const NPC_IDS: Array[StringName] = [
	&"bento", &"joaquim", &"tiago", &"clara", &"otto", &"zulmira", &"tadeu", &"bia", &"ze", &"joselino",
]
const BUILDING_NODES: Array[String] = [
	"Cave", "LumberjackHouse", "Bakery", "FruitStand",
	"GuardPost", "Smithy", "HealerHouse", "Farm", "Tavern", "FisherTent",
]
const TimeManagerScript: GDScript = preload("res://src/autoload/time_manager.gd")
## A routine target counts as reachable if the navmesh gets this close to it
## (targets such as beds sit on furniture, off the navmesh).
const REACH_TOLERANCE: float = 1.6
const GUARD_HEARING_NEAR: float = 20.0
const GUARD_HEARING_FAR: float = 30.0
## Navmesh polygon count before Stage 51: the dirt roads must not change it.
const NAVMESH_POLYGONS: int = 8192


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
		for routine: RoutineResource in profile.get_routines():
			for marker: StringName in routine.get_marker_names():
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
		var markers: Array[StringName] = []
		for routine: RoutineResource in profile.get_routines():
			for marker: StringName in routine.get_marker_names():
				if marker not in markers:
					markers.append(marker)
		for marker: StringName in markers:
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
		var mesh: MeshInstance3D = road as MeshInstance3D
		var north_end: float = mesh.position.z + mesh.mesh.get_aabb().position.z
		check(north_end >= forest_south_z - 0.01, "%s stops at the forest edge" % mesh.name)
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


func test_village_is_ringed_by_forest() -> void:
	var world: Node = _load_world()
	var plaza: Vector3 = _marker_position(world, &"PlazaMarker")
	var sectors: Array[int] = []
	sectors.resize(16)
	for tree: Node in world.get_node(^"Forest").get_children():
		var offset: Vector3 = _global_position(tree) - plaza
		sectors[int(fposmod(atan2(offset.x, offset.z), TAU) / TAU * 16.0) % 16] += 1
	for i: int in sectors.size():
		check(sectors[i] >= 5, "forest in every direction from the plaza (sector %d has %d trees)" % [i, sectors[i]])
	world.free()


func test_forest_thickens_toward_the_edge() -> void:
	var world: Node = _load_world()
	var bounds: Rect2 = _playable_rect(world)
	var trunks: Array[Vector3] = []
	for shape: Node in world.get_node(^"Thicket/ThicketTrunks").get_children():
		trunks.append(_global_position(shape))
	var near_wall: Array[Vector3] = trunks.filter(func(p: Vector3) -> bool: return _wall_distance(bounds, p) > -4.0)
	var forest: Array[Vector3] = []
	for tree: Node in world.get_node(^"Forest").get_children():
		forest.append(_global_position(tree))
	check(near_wall.size() > 500, "a thicket stands along the wall (got %d trunks)" % near_wall.size())
	var forest_spacing: float = _mean_nearest(forest.slice(0, 200), forest)
	var wall_spacing: float = _mean_nearest(near_wall.slice(0, 200), trunks)
	check(wall_spacing < 1.6, "trunks crowd together at the wall (mean gap %.2f m)" % wall_spacing)
	check(wall_spacing * 2.0 < forest_spacing,
		"forest is much denser at the wall (%.2f m) than inside (%.2f m)" % [wall_spacing, forest_spacing])
	# The builder runs headless: instances must be stored in the nodes, not in MultiMesh data.
	var drawn: int = 0
	for mmi: Node in world.get_node(^"Thicket").find_children("*", "MultiMeshInstance3D", true, false):
		drawn += (mmi as ScatterMultiMesh).get_instance_count()
	check(drawn > 10000, "the thicket and distant forest are drawn (%d instances)" % drawn)
	check(world.get_node(^"Thicket/DistantForest").get_child_count() > 0, "forest goes on beyond the wall")
	world.free()


func test_player_cannot_leave_the_map() -> void:
	var world: Node3D = _load_world() as Node3D
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(world)
	await tree.physics_frame
	await tree.physics_frame
	var boundary: StaticBody3D = world.get_node(^"WorldBoundary")
	check(boundary.collision_layer == 1, "the boundary is world_static")
	var bounds: Rect2 = _playable_rect(world)
	var ground: BoxShape3D = (world.get_node(^"Ground/CollisionShape3D") as CollisionShape3D).shape
	var ground_center: Vector3 = (world.get_node(^"Ground") as Node3D).position
	var ground_rect: Rect2 = Rect2(Vector2(ground_center.x, ground_center.z) - Vector2(ground.size.x, ground.size.z) / 2.0,
		Vector2(ground.size.x, ground.size.z))
	check(ground_rect.grow(-50.0).encloses(bounds), "the ground reaches well past the wall")
	for shape: Node in boundary.get_children():
		check(((shape as CollisionShape3D).shape as BoxShape3D).size.y >= 10.0, "%s is too high to jump" % shape.name)
	# Rays at hip height from the plaza, ignoring everything but the wall.
	var exclude: Array[RID] = []
	for body: Node in world.find_children("*", "CollisionObject3D", true, false):
		if body != boundary:
			exclude.append((body as CollisionObject3D).get_rid())
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var plaza: Vector3 = _marker_position(world, &"PlazaMarker") + Vector3.UP
	var blocked: int = 0
	for i: int in 32:
		var direction: Vector3 = Vector3(sin(TAU * i / 32.0), 0, cos(TAU * i / 32.0))
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(plaza, plaza + direction * 600.0, 1, exclude)
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty() and ground_rect.has_point(Vector2(hit["position"].x, hit["position"].z)):
			blocked += 1
	check_eq(blocked, 32, "the wall blocks every way out of the map")
	world.queue_free()
	await tree.process_frame


func test_lake() -> void:
	var world: Node = _load_world()
	var lake: Node3D = world.get_node_or_null(^"Lake")
	check(lake != null, "world has a lake")
	if lake == null:
		world.free()
		return
	var plaza: Vector3 = _marker_position(world, &"PlazaMarker")
	check(lake.position.x < plaza.x - 15.0 and lake.position.z > plaza.z + 10.0, "the lake is south-west of the village")
	var water: MeshInstance3D = lake.get_node(^"Water")
	var shader: Shader = (water.material_override as ShaderMaterial).shader
	check(shader.resource_path == "res://assets/shaders/lake_water.gdshader", "water uses the lake shader")
	var block: StaticBody3D = lake.find_child("lake_col", true, false) as StaticBody3D
	check(block != null and block.collision_layer == 1, "the lake blocks the Saci (lake_col on world_static)")
	var outline: PackedVector2Array = _lake_outline(lake)
	var in_lake: int = 0
	for tree: Node in world.get_node(^"Forest").get_children() + world.get_node(^"Thicket/ThicketTrunks").get_children():
		var p: Vector3 = _global_position(tree)
		if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), outline):
			in_lake += 1
	check_eq(in_lake, 0, "no tree stands in the lake")
	var region: NavigationRegion3D = world.get_node(^"Navigation")
	var map: RID = _create_nav_map(region.navigation_mesh)
	await _wait_for_region_sync(map, plaza)
	var centre: Vector3 = lake.position + Vector3.UP * 0.05
	var closest: Vector3 = NavigationServer3D.map_get_closest_point(map, centre)
	check(_flat_distance(closest, centre) > 3.0, "the lake is off the navmesh (closest point %s)" % closest)
	check(closest.y < 1.0, "no navmesh island on top of the lake block")
	for region_rid: RID in NavigationServer3D.map_get_regions(map):
		NavigationServer3D.free_rid(region_rid)
	NavigationServer3D.free_rid(map)
	world.free()


func test_distant_mountains() -> void:
	var world: Node = _load_world()
	var bounds: Rect2 = _playable_rect(world)
	var mountains: Array[Node] = world.get_node(^"DistantMountains").get_children()
	check(mountains.size() >= 6, "mountains close the horizon (got %d)" % mountains.size())
	var quadrants: Dictionary = {}
	var centre: Vector2 = bounds.get_center()
	for mountain: Node in mountains:
		var p: Vector3 = _global_position(mountain)
		check(_wall_distance(bounds, p) > 100.0, "%s is far beyond the wall" % mountain.name)
		quadrants[Vector2i(signi(int(p.x - centre.x)), signi(int(p.z - centre.y)))] = true
	check(quadrants.size() == 4, "mountains on every side (quadrants %s)" % [quadrants.keys()])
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
	check(lights.size() >= 1, "guard post lantern exists (got %d)" % lights.size())
	for light: Node in lights:
		light.call(&"update_for_phase", TimeManagerScript.DayPhase.DAY)
		check(not (light as OmniLight3D).visible, "%s off by day" % light.name)
		light.call(&"update_for_phase", TimeManagerScript.DayPhase.NIGHT)
		check((light as OmniLight3D).visible, "%s on at night" % light.name)
	world.free()


## Stage 51: the roads are trodden dirt with an irregular outline, not rectangles; still
## visual only (the navmesh keeps its polygon count).
func test_roads_are_irregular_dirt() -> void:
	var world: Node = _load_world()
	var roads: Node = world.get_node(^"Roads")
	var outlines: Dictionary = roads.get_meta(&"outlines")
	var street: PackedVector2Array = outlines["Street"]
	check(street.size() > 100, "street outline has many vertices (got %d)" % street.size())
	for road_name: String in ["FarmRoad", "FootpathToForest", "Plaza"]:
		check((outlines[road_name] as PackedVector2Array).size() > 20, "%s outline is irregular" % road_name)
	var widths: Array[float] = []
	for x: int in range(-30, 31, 2):
		var cut: Array[PackedVector2Array] = Geometry2D.intersect_polyline_with_polygon(
			PackedVector2Array([Vector2(x, -10), Vector2(x, 10)]), street)
		var width: float = 0.0
		for segment: PackedVector2Array in cut:
			width += segment[0].distance_to(segment[segment.size() - 1])
		widths.append(width)
	var mean: float = 0.0
	for width: float in widths:
		mean += width / widths.size()
	var variance: float = 0.0
	for width: float in widths:
		variance += pow(width - mean, 2.0) / widths.size()
	check(absf(mean - 5.0) < 0.5, "street keeps its mean width (got %.2f)" % mean)
	check(sqrt(variance) > 0.1, "street width varies (std dev %.3f)" % sqrt(variance))
	for post: Node in world.get_node(^"StreetTorches").get_children():
		var p: Vector3 = (post as Node3D).position
		check(not Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), street),
			"%s stands off the street's dirt" % post.name)
	for node_name: String in ["Street", "FootpathToForest", "DirtEdge", "Ruts", "RutsEdge"]:
		var node: Node = roads.get_node_or_null(node_name)
		check(node is MeshInstance3D and (node as MeshInstance3D).mesh is ArrayMesh, "Roads/%s mesh" % node_name)
	for road: Node in roads.get_children():
		check(road.get_child_count() == 0, "%s has no collider" % road.name)
	var edge: StandardMaterial3D = (roads.get_node(^"DirtEdge") as MeshInstance3D).material_override
	check(edge.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and edge.vertex_color_use_as_albedo,
		"road edge fades out by vertex alpha")
	var region: NavigationRegion3D = world.get_node(^"Navigation")
	check_eq(region.navigation_mesh.get_polygon_count(), NAVMESH_POLYGONS, "navmesh unchanged by the roads")
	world.free()


## Stage 18: fire torches (no electricity) on the street posts and the tavern.
func test_street_torches() -> void:
	var world: Node = _load_world()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	await wait_frames(1)
	var torches: Array[Node] = world.find_children("*", "Torch", true, false)
	check(world.get_node(^"StreetTorches").get_child_count() >= 6, "at least six street torch posts")
	check(torches.size() >= 8, "street and tavern torches exist (got %d)" % torches.size())
	check(world.get_node_or_null(^"StreetLamps") == null, "no electric street lamps left")
	for node: Node in torches:
		var torch: Torch = node as Torch
		torch.update_for_phase(TimeManagerScript.DayPhase.DAY)
		check(not torch.lit and not torch.light.visible and not torch.flame.emitting,
			"%s out by day" % torch.get_path())
		torch.update_for_phase(TimeManagerScript.DayPhase.DUSK)
		check(torch.lit and torch.light.visible and torch.flame.emitting, "%s burns at dusk" % torch.get_path())
		torch.update_for_phase(TimeManagerScript.DayPhase.NIGHT)
		check(torch.lit, "%s burns at night" % torch.get_path())
	var first: Torch = torches[0] as Torch
	check(first.douse(), "torch can be doused")
	check(not first.lit and not first.light.visible, "doused torch is dark at night")
	first.update_for_phase(TimeManagerScript.DayPhase.DAY)
	first.update_for_phase(TimeManagerScript.DayPhase.DUSK)
	check(not first.lit, "doused torch stays dark at the next dusk")
	check(first.relight() and first.lit, "relit torch burns again")
	world.queue_free()
	await wait_frames(1)


## Stage 18: village props are in the world and keep clear of doors and routine spots.
func test_village_props_clear_of_doors_and_spots() -> void:
	var world: Node = _load_world()
	(Engine.get_main_loop() as SceneTree).root.add_child(world)
	await wait_frames(1)
	var props: Array[Node] = world.get_node(^"VillageProps").get_children()
	check(props.size() >= 12, "village props placed (got %d)" % props.size())
	var keep_clear: Array[Node3D] = []
	for node: Node in world.find_children("*", "InteractiveDoor", true, false):
		keep_clear.append(node as Node3D)
	for node: Node in world.find_children("*_spot_*", "Node3D", true, false):
		keep_clear.append(node as Node3D)
	for node: Node in world.get_node(^"RouteMarkers").find_children("*", "Marker3D", true, false):
		keep_clear.append(node as Node3D)
	for prop: Node in props:
		var p: Vector3 = (prop as Node3D).global_position
		check(prop.find_child("*_col", true, false) is StaticBody3D, "%s collides" % prop.name)
		for spot: Node3D in keep_clear:
			var d: float = Vector2(p.x, p.z).distance_to(Vector2(spot.global_position.x, spot.global_position.z))
			check(d > 1.8, "%s too close to %s (%.1f m)" % [prop.name, spot.name, d])
	world.queue_free()
	await wait_frames(1)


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


## Inner rectangle (x/z) enclosed by the four WorldBoundary boxes.
func _playable_rect(world: Node) -> Rect2:
	var faces: Dictionary = {}
	for shape: CollisionShape3D in world.get_node(^"WorldBoundary").get_children():
		var half: Vector3 = (shape.shape as BoxShape3D).size / 2.0
		faces[shape.name] = shape.position
		faces[String(shape.name) + "Half"] = half
	var west: float = faces["West"].x + faces["WestHalf"].x
	var east: float = faces["East"].x - faces["EastHalf"].x
	var north: float = faces["North"].z + faces["NorthHalf"].z
	var south: float = faces["South"].z - faces["SouthHalf"].z
	return Rect2(west, north, east - west, south - north)


## Signed distance from `p` to the rectangle's border, negative inside.
func _wall_distance(rect: Rect2, p: Vector3) -> float:
	var q: Vector2 = Vector2(absf(p.x - rect.get_center().x), absf(p.z - rect.get_center().y)) - rect.size / 2.0
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


## Mean distance from each of `samples` to its nearest other point in `points`.
func _mean_nearest(samples: Array[Vector3], points: Array[Vector3]) -> float:
	var total: float = 0.0
	for p: Vector3 in samples:
		var best: float = INF
		for other: Vector3 in points:
			var d: float = _flat_distance(p, other)
			if d > 0.001 and d < best:
				best = d
		total += best
	return total / maxf(1.0, samples.size())


## The lake's waterline (scenery.json, lake-local x/z) in world x/z.
func _lake_outline(lake: Node3D) -> PackedVector2Array:
	var scenery: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://assets/models/scenery/scenery.json"))
	var result: PackedVector2Array = PackedVector2Array()
	for point: Array in scenery["lake"]["outline"]:
		var world_point: Vector3 = _global_transform(lake) * Vector3(point[0], 0.0, point[1])
		result.append(Vector2(world_point.x, world_point.z))
	return result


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
