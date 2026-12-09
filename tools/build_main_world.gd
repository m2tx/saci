## Headless world builder (GDD §3, §6, §8.6 step 3). Source of truth for the map layout.
## Usage: make world
##   (godot --headless --path . --script res://tools/build_main_world.gd)
##
## 1. Generates building wrapper scenes src/world/buildings/<id>.tscn
##    (imported .glb + InteriorZone sized from buildings.json).
## 2. Lays out scenes/main_world.tscn: textured ground, roads, buildings, a mixed forest
##    with undergrowth (the cave mountain rises deep inside it, with no road leading there),
##    forest edge, lights, day/night cycle and the routine markers.
## 3. Bakes one NavigationMesh from the static colliders (roofs excluded) into
##    scenes/main_world_navmesh.res.
## Gameplay nodes (player, NPCs, UI) do NOT belong here: instance main_world.tscn
## from a game scene instead, so rebuilding the world never overwrites them.
extends SceneTree

const BUILDINGS_JSON: String = "res://assets/models/buildings/buildings.json"
const WRAPPER_DIR: String = "res://src/world/buildings"
const WORLD_PATH: String = "res://scenes/main_world.tscn"
const NAVMESH_PATH: String = "res://scenes/main_world_navmesh.res"
## Tree variants and their relative weights in the forest.
const TREE_SCENES: Dictionary = {
	"res://assets/models/props/tree_broadleaf.glb": 5.0,
	"res://assets/models/props/tree_embauba.glb": 2.0,
	"res://assets/models/props/tree_araucaria.glb": 1.5,
	"res://assets/models/props/tree_palm.glb": 1.5,
	"res://assets/models/props/tree_ipe.glb": 1.0,
	"res://assets/models/props/tree_ipe_pink.glb": 0.6,
}
## Undergrowth: visual only (no collision), so it never changes the navmesh.
const UNDERGROWTH_SCENES: Dictionary = {
	"res://assets/models/props/bush_a.glb": 2.0,
	"res://assets/models/props/bush_b.glb": 1.5,
	"res://assets/models/props/fern.glb": 3.0,
}
const STUMP_SCENE: String = "res://assets/models/props/tree_stump.glb"
# Scripts that use autoloads are loaded at runtime: autoload names are not registered
# yet when the --script main script compiles, so class_name references would fail.
const DAY_NIGHT_CYCLE_SCRIPT: String = "res://src/world/day_night_cycle.gd"
const SKY_SHADER: String = "res://assets/shaders/village_sky.gdshader"
const NIGHT_LIGHT_SCRIPT: String = "res://src/world/night_light.gd"
const FOREST_EDGE_SCRIPT: String = "res://src/world/forest_edge.gd"
const WINDOW_AREA_SCRIPT: String = "res://src/world/window_area.gd"
const DOOR_SCRIPT: String = "res://src/world/interactive_door.gd"
## Outward direction of each wall in building-local Godot coordinates (front = -Z).
const WALL_OUTWARD: Dictionary = {
	"north": Vector3.FORWARD, "south": Vector3.BACK, "east": Vector3.RIGHT, "west": Vector3.LEFT,
}
## Cave chamber + mouth passage in building-local coordinates (the rock face is at z = -6)
## and the dim ambient light inside it. The box reaches well below the floor: a probe's
## light fades out within `blend_distance` of every face of its box.
const CAVE_DARKNESS_BOX: AABB = AABB(Vector3(-7.0, -3.0, -6.3), Vector3(14.0, 8.0, 12.3))
const CAVE_DARKNESS_BLEND: float = 0.5
const CAVE_AMBIENT: Color = Color(0.3, 0.27, 0.24)
## How far outside the wall the window peek spot sits.
const WINDOW_PEEK_OFFSET: float = 0.7

const LAYER_WORLD_STATIC: int = 1 << 0
const LAYER_PLAYER: int = 1 << 1
const LAYER_TRIGGERS: int = 1 << 4

const NAV_CELL_SIZE: float = 0.1
const NAV_CELL_HEIGHT: float = 0.1
const NAV_AGENT_RADIUS: float = 0.3
const NAV_AGENT_HEIGHT: float = 1.6

