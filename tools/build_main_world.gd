## Headless world builder (GDD §3, §6, §8.6 step 3). Source of truth for the map layout.
## Usage: make world
##   (godot --headless --path . --script res://tools/build_main_world.gd)
##
## 1. Generates building wrapper scenes src/world/buildings/<id>.tscn
##    (imported .glb + InteriorZone sized from buildings.json).
## 2. Lays out scenes/main_world.tscn: textured ground, roads, buildings, a lake, a mixed
##    forest with undergrowth all round the village (the cave mountain rises deep inside it,
##    with no road leading there), a thicket that closes the map behind an invisible wall,
##    distant forest and mountains, forest edge, lights, day/night cycle and route markers.
##    The thicket and distant forest are saved apart, in scenes/main_world_thicket.scn.
## 3. Bakes one NavigationMesh from the static colliders (roofs excluded) into
##    scenes/main_world_navmesh.res.
## Gameplay nodes (player, NPCs, UI) do NOT belong here: instance main_world.tscn
## from a game scene instead, so rebuilding the world never overwrites them.
extends SceneTree

const BUILDINGS_JSON: String = "res://assets/models/buildings/buildings.json"
const WRAPPER_DIR: String = "res://src/world/buildings"
const WORLD_PATH: String = "res://scenes/main_world.tscn"
const NAVMESH_PATH: String = "res://scenes/main_world_navmesh.res"
## Thicket and distant forest (instanced into the world; binary, compressed).
const THICKET_PATH: String = "res://scenes/main_world_thicket.scn"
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
	"res://assets/models/props/plant_taioba.glb": 1.5,
	"res://assets/models/props/plant_banana.glb": 0.8,
	"res://assets/models/props/grass_tuft.glb": 2.5,
}
const STUMP_SCENE: String = "res://assets/models/props/tree_stump.glb"
const SCENERY_JSON: String = "res://assets/models/scenery/scenery.json"
const LAKE_SCENE: String = "res://assets/models/scenery/lake.glb"
const LAKE_WATER_SHADER: String = "res://assets/shaders/lake_water.gdshader"
const MOUNTAIN_SCENES: Array[String] = [
	"res://assets/models/scenery/mountain_a.glb",
	"res://assets/models/scenery/mountain_b.glb",
	"res://assets/models/scenery/mountain_c.glb",
]
# Scripts that use autoloads are loaded at runtime: autoload names are not registered
# yet when the --script main script compiles, so class_name references would fail.
const DAY_NIGHT_CYCLE_SCRIPT: String = "res://src/world/day_night_cycle.gd"
const SKY_SHADER: String = "res://assets/shaders/village_sky.gdshader"
const NIGHT_LIGHT_SCRIPT: String = "res://src/world/night_light.gd"
const TORCH_SCRIPT: String = "res://src/world/torch.gd"
const RAIN_EFFECT_SCRIPT: String = "res://src/world/rain_effect.gd"
const VILLAGE_CLEARING_SCRIPT: String = "res://src/world/village_clearing.gd"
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
	"bakery": [Vector3(-2, 0, -12), 180.0],
	"smithy": [Vector3(12, 0, -12), 180.0],
	"fruit_stand": [Vector3(-10, 0, 12), 0.0],
	"tavern": [Vector3(6, 0, 12), 0.0],
	"guard_post": [Vector3(18, 0, 8), 0.0],
	"healer_house": [Vector3(-40, 0, -24), 180.0],
	"farm": [Vector3(32, 0, 26), 0.0],
	"cave": [Vector3(-10, 0, -85), 180.0],
	# Joselino's tent on the lake's east bank, its open front (west) towards the water.
	"fisher_tent": [Vector3(-17.5, 0, 26), 90.0],
}

const GROUND_CENTER: Vector3 = Vector3(0, 0, -30)
## Reaches past the distant mountains, so the horizon never shows the ground's edge.
const GROUND_SIZE: Vector2 = Vector2(900, 900)
const FOREST_SOUTH_Z: float = -30.0
## Walkable area (x, z, width, depth). Its border is the WorldBoundary wall, hidden in
## the thicket; the navmesh stops where the thicket starts.
const PLAYABLE_RECT: Rect2 = Rect2(-100, -128, 200, 220)
const BOUNDARY_HEIGHT: float = 20.0
## Village meadow (world x/z): no forest grows inside. Its north side is the forest
## line; it holds the houses, the farm and the lake.
const VILLAGE_CLEARING: Array[Vector2] = [
	Vector2(-58, -30), Vector2(54, -30), Vector2(57, 0), Vector2(55, 24), Vector2(46, 44),
	Vector2(16, 50), Vector2(-24, 52), Vector2(-52, 46), Vector2(-60, 20),
]
## The meadow's grass reaches a little under the first trees.
const MEADOW_MARGIN: float = 5.0
## South-west of the village; the Saci cannot enter the water (lake_col).
const LAKE_PLACEMENT: Array = [Vector3(-34, 0, 26), 12.0]
const LAKE_TREE_MARGIN: float = 4.0
## Forest density: the last THICKET_INSIDE metres before the wall thicken from
## THICKET_SPACING.x to .y between trunks; beyond the wall a band THICKET_OUTSIDE deep
## stays as thick, then the distant forest thins out to DISTANT_SPACING over DISTANT_REACH.
const THICKET_INSIDE: float = 9.0
const THICKET_OUTSIDE: float = 14.0
const THICKET_SPACING: Vector2 = Vector2(3.4, 2.2)
const THICKET_OUTSIDE_SPACING: float = 2.4
const DISTANT_REACH: float = 170.0
const DISTANT_SPACING: Vector2 = Vector2(2.6, 6.0)
const SCATTER_CELL: float = 1.2
## Share of thicket trees with a bush or fern beside them.
const THICKET_BUSH_CHANCE: float = 0.4
## Thicket plants are drawn with MultiMeshes per CHUNK_SIZE square: full trees up to
## DETAIL_RANGE from the camera, low-poly canopy blobs beyond.
const CHUNK_SIZE: float = 32.0
const DETAIL_RANGE: float = 100.0
const DETAIL_RANGE_MARGIN: float = 10.0
const TRUNK_RADIUS: float = 0.3
## Distant mountains: ring round MOUNTAIN_RING_CENTER, out of reach.
const MOUNTAIN_COUNT: int = 10
const MOUNTAIN_RING_CENTER: Vector3 = Vector3(0, 0, -20)
const MOUNTAIN_RING_RADIUS: Vector2 = Vector2(250, 320)
## Canopy blob colour per tree variant (thicket trees seen from afar).
const CANOPY_COLORS: Dictionary = {
	"res://assets/models/props/tree_broadleaf.glb": Color(0.13, 0.3, 0.09),
	"res://assets/models/props/tree_embauba.glb": Color(0.33, 0.4, 0.3),
	"res://assets/models/props/tree_araucaria.glb": Color(0.08, 0.2, 0.07),
	"res://assets/models/props/tree_palm.glb": Color(0.2, 0.35, 0.1),
	"res://assets/models/props/tree_ipe.glb": Color(0.75, 0.6, 0.08),
	"res://assets/models/props/tree_ipe_pink.glb": Color(0.7, 0.35, 0.48),
}
## Cell of the spatial hash used for spacing checks (>= the largest spacing).
const NEIGHBOUR_CELL: float = 5.0
## The Saci's hidden way through the trees from the village side to the cave. There is
## no road: it only sets the edge-tree cut order (trees nearest it fall last, GDD §4.2)
## and where the lumberjack's footpath ends at the forest edge.
const CAVE_APPROACH_X: float = -10.0
## Small clearing in front of the cave mouth (rock face at z = -79, facing +Z).
const CAVE_CLEARING_CENTER: Vector3 = Vector3(-10, 0, -75.5)
const CAVE_CLEARING_RADIUS: float = 4.0
## Forest trees placed first within CAVE_COVER_RADIUS of the cave clearing, so the mouth
## is always hidden among trees whatever the random scatter does elsewhere.
const CAVE_COVER_TREES: int = 12
const CAVE_COVER_RADIUS: float = 14.0
const EDGE_BAND_Z: Vector2 = Vector2(-42, -31)
const EDGE_BAND_X: Vector2 = Vector2(-30, 10)
## Walkable forest (inside the thicket): same density as the original north forest.
const FOREST_TREE_COUNT: int = 560
const FOREST_SPACING: Vector2 = Vector2(2.8, 4.5)
const UNDERGROWTH_COUNT: int = 570
const FOREST_SEED: int = 1907

