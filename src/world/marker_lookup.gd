## Finds named markers (building spots, RouteMarkers) anywhere in the running scene,
## so gameplay nodes survive world rebuilds without hard-coded positions.
class_name MarkerLookup


## Top-most ancestor below the root Window (the current scene, or a test's root node).
static func scene_root(node: Node) -> Node:
	var top: Node = node
	while top.get_parent() != null and not top.get_parent() is Window:
		top = top.get_parent()
	return top


static func find(node: Node, marker_name: StringName) -> Node3D:
	if marker_name.is_empty():
		return null
	return scene_root(node).find_child(String(marker_name), true, false) as Node3D


## Moves `node` to the marker; `offset` is in the marker's local space, so it follows
## the building's rotation. Returns false when the marker is missing.
static func place_at(node: Node3D, marker_name: StringName, offset: Vector3 = Vector3.ZERO) -> bool:
	var marker: Node3D = find(node, marker_name)
	if marker == null:
		push_warning("%s: marker %s not found" % [node.name, marker_name])
		return false
	node.global_position = marker.global_transform * offset
	return true