## Village to the south (+Z), forest to the north (-Z). Yaw 0 = building front faces
## north (-Z); 180 = faces south (+Z).
const LAYOUT: Dictionary = {
	"lumberjack_house": [Vector3(-24, 0, -12), 180.0],
	"firewood_depot": [Vector3(-13, 0, -12), 180.0],
	"bakery": [Vector3(-2, 0, -12), 180.0],
	"smithy": [Vector3(12, 0, -12), 180.0],
	"fruit_stand": [Vector3(-10, 0, 12), 0.0],
	"tavern": [Vector3(6, 0, 12), 0.0],
	"guard_post": [Vector3(18, 0, 8), 0.0],
	"healer_house": [Vector3(-40, 0, -24), 180.0],
	"farm": [Vector3(32, 0, 26), 0.0],
	"cave": [Vector3(-10, 0, -85), 180.0],
}

const GROUND_CENTER: Vector3 = Vector3(0, 0, -30)
const GROUND_SIZE: Vector2 = Vector2(160, 160)
const FOREST_SOUTH_Z: float = -30.0
## The Saci's hidden way through the trees from the village side to the cave. There is
## no road: it only sets the edge-tree cut order (trees nearest it fall last, GDD §4.2)
## and where the lumberjack's footpath ends at the forest edge.
const CAVE_APPROACH_X: float = -10.0
## Small clearing in front of the cave mouth (rock face at z = -79, facing +Z).
const CAVE_CLEARING_CENTER: Vector3 = Vector3(-10, 0, -75.5)
const CAVE_CLEARING_RADIUS: float = 4.0
const EDGE_BAND_Z: Vector2 = Vector2(-42, -31)
const EDGE_BAND_X: Vector2 = Vector2(-30, 10)
const FOREST_TREE_COUNT: int = 260
const FOREST_SPACING: Vector2 = Vector2(2.8, 4.5)
const UNDERGROWTH_COUNT: int = 260
const FOREST_SEED: int = 1907

const WORLD_MARKERS: Dictionary = {
	"ForestCutMarker": Vector3(CAVE_APPROACH_X + 4.0, 0, FOREST_SOUTH_Z + 1.5),
	"ForestEdgeHerbsMarker": Vector3(-40, 0, -31),
	"PlazaMarker": Vector3(-2, 0, 2),
	"SaciSpawn": Vector3(-10, 0.1, -86),
}
const PATROL_POINTS: Array[Vector3] = [
	Vector3(-22, 0, 2), Vector3(-6, 0, 3), Vector3(10, 0, 3), Vector3(22, 0, 3),
	Vector3(16, 0, -3), Vector3(0, 0, -3), Vector3(-16, 0, -3),
]
const STREET_LAMPS: Array[Vector3] = [Vector3(-16, 0, 3.2), Vector3(0, 0, -3.2), Vector3(16, 0, 3.2)]

var _world: Node3D
var _frame: int = 0
## Base outline of the cave mountain in world x/z (from buildings.json).
var _cave_outline: PackedVector2Array
## `_cave_outline` grown by a margin, per margin.
var _grown_cave_outlines: Dictionary[float, Array] = {}


func _initialize() -> void:
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_JSON))
	DirAccess.make_dir_recursive_absolute(WRAPPER_DIR)
	for id: String in metadata:
		_save_wrapper(id, metadata[id])
	_cave_outline = _world_outline(metadata["cave"]["outline"], LAYOUT["cave"])
	_world = _build_world()
	root.add_child.call_deferred(_world)
	process_frame.connect(_on_process_frame)


func _on_process_frame() -> void:
	_frame += 1
	if _frame < 2 or not _world.is_inside_tree():
		return
	process_frame.disconnect(_on_process_frame)
	_add_building_lights()
	_bake_navigation()
	var packed: PackedScene = PackedScene.new()
	var err: Error = packed.pack(_world)
	assert(err == OK, "pack failed")
	_check(ResourceSaver.save(packed, WORLD_PATH), WORLD_PATH)
	quit()


# --- building wrappers -------------------------------------------------------------