## Dirt roads (Stage 51), visual only. Centre lines: [from, to, mean width, sideways
## wobble, end taper]. Same centre lines and mean widths as the old flat planes, so the
## torch posts (z ±3.2), doors, routine spots and the patrol keep their place by the road.
## The footpath stops at the forest edge (no road leads to the cave): its feather too.
const ROAD_LINES: Dictionary = {
	"Street": [Vector2(-40, 0), Vector2(40, 0), 5.0, 0.0, 7.0],
	"FarmRoad": [Vector2(27, 1), Vector2(27, 23), 3.0, 0.0, 0.0],
	"FootpathToForest": [Vector2(CAVE_APPROACH_X, -14), Vector2(CAVE_APPROACH_X, FOREST_SOUTH_Z + 0.9),
		1.6, 0.35, 1.0],
}
const PLAZA_CENTER: Vector2 = Vector2(-2, 1)
const PLAZA_SIZE: Vector2 = Vector2(14, 10)
const ROAD_Y: float = 0.02
const ROAD_STEP: float = 0.5
const ROAD_WIDTH_VARIATION: float = 0.15
const ROAD_JITTER: float = 0.04
const ROAD_FEATHER: float = 0.8
## Worn trails from the front doors; the cave and the tent by the lake get none.
const TRAIL_WIDTH: float = 0.9
const TRAIL_SKIP: Array[String] = ["cave", "fisher_tent"]
## Bare earth by the plaza: [centre, size].
const BARE_PATCHES: Array = [
	[Vector2(-7.5, -6.6), Vector2(2.2, 1.6)],
	[Vector2(4.2, -5.9), Vector2(1.8, 1.4)],
	[Vector2(-13.6, 6.2), Vector2(2.4, 1.8)],
	[Vector2(2.8, 7.6), Vector2(1.6, 1.3)],
]
## Darker wheel ruts on the street and the farm road: [from, to].
const RUT_LINES: Array = [
	[Vector2(-33, -0.7), Vector2(33, -0.7)], [Vector2(-33, 0.7), Vector2(33, 0.7)],
	[Vector2(26.4, 3), Vector2(26.4, 22)], [Vector2(27.6, 3), Vector2(27.6, 22)],
]
const RUT_Y: float = 0.03
const RUT_WIDTH: float = 0.3
const RUT_FEATHER: float = 0.15

const WORLD_MARKERS: Dictionary = {
	"ForestCutMarker": Vector3(CAVE_APPROACH_X + 4.0, 0, FOREST_SOUTH_Z + 1.5),
	"ForestEdgeHerbsMarker": Vector3(-40, 0, -31),
	"PlazaMarker": Vector3(-2, 0, 2),
	# Bento looks over the firewood here, east of the woodpile shelter.
	"LumberjackWoodpileCheck": Vector3(-18.3, 0, -12.3),
	"SaciSpawn": Vector3(-10, 0.1, -86),
}
## Where Joselino fishes (GDD §6.12): on the lake shore, [position, yaw]; the marker's -Z
## looks over the water.
const FISHING_SPOTS: Dictionary = {
	"LakeFishingSpot": [Vector3(-27.5, 0, 18.0), 180.0],
	"LakeFishingSpot2": [Vector3(-21.5, 0, 23.2), 90.0],
}
## The village's firewood (GDD §4.2, §6.3): a lean-to shelter against the lumberjack
## house's east wall (it has no window there). FirewoodDepot puts a pile on each
## LumberjackWoodpile<i> marker, on the shelter's deck; the deck is a static collider, so
## the navmesh goes round it.
const WOODPILE_SHELTER_SCENE: String = "res://assets/models/props/woodpile_shelter.glb"
const WOODPILE_POSITION: Vector3 = Vector3(-20.15, 0, -12.3)
## WOODPILE_DECK_HEIGHT in generate_props.py.
const WOODPILE_DECK_HEIGHT: float = 0.32
## Pile marker offsets along the shelter (z); the piles' logs run along it (yaw 90).
const WOODPILE_PILE_Z: Array[float] = [-1.3, 0.0, 1.3]
const PATROL_POINTS: Array[Vector3] = [
	Vector3(-22, 0, 2), Vector3(-6, 0, 3), Vector3(10, 0, 3), Vector3(22, 0, 3),
	Vector3(16, 0, -3), Vector3(0, 0, -3), Vector3(-16, 0, -3),
]
## Rounds around the houses (GDD §4.3), walked by the guards while the Capital Guards are
## in the village: behind and beside each house, off doorways and props. Clockwise from
## the healer's house.
const HOUSE_ROUND_POINTS: Array[Vector3] = [
	Vector3(-34.5, 0, -22), Vector3(-28, 0, -17), Vector3(-19, 0, -17), Vector3(-9, 0, -18),
	Vector3(3, 0, -18), Vector3(12, 0, -18), Vector3(19.5, 0, -12), Vector3(26, 0, 21),
	Vector3(39, 0, 24), Vector3(31, 0, 32), Vector3(14, 0, 15), Vector3(6, 0, 18.5),
	Vector3(-3, 0, 18.5), Vector3(-10, 0, 18.5), Vector3(-16.5, 0, 15),
]
## Fire torches on posts along the street, the plaza and the farm road (no electricity).
const TORCH_POSTS: Array[Vector3] = [
	Vector3(-30, 0, -3.2), Vector3(-16, 0, 3.2), Vector3(0, 0, -3.2), Vector3(16, 0, 3.2),
	Vector3(30, 0, -3.2), Vector3(24.6, 0, 14),
]
const TORCH_POST_SCENE: String = "res://assets/models/props/torch_post.glb"
## Flame base above the post's foot (TORCH_FLAME_HEIGHT in generate_props.py).
const TORCH_FLAME_HEIGHT: float = 2.3
## The tavern's two torch posts beside its front door, in tavern-local coordinates.
const TAVERN_TORCHES: Array[Vector3] = [Vector3(-2, 0, -4.6), Vector3(2, 0, -4.6)]
## TorchRoute points stand this far from their torch, towards the plaza (the guard's
## relighting round, GDD §6.11).
const TORCH_ROUTE_OFFSET: float = 1.2
## Village clutter: [prop name, world position, yaw degrees]. Static colliders on layer 1
## (baked into the navmesh); kept clear of roads, doors, routine spots and the patrol.
const VILLAGE_PROPS: Array = [
	# Tavern: barrels by the side walls.
	["barrel_stack", Vector3(12.0, 0, 9.3), 90.0],
	["barrel", Vector3(12.1, 0, 11.0), 0.0],
	["barrel", Vector3(0.1, 0, 9.0), 0.0],
	["crate", Vector3(0.0, 0, 10.4), 15.0],
	# Fruit stand: goods waiting to be sold.
	["sack_pile", Vector3(-6.2, 0, 12.8), 80.0],
	["crate_stack", Vector3(-6.0, 0, 14.6), 90.0],
	["barrel", Vector3(-13.8, 0, 12.6), 0.0],
	# Between the bakery and the smithy.
	["sack_pile", Vector3(3.8, 0, -8.2), 10.0],
	["crate_stack", Vector3(6.2, 0, -9.8), 90.0],
	["crate", Vector3(6.2, 0, -11.4), -20.0],
	# Lumberjack's yard (the woodpile shelter is placed by _build_woodpile).
	["barrel", Vector3(-20.2, 0, -8.6), 0.0],
	["cart", Vector3(-18.2, 0, -6.4), 200.0],
	# Farm: hay, a trough for the animals and a loaded cart by the road.
	["hay_bale", Vector3(36.6, 0, 29.6), 0.0],
	["hay_bale", Vector3(38.0, 0, 30.0), 20.0],
	["hay_bale", Vector3(37.2, 0, 29.8), 8.0, 0.5],
	["water_trough", Vector3(42.0, 0, 28.4), 90.0],
	["cart", Vector3(34.6, 0, 20.8), 100.0],
	# Guard post.
	["barrel", Vector3(20.6, 0, 6.2), 0.0],
]

