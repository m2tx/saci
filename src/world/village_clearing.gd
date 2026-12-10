## The village meadow (GDD §3): everything outside its outline is forest. NPCs use it to
## slow down among the trees and to stay out of the forest at night (GDD §4, "fuga pela
## mata"); the ambient audio uses its depth to blend forest and village sounds.
## Built by tools/build_main_world.gd from VILLAGE_CLEARING (world x/z outline).
class_name VillageClearing
extends Node3D

const GROUP: StringName = &"village_clearing"
## How far onto the meadow `edge_point_towards` steps back from the outline.
const EDGE_INSET: float = 1.0

## Meadow outline in world x/z.
@export var polygon: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	add_to_group(GROUP)


## The world's clearing, or null (scenes without the main world, e.g. some tests).
static func find(from: Node) -> VillageClearing:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().get_first_node_in_group(GROUP) as VillageClearing


func is_in_forest(point: Vector3) -> bool:
	return polygon.size() >= 3 and not Geometry2D.is_point_in_polygon(_flat(point), polygon)


## Signed distance (m) from the meadow's outline: positive in the forest, negative on the meadow.
func forest_depth(point: Vector3) -> float:
	if polygon.size() < 3:
		return -INF
	var flat: Vector2 = _flat(point)
	var distance: float = flat.distance_to(_closest_on_outline(flat))
	return -distance if Geometry2D.is_point_in_polygon(flat, polygon) else distance


## Where to stop when `point` lies in the forest: on the meadow EDGE_INSET from the
## outline point nearest to it. Points on the meadow come back unchanged.
func edge_point_towards(point: Vector3) -> Vector3:
	if not is_in_forest(point):
		return point
	var flat: Vector2 = _flat(point)
	var edge: Vector2 = _closest_on_outline(flat)
	var inward: Vector2 = (edge - flat).normalized()
	var stop: Vector2 = edge + inward * EDGE_INSET
	return Vector3(stop.x, point.y, stop.y)


func _closest_on_outline(flat: Vector2) -> Vector2:
	var best: Vector2 = polygon[0]
	var best_distance: float = INF
	for i: int in polygon.size():
		var candidate: Vector2 = Geometry2D.get_closest_point_to_segment(flat, polygon[i],
			polygon[(i + 1) % polygon.size()])
		var distance: float = flat.distance_squared_to(candidate)
		if distance < best_distance:
			best = candidate
			best_distance = distance
	return best


static func _flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)