func _save_wrapper(id: String, entry: Dictionary) -> void:
	var building: Building = Building.new()
	building.name = id.to_pascal_case()
	building.building_id = StringName(id)
	var model: Node = (load(entry["scene"]) as PackedScene).instantiate()
	model.name = "Model"
	building.add_child(model)
	model.owner = building

	var zone: InteriorZone = InteriorZone.new()
	zone.name = "InteriorZone"
	zone.collision_layer = LAYER_TRIGGERS
	zone.collision_mask = LAYER_PLAYER
	zone.monitorable = false
	building.add_child(zone)
	zone.owner = building
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = _vec3(entry["interior"]["size"])
	shape.shape = box
	shape.position = _vec3(entry["interior"]["center"])
	zone.add_child(shape)
	shape.owner = building

	var windows: Node3D = Node3D.new()
	windows.name = "Windows"
	building.add_child(windows)
	windows.owner = building
	for opening: Dictionary in entry["openings"]:
		if opening["kind"] == "window":
			_add_window_area(windows, building, opening)

	# Door panels are built by InteractiveDoor at runtime; they sit on layer 4, so the
	# layer-1 navmesh bake never sees them.
	var doors: Node3D = Node3D.new()
	doors.name = "Doors"
	building.add_child(doors)
	doors.owner = building
	for opening: Dictionary in entry["openings"]:
		if opening["kind"] == "door":
			_add_door(doors, building, opening)

	if id == "cave":
		_add_cave_darkness(building)

	var packed: PackedScene = PackedScene.new()
	packed.pack(building)
	var path: String = "%s/%s.tscn" % [WRAPPER_DIR, id]
	_check(ResourceSaver.save(packed, path), path)
	building.free()


## Dim ambient light in the cave chamber and its passage (the sky's ambient would light
## them like the open forest): the mouth reads as a dark opening in the rock.
func _add_cave_darkness(building: Node) -> void:
	var probe: ReflectionProbe = ReflectionProbe.new()
	probe.name = "CaveDarkness"
	probe.position = CAVE_DARKNESS_BOX.position + CAVE_DARKNESS_BOX.size / 2.0
	probe.size = CAVE_DARKNESS_BOX.size
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = CAVE_AMBIENT
	probe.ambient_color_energy = 1.0
	probe.blend_distance = CAVE_DARKNESS_BLEND
	building.add_child(probe)
	probe.owner = building


## Interactable spot outside a window; its -Z looks into the building.
func _add_window_area(parent: Node3D, building: Node, opening: Dictionary) -> void:
	var area: Area3D = _new_node(WINDOW_AREA_SCRIPT)
	area.name = "WindowArea_" + String(opening["node"]).get_slice("_window_", 1)
	var outward: Vector3 = WALL_OUTWARD[opening["wall"]]
	area.position = _vec3(opening["position"]) + outward * WINDOW_PEEK_OFFSET
	area.basis = Basis.looking_at(-outward)
	parent.add_child(area)
	area.owner = building
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(float(opening["width"]) + 0.4, 2.0, 1.2)
	shape.shape = box
	# The area node sits at the window's centre height; reach down to the ground.
	shape.position = Vector3(0.0, 1.0 - area.position.y, 0.0)
	area.add_child(shape)
	shape.owner = building


## InteractiveDoor at the bottom centre of the doorway; local -Z points outward.
func _add_door(parent: Node3D, building: Node, opening: Dictionary) -> void:
	var door: Area3D = _new_node(DOOR_SCRIPT)
	door.name = "InteractiveDoor_" + String(opening["node"]).get_slice("_door_", 1)
	var outward: Vector3 = WALL_OUTWARD[opening["wall"]]
	door.position = _vec3(opening["position"]) + Vector3.UP * float(opening["bottom"])
	door.basis = Basis.looking_at(outward)
	door.set(&"width", float(opening["width"]))
	door.set(&"height", float(opening["top"]) - float(opening["bottom"]))
	parent.add_child(door)
	door.owner = building


# --- world layout -------------------------------------------------------------------


func _build_world() -> Node3D:
	var world: Node3D = Node3D.new()
	world.name = "MainWorld"
	_build_environment(world)
	_build_ground(world)
	var buildings: Node3D = _add(world, Node3D.new(), "Buildings")
	for id: String in LAYOUT:
		var instance: Node3D = (load("%s/%s.tscn" % [WRAPPER_DIR, id]) as PackedScene).instantiate()
		instance.position = LAYOUT[id][0]
		instance.rotation_degrees.y = LAYOUT[id][1]
		_add(buildings, instance, instance.name, world)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = FOREST_SEED
	var trees: Array[Vector3] = _build_forest(world, rng)
	_build_undergrowth(world, rng, trees)
	_build_forest_edge(world, rng)
	_build_markers(world)
	_build_street_lamps(world)
	var region: NavigationRegion3D = _add(world, NavigationRegion3D.new(), "Navigation")
	region.navigation_mesh = _new_navmesh()
	var camera: Camera3D = _add(world, Camera3D.new(), "OverviewCamera")
	camera.position = Vector3(0, 55, 45)
	camera.rotation_degrees = Vector3(-50, 0, 0)
	camera.current = true
	return world


