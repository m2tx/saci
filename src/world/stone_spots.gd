## Stones lying around for the Saci to throw (GDD §4.5, Stage 44): one at each spot along the
## forest trails and outside the houses, plus loose ones where a thrown stone came to rest or the
## Saci laid one down. A spot whose stone was taken gets a new one after `respawn_hours` of game
## time, unless a stone already lies close by. Stones are not loot: no glint, no theft.
class_name StoneSpots
extends Node3D

const GROUP: StringName = &"stone_spots"
const STONE_ID: StringName = &"stone"
const LAYER_WORLD_STATIC: int = 1 << 0

## World positions of the spots (snapped to the ground below when the world is ready).
@export var spots: PackedVector3Array = PackedVector3Array()
## Game hours before an emptied spot gets a new stone.
@export var respawn_hours: float = 24.0
## A spot is not refilled while a stone lies within this distance (m).
@export var clear_radius: float = 1.0

var stone_item: ItemData
## spot index → its StealableItem (or null once taken).
var _spot_stones: Dictionary = {}
## spot index → TimeManager.total_minutes when its stone was taken.
var _emptied_at: Dictionary = {}


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	stone_item = ItemData.load_by_id(STONE_ID)
	TimeManager.hour_changed.connect(func(_hour: int) -> void: check_respawns())
	for index: int in spots.size():
		_fill(index)
	# The ground's collision is only queryable once the physics space has stepped.
	_snap_to_ground.call_deferred()


## The StoneSpots in `tree`, or null.
static func find_in(tree: SceneTree) -> StoneSpots:
	return tree.get_first_node_in_group(GROUP) as StoneSpots if tree != null else null


## A stone lying at `point` (its bottom), e.g. where a thrown one came to rest.
func spawn_loose(point: Vector3, yaw: float = 0.0) -> StealableItem:
	var stone: StealableItem = _new_stone("StoneLoose")
	stone.global_position = point
	stone.rotation.y = yaw
	return stone


## Every stone lying in the world (spot and loose ones).
func get_stones() -> Array[StealableItem]:
	var result: Array[StealableItem] = []
	for child: Node in get_children():
		var stone: StealableItem = child as StealableItem
		if stone != null and not stone.is_queued_for_deletion():
			result.append(stone)
	return result


## Puts a new stone at every spot emptied `respawn_hours` ago with no stone close by (hourly).
func check_respawns() -> void:
	for index: int in _emptied_at.keys():
		if TimeManager.total_minutes - _emptied_at[index] < respawn_hours * 60.0:
			continue
		if _stone_near(spots[index]):
			continue
		_fill(index)


func has_stone_at_spot(index: int) -> bool:
	var stone: Variant = _spot_stones.get(index)
	return stone != null and is_instance_valid(stone) and not (stone as Node).is_queued_for_deletion()


func _fill(index: int) -> void:
	_emptied_at.erase(index)
	var stone: StealableItem = _new_stone("Stone%d" % index)
	stone.global_position = spots[index]
	stone.rotation.y = float(index) * 2.39  # golden-angle turns: no two lie alike
	_spot_stones[index] = stone
	stone.tree_exiting.connect(_on_spot_emptied.bind(index, stone))


func _new_stone(stone_name: String) -> StealableItem:
	var stone: StealableItem = StealableItem.new()
	stone.name = stone_name
	stone.item = stone_item
	stone.show_glint = false
	add_child(stone, true)
	return stone


func _on_spot_emptied(index: int, stone: StealableItem) -> void:
	if _spot_stones.get(index) == stone:
		_spot_stones[index] = null
		_emptied_at[index] = TimeManager.total_minutes


func _stone_near(point: Vector3) -> bool:
	for stone: StealableItem in get_stones():
		var flat: Vector2 = Vector2(stone.global_position.x - point.x, stone.global_position.z - point.z)
		if flat.length() < clear_radius:
			return true
	return false


func _snap_to_ground() -> void:
	if not is_inside_tree():
		return
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for index: int in spots.size():
		var point: Vector3 = spots[index]
		var from: Vector3 = point + Vector3.UP * 2.0
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, point + Vector3.DOWN * 3.0, LAYER_WORLD_STATIC)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		spots[index] = hit.position
		if has_stone_at_spot(index):
			(_spot_stones[index] as Node3D).global_position = hit.position
