## The Saci's single inventory slot (GDD §2 pillar 1, §8.4 B): one item at a time,
## held at `anchor` until it is deposited in the cave.
class_name CarryComponent
extends Node

signal item_picked_up(item: ItemData)
signal item_deposited(item: ItemData)
signal item_dropped(item: ItemData)

## Where the carried item's model is attached (a Marker3D on the Saci).
@export var anchor: Node3D

var held_item: ItemData = null
var held_visual: Node3D = null


func is_carrying() -> bool:
	return held_item != null


func can_pick_up() -> bool:
	return held_item == null


## Takes `item`; `visual` is the model already in the world (moved to the anchor).
## Returns false while another item is held.
func pick_up(item: ItemData, visual: Node3D = null) -> bool:
	if item == null or not can_pick_up():
		return false
	held_item = item
	if visual == null and item.model != null:
		visual = item.model.instantiate()
	if visual != null:
		if visual.get_parent() != null:
			visual.get_parent().remove_child(visual)
		if anchor != null:
			anchor.add_child(visual)
			visual.transform = Transform3D.IDENTITY
	held_visual = visual
	# Taking back an item it hid earlier is not a new theft.
	if not WorldState.is_item_missing(item.id):
		EventBus.item_stolen.emit(item.id)
	item_picked_up.emit(item)
	return true


## Deposits the held item in the cave stash and records it in WorldState.
func deposit() -> ItemData:
	var item: ItemData = _release()
	if item != null:
		WorldState.deposit_item(item.id)
		item_deposited.emit(item)
	return item


## Lets go of the held item (the Saci hides it where it stands); the caller places it.
func drop() -> ItemData:
	var item: ItemData = _release()
	if item != null:
		item_dropped.emit(item)
	return item


func _release() -> ItemData:
	var item: ItemData = held_item
	held_item = null
	if held_visual != null:
		if held_visual.is_inside_tree():
			held_visual.queue_free()
		else:
			held_visual.free()
		held_visual = null
	return item