var _world: Node3D
var _frame: int = 0
## Base outline of the cave mountain in world x/z (from buildings.json).
var _cave_outline: PackedVector2Array
## `_cave_outline` grown by a margin, per margin.
var _grown_cave_outlines: Dictionary[float, Array] = {}
var _clearing: PackedVector2Array = PackedVector2Array(VILLAGE_CLEARING)
## Lake waterline (local x/z from scenery.json) and the same in world x/z, grown by
## LAKE_TREE_MARGIN.
var _lake: Dictionary
var _lake_keep_out: PackedVector2Array
## buildings.json (door positions for the worn trails).
var _metadata: Dictionary
var _road_noise: FastNoiseLite


func _initialize() -> void:
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_JSON))
	_metadata = metadata
	DirAccess.make_dir_recursive_absolute(WRAPPER_DIR)
	for id: String in metadata:
		_save_wrapper(id, metadata[id])
	_cave_outline = _world_outline(metadata["cave"]["outline"], LAYOUT["cave"])
	var scenery: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCENERY_JSON))
	_lake = scenery["lake"]
	_lake_keep_out = Geometry2D.offset_polygon(
		_world_outline(_lake["outline"], LAKE_PLACEMENT), LAKE_TREE_MARGIN)[0]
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
			_add_door(doors, building, opening, String(entry.get("door_color", "")))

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
## `color`: the building's `door_color` (empty: the door's default).
func _add_door(parent: Node3D, building: Node, opening: Dictionary, color: String) -> void:
	var door: Area3D = _new_node(DOOR_SCRIPT)
	door.name = "InteractiveDoor_" + String(opening["node"]).get_slice("_door_", 1)
	var outward: Vector3 = WALL_OUTWARD[opening["wall"]]
	door.position = _vec3(opening["position"]) + Vector3.UP * float(opening["bottom"])
	door.basis = Basis.looking_at(outward)
	door.set(&"width", float(opening["width"]))
	door.set(&"height", float(opening["top"]) - float(opening["bottom"]))
	if not color.is_empty():
		door.set(&"panel_color", Color.html(color))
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
	_build_lake(world)
	var trees: Array[Vector3] = _build_forest(world, rng)
	_build_undergrowth(world, rng, trees)
	_build_forest_edge(world, rng)
	_build_thicket(world, rng)
	_build_world_boundary(world)
	_build_mountains(world, rng)
	_build_markers(world)
	var clearing: Node3D = _add(world, _new_node(VILLAGE_CLEARING_SCRIPT), "VillageClearing", world)
	clearing.set(&"polygon", _clearing)
	_build_village_props(world)
	_build_woodpile(world)
	_build_torches(world)
	_add(world, _new_node(RAIN_EFFECT_SCRIPT), "RainEffect", world)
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
	# Forest floor everywhere: dark green moss mixed with brown leaf litter.
	_add_plane(ground, "ForestFloor", Vector3.ZERO, GROUND_SIZE, _ground_material(
		Color(0.2, 0.3, 0.13), Color(0.12, 0.2, 0.08), Color(0.32, 0.25, 0.14), 9.0), world)
	# The village meadow on top of it, reaching a little under the first trees.
	var meadow: PackedVector2Array = Geometry2D.offset_polygon(_clearing, MEADOW_MARGIN)[0]
	var grass: MeshInstance3D = _add(ground, MeshInstance3D.new(), "Grass", world)
	grass.mesh = _polygon_mesh(meadow, 0.01, Vector2(GROUND_CENTER.x, GROUND_CENTER.z))
	grass.material_override = _ground_material(
		Color(0.36, 0.5, 0.22), Color(0.26, 0.4, 0.16), Color(0.48, 0.58, 0.28), 14.0)

	_build_roads(world)


