## Stage 1: generated .glb models import with the node hierarchy the game relies on.
extends "res://tests/test_case.gd"

const BUILDINGS_JSON: String = "res://assets/models/buildings/buildings.json"
const BUILDINGS: Array[String] = [
	"cave", "lumberjack_house", "bakery", "fruit_stand",
	"guard_post", "smithy", "healer_house", "farm", "tavern", "fisher_tent",
]
const MESH_SUFFIXES: Array[String] = ["_roof", "_walls_ns", "_walls_ew", "_floor_interior"]
const BODY_SUFFIXES: Array[String] = ["_col", "_roof_col"]
const STATIC_PROPS: Array[String] = [
	"anvil", "bed", "firewood_full", "firewood_medium", "firewood_low", "tree", "tree_stump",
	"tree_broadleaf", "tree_ipe", "tree_ipe_pink", "tree_araucaria", "tree_embauba", "tree_palm",
	"barrel", "barrel_stack", "crate", "crate_stack", "hay_bale", "water_trough", "cart",
	"sack_pile", "torch_post", "woodpile_shelter",
]
const STEALABLE_PROPS: Array[String] = [
	"axe", "bread", "fruit_crate", "scale", "lantern",
	"smith_hammer", "herb_basket", "egg_basket", "cachaca_jug", "errand_basket", "fishing_rod", "stone",
]
## Undergrowth: visual only, no collision (like stealables, but never picked up).
const DECOR_PROPS: Array[String] = [
	"bush_a", "bush_b", "fern", "plant_taioba", "plant_banana", "grass_tuft", "fish_bucket",
	"door_panel",
]
## Stage 48: the door panel model (InteractiveDoor collides with its own box).
const DOOR_PANEL_TRIANGLE_BUDGET: int = 1500
## Wall thickness of the houses (`shell` default) and how far window shutters may stand proud.
const WALL_THICKNESS: float = 0.2
const SHUTTER_PROUD: Vector2 = Vector2(0.01, 0.06)
## Stage 45: forest plants are drawn thousands of times in the thicket MultiMeshes, so their
## imported triangle counts stay bounded.
const FOREST_TREES: Array[String] = [
	"tree_broadleaf", "tree_ipe", "tree_ipe_pink", "tree_araucaria", "tree_embauba", "tree_palm",
]
const UNDERGROWTH: Array[String] = [
	"bush_a", "bush_b", "fern", "plant_taioba", "plant_banana", "grass_tuft",
]
## Stage 47: the eight houses (not the cave nor the tent) after the structure and roof pass.
const HOUSES: Array[String] = [
	"lumberjack_house", "bakery", "fruit_stand", "guard_post", "smithy", "healer_house", "farm", "tavern",
]
## Stage 49 detailed furniture added up to ~4k (the tavern's bar, shelves of bottles, tables and stools).
## Stage 50 exterior details (flower boxes, signs, lanterns) took the tavern to ~19k.
const HOUSE_TRIANGLE_BUDGET: int = 20000
## Stage 46 trimesh colliders had up to 1392 triangles; proxies keep them below that. Stage 49:
## furniture collides as the plain shapes it replaced (max 768), never as its detailed mesh.
const HOUSE_COLLISION_BUDGET: int = 800
## The roof prism (8) plus a chimney or awning box (12).
const ROOF_COLLISION_BUDGET: int = 20
const TREE_TRIANGLE_BUDGET: int = 3000
const UNDERGROWTH_TRIANGLE_BUDGET: int = 1000
## Stage 52: the redrawn village props stay within a triangle budget each and keep the
## Stage 18 colliders: [collision triangles, collider AABB (Godot space)].
const VILLAGE_PROP_TRIANGLE_BUDGET: int = 3000
const CART_TRIANGLE_BUDGET: int = 5000
const VILLAGE_PROP_COLLIDERS: Dictionary = {
	"barrel": [28, AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 0.9, 0.6))],
	"barrel_stack": [12, AABB(Vector3(-0.65, 0.0, -0.31), Vector3(1.3, 1.5, 0.62))],
	"crate": [12, AABB(Vector3(-0.38, 0.0, -0.38), Vector3(0.76, 0.7, 0.76))],
	"crate_stack": [12, AABB(Vector3(-0.75, 0.0, -0.4), Vector3(1.5, 1.3, 0.8))],
	"hay_bale": [12, AABB(Vector3(-0.5, 0.0, -0.25), Vector3(1.0, 0.5, 0.5))],
	"water_trough": [12, AABB(Vector3(-0.9, 0.0, -0.3), Vector3(1.8, 0.55, 0.6))],
	"cart": [12, AABB(Vector3(-0.75, 0.0, -1.1), Vector3(1.5, 1.0, 2.0))],
	"sack_pile": [12, AABB(Vector3(-0.6, 0.0, -0.375), Vector3(1.2, 0.7, 0.75))],
	"torch_post": [28, AABB(Vector3(-0.12, 0.0, -0.12), Vector3(0.24, 2.3, 0.24))],
	"woodpile_shelter": [60, AABB(Vector3(-0.8, 0.0, -2.1), Vector3(1.6, 2.5, 4.2))],
}
## Stage 53: the cave and the tent are drawn in detail but collide exactly as before (their
## pre-Stage 53 shapes, plus the tent's fish-drying line): [triangles, collider AABB (Godot space)] per collision body.
const CAVE_TRIANGLE_BUDGET: int = 30000
const TENT_TRIANGLE_BUDGET: int = 8000
const CAMP_COLLIDERS: Dictionary = {
	"cave_col": [1340, AABB(Vector3(-6.2, -0.336722, -6.3), Vector3(12.4, 4.587731, 11.5))],
	"cave_roof_col": [3567, AABB(Vector3(-24.33072, -1.355387, -9.509642), Vector3(46.53388, 21.62031, 32.66705))],
	"fisher_tent_col": [884, AABB(Vector3(-2.31, -0.06, -3.728227), Vector3(4.33165, 2.16, 6.235552))],
	"fisher_tent_roof_col": [10, AABB(Vector3(-1.3, 0.06, -1.6), Vector3(2.6, 1.94, 3.2))],
}
## Landscape models (Stage 12): only the lake collides.
const SCENERY: Array[String] = ["lake", "mountain_a", "mountain_b", "mountain_c"]
const SCENERY_JSON: String = "res://assets/models/scenery/scenery.json"
## Rigged, animated characters (Stage 14+), described by characters.json.
const CHARACTERS: Array[String] = [
	"villager_male", "villager_male_stout", "villager_female", "villager_female_stout", "saci",
]
## Body height (feet to top of the head, metres) per character.
const CHARACTER_HEIGHTS: Dictionary = {
	"villager_male": Vector2(1.5, 1.85), "villager_male_stout": Vector2(1.5, 1.85),
	"villager_female": Vector2(1.5, 1.85), "villager_female_stout": Vector2(1.5, 1.85),
	"saci": Vector2(1.0, 1.2),
}
## Vertex budget: imported vertices (after normal and UV splits) of a body mesh and of any
## one accessory. Stage 16 kept bodies at 1400; Stage 39 raised the definition (smoother
## shapes, blended joints, textured cloth).
const BODY_VERTEX_BUDGET: int = 5500
const ACCESSORY_VERTEX_BUDGET: int = 900
## Cartoon proportions: the head is at least this share of the body height (~3.5 heads).
const MIN_HEAD_SHARE: float = 0.25
const CHARACTERS_JSON: String = "res://assets/models/characters/characters.json"