func _build_environment(world: Node3D) -> void:
	var sky_material: ShaderMaterial = ShaderMaterial.new()
	sky_material.shader = load(SKY_SHADER) as Shader
	var sky: Sky = Sky.new()
	sky.sky_material = sky_material
	# The sky changes every frame (sun path, clouds): keep its radiance small and live.
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Interiors keep the hidden roof's shadow (GDD §8.3): a mostly neutral ambient keeps
	# them readable instead of tinted sky-blue.
	env.ambient_light_sky_contribution = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.002
	# The sky shader draws its own horizon haze; fog would wash out sun, moon and clouds.
	env.fog_sky_affect = 0.0
	var world_env: WorldEnvironment = _add(world, WorldEnvironment.new(), "WorldEnvironment")
	world_env.environment = env

	var sun: DirectionalLight3D = _add(world, DirectionalLight3D.new(), "Sun")
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY

	var moon: DirectionalLight3D = _add(world, DirectionalLight3D.new(), "Moon")
	moon.shadow_enabled = true
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.visible = false

	var cycle: Node = _add(world, _new_node(DAY_NIGHT_CYCLE_SCRIPT), "DayNightCycle")
	cycle.set(&"sun", sun)
	cycle.set(&"moon", moon)
	cycle.set(&"world_environment", world_env)


func _build_ground(world: Node3D) -> void:
	var ground: StaticBody3D = _add(world, StaticBody3D.new(), "Ground")
	ground.collision_layer = LAYER_WORLD_STATIC
	ground.position = GROUND_CENTER
	var shape: CollisionShape3D = _add(ground, CollisionShape3D.new(), "CollisionShape3D", world)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(GROUND_SIZE.x, 1.0, GROUND_SIZE.y)
	shape.shape = box
	shape.position.y = -0.5
	_add_plane(ground, "Grass", Vector3.ZERO, GROUND_SIZE, _ground_material(
		Color(0.36, 0.5, 0.22), Color(0.26, 0.4, 0.16), Color(0.48, 0.58, 0.28), 14.0), world)

	var forest_depth: float = FOREST_SOUTH_Z - (GROUND_CENTER.z - GROUND_SIZE.y / 2.0)
	var forest_center: Vector3 = Vector3(0, 0.01, FOREST_SOUTH_Z - forest_depth / 2.0) - GROUND_CENTER
	# Forest floor: dark green moss mixed with brown leaf litter.
	_add_plane(ground, "ForestFloor", forest_center, Vector2(GROUND_SIZE.x, forest_depth),
		_ground_material(Color(0.2, 0.3, 0.13), Color(0.12, 0.2, 0.08), Color(0.32, 0.25, 0.14), 9.0), world)

	var dirt: StandardMaterial3D = _ground_material(
		Color(0.5, 0.4, 0.28), Color(0.4, 0.31, 0.21), Color(0.6, 0.5, 0.36), 6.0)
	var roads: Node3D = _add(world, Node3D.new(), "Roads")
	_add_plane(roads, "Street", Vector3(0, 0.02, 0), Vector2(80, 5), dirt, world)
	_add_plane(roads, "Plaza", Vector3(-2, 0.02, 1), Vector2(14, 10), dirt, world)
	# The lumberjack's footpath stops at the forest edge: no road leads to the cave.
	var path_length: float = absf(FOREST_SOUTH_Z) - 14.0
	_add_plane(roads, "FootpathToForest", Vector3(CAVE_APPROACH_X, 0.02, -14.0 - path_length / 2.0),
		Vector2(1.6, path_length), dirt, world)
	_add_plane(roads, "FarmRoad", Vector3(27, 0.02, 12), Vector2(3, 22), dirt, world)