## Dirt roads (Stage 51): the street, plaza, farm road and footpath are built from centre
## lines with a noisy width, united with worn door trails and bare patches into one
## outline set (no overlapping meshes), with a soft feathered edge into the grass and
## darker wheel ruts. Visual only: no collider, so the navmesh never sees them.
func _build_roads(world: Node3D) -> void:
	_road_noise = FastNoiseLite.new()
	_road_noise.seed = FOREST_SEED
	_road_noise.frequency = 1.0
	_road_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var roads: Node3D = _add(world, Node3D.new(), "Roads")
	var dirt: StandardMaterial3D = _ground_material(
		Color(0.5, 0.4, 0.28), Color(0.4, 0.31, 0.21), Color(0.6, 0.5, 0.36), 6.0)
	var outlines: Dictionary = {}
	var row: float = 0.0
	for road_name: String in ROAD_LINES:
		var line: Array = ROAD_LINES[road_name]
		outlines[road_name] = _strip_outline(line[0], line[1], line[2], line[3], line[4], row)
		row += 10.0
	outlines["Plaza"] = _blob_outline(PLAZA_CENTER, PLAZA_SIZE, 0.12, row)
	# The source outlines, before they are united (tests read them).
	roads.set_meta(&"outlines", outlines)
	var pieces: Array[PackedVector2Array] = []
	for road_name: String in outlines:
		pieces.append(outlines[road_name])
	pieces.append_array(_door_trails())
	for i: int in BARE_PATCHES.size():
		var patch: Array = BARE_PATCHES[i]
		pieces.append(_blob_outline(patch[0], patch[1], 0.25, 500.0 + 10.0 * i))
	var united: Array[PackedVector2Array] = _union(pieces)
	var patch_count: int = 0
	for polygon: PackedVector2Array in united:
		var piece_name: String = "BarePatch%d" % patch_count
		for road_name: String in ["Street", "FootpathToForest"]:
			if Geometry2D.is_point_in_polygon(_strip_middle(road_name), polygon):
				piece_name = road_name
		if piece_name.begins_with("BarePatch"):
			patch_count += 1
		_add_road_mesh(roads, piece_name, _polygons_mesh([polygon], ROAD_Y), dirt, world)
	_add_road_mesh(roads, "DirtEdge", _feather_mesh(united, ROAD_FEATHER, ROAD_Y),
		_feather_material(dirt), world)

	var rut_material: StandardMaterial3D = _ground_material(
		Color(0.38, 0.29, 0.19), Color(0.3, 0.22, 0.14), Color(0.46, 0.36, 0.25), 6.0)
	var ruts: Array[PackedVector2Array] = []
	for i: int in RUT_LINES.size():
		var rut: Array = RUT_LINES[i]
		ruts.append(_strip_outline(rut[0], rut[1], RUT_WIDTH, 0.06, 1.5, 300.0 + 10.0 * i))
	ruts = _union(ruts)
	_add_road_mesh(roads, "Ruts", _polygons_mesh(ruts, RUT_Y), rut_material, world)
	_add_road_mesh(roads, "RutsEdge", _feather_mesh(ruts, RUT_FEATHER, RUT_Y),
		_feather_material(rut_material), world)


func _add_road_mesh(parent: Node3D, mesh_name: String, mesh: ArrayMesh, material: Material,
		owner_node: Node) -> void:
	var instance: MeshInstance3D = _add(parent, MeshInstance3D.new(), mesh_name, owner_node)
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Middle of a road's centre line, to recognise its piece after the union.
func _strip_middle(road_name: String) -> Vector2:
	var line: Array = ROAD_LINES[road_name]
	return ((line[0] as Vector2) + (line[1] as Vector2)) / 2.0


## Outline of a straight strip from `from` to `to`: vertices every ROAD_STEP on both
## sides; each edge's distance from the centre varies with low-frequency noise (within
## ROAD_WIDTH_VARIATION) plus a fine jitter. `wobble` moves the centre sideways; the
## last `taper` metres at each end narrow into a point (0: blunt ends).
func _strip_outline(from: Vector2, to: Vector2, width: float, wobble: float, taper: float,
		row: float) -> PackedVector2Array:
	var length: float = from.distance_to(to)
	var direction: Vector2 = (to - from) / length
	var side: Vector2 = Vector2(-direction.y, direction.x)
	var count: int = maxi(2, ceili(length / ROAD_STEP))
	var left: PackedVector2Array = PackedVector2Array()
	var right: PackedVector2Array = PackedVector2Array()
	for i: int in count + 1:
		var s: float = length * i / count
		var centre: Vector2 = from + direction * s \
			+ side * wobble * _road_noise.get_noise_2d(s * 0.08, row)
		var half: float = width * 0.5
		if taper > 0.0:
			half *= lerpf(0.15, 1.0, smoothstep(0.0, taper, minf(s, length - s)))
		left.append(centre + side * half * _edge_scale(s, row + 1.0))
		right.append(centre - side * half * _edge_scale(s, row + 2.0))
	right.reverse()
	left.append_array(right)
	return left


## 1 ± ROAD_WIDTH_VARIATION (low-frequency, ~15 m waves) plus a fine ±ROAD_JITTER.
func _edge_scale(s: float, row: float) -> float:
	var low: float = clampf(_road_noise.get_noise_2d(s * 0.06, row * 10.0) * 0.22,
		-ROAD_WIDTH_VARIATION, ROAD_WIDTH_VARIATION)
	return 1.0 + low + _road_noise.get_noise_2d(s * 1.3, row * 10.0 + 5.0) * ROAD_JITTER


## Noisy ellipse of `size` round `centre`: radius ± `variation`, plus a fine jitter.
func _blob_outline(centre: Vector2, size: Vector2, variation: float, row: float) -> PackedVector2Array:
	var perimeter: float = PI * (size.x + size.y) * 0.5
	var count: int = maxi(12, ceili(perimeter / ROAD_STEP))
	var fine_radius: float = perimeter * 1.3 / TAU
	var result: PackedVector2Array = PackedVector2Array()
	for i: int in count:
		var angle: float = TAU * i / count
		var ring: Vector2 = Vector2(cos(angle), sin(angle))
		var scale: float = 1.0 \
			+ _road_noise.get_noise_2d(ring.x * 1.2 + row * 10.0, ring.y * 1.2) * variation * 1.4 \
			+ _road_noise.get_noise_2d(ring.x * fine_radius + row * 10.0 + 5.0, ring.y * fine_radius) * ROAD_JITTER
		result.append(centre + ring * size * 0.5 * scale)
	return result


## A worn trail from each building's front door (its north-wall doorway, else its first
## door) out to the nearest road centre line.
func _door_trails() -> Array[PackedVector2Array]:
	var targets: Array = []
	for road_name: String in ROAD_LINES:
		targets.append(ROAD_LINES[road_name].slice(0, 2))
	var trails: Array[PackedVector2Array] = []
	var row: float = 700.0
	for id: String in LAYOUT:
		if id in TRAIL_SKIP:
			continue
		var doorway: Dictionary = {}
		for opening: Dictionary in _metadata[id]["openings"]:
			if opening["kind"] in ["door", "entrance"] and float(opening["bottom"]) == 0.0:
				if doorway.is_empty() or (opening["wall"] == "north" and doorway["wall"] != "north"):
					doorway = opening
		var basis: Basis = Basis(Vector3.UP, deg_to_rad(LAYOUT[id][1]))
		var door: Vector3 = LAYOUT[id][0] + basis * (_vec3(doorway["position"])
			+ WALL_OUTWARD[doorway["wall"]] * 0.4)
		var start: Vector2 = Vector2(door.x, door.z)
		var nearest: Vector2 = Vector2.INF
		for target: Array in targets:
			var point: Vector2 = Geometry2D.get_closest_point_to_segment(start, target[0], target[1])
			if start.distance_to(point) < start.distance_to(nearest):
				nearest = point
		trails.append(_strip_outline(start, nearest, TRAIL_WIDTH, 0.25, 0.0, row))
		row += 10.0
	return trails


