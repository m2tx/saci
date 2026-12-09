## Root of a building wrapper scene (src/world/buildings/<id>.tscn): the imported
## .glb model plus its InteriorZone. Gives typed access to the model parts.
class_name Building
extends Node3D

@export var building_id: StringName


func get_part(suffix: String) -> Node:
	return find_child("%s_%s" % [building_id, suffix], true, false)


## Meshes hidden in third person while the player is inside (GDD §3, §8.3).
func get_hideable_meshes() -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for suffix: String in ["roof", "walls_ew"]:
		var mesh: MeshInstance3D = get_part(suffix) as MeshInstance3D
		if mesh != null:
			meshes.append(mesh)
	return meshes


func get_spot(label: String) -> Node3D:
	return get_part("spot_" + label) as Node3D


func get_interior_zone() -> InteriorZone:
	return get_node_or_null(^"InteriorZone") as InteriorZone
