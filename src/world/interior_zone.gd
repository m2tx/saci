## Trigger covering a building's interior (GDD §8.3). Layer 5 `triggers`, watches
## layer 2 `player`. Stage 4 reacts to these signals to hide roof / east-west walls.
class_name InteriorZone
extends Area3D

signal player_entered(building: Building)
signal player_exited(building: Building)

const PLAYER_GROUP: StringName = &"player"


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func get_building() -> Building:
	return get_parent() as Building


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(PLAYER_GROUP):
		player_entered.emit(get_building())


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group(PLAYER_GROUP):
		player_exited.emit(get_building())