## Union of overlapping polygons (holes filled): the outlines that do not touch stay apart.
func _union(polygons: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for polygon: PackedVector2Array in polygons:
		var current: PackedVector2Array = polygon
		var i: int = 0
		while i < result.size():
			var outers: Array[PackedVector2Array] = _outer_polygons(
				Geometry2D.merge_polygons(current, result[i]))
			if outers.size() == 1:
				current = outers[0]
				result.remove_at(i)
				i = 0
			else:
				i += 1
		result.append(current)
	return result


## Drops the holes of a Clipper result (polygons lying inside another one).
func _outer_polygons(polygons: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var outers: Array[PackedVector2Array] = []
	for polygon: PackedVector2Array in polygons:
		var hole: bool = false
		for other: PackedVector2Array in polygons:
			if other != polygon and Geometry2D.is_point_in_polygon(polygon[0], other):
				hole = true
				break
		if not hole:
			outers.append(polygon)
	return outers


func _inside_any(point: Vector2, polygons: Array[PackedVector2Array]) -> bool:
	for polygon: PackedVector2Array in polygons:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
	return false


## Ring `width` wide round `inner` whose vertex alpha goes 1 (on the inner outline) to 0
## (on the grown one): the dirt fades into the grass instead of ending on a hard line.
func _feather_mesh(inner: Array[PackedVector2Array], width: float, y: float) -> ArrayMesh:
	var outer: Array[PackedVector2Array] = []
	for polygon: PackedVector2Array in inner:
		outer.append_array(_outer_polygons(
			Geometry2D.offset_polygon(polygon, width, Geometry2D.JOIN_ROUND)))
	outer = _union(outer)
	var points: PackedVector2Array = PackedVector2Array()
	var alphas: PackedFloat32Array = PackedFloat32Array()
	for polygon: PackedVector2Array in inner:
		points.append_array(polygon)
		for k: int in polygon.size():
			alphas.append(1.0)
	for polygon: PackedVector2Array in outer:
		points.append_array(polygon)
		for k: int in polygon.size():
			alphas.append(0.0)
	var indices: PackedInt32Array = Geometry2D.triangulate_delaunay(points)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t: int in range(0, indices.size(), 3):
		var ids: Array[int] = [indices[t], indices[t + 1], indices[t + 2]]
		var centroid: Vector2 = (points[ids[0]] + points[ids[1]] + points[ids[2]]) / 3.0
		if not _inside_any(centroid, outer) or _inside_any(centroid, inner):
			continue
		var corners: Array[Vector3] = []
		for id: int in ids:
			corners.append(Vector3(points[id].x, y, points[id].y))
		if Plane(corners[0], corners[1], corners[2]).normal.y < 0.0:
			ids.reverse()
		for id: int in ids:
			st.set_color(Color(1, 1, 1, alphas[id]))
			st.set_normal(Vector3.UP)
			st.set_uv(points[id])
			st.add_vertex(Vector3(points[id].x, y, points[id].y))
	return st.commit()


## `base` with alpha blending driven by the vertex alpha (the feather rings).
func _feather_material(base: StandardMaterial3D) -> StandardMaterial3D:
	var material: StandardMaterial3D = base.duplicate() as StandardMaterial3D
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	return material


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


## Walkable forest all round the village meadow, up to the thicket.
func _build_forest(world: Node3D, rng: RandomNumberGenerator) -> Array[Vector3]:
	var forest: Node3D = _add(world, Node3D.new(), "Forest")
	var picker: Callable = _weighted_picker(TREE_SCENES)
	var area: Rect2 = PLAYABLE_RECT.grow(-THICKET_INSIDE)
	var placed: Array[Vector3] = []
	var grid: Dictionary[Vector2i, Array] = {}
	var attempts: int = 0
	while placed.size() < FOREST_TREE_COUNT and attempts < 60000:
		attempts += 1
		var p: Vector3 = _random_point(rng, area)
		if placed.size() < CAVE_COVER_TREES:  # cover the cave mouth first
			var offset: Vector2 = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * CAVE_COVER_RADIUS
			p = CAVE_CLEARING_CENTER + Vector3(offset.x, 0, offset.y)
		var spacing: float = rng.randf_range(FOREST_SPACING.x, FOREST_SPACING.y)
		if not _is_forest_ground(p, 1.0, 12.0) or _has_neighbour(grid, p, spacing):
			continue
		_grid_insert(grid, p)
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
	var area: Rect2 = PLAYABLE_RECT.grow(-THICKET_INSIDE)
	var grid: Dictionary[Vector2i, Array] = {}
	for tree: Vector3 in trees:
		_grid_insert(grid, tree)
	var count: int = 0
	var attempts: int = 0
	while count < UNDERGROWTH_COUNT and attempts < 30000:
		attempts += 1
		var p: Vector3 = _random_point(rng, area)
		if not _is_forest_ground(p, 0.0, 10.0) or _has_neighbour(grid, p, 1.0):
			continue
		count += 1
		var plant: Node3D = (picker.call(rng.randf()) as PackedScene).instantiate()
		plant.position = p
		_vary_transform(plant, rng, Vector2(0.7, 1.3))
		_add(undergrowth, plant, "Plant%03d" % count, world)


func _random_point(rng: RandomNumberGenerator, area: Rect2) -> Vector3:
	return Vector3(rng.randf_range(area.position.x, area.end.x), 0,
		rng.randf_range(area.position.y, area.end.y))


## Where forest may grow: off the meadow, the lake, the edge band (its trees are the
## ForestEdge slots), the cave area grown by `cave_margin` and the healer's herb garden.
func _is_forest_ground(p: Vector3, cave_margin: float, healer_radius: float) -> bool:
	var flat: Vector2 = Vector2(p.x, p.z)
	if Geometry2D.is_point_in_polygon(flat, _clearing) or Geometry2D.is_point_in_polygon(flat, _lake_keep_out):
		return false
	if p.z > EDGE_BAND_Z.x - 1.0 and p.z < FOREST_SOUTH_Z + 1.0 \
			and p.x > EDGE_BAND_X.x - 2.0 and p.x < EDGE_BAND_X.y + 3.0:
		return false
	if p.distance_to(LAYOUT["healer_house"][0]) < healer_radius:
		return false
	return not _in_cave_area(p, cave_margin)


## Signed distance from `p` to the WorldBoundary wall: negative inside the playable area.
func _wall_distance(p: Vector3) -> float:
	var center: Vector2 = PLAYABLE_RECT.get_center()
	var q: Vector2 = Vector2(absf(p.x - center.x), absf(p.z - center.y)) - PLAYABLE_RECT.size / 2.0
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


func _grid_key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / NEIGHBOUR_CELL), floori(p.z / NEIGHBOUR_CELL))


