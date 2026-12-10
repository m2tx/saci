## Parent of the game's StealableItems. Remembers where each item belongs and puts a
## fresh copy back there when EventBus.item_replaced fires (e.g. Otto forged a new axe) or
## item_returned (a hidden item was handed back). Also holds the items the Saci dropped.
class_name ItemSpawner
extends Node3D

const GROUP: StringName = &"item_spawners"

## item_id → [ItemData, anchor_marker, anchor_offset]
var _anchors: Dictionary = {}


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	for child: Node in get_children():
		var stealable: StealableItem = child as StealableItem
		if stealable != null and stealable.item != null:
			_anchors[stealable.item.id] = [stealable.item, stealable.anchor_marker, stealable.anchor_offset]
	EventBus.item_replaced.connect(_on_item_replaced)
	EventBus.item_returned.connect(func(item_id: StringName, _by: StringName, _owner: StringName) -> void:
		_on_item_replaced(item_id))


## Building spot where `item_id` belongs (empty when unknown).
func anchor_marker_of(item_id: StringName) -> StringName:
	return _anchors[item_id][1] if _anchors.has(item_id) else &""


## The StealableItem for `item_id` lying in the world, or null.
func find_item(item_id: StringName) -> StealableItem:
	for child: Node in get_children():
		var stealable: StealableItem = child as StealableItem
		if stealable != null and not stealable.is_queued_for_deletion() and stealable.item != null \
				and stealable.item.id == item_id:
			return stealable
	return null


## The owner takes its tool along (true) or puts it back (false). Returns false when the
## item is not lying in the world (stolen).
func set_held_by_owner(item_id: StringName, held: bool) -> bool:
	var stealable: StealableItem = find_item(item_id)
	if stealable == null:
		return false
	stealable.held_by_owner = held
	return true


func has_item_in_world(item_id: StringName) -> bool:
	for child: Node in get_children():
		var stealable: StealableItem = child as StealableItem
		if stealable != null and not stealable.is_queued_for_deletion() and stealable.item != null \
				and stealable.item.id == item_id:
			return true
	return false


func spawn(item_id: StringName) -> StealableItem:
	if not _anchors.has(item_id) or has_item_in_world(item_id):
		return null
	var entry: Array = _anchors[item_id]
	var stealable: StealableItem = StealableItem.new()
	stealable.name = String(item_id).to_pascal_case()
	stealable.item = entry[0]
	stealable.anchor_marker = entry[1]
	stealable.anchor_offset = entry[2]
	add_child(stealable, true)
	return stealable


## An item the Saci hid at `point` (no anchor; NPCs may spot it).
func spawn_dropped(item: ItemData, point: Vector3, yaw: float = 0.0) -> StealableItem:
	var stealable: StealableItem = StealableItem.new()
	stealable.name = String(item.id).to_pascal_case() + "Dropped"
	stealable.item = item
	stealable.dropped = true
	add_child(stealable, true)
	stealable.global_position = point
	stealable.rotation.y = yaw
	return stealable


## The dropped copies of `item_id` still lying in the world.
func find_dropped(item_id: StringName) -> Array[StealableItem]:
	var result: Array[StealableItem] = []
	for child: Node in get_children():
		var stealable: StealableItem = child as StealableItem
		if stealable != null and stealable.dropped and not stealable.is_queued_for_deletion() \
				and stealable.item != null and stealable.item.id == item_id:
			result.append(stealable)
	return result


## A replacement or a return puts the item back at its anchor; a hidden copy left somewhere
## would make two, so it goes.
func _on_item_replaced(item_id: StringName) -> void:
	for stealable: StealableItem in find_dropped(item_id):
		stealable.queue_free()
	spawn.call_deferred(item_id)
