## Trigger covering a building's interior (GDD §3, §8.3). Layer 5 `triggers`, watches
## layer 2 `player`. While the player is inside in third person, the roof (or cave top)
## and the east/west walls only cast shadows; in first person or outside they render.
class_name InteriorZone
extends Area3D

signal player_entered(building: Building)
signal player_exited(building: Building)

const PLAYER_GROUP: StringName = &"player"

var _player: Node = null


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func get_building() -> Building:
	return get_parent() as Building


func is_player_inside() -> bool:
	return _player != null


func update_visibility(player_inside: bool, first_person: bool) -> void:
	var building: Building = get_building()
	if building == null:
		return
	var hidden: bool = player_inside and not first_person
	for mesh: MeshInstance3D in building.get_hideable_meshes():
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hidden \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group(PLAYER_GROUP):
		return
	_player = body
	if body.has_signal(&"camera_mode_changed"):
		body.connect(&"camera_mode_changed", _on_camera_mode_changed)
	update_visibility(true, _is_first_person(body))
	player_entered.emit(get_building())


func _on_body_exited(body: Node3D) -> void:
	if body != _player:
		return
	if body.has_signal(&"camera_mode_changed") and body.is_connected(&"camera_mode_changed", _on_camera_mode_changed):
		body.disconnect(&"camera_mode_changed", _on_camera_mode_changed)
	_player = null
	update_visibility(false, false)
	player_exited.emit(get_building())


func _on_camera_mode_changed(first_person: bool) -> void:
	update_visibility(_player != null, first_person)


func _is_first_person(body: Node) -> bool:
	return body.has_method(&"is_first_person") and body.call(&"is_first_person")