func _grid_insert(grid: Dictionary[Vector2i, Array], p: Vector3) -> void:
	var key: Vector2i = _grid_key(p)
	if not grid.has(key):
		grid[key] = []
	grid[key].append(p)


## True if a point in `grid` is closer than `spacing` (at most NEIGHBOUR_CELL) to `p`.
func _has_neighbour(grid: Dictionary[Vector2i, Array], p: Vector3, spacing: float) -> bool:
	var key: Vector2i = _grid_key(p)
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			for other: Vector3 in grid.get(key + Vector2i(dx, dz), []):
				if p.distance_to(other) < spacing:
					return true
	return false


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


## Lake model (bank, bed, reeds, collision block), a shader water surface over the
## waterline and an obstacle that keeps the lake off the navmesh.
func _build_lake(world: Node3D) -> void:
	var lake: Node3D = _add(world, Node3D.new(), "Lake")
	lake.position = LAKE_PLACEMENT[0]
	lake.rotation_degrees.y = LAKE_PLACEMENT[1]
	_add(lake, (load(LAKE_SCENE) as PackedScene).instantiate(), "Model", world)
	var outline: PackedVector2Array = PackedVector2Array()
	for point: Array in _lake["outline"]:
		outline.append(Vector2(point[0], point[1]))
	# The surface runs on under the bank (which rises above the water level): no seam.
	var water: MeshInstance3D = _add(lake, MeshInstance3D.new(), "Water", world)
	water.mesh = _polygon_mesh(Geometry2D.offset_polygon(outline, 0.6)[0], float(_lake["water_level"]))
	water.material_override = _water_material()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var obstacle: NavigationObstacle3D = _add(lake, NavigationObstacle3D.new(), "NavigationObstacle", world)
	var vertices: PackedVector3Array = PackedVector3Array()
	for point: Vector2 in outline:
		vertices.append(Vector3(point.x, 0.0, point.y))
	obstacle.vertices = vertices
	obstacle.height = 3.0
	obstacle.avoidance_enabled = false
	obstacle.affect_navigation_mesh = true


func _water_material() -> ShaderMaterial:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = FOREST_SEED
	noise.frequency = 0.05
	var ripples: NoiseTexture2D = NoiseTexture2D.new()
	ripples.width = 256
	ripples.height = 256
	ripples.seamless = true
	ripples.as_normal_map = true
	ripples.bump_strength = 4.0
	ripples.noise = noise
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(LAKE_WATER_SHADER) as Shader
	material.set_shader_parameter(&"ripple_noise", ripples)
	return material


## Dense trees and bushes over the last THICKET_INSIDE metres before the wall, a wall of
## trees beyond it, then the distant forest thinning out to the horizon. Drawn with
## MultiMeshes per chunk (full trees near the camera, canopy blobs farther away);
## trunks inside the wall collide (ThicketTrunks), everything beyond is scenery.
func _build_thicket(world: Node3D, rng: RandomNumberGenerator) -> void:
	# Built as its own scene: tens of thousands of instances would bloat main_world.tscn.
	var thicket: Node3D = Node3D.new()
	thicket.name = "Thicket"
	var trunks: StaticBody3D = _add(thicket, StaticBody3D.new(), "ThicketTrunks", thicket)
	trunks.collision_layer = LAYER_WORLD_STATIC
	var trunk_shape: CylinderShape3D = CylinderShape3D.new()
	trunk_shape.radius = TRUNK_RADIUS
	trunk_shape.height = 6.0

	var variants: Array[String] = []
	variants.append_array(TREE_SCENES.keys())
	variants.append_array(UNDERGROWTH_SCENES.keys())
	var meshes: Array[Mesh] = []
	for path: String in variants:
		meshes.append(_visual_mesh(path))
	var tree_picker: Callable = _weighted_picker(TREE_SCENES)
	var bush_picker: Callable = _weighted_picker(UNDERGROWTH_SCENES)

	var detail: Dictionary[Vector3i, Array] = {}  # (chunk x, chunk z, variant) -> transforms
	var near_blobs: Dictionary[Vector2i, Array] = {}  # stand-ins for the detail trees
	var far_blobs: Dictionary[Vector2i, Array] = {}
	var outer: Rect2 = PLAYABLE_RECT.grow(THICKET_OUTSIDE + DISTANT_REACH)
	var trunk_count: int = 0
	for i: int in ceili(outer.size.x / SCATTER_CELL):
		for j: int in ceili(outer.size.y / SCATTER_CELL):
			var p: Vector3 = Vector3(outer.position.x + (i + rng.randf_range(0.1, 0.9)) * SCATTER_CELL, 0,
				outer.position.y + (j + rng.randf_range(0.1, 0.9)) * SCATTER_CELL)
			var d: float = _wall_distance(p)
			var spacing: float = _thicket_spacing(d)
			if spacing <= 0.0 or rng.randf() > pow(SCATTER_CELL / spacing, 2.0):
				continue
			if d < 0.0 and not _is_forest_ground(p, 1.0, 12.0):
				continue
			var path: String = (tree_picker.call(rng.randf()) as PackedScene).resource_path
			var xform: Transform3D = _random_transform(rng, p, Vector2(0.85, 1.25))
			var chunk: Vector2i = Vector2i(floori(p.x / CHUNK_SIZE), floori(p.z / CHUNK_SIZE))
			var mesh: Mesh = meshes[variants.find(path)]
			var blob: Array = [xform * _blob_transform(mesh.get_aabb()),
				(CANOPY_COLORS[path] as Color) * rng.randf_range(0.8, 1.1)]
			if d >= THICKET_OUTSIDE:
				_append(far_blobs, chunk, blob)
				continue
			_append(detail, Vector3i(chunk.x, chunk.y, variants.find(path)), xform)
			_append(near_blobs, chunk, blob)
			if d < 0.0:
				trunk_count += 1
				var trunk: CollisionShape3D = _add(trunks, CollisionShape3D.new(), "Trunk%d" % trunk_count, thicket)
				trunk.shape = trunk_shape
				trunk.position = p + Vector3.UP * trunk_shape.height / 2.0
			if rng.randf() < THICKET_BUSH_CHANCE:  # a bush or fern beside many thicket trees
				var bush_path: String = (bush_picker.call(rng.randf()) as PackedScene).resource_path
				var offset: Vector3 = Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
				_append(detail, Vector3i(chunk.x, chunk.y, variants.find(bush_path)),
					_random_transform(rng, p + offset, Vector2(0.9, 1.5)))

	var blob_mesh: SphereMesh = SphereMesh.new()
	blob_mesh.radial_segments = 8
	blob_mesh.rings = 4
	var blob_material: StandardMaterial3D = StandardMaterial3D.new()
	blob_material.vertex_color_use_as_albedo = true
	blob_material.roughness = 1.0
	blob_mesh.material = blob_material
	for key: Vector3i in detail:
		var mmi: ScatterMultiMesh = _multimesh(thicket, "Detail_%d_%d_%d" % [key.x, key.y, key.z],
			variants[key.z], detail[key], thicket)
		mmi.visibility_range_end = DETAIL_RANGE
		mmi.visibility_range_end_margin = DETAIL_RANGE_MARGIN
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for key: Vector2i in near_blobs:
		var mmi: ScatterMultiMesh = _multimesh(thicket, "Canopy_%d_%d" % [key.x, key.y],
			blob_mesh, near_blobs[key], thicket)
		mmi.visibility_range_begin = DETAIL_RANGE
		mmi.visibility_range_begin_margin = DETAIL_RANGE_MARGIN
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var distant: Node3D = _add(thicket, Node3D.new(), "DistantForest", thicket)
	for key: Vector2i in far_blobs:
		_multimesh(distant, "Canopy_%d_%d" % [key.x, key.y], blob_mesh, far_blobs[key], thicket)
	var packed: PackedScene = PackedScene.new()
	var err: Error = packed.pack(thicket)
	assert(err == OK, "pack failed")
	_check(ResourceSaver.save(packed, THICKET_PATH, ResourceSaver.FLAG_COMPRESS), THICKET_PATH)
	thicket.free()
	var saved: PackedScene = ResourceLoader.load(THICKET_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
	_add(world, saved.instantiate(), "Thicket", world)


## Trunk spacing at signed distance `d` from the wall; 0 where the thicket does not grow.
func _thicket_spacing(d: float) -> float:
	if d < -THICKET_INSIDE or d > THICKET_OUTSIDE + DISTANT_REACH:
		return 0.0
	if d < 0.0:
		return lerpf(THICKET_SPACING.x, THICKET_SPACING.y, (d + THICKET_INSIDE) / THICKET_INSIDE)
	if d < THICKET_OUTSIDE:
		return THICKET_OUTSIDE_SPACING
	return lerpf(DISTANT_SPACING.x, DISTANT_SPACING.y, (d - THICKET_OUTSIDE) / DISTANT_REACH)


## The first MeshInstance3D of a model (its `_col` body has no mesh after import).
func _visual_mesh(path: String) -> Mesh:
	var instance: Node = (load(path) as PackedScene).instantiate()
	var mesh: Mesh = (instance.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	instance.free()
	return mesh


## Unit sphere scaled into the tree's bounding box (slightly narrower): its canopy mass.
func _blob_transform(aabb: AABB) -> Transform3D:
	var half: Vector3 = aabb.size / 2.0 * Vector3(0.85, 1.0, 0.85)
	return Transform3D(Basis.from_scale(half), aabb.get_center())


## Same variation as `_vary_transform`, as a Transform3D at `p`.
func _random_transform(rng: RandomNumberGenerator, p: Vector3, size_range: Vector2) -> Transform3D:
	var yaw: float = rng.randf_range(0, TAU)
	var s: float = rng.randf_range(size_range.x, size_range.y)
	var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s))
	return Transform3D(basis, p)