func test_buildings_have_required_nodes() -> void:
	for building: String in BUILDINGS:
		var root: Node = _instantiate("res://assets/models/buildings/%s.glb" % building)
		if root == null:
			continue
		for suffix: String in MESH_SUFFIXES:
			check(root.find_child(building + suffix, true, false) is MeshInstance3D,
				"%s: missing MeshInstance3D %s%s" % [building, building, suffix])
		for suffix: String in BODY_SUFFIXES:
			check(root.find_child(building + suffix, true, false) is StaticBody3D,
				"%s: missing StaticBody3D %s%s" % [building, building, suffix])
		root.free()


func test_buildings_metadata_matches_models() -> void:
	var metadata: Dictionary = _load_metadata()
	check_eq(metadata.size(), BUILDINGS.size(), "buildings.json entry count")
	for building: String in metadata:
		var entry: Dictionary = metadata[building]
		var root: Node = _instantiate(entry["scene"])
		if root == null:
			continue
		var node_names: Array = entry["spots"].duplicate()
		for opening: Dictionary in entry["openings"]:
			node_names.append(opening["node"])
		check(not entry["openings"].is_empty(), "%s: has no openings" % building)
		for node_name: String in node_names:
			check(root.find_child(node_name, true, false) is Node3D,
				"%s: missing marker %s" % [building, node_name])
		root.free()


