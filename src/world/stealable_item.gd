## An item lying in the world that the Saci can take (GDD §2 pillar 1).
## Shows `item.model`; placed at `anchor_marker` (a building spot) when it enters the tree.
## An ItemGlint above it twinkles when the Saci comes near.
class_name StealableItem
extends Interactable

const PICK_RADIUS: float = 0.6

@export var item: ItemData
@export var anchor_marker: StringName
## Offset in the marker's local space.
@export var anchor_offset: Vector3 = Vector3.ZERO

var visual: Node3D
var glint: ItemGlint
## The owner has it in hand (Bento's axe while he cuts): hidden and out of reach.
var held_by_owner: bool = false:
	set(value):
		held_by_owner = value
		visible = not value
		monitorable = not value


func _ready() -> void:
	if item != null and item.model != null and visual == null:
		visual = item.model.instantiate()
		add_child(visual)
	if item != null and glint == null:
		glint = ItemGlint.new()
		glint.name = "Glint"
		add_child(glint)
		if visual != null:
			glint.fit_above(visual)
	if get_node_or_null(^"CollisionShape3D") == null:
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.name = "CollisionShape3D"
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = PICK_RADIUS
		shape.shape = sphere
		add_child(shape)
	if not anchor_marker.is_empty():
		MarkerLookup.place_at(self, anchor_marker, anchor_offset)


func can_interact(player: Node) -> bool:
	var carry: CarryComponent = player.get(&"carry")
	return item != null and not held_by_owner and carry != null and carry.can_pick_up()


func interact(player: Node) -> void:
	var carry: CarryComponent = player.get(&"carry")
	if carry != null and carry.pick_up(item, visual):
		visual = null
		queue_free()


func get_prompt_key() -> String:
	return "PROMPT_PICK_UP"


func get_prompt_args() -> Array:
	return [UiText.item_name_in_sentence(item.id)] if item != null else [""]