## Tiling world-space noise texture between `dark`, `base` and `light`; one tile spans
## `tile_metres`, so every plane shares the same texel density.
func _ground_material(base: Color, dark: Color, light: Color, tile_metres: float) -> StandardMaterial3D:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = FOREST_SEED
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([dark, base, light])
	var texture: NoiseTexture2D = NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	texture.color_ramp = ramp
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = texture
	material.roughness = 1.0
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / tile_metres
	return material


func _build_forest(world: Node3D, rng: RandomNumberGenerator) -> Array[Vector3]:
	var forest: Node3D = _add(world, Node3D.new(), "Forest")
	var picker: Callable = _weighted_picker(TREE_SCENES)
	var placed: Array[Vector3] = []
	var attempts: int = 0
	while placed.size() < FOREST_TREE_COUNT and attempts < 40000:
		attempts += 1
		var p: Vector3 = Vector3(rng.randf_range(-76, 76), 0, rng.randf_range(-106, EDGE_BAND_Z.x - 1.0))
		if not _is_free_forest_spot(p, placed, rng.randf_range(FOREST_SPACING.x, FOREST_SPACING.y)):
			continue
		placed.append(p)
		var tree: Node3D = (picker.call(rng.randf()) as PackedScene).instantiate()
		tree.position = p
		_vary_transform(tree, rng, Vector2(0.8, 1.25))
		_add(forest, tree, "Tree%03d" % placed.size(), world)
	return placed


## Bushes and ferns between the trunks, off the cave clearing.
func _build_undergrowth(world: Node3D, rng: RandomNumberGenerator, trees: Array[Vector3]) -> void:
	var undergrowth: Node3D = _add(world, Node3D.new(), "Undergrowth")
	var picker: Callable = _weighted_picker(UNDERGROWTH_SCENES)
	var count: int = 0
	var attempts: int = 0
	while count < UNDERGROWTH_COUNT and attempts < 20000:
		attempts += 1
		var p: Vector3 = Vector3(rng.randf_range(-76, 76), 0, rng.randf_range(-106, EDGE_BAND_Z.x - 0.5))
		if _in_cave_area(p, 0.0) or p.distance_to(LAYOUT["healer_house"][0]) < 10.0:
			continue
		if trees.any(func(t: Vector3) -> bool: return p.distance_to(t) < 1.0):
			continue
		count += 1
		var plant: Node3D = (picker.call(rng.randf()) as PackedScene).instantiate()
		plant.position = p
		_vary_transform(plant, rng, Vector2(0.7, 1.3))
		_add(undergrowth, plant, "Plant%03d" % count, world)


func _is_free_forest_spot(p: Vector3, placed: Array[Vector3], spacing: float) -> bool:
	if _in_cave_area(p, 1.0):
		return false
	var healer: Vector3 = LAYOUT["healer_house"][0]
	if p.distance_to(healer) < 12.0:
		return false
	for other: Vector3 in placed:
		if p.distance_to(other) < spacing:
			return false
	return true


## On the cave mountain (base outline grown by `margin`) or in its entrance clearing.
func _in_cave_area(p: Vector3, margin: float) -> bool:
	if p.distance_to(CAVE_CLEARING_CENTER) < CAVE_CLEARING_RADIUS + margin:
		return true
	var flat: Vector2 = Vector2(p.x, p.z)
	if margin <= 0.0:
		return Geometry2D.is_point_in_polygon(flat, _cave_outline)
	if not _grown_cave_outlines.has(margin):
		_grown_cave_outlines[margin] = Geometry2D.offset_polygon(_cave_outline, margin)
	for grown: PackedVector2Array in _grown_cave_outlines[margin]:
		if Geometry2D.is_point_in_polygon(flat, grown):
			return true
	return false


## Building-local [x, z] outline points placed by a LAYOUT entry (position, yaw).
func _world_outline(points: Array, placement: Array) -> PackedVector2Array:
	var basis: Basis = Basis(Vector3.UP, deg_to_rad(placement[1]))
	var result: PackedVector2Array = PackedVector2Array()
	for point: Array in points:
		var world: Vector3 = placement[0] + basis * Vector3(point[0], 0.0, point[1])
		result.append(Vector2(world.x, world.z))
	return result


## Random yaw, size and a slight independent height stretch, so no two plants match.
func _vary_transform(node: Node3D, rng: RandomNumberGenerator, size_range: Vector2) -> void:
	node.rotation_degrees.y = rng.randf_range(0, 360)
	var s: float = rng.randf_range(size_range.x, size_range.y)
	node.scale = Vector3(s, s * rng.randf_range(0.9, 1.15), s)


