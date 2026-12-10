## Trees at the forest edge that hide the trail to the cave (GDD §4.2).
## Each child is an edge tree slot with a `Tree` and a `Stump` instance; children are
## ordered by cut order (first child is cut first). As WorldState.forest_edge_progress
## grows, trees are replaced by stumps; at 1.0 the trail is fully exposed.
class_name ForestEdge
extends Node3D

const GROUP: StringName = &"forest_edge"


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	EventBus.forest_edge_changed.connect(apply_progress)
	apply_progress(WorldState.forest_edge_progress)


func get_slot_count() -> int:
	return get_child_count()


## The edge tree the lumberjack fells next (first standing slot in cut order); null when
## all are cut.
func get_next_standing_slot() -> Node3D:
	for slot: Node in get_children():
		if _is_standing(slot):
			return slot as Node3D
	return null


func get_cut_count() -> int:
	var count: int = 0
	for slot: Node in get_children():
		if not _is_standing(slot):
			count += 1
	return count


func apply_progress(progress: float) -> void:
	var cut: int = roundi(clampf(progress, 0.0, 1.0) * get_child_count())
	for i: int in get_child_count():
		_set_standing(get_child(i), i >= cut)


func _is_standing(slot: Node) -> bool:
	var tree: Node3D = slot.get_node_or_null(^"Tree") as Node3D
	return tree != null and tree.visible


func _set_standing(slot: Node, standing: bool) -> void:
	var tree: Node3D = slot.get_node_or_null(^"Tree") as Node3D
	var stump: Node3D = slot.get_node_or_null(^"Stump") as Node3D
	if tree != null:
		tree.visible = standing
		tree.process_mode = Node.PROCESS_MODE_INHERIT if standing else Node.PROCESS_MODE_DISABLED
	if stump != null:
		stump.visible = not standing
		stump.process_mode = Node.PROCESS_MODE_DISABLED if standing else Node.PROCESS_MODE_INHERIT