func test_props_import() -> void:
	for prop: String in STATIC_PROPS + STEALABLE_PROPS + DECOR_PROPS:
		var root: Node = _instantiate("res://assets/models/props/%s.glb" % prop)
		if root == null:
			continue
		check(root.find_child(prop, true, false) is MeshInstance3D,
			"%s: missing MeshInstance3D %s" % [prop, prop])
		var body: Node = root.find_child(prop + "_col", true, false)
		if prop in STATIC_PROPS:
			check(body is StaticBody3D, "%s: missing StaticBody3D %s_col" % [prop, prop])
		else:
			check(body == null, "%s: stealable/decor prop must not have static collision" % prop)
		root.free()


func test_materials_are_textured() -> void:
	var models: Array[String] = [
		"res://assets/models/buildings/bakery.glb", "res://assets/models/buildings/cave.glb",
		"res://assets/models/props/tree_broadleaf.glb", "res://assets/models/props/bush_a.glb",
		"res://assets/models/props/fern.glb", "res://assets/models/props/plant_taioba.glb",
	]
	for path: String in models:
		var root: Node = _instantiate(path)
		if root == null:
			continue
		for mesh_instance: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (mesh_instance as MeshInstance3D).mesh
			for surface: int in mesh.get_surface_count():
				var material: BaseMaterial3D = mesh.surface_get_material(surface) as BaseMaterial3D
				check(material != null and material.albedo_texture != null,
					"%s: %s surface %d has an albedo texture" % [path, mesh_instance.name, surface])
		root.free()


## Stage 11: walls have relief (normal maps) and the buildings do not all share one look.
func test_building_walls_have_identity() -> void:
	var wall_materials: Dictionary[String, bool] = {}
	for building: String in BUILDINGS:
		var root: Node = _instantiate("res://assets/models/buildings/%s.glb" % building)
		if root == null:
			continue
		var walls: MeshInstance3D = root.find_child(building + "_walls_ns", true, false) as MeshInstance3D
		check(walls != null, "%s: has north/south walls" % building)
		if walls != null:
			for surface: int in walls.mesh.get_surface_count():
				var material: BaseMaterial3D = walls.mesh.surface_get_material(surface) as BaseMaterial3D
				if material == null:
					continue
				check(material.normal_enabled and material.normal_texture != null,
					"%s: wall material %s has a normal map" % [building, material.resource_name])
				var mat_name: String = material.resource_name
				if (mat_name.begins_with("plaster_") or mat_name.begins_with("wall_")) \
						and mat_name != "wall_base":
					wall_materials[mat_name] = true
		root.free()
	check(wall_materials.size() >= 5,
		"buildings use varied wall materials (got %s)" % [wall_materials.keys()])


