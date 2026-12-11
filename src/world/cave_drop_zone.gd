## Stash inside the cave (GDD §6.1, §8.4 B): when the Saci walks in carrying an item it
## is deposited (WorldState.stolen_items) and displayed on the stash platform.
class_name CaveDropZone
extends Area3D

signal item_stored(item: ItemData)

const LAYER_TRIGGERS: int = 1 << 4
const LAYER_PLAYER: int = 1 << 1
const PLAYER_GROUP: StringName = &"player"
const ZONE_SIZE: Vector3 = Vector3(4.5, 2.0, 2.5)

@export var anchor_marker: StringName = &"cave_spot_drop_zone"
@export var stash_spacing: float = 0.7
@export var stash_columns: int = 6

var stored_count: int = 0


func _init() -> void:
	collision_layer = LAYER_TRIGGERS
	collision_mask = LAYER_PLAYER
	monitorable = false


func _ready() -> void:
	if get_node_or_null(^"CollisionShape3D") == null:
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.name = "CollisionShape3D"
		var box: BoxShape3D = BoxShape3D.new()
		box.size = ZONE_SIZE
		shape.shape = box
		shape.position.y = ZONE_SIZE.y / 2.0
		add_child(shape)
	body_entered.connect(_on_body_entered)
	if not anchor_marker.is_empty():
		MarkerLookup.place_at(self, anchor_marker)


func try_deposit(carry: CarryComponent) -> bool:
	if carry == null or not carry.is_carrying() or not carry.held_item.theft:
		return false  # nothing to stash (a stone is no loot)
	var item: ItemData = carry.deposit()
	_display(item)
	item_stored.emit(item)
	return true


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(PLAYER_GROUP):
		try_deposit(body.get(&"carry"))


func _display(item: ItemData) -> void:
	if item.model != null:
		var visual: Node3D = item.model.instantiate()
		var column: int = stored_count % stash_columns
		var row: int = stored_count / stash_columns
		visual.position = Vector3((column - (stash_columns - 1) / 2.0) * stash_spacing, 0.0, row * stash_spacing)
		add_child(visual)
	stored_count += 1
