## Base for things the Saci can use with the `interact` action (items, windows, doors).
## An Area3D on layer 4 `interactables`; the player's InteractionArea detects it.
## Subclasses override can_interact / interact / get_prompt_key.
class_name Interactable
extends Area3D

const GROUP: StringName = &"interactable"
const LAYER_INTERACTABLES: int = 1 << 3


func _init() -> void:
	collision_layer = LAYER_INTERACTABLES
	collision_mask = 0
	monitoring = false
	monitorable = true
	add_to_group(GROUP)


func can_interact(_player: Node) -> bool:
	return true


func interact(_player: Node) -> void:
	pass


## Seconds the player is locked in the INTERACT state; negative = the player's default.
func get_interact_duration(_player: Node) -> float:
	return -1.0


## Translation key of the action shown to the player (pt-BR in strings.csv).
func get_prompt_key() -> String:
	return ""


## Values for the prompt's placeholders (e.g. the item name in "Pegar %s"); empty = none.
func get_prompt_args() -> Array:
	return []
