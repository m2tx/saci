## The Saci's single inventory slot (GDD §2 pillar 1, §8.4 B): one item at a time, until it
## is deposited in the cave. Held the way it is carried (Stage 43, ItemGrip): two-handed items
## (crate, scale) at `anchor` in front of the chest, the rest in the right hand (`hand_anchor`).
class_name CarryComponent
extends Node

signal item_picked_up(item: ItemData)
signal item_deposited(item: ItemData)
signal item_dropped(item: ItemData)

## Where a two-handed item's model is attached (a Marker3D on the Saci's chest).
@export var anchor: Node3D
## Where a one-hand item's model is attached (a Marker3D on the right hand bone, the throwing
## hand). Without one, every item goes to `anchor`.
@export var hand_anchor: Node3D

var held_item: ItemData = null
var held_visual: Node3D = null


func is_carrying() -> bool:
	return held_item != null


func can_pick_up() -> bool:
	return held_item == null


## True while the held item is hugged with both hands (the `carry_*` clips play).
func holds_with_both_hands() -> bool:
	return ItemGrip.is_two_handed(held_item)


## The anchor `item` is held at.
func anchor_for(item: ItemData) -> Node3D:
	if hand_anchor != null and not ItemGrip.is_two_handed(item):
		return hand_anchor
	return anchor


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
		var target: Node3D = anchor_for(item)
		if target != null:
			target.add_child(visual)
			visual.transform = ItemGrip.transform_for(item)
	held_visual = visual
	# Taking back an item it hid earlier is not a new theft; a stone is never one.
	if item.theft and not WorldState.is_item_missing(item.id):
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


## Takes the held item out of the hands with no signal (a stone leaving the hand in a throw).
func take_out() -> ItemData:
	return _release()


## True while holding something the Saci can throw (a stone).
func holds_throwable() -> bool:
	return held_item != null and held_item.throwable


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