## The cave is a mountain much larger than the hideout chamber inside it (its "roof").
func test_cave_is_a_mountain() -> void:
	var root: Node = _instantiate("res://assets/models/buildings/cave.glb")
	if root == null:
		return
	var mountain: MeshInstance3D = root.find_child("cave_roof", true, false) as MeshInstance3D
	var chamber: MeshInstance3D = root.find_child("cave_walls_ns", true, false) as MeshInstance3D
	var size: Vector3 = mountain.get_aabb().size
	check(size.x >= 30.0 and size.z >= 20.0 and size.y >= 15.0,
		"cave mountain is large (got %s)" % size)
	check(size.x >= 3.0 * chamber.get_aabb().size.x, "mountain dwarfs the chamber")
	var entry: Dictionary = _load_metadata().get("cave", {})
	check(entry.get("outline", []).size() >= 16, "cave metadata lists the mountain outline")
	root.free()


func test_scenery_models() -> void:
	for mountain: String in SCENERY.slice(1):
		var root: Node = _instantiate("res://assets/models/scenery/%s.glb" % mountain)
		if root == null:
			continue
		var mesh: MeshInstance3D = root.find_child(mountain, true, false) as MeshInstance3D
		check(mesh != null, "%s: missing MeshInstance3D" % mountain)
		if mesh != null:
			var size: Vector3 = mesh.get_aabb().size
			check(size.x >= 80.0 and size.y >= 30.0, "%s is a large mountain (got %s)" % [mountain, size])
		check(root.find_children("*", "StaticBody3D", true, false).is_empty(),
			"%s is out of reach: no collision" % mountain)
		root.free()
	var lake: Node = _instantiate("res://assets/models/scenery/lake.glb")
	if lake == null:
		return
	check(lake.find_child("lake_shore", true, false) is MeshInstance3D, "lake has its shore mesh")
	var body: StaticBody3D = lake.find_child("lake_col", true, false) as StaticBody3D
	check(body != null, "lake has the lake_col block")
	if body != null:
		var shape: Shape3D = (body.get_child(0) as CollisionShape3D).shape
		check(shape.get_debug_mesh().get_aabb().size.y >= 2.0, "lake block is taller than a jump")
	var bank: StaticBody3D = lake.find_child("lake_bank_col", true, false) as StaticBody3D
	check(bank != null, "lake has the lake_bank_col bank surface")
	if bank != null:
		var top: float = (bank.get_child(0) as CollisionShape3D).shape.get_debug_mesh().get_aabb().end.y
		var water_level: float = float(JSON.parse_string(FileAccess.get_file_as_string(SCENERY_JSON))["lake"]["water_level"])
		check(top > water_level, "the bank collides above the water level (top %.2f)" % top)
	lake.free()
	var scenery: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCENERY_JSON))
	check(scenery is Dictionary and scenery["lake"]["outline"].size() >= 16,
		"scenery.json lists the lake outline")
	check(scenery is Dictionary and float(scenery["lake"]["water_level"]) > 0.0,
		"scenery.json gives the water level")


func test_character_models() -> void:
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHARACTERS_JSON))
	check_eq(metadata.keys().size(), CHARACTERS.size(), "characters.json entry count")
	for character: String in CHARACTERS:
		var info: Dictionary = metadata.get(character, {})
		check(not info.is_empty(), "%s in characters.json" % character)
		var root: Node = _instantiate("res://assets/models/characters/%s.glb" % character)
		if root == null or info.is_empty():
			continue
		var skeletons: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
		check_eq(skeletons.size(), 1, "%s has one skeleton" % character)
		if skeletons.size() == 1:
			var skeleton: Skeleton3D = skeletons[0]
			for bone: String in info["bones"]:
				check(skeleton.find_bone(bone) >= 0, "%s: bone %s" % [character, bone])
		var player: AnimationPlayer = CharacterAnimator.find_player(root)
		check(player != null, "%s has an AnimationPlayer" % character)
		if player != null:
			check(player.has_animation(&"RESET"), "%s: RESET pose (import_rest_as_RESET)" % character)
			for clip: String in info["clips"]:
				check(player.has_animation(clip), "%s: clip %s" % [character, clip])
				if player.has_animation(clip):
					check(player.get_animation(clip).length > 0.2, "%s: clip %s has frames" % [character, clip])
		var slots: Dictionary = {}
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			check((node as MeshInstance3D).skin != null, "%s: %s is skinned" % [character, node.name])
			for surface: int in mesh.get_surface_count():
				slots[mesh.surface_get_material(surface).resource_name] = true
		for slot: String in info["slots"]:
			check(slots.has(slot), "%s: material slot %s" % [character, slot])
		for accessory: String in info["accessories"]:
			check(root.find_child(accessory, true, false) is MeshInstance3D,
				"%s: accessory %s" % [character, accessory])
		var height: float = info["height"]
		var limits: Vector2 = CHARACTER_HEIGHTS[character]
		check(height > limits.x and height < limits.y, "%s: height %.2f m" % [character, height])
		root.free()