## Returns a Callable mapping a uniform roll in [0, 1) to one of the weighted scenes.
func _weighted_picker(weights: Dictionary) -> Callable:
	var scenes: Array[PackedScene] = []
	var cumulative: Array[float] = []
	var total: float = 0.0
	for path: String in weights:
		total += float(weights[path])
		scenes.append(load(path))
		cumulative.append(total)
	return func(roll: float) -> PackedScene:
		for i: int in cumulative.size():
			if roll * total < cumulative[i]:
				return scenes[i]
		return scenes[-1]


## Edge trees: rows across the band; cut order = farthest from the cave approach first,
## so the cover over the Saci's way to the cave disappears last (GDD §4.2).
func _build_forest_edge(world: Node3D, rng: RandomNumberGenerator) -> void:
	var edge: Node3D = _add(world, _new_node(FOREST_EDGE_SCRIPT), "ForestEdge")
	var picker: Callable = _weighted_picker(TREE_SCENES)
	var stump_scene: PackedScene = load(STUMP_SCENE)
	var spots: Array[Vector3] = []
	var z: float = EDGE_BAND_Z.y
	var row: int = 0
	while z >= EDGE_BAND_Z.x:
		var x: float = EDGE_BAND_X.x + (1.75 if row % 2 == 1 else 0.0)
		while x <= EDGE_BAND_X.y:
			spots.append(Vector3(x + rng.randf_range(-0.5, 0.5), 0, z + rng.randf_range(-0.5, 0.5)))
			x += 3.5
		z -= 3.6
		row += 1
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		var da: float = absf(a.x - CAVE_APPROACH_X) - (a.z - EDGE_BAND_Z.x) * 0.1
		var db: float = absf(b.x - CAVE_APPROACH_X) - (b.z - EDGE_BAND_Z.x) * 0.1
		return da > db)
	for i: int in spots.size():
		var slot: Node3D = _add(edge, Node3D.new(), "EdgeTree%02d" % i, world)
		slot.position = spots[i]
		var tree: Node3D = _add(slot, (picker.call(rng.randf()) as PackedScene).instantiate(), "Tree", world)
		_vary_transform(tree, rng, Vector2(0.85, 1.2))
		var stump: Node3D = _add(slot, stump_scene.instantiate(), "Stump", world)
		stump.visible = false
		stump.process_mode = Node.PROCESS_MODE_DISABLED


func _build_markers(world: Node3D) -> void:
	var markers: Node3D = _add(world, Node3D.new(), "RouteMarkers")
	for marker_name: String in WORLD_MARKERS:
		var marker: Marker3D = _add(markers, Marker3D.new(), marker_name, world)
		marker.position = WORLD_MARKERS[marker_name]
	var route: Node3D = _add(markers, Node3D.new(), "VillagePatrolRoute", world)
	for i: int in PATROL_POINTS.size():
		var point: Marker3D = _add(route, Marker3D.new(), "PatrolPoint%d" % i, world)
		point.position = PATROL_POINTS[i]


func _build_street_lamps(world: Node3D) -> void:
	var lamps: Node3D = _add(world, Node3D.new(), "StreetLamps")
	var post_mesh: CylinderMesh = CylinderMesh.new()
	post_mesh.top_radius = 0.06
	post_mesh.bottom_radius = 0.08
	post_mesh.height = 2.6
	var glow_mesh: BoxMesh = BoxMesh.new()
	glow_mesh.size = Vector3(0.3, 0.3, 0.3)
	var glow_material: StandardMaterial3D = StandardMaterial3D.new()
	glow_material.albedo_color = Color(1.0, 0.85, 0.4)
	glow_material.emission_enabled = true
	glow_material.emission = Color(1.0, 0.8, 0.4)
	glow_mesh.material = glow_material
	for i: int in STREET_LAMPS.size():
		var lamp: Node3D = _add(lamps, Node3D.new(), "Lamp%d" % i, world)
		lamp.position = STREET_LAMPS[i]
		var post: MeshInstance3D = _add(lamp, MeshInstance3D.new(), "Post", world)
		post.mesh = post_mesh
		post.position.y = 1.3
		var glow: MeshInstance3D = _add(lamp, MeshInstance3D.new(), "Glow", world)
		glow.mesh = glow_mesh
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow.position.y = 2.7
		_add_night_light(lamp, Vector3(0, 2.7, 0), 10.0, world)