func _append(groups: Dictionary, key: Variant, value: Variant) -> void:
	if not groups.has(key):
		groups[key] = []
	groups[key].append(value)


## `source` is a model path or a Mesh; `items` are Transform3D, or [Transform3D, Color]
## pairs for per-instance colours (canopy blobs, which cast no shadow).
func _multimesh(parent: Node3D, mmi_name: String, source: Variant, items: Array, owner_node: Node) -> ScatterMultiMesh:
	var mmi: ScatterMultiMesh = _add(parent, ScatterMultiMesh.new(), mmi_name, owner_node)
	if source is String:
		mmi.source_scene = source
	else:
		mmi.mesh = source
	var colored: bool = items[0] is Array
	mmi.use_colors = colored
	var buffer: PackedFloat32Array = PackedFloat32Array()
	for item: Variant in items:
		if colored:
			buffer.append_array(ScatterMultiMesh.instance_floats(item[0], item[1]))
		else:
			buffer.append_array(ScatterMultiMesh.instance_floats(item))
	mmi.buffer = buffer
	if colored:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Invisible wall round PLAYABLE_RECT, inside the thicket: nobody walks off the map.
func _build_world_boundary(world: Node3D) -> void:
	var body: StaticBody3D = _add(world, StaticBody3D.new(), "WorldBoundary")
	body.collision_layer = LAYER_WORLD_STATIC
	var r: Rect2 = PLAYABLE_RECT
	var t: float = 2.0
	var y: float = BOUNDARY_HEIGHT / 2.0
	var sides: Dictionary = {
		"North": [Vector3(r.get_center().x, y, r.position.y - t / 2.0), Vector3(r.size.x + 2.0 * t, BOUNDARY_HEIGHT, t)],
		"South": [Vector3(r.get_center().x, y, r.end.y + t / 2.0), Vector3(r.size.x + 2.0 * t, BOUNDARY_HEIGHT, t)],
		"West": [Vector3(r.position.x - t / 2.0, y, r.get_center().y), Vector3(t, BOUNDARY_HEIGHT, r.size.y)],
		"East": [Vector3(r.end.x + t / 2.0, y, r.get_center().y), Vector3(t, BOUNDARY_HEIGHT, r.size.y)],
	}
	for side: String in sides:
		var shape: CollisionShape3D = _add(body, CollisionShape3D.new(), side, world)
		var box: BoxShape3D = BoxShape3D.new()
		box.size = sides[side][1]
		shape.shape = box
		shape.position = sides[side][0]


## Forested mountains in a ring far beyond the wall, their long side towards the village.
func _build_mountains(world: Node3D, rng: RandomNumberGenerator) -> void:
	var mountains: Node3D = _add(world, Node3D.new(), "DistantMountains")
	for i: int in MOUNTAIN_COUNT:
		var angle: float = TAU * (i + rng.randf_range(-0.2, 0.2)) / MOUNTAIN_COUNT
		var mountain: Node3D = (load(MOUNTAIN_SCENES[i % MOUNTAIN_SCENES.size()]) as PackedScene).instantiate()
		mountain.position = MOUNTAIN_RING_CENTER + Vector3(sin(angle), 0, cos(angle)) \
			* rng.randf_range(MOUNTAIN_RING_RADIUS.x, MOUNTAIN_RING_RADIUS.y)
		mountain.rotation.y = angle + rng.randf_range(-0.3, 0.3)
		var s: float = rng.randf_range(0.85, 1.3)
		mountain.scale = Vector3(s, s * rng.randf_range(0.85, 1.2), s)
		_add(mountains, mountain, "Mountain%02d" % i, world)