## Stage 45: forest trees and undergrowth stay within their triangle budgets.
func test_forest_plant_budget() -> void:
	for prop: String in FOREST_TREES + UNDERGROWTH:
		var root: Node = _instantiate("res://assets/models/props/%s.glb" % prop)
		if root == null:
			continue
		var mesh: Mesh = (root.find_child(prop, true, false) as MeshInstance3D).mesh
		var triangles: int = 0
		for surface: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			triangles += (indices.size() if not indices.is_empty() \
				else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		var budget: int = TREE_TRIANGLE_BUDGET if prop in FOREST_TREES else UNDERGROWTH_TRIANGLE_BUDGET
		check(triangles <= budget, "%s: %d triangles (budget %d)" % [prop, triangles, budget])
		root.free()


## Stage 52: redrawn village props: bounded triangles, Stage 18 colliders untouched.
func test_village_prop_budget_and_colliders() -> void:
	for prop: String in VILLAGE_PROP_COLLIDERS:
		var root: Node = _instantiate("res://assets/models/props/%s.glb" % prop)
		if root == null:
			continue
		var triangles: int = _triangle_count((root.find_child(prop, true, false) as MeshInstance3D).mesh)
		var budget: int = CART_TRIANGLE_BUDGET if prop == "cart" else VILLAGE_PROP_TRIANGLE_BUDGET
		check(triangles <= budget, "%s: %d triangles (budget %d)" % [prop, triangles, budget])
		var expected: Array = VILLAGE_PROP_COLLIDERS[prop]
		check_eq(_collision_triangles(root, prop + "_col"), expected[0], "%s: collider triangles" % prop)
		var faces: PackedVector3Array = PackedVector3Array()
		for node: Node in root.find_child(prop + "_col", true, false).find_children("*", "CollisionShape3D", true, false):
			faces.append_array(((node as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces())
		var box: AABB = AABB(faces[0], Vector3.ZERO)
		for face: Vector3 in faces:
			box = box.expand(face)
		var want: AABB = expected[1]
		check(box.position.is_equal_approx(want.position) and box.size.is_equal_approx(want.size),
			"%s: collider unchanged (%s)" % [prop, box])
		root.free()


## Stage 53: the redrawn cave and tent stay within their triangle budgets and keep their
## colliders (so the navmesh round and inside them is unchanged).
func test_cave_and_tent_detail() -> void:
	for building: String in ["cave", "fisher_tent"]:
		var root: Node = _instantiate("res://assets/models/buildings/%s.glb" % building)
		if root == null:
			continue
		var triangles: int = 0
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			triangles += _triangle_count((node as MeshInstance3D).mesh)
		var budget: int = CAVE_TRIANGLE_BUDGET if building == "cave" else TENT_TRIANGLE_BUDGET
		check(triangles <= budget, "%s: %d triangles (budget %d)" % [building, triangles, budget])
		for body: String in [building + "_col", building + "_roof_col"]:
			var expected: Array = CAMP_COLLIDERS[body]
			check_eq(_collision_triangles(root, body), expected[0], "%s: collider triangles" % body)
			var faces: PackedVector3Array = PackedVector3Array()
			for node: Node in root.find_child(body, true, false).find_children("*", "CollisionShape3D", true, false):
				faces.append_array(((node as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces())
			var box: AABB = AABB(faces[0], Vector3.ZERO)
			for face: Vector3 in faces:
				box = box.expand(face)
			var want: AABB = expected[1]
			check(box.position.is_equal_approx(want.position) and box.size.is_equal_approx(want.size),
				"%s: collider unchanged (%s)" % [body, box])
		root.free()


## Stage 47: detailed houses stay within a triangle budget, and their collision stays simple:
## walls collide through proxy boxes and gable roofs through the plain prism.
func test_building_detail_budget() -> void:
	for building: String in HOUSES:
		var root: Node = _instantiate("res://assets/models/buildings/%s.glb" % building)
		if root == null:
			continue
		var triangles: int = 0
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			triangles += _triangle_count((node as MeshInstance3D).mesh)
		check(triangles <= HOUSE_TRIANGLE_BUDGET,
			"%s: %d triangles (budget %d)" % [building, triangles, HOUSE_TRIANGLE_BUDGET])
		var col: int = _collision_triangles(root, building + "_col")
		check(col > 0 and col <= HOUSE_COLLISION_BUDGET,
			"%s: %d collision triangles (budget %d)" % [building, col, HOUSE_COLLISION_BUDGET])
		var roof_col: int = _collision_triangles(root, building + "_roof_col")
		check(roof_col > 0 and roof_col <= ROOF_COLLISION_BUDGET,
			"%s: %d roof collision triangles (budget %d)" % [building, roof_col, ROOF_COLLISION_BUDGET])
		root.free()


## Stage 48: the door panel is a detailed, tintable board door of the size InteractiveDoor
## scales it from.
func test_door_panel_model() -> void:
	var root: Node = _instantiate("res://assets/models/props/door_panel.glb")
	if root == null:
		return
	var mesh_instance: MeshInstance3D = root.find_child("door_panel", true, false) as MeshInstance3D
	var mesh: Mesh = mesh_instance.mesh
	var triangles: int = _triangle_count(mesh)
	check(triangles <= DOOR_PANEL_TRIANGLE_BUDGET,
		"door_panel: %d triangles (budget %d)" % [triangles, DOOR_PANEL_TRIANGLE_BUDGET])
	var materials: Array[String] = []
	for surface: int in mesh.get_surface_count():
		materials.append(mesh.surface_get_material(surface).resource_name)
	check(InteractiveDoor.TINTED_MATERIAL in materials and "metal" in materials,
		"door_panel: tintable planks and iron fittings (%s)" % [materials])
	var box: AABB = mesh.get_aabb()
	var size: Vector2 = InteractiveDoor.DOOR_MODEL_SIZE
	check(absf(box.size.x - size.x) < 0.03 and absf(box.end.y - size.y) < 0.02 and absf(box.position.y) < 0.01,
		"door_panel: %s wide and %s tall from its base (aabb %s)" % [size.x, size.y, box])
	check(box.size.z < 0.16, "door_panel: thin (%.2f m)" % box.size.z)
	root.free()


## Stage 48: every building with doors gives them a colour.
func test_buildings_have_door_colors() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_JSON))
	for building: String in data:
		var entry: Dictionary = data[building]
		var has_door: bool = (entry["openings"] as Array).any(
			func(opening: Dictionary) -> bool: return opening["kind"] == "door")
		if not has_door:
			continue
		check(entry.has("door_color") and Color.html_is_valid(String(entry["door_color"])),
			"%s: door_color is a valid colour (%s)" % [building, entry.get("door_color")])


## Stage 48: windows get open shutters flat against the outer wall beside them, and nothing
## stands inside the opening (peeking through stays clear).
func test_windows_have_shutters_and_clear_openings() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_JSON))
	for building: String in HOUSES:
		var root: Node = _instantiate("res://assets/models/buildings/%s.glb" % building)
		if root == null:
			continue
		var points: PackedVector3Array = PackedVector3Array()
		for suffix: String in ["_walls_ns", "_walls_ew"]:
			var mesh_instance: MeshInstance3D = root.find_child(building + suffix, true, false)
			var xform: Transform3D = mesh_instance.transform
			for surface: int in mesh_instance.mesh.get_surface_count():
				for v: Vector3 in mesh_instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					points.append(xform * v)
		for opening: Dictionary in data[building]["openings"]:
			if opening["kind"] != "window":
				continue
			var centre: Vector3 = Vector3(opening["position"][0], 0.0, opening["position"][2])
			var outward: Vector3 = {"north": Vector3.FORWARD, "south": Vector3.BACK,
				"east": Vector3.RIGHT, "west": Vector3.LEFT}[opening["wall"]]
			var along: Vector3 = outward.cross(Vector3.UP)
			var half: float = float(opening["width"]) / 2.0
			var bottom: float = opening["bottom"]
			var top: float = opening["top"]
			var shutters: int = 0
			var inside: int = 0
			for side: float in [-1.0, 1.0]:
				var found: bool = false
				for p: Vector3 in points:
					var a: float = (p - centre).dot(along) * side
					var out: float = (p - centre).dot(outward) - WALL_THICKNESS / 2.0
					if p.y > bottom and p.y < top and a > half + 0.15 and a < half + 0.9 \
							and out > SHUTTER_PROUD.x and out < SHUTTER_PROUD.y:
						found = true
						break
				shutters += 1 if found else 0
			for p: Vector3 in points:
				var a: float = absf((p - centre).dot(along))
				var across: float = absf((p - centre).dot(outward))
				if a < half - 0.01 and p.y > bottom + 0.03 and p.y < top - 0.01 and across < WALL_THICKNESS:
					inside += 1
			check(shutters == 2, "%s %s: two shutters beside the window (found %d)"
				% [building, opening["node"], shutters])
			check(inside == 0, "%s %s: nothing inside the opening (%d vertices)"
				% [building, opening["node"], inside])
		root.free()


func _triangle_count(mesh: Mesh) -> int:
	var triangles: int = 0
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += (indices.size() if not indices.is_empty() \
			else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return triangles


func _collision_triangles(root: Node, body_name: String) -> int:
	var body: Node = root.find_child(body_name, true, false)
	if body == null:
		return 0
	var triangles: int = 0
	for node: Node in body.find_children("*", "CollisionShape3D", true, false):
		var shape: ConcavePolygonShape3D = (node as CollisionShape3D).shape as ConcavePolygonShape3D
		if shape != null:
			triangles += shape.get_faces().size() / 3
	return triangles


## Stage 16: cartoony, low-poly bodies.
func test_character_poly_budget() -> void:
	for character: String in CHARACTERS:
		var root: Node = _instantiate("res://assets/models/characters/%s.glb" % character)
		if root == null:
			continue
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var count: int = 0
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for surface: int in mesh.get_surface_count():
				count += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var budget: int = ACCESSORY_VERTEX_BUDGET if String(node.name).begins_with("acc_") \
				else BODY_VERTEX_BUDGET
			check(count <= budget, "%s/%s: %d vertices (budget %d)" % [character, node.name, count, budget])
		root.free()


## Stage 39: joints are blended between two bones at most, and every vertex's weights sum to 1.
func test_character_skin_weights() -> void:
	for character: String in CHARACTERS:
		var root: Node = _instantiate("res://assets/models/characters/%s.glb" % character)
		if root == null:
			continue
		var blended: int = 0
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			var bad: int = 0
			for surface: int in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(surface)
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				var per_vertex: int = weights.size() / maxi(count, 1)
				for v: int in count:
					var used: int = 0
					var total: float = 0.0
					for k: int in per_vertex:
						var w: float = weights[v * per_vertex + k]
						total += w
						if w > 0.001:
							used += 1
					if used > 2 or absf(total - 1.0) > 0.01:
						bad += 1
					elif used == 2:
						blended += 1
			check_eq(bad, 0, "%s/%s: vertices with >2 bones or unnormalised weights" % [character, node.name])
		check(blended > 0, "%s: some vertices blend across a joint" % character)
		root.free()


func test_character_head_proportion() -> void:
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHARACTERS_JSON))
	for character: String in CHARACTERS:
		var root: Node = _instantiate("res://assets/models/characters/%s.glb" % character)
		if root == null:
			continue
		var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
		var head: int = skeleton.find_bone("head")
		var head_base: float = skeleton.get_bone_global_rest(head).origin.y
		var height: float = metadata[character]["height"]
		var share: float = (height - head_base) / height
		check(share >= MIN_HEAD_SHARE, "%s: head is %.0f%% of the height" % [character, share * 100.0])
		root.free()


