## Stage 1: generated .glb models import with the node hierarchy the game relies on.
extends "res://tests/test_case.gd"

const BUILDINGS_JSON: String = "res://assets/models/buildings/buildings.json"
const BUILDINGS: Array[String] = [
	"cave", "firewood_depot", "lumberjack_house", "bakery", "fruit_stand",
	"guard_post", "smithy", "healer_house", "farm", "tavern",
]
const MESH_SUFFIXES: Array[String] = ["_roof", "_walls_ns", "_walls_ew", "_floor_interior"]
const BODY_SUFFIXES: Array[String] = ["_col", "_roof_col"]
const STATIC_PROPS: Array[String] = [
	"anvil", "bed", "firewood_full", "firewood_medium", "firewood_low", "tree", "tree_stump",
]
const STEALABLE_PROPS: Array[String] = ["axe", "bread", "fruit_crate", "scale", "lantern"]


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
	for prop: String in STATIC_PROPS + STEALABLE_PROPS:
		var root: Node = _instantiate("res://assets/models/props/%s.glb" % prop)
		if root == null:
			continue
		check(root.find_child(prop, true, false) is MeshInstance3D,
			"%s: missing MeshInstance3D %s" % [prop, prop])
		var body: Node = root.find_child(prop + "_col", true, false)
		if prop in STATIC_PROPS:
			check(body is StaticBody3D, "%s: missing StaticBody3D %s_col" % [prop, prop])
		else:
			check(body == null, "%s: stealable prop must not have static collision" % prop)
		root.free()


func test_every_glb_is_imported() -> void:
	var expected: Array[String] = []
	for building: String in BUILDINGS:
		expected.append("res://assets/models/buildings/%s.glb" % building)
	for prop: String in STATIC_PROPS + STEALABLE_PROPS:
		expected.append("res://assets/models/props/%s.glb" % prop)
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