## Lights attached to lamps that are part of the building models. They sit just
## outside the lamp boxes, otherwise the boxes would shadow their own light.
func _add_building_lights() -> void:
	var lights: Node3D = _add(_world, Node3D.new(), "BuildingLights")
	var tavern: Building = _world.get_node(^"Buildings/Tavern")
	for x: float in [-2.0, 2.0]:
		_add_night_light(lights, tavern.to_global(Vector3(x, 2.0, -4.6)), 8.0, _world)
	var guard: Building = _world.get_node(^"Buildings/GuardPost")
	_add_night_light(lights, guard.get_spot("lantern").global_position + Vector3.UP * 0.5, 6.0, _world)


func _add_night_light(parent: Node3D, position: Vector3, light_range: float, owner_node: Node) -> void:
	var light: OmniLight3D = _add(parent, _new_node(NIGHT_LIGHT_SCRIPT), "NightLight%d" % parent.get_child_count(), owner_node)
	light.position = position
	light.omni_range = light_range
	light.light_color = Color(1.0, 0.75, 0.4)
	light.light_energy = 1.5
	light.shadow_enabled = true


# --- navigation ---------------------------------------------------------------------


func _new_navmesh() -> NavigationMesh:
	var navmesh: NavigationMesh = NavigationMesh.new()
	navmesh.cell_size = NAV_CELL_SIZE
	navmesh.cell_height = NAV_CELL_HEIGHT
	navmesh.agent_radius = NAV_AGENT_RADIUS
	navmesh.agent_height = NAV_AGENT_HEIGHT
	navmesh.agent_max_climb = 0.3
	navmesh.agent_max_slope = 40.0
	# Drop isolated islands under 16² cells (~2.5 m²): bed, table and oven tops.
	navmesh.region_min_size = 16.0
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = LAYER_WORLD_STATIC
	navmesh.filter_baking_aabb = AABB(
		GROUND_CENTER - Vector3(GROUND_SIZE.x / 2.0, 1.0, GROUND_SIZE.y / 2.0),
		Vector3(GROUND_SIZE.x, 6.0, GROUND_SIZE.y))
	return navmesh


func _bake_navigation() -> void:
	# Roofs must not become walkable islands: take them out of the parse. The cave's
	# "roof" is its mountain: it stays in, so its foot is an obstacle on the navmesh.
	var roofs: Array[StaticBody3D] = []
	for body: Node in _world.find_children("*_roof_col", "StaticBody3D", true, false):
		if body.name == &"cave_roof_col":
			continue
		roofs.append(body)
		(body as StaticBody3D).collision_layer = 0
	var region: NavigationRegion3D = _world.get_node(^"Navigation")
	var navmesh: NavigationMesh = region.navigation_mesh
	var source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	var started: int = Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, _world)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	print("navmesh baked: %d polygons in %d ms" % [navmesh.get_polygon_count(), Time.get_ticks_msec() - started])
	for body: StaticBody3D in roofs:
		body.collision_layer = LAYER_WORLD_STATIC
	_check(ResourceSaver.save(navmesh, NAVMESH_PATH, ResourceSaver.FLAG_CHANGE_PATH), NAVMESH_PATH)


# --- helpers ------------------------------------------------------------------------


func _new_node(script_path: String) -> Node:
	return (load(script_path) as GDScript).new()


func _add(parent: Node, child: Node, child_name: String, owner_node: Node = null) -> Node:
	child.name = child_name
	parent.add_child(child)
	child.owner = owner_node if owner_node != null else (parent if parent.owner == null else parent.owner)
	return child


func _add_plane(parent: Node3D, plane_name: String, position: Vector3, size: Vector2,
		material: Material, owner_node: Node) -> void:
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = size
	mesh.material = material
	var instance: MeshInstance3D = _add(parent, MeshInstance3D.new(), plane_name, owner_node)
	instance.mesh = mesh
	instance.position = position


func _vec3(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _check(err: Error, path: String) -> void:
	if err != OK:
		printerr("failed to save %s: %s" % [path, error_string(err)])
	else:
		print("saved ", path)