func test_saci_foot_stays_on_the_ground() -> void:
	# The ankle is 0.06 m up at rest with the foot level: below that the foot sinks into the
	# floor. Clips where the foot never leaves the ground must also not float.
	const REST_ANKLE: float = 0.06
	const PLANTED: Array[StringName] = [&"idle", &"sneak_idle", &"land", &"interact", &"carry_idle"]
	const ALL: Array[StringName] = [&"idle", &"hop", &"sneak_idle", &"sneak_hop", &"jump", &"land",
		&"interact", &"carry_idle", &"carry_hop"]
	var root: Node = _instantiate("res://assets/models/characters/saci.glb")
	if root == null:
		return
	var skeleton: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = CharacterAnimator.find_player(root)
	var foot: int = skeleton.find_bone("foot")
	for clip: StringName in ALL:
		player.play(clip)
		var lowest: float = INF
		var highest: float = -INF
		for i: int in 16:
			player.seek(player.get_animation(clip).length * i / 16.0, true)
			var pose: Transform3D = skeleton.get_bone_pose(foot)
			var bone: int = skeleton.get_bone_parent(foot)
			while bone >= 0:
				pose = skeleton.get_bone_pose(bone) * pose
				bone = skeleton.get_bone_parent(bone)
			lowest = minf(lowest, pose.origin.y)
			highest = maxf(highest, pose.origin.y)
		check(lowest > REST_ANKLE - 0.006, "saci %s: foot under the ground (ankle %.3f m)" % [clip, lowest])
		if clip in PLANTED:
			check(highest < REST_ANKLE + 0.006, "saci %s: foot floats (ankle %.3f m)" % [clip, highest])
	root.free()