func _build_markers(world: Node3D) -> void:
	var markers: Node3D = _add(world, Node3D.new(), "RouteMarkers")
	for marker_name: String in WORLD_MARKERS:
		var marker: Marker3D = _add(markers, Marker3D.new(), marker_name, world)
		marker.position = WORLD_MARKERS[marker_name]
	for marker_name: String in FISHING_SPOTS:
		var spot: Marker3D = _add(markers, Marker3D.new(), marker_name, world)
		spot.position = FISHING_SPOTS[marker_name][0]
		spot.rotation_degrees.y = FISHING_SPOTS[marker_name][1]
	var route: Node3D = _add(markers, Node3D.new(), "VillagePatrolRoute", world)
	for i: int in PATROL_POINTS.size():
		var point: Marker3D = _add(route, Marker3D.new(), "PatrolPoint%d" % i, world)
		point.position = PATROL_POINTS[i]
	var rounds: Node3D = _add(markers, Node3D.new(), "HouseRoundsRoute", world)
	for i: int in HOUSE_ROUND_POINTS.size():
		var point: Marker3D = _add(rounds, Marker3D.new(), "HousePoint%d" % i, world)
		point.position = HOUSE_ROUND_POINTS[i]


func _build_village_props(world: Node3D) -> void:
	var props: Node3D = _add(world, Node3D.new(), "VillageProps")
	var counts: Dictionary[String, int] = {}
	for entry: Array in VILLAGE_PROPS:
		var prop_name: String = entry[0]
		var instance: Node3D = (load("res://assets/models/props/%s.glb" % prop_name) as PackedScene).instantiate()
		instance.position = entry[1]
		if entry.size() > 3:  # stacked on another prop
			instance.position.y += float(entry[3])
		instance.rotation_degrees.y = entry[2]
		counts[prop_name] = counts.get(prop_name, 0) + 1
		_add(props, instance, "%s_%d" % [prop_name.to_pascal_case(), counts[prop_name]], world)


func _build_woodpile(world: Node3D) -> void:
	var woodpile: Node3D = _add(world, Node3D.new(), "LumberjackWoodpile")
	woodpile.position = WOODPILE_POSITION
	_add(woodpile, (load(WOODPILE_SHELTER_SCENE) as PackedScene).instantiate(), "Shelter", world)
	for i: int in WOODPILE_PILE_Z.size():
		var marker: Marker3D = _add(woodpile, Marker3D.new(), "LumberjackWoodpile%d" % i, world)
		marker.position = Vector3(0.0, WOODPILE_DECK_HEIGHT, WOODPILE_PILE_Z[i])
		marker.rotation_degrees.y = 90.0


## Torch posts (static, layer 1) with a Torch flame on top: along the streets and by the
## tavern's door.
func _build_torches(world: Node3D) -> void:
	var torches: Node3D = _add(world, Node3D.new(), "StreetTorches")
	var points: Array[Vector3] = TORCH_POSTS.duplicate()
	var tavern: Array = LAYOUT["tavern"]
	for local: Vector3 in TAVERN_TORCHES:
		points.append(tavern[0] + local.rotated(Vector3.UP, deg_to_rad(tavern[1])))
	for i: int in points.size():
		var post: Node3D = (load(TORCH_POST_SCENE) as PackedScene).instantiate()
		post.position = points[i]
		_add(torches, post, "TorchPost%d" % i, world)
		var torch: Node3D = _add(post, _new_node(TORCH_SCRIPT), "Torch", world)
		torch.position = Vector3.UP * TORCH_FLAME_HEIGHT
	# The guard's relighting round: one point beside each torch, west to east.
	points.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	var route: Node3D = _add(world.get_node(^"RouteMarkers"), Node3D.new(), "TorchRoute", world)
	var plaza: Vector3 = WORLD_MARKERS["PlazaMarker"]
	for i: int in points.size():
		var point: Marker3D = _add(route, Marker3D.new(), "TorchPoint%d" % i, world)
		var toward: Vector3 = (plaza - points[i]) * Vector3(1, 0, 1)
		point.position = points[i] + toward.normalized() * TORCH_ROUTE_OFFSET


## The guard post's oil lantern is part of its model: its light sits just outside the
## lantern box, which would otherwise shadow it.
func _add_building_lights() -> void:
	var lights: Node3D = _add(_world, Node3D.new(), "BuildingLights")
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
	# NPCs never walk into the thicket: bake up to its inner edge only.
	var area: Rect2 = PLAYABLE_RECT.grow(-THICKET_INSIDE)
	navmesh.filter_baking_aabb = AABB(Vector3(area.position.x, -1.0, area.position.y),
		Vector3(area.size.x, 6.0, area.size.y))
	return navmesh


func _bake_navigation() -> void:
	# Roofs must not become walkable islands: take them out of the parse. The cave's
	# "roof" is its mountain and the tent's is its canvas, down to the ground: they stay in,
	# so NPCs walk round them.
	var excluded: Array[StaticBody3D] = []
	for body: Node in _world.find_children("*_roof_col", "StaticBody3D", true, false):
		if body.name not in [&"cave_roof_col", &"fisher_tent_roof_col"]:
			excluded.append(body)
	# The lake's block would also become an island on top of the water; its
	# NavigationObstacle3D cuts the lake out of the navmesh instead.
	excluded.append_array(_world.find_children("lake_col", "StaticBody3D", true, false))
	for body: StaticBody3D in excluded:
		body.collision_layer = 0
	var region: NavigationRegion3D = _world.get_node(^"Navigation")
	var navmesh: NavigationMesh = region.navigation_mesh
	var source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	var started: int = Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, _world)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	print("navmesh baked: %d polygons in %d ms" % [navmesh.get_polygon_count(), Time.get_ticks_msec() - started])
	for body: StaticBody3D in excluded:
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


## Flat mesh at height `y` over a polygon given in x/z (minus `origin`), facing up.
func _polygon_mesh(polygon: PackedVector2Array, y: float, origin: Vector2 = Vector2.ZERO) -> ArrayMesh:
	return _polygons_mesh([polygon], y, origin)


## One flat, upward mesh over several polygons given in x/z (minus `origin`).
func _polygons_mesh(polygons: Array[PackedVector2Array], y: float,
		origin: Vector2 = Vector2.ZERO) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for polygon: PackedVector2Array in polygons:
		var indices: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
		for t: int in range(0, indices.size(), 3):
			var corners: Array[Vector3] = []
			for k: int in 3:
				var point: Vector2 = polygon[indices[t + k]] - origin
				corners.append(Vector3(point.x, y, point.y))
			if Plane(corners[0], corners[1], corners[2]).normal.y < 0.0:
				corners.reverse()
			for corner: Vector3 in corners:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(corner.x, corner.z))
				st.add_vertex(corner)
	st.generate_tangents()
	return st.commit()


func _vec3(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _check(err: Error, path: String) -> void:
	if err != OK:
		printerr("failed to save %s: %s" % [path, error_string(err)])
	else:
		print("saved ", path)