func test_every_glb_is_imported() -> void:
	var expected: Array[String] = []
	for building: String in BUILDINGS:
		expected.append("res://assets/models/buildings/%s.glb" % building)
	for prop: String in STATIC_PROPS + STEALABLE_PROPS + DECOR_PROPS:
		expected.append("res://assets/models/props/%s.glb" % prop)
	for model: String in SCENERY:
		expected.append("res://assets/models/scenery/%s.glb" % model)
	for model: String in CHARACTERS:
		expected.append("res://assets/models/characters/%s.glb" % model)
	var found: Array[String] = _find_glb("res://assets/models")
	found.sort()
	expected.sort()
	check_eq(found, expected, "glb files on disk")
	for path: String in found:
		check(FileAccess.file_exists(path + ".import"), "%s has a .import file" % path)
		check(load(path) is PackedScene, "%s imports as a scene" % path)


func _find_glb(dir_path: String) -> Array[String]:
	var result: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return result
	for file_name: String in dir.get_files():
		if file_name.ends_with(".glb"):
			result.append(dir_path.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		result.append_array(_find_glb(dir_path.path_join(sub_dir)))
	return result


func _instantiate(path: String) -> Node:
	var scene: PackedScene = load(path) as PackedScene
	check(scene != null, "cannot load %s (run make assets && make import)" % path)
	return scene.instantiate() if scene != null else null


func _load_metadata() -> Dictionary:
	var text: String = FileAccess.get_file_as_string(BUILDINGS_JSON)
	var parsed: Variant = JSON.parse_string(text)
	check(parsed is Dictionary, "cannot parse %s" % BUILDINGS_JSON)
	return parsed if parsed is Dictionary else {}
