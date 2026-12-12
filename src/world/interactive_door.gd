## A door the Saci opens by hand (GDD §3, §4.1, §8.4 C). States CLOSED / OPEN / LOCKED.
## The root is the Interactable area (both sides of the doorway); a Panel (AnimatableBody3D
## on layer 4 `interactables`: it blocks the Saci but is not part of the layer-1 navmesh)
## swings around the hinge at x = -width/2. The swing is applied to the Panel's own
## transform: an AnimatableBody3D ignores transforms inherited from a moving parent, so a
## rotating parent node would leave the collider (and the mesh) across the doorway. Opening emits `door_open` noise; sneaking cuts the radius
## by 40 % and makes the interaction longer. A locked door can be forced: every attempt
## is loud (`door_force`) and the lock gives after `force_attempts`. Each action is also
## heard by the player (`sound`): a creak opening, a thump closing, a rattle when forced.
## Origin = bottom centre of the doorway, local -Z = outward (like the building markers).
## Generated per door into the building wrappers by tools/build_main_world.gd.
## The panel shows props/door_panel.glb (planks, Z-brace, strap hinges, ring pull) scaled to the
## panel size, its `door_wood` planks tinted with `panel_color` (Stage 48); the collider stays
## the plain box.
class_name InteractiveDoor
extends Interactable

enum State { CLOSED, OPEN, LOCKED }

## Every door is in this group (NPCs look for their own house's open doors).
const DOOR_GROUP: StringName = &"doors"

signal state_changed(state: State)

const PANEL_THICKNESS: float = 0.06
const EFFECTS_BUS: StringName = &"Effects"
const OPEN_SOUNDS: Array[String] = ["res://assets/audio/door_creak_0.wav", "res://assets/audio/door_creak_1.wav"]
const CLOSE_SOUND: String = "res://assets/audio/door_close.wav"
const FORCE_SOUND: String = "res://assets/audio/door_force.wav"
const PANEL_COLOR: Color = Color(0.42, 0.27, 0.14)
const PANEL_SCENE: String = "res://assets/models/props/door_panel.glb"
## Size of door_panel.glb (DOOR_PANEL_WIDTH / _HEIGHT in generate_props.py); origin at its
## bottom centre. Its depth is not scaled.
const DOOR_MODEL_SIZE: Vector2 = Vector2(1.0, 2.08)
## Material of the planks, tinted per door; the iron fittings keep their colour.
const TINTED_MATERIAL: String = "door_wood"

@export var state: State = State.CLOSED
## Tint of the planks (the building's `door_color` in buildings.json).
@export var panel_color: Color = PANEL_COLOR
@export var width: float = 1.0
@export var height: float = 2.1
@export var open_angle_degrees: float = 95.0
@export var noise_radius: float = 12.0
@export_range(0.0, 1.0) var noise_intensity: float = 0.6
@export var close_noise_radius: float = 8.0
@export_range(0.0, 1.0) var close_noise_intensity: float = 0.4
@export var force_noise_radius: float = 16.0
@export_range(0.0, 1.0) var force_noise_intensity: float = 0.9
@export var force_attempts: int = 3
## GDD §8.4 C: sneaking reduces the door noise radius by 40 %...
@export_range(0.0, 1.0) var sneak_radius_reduction: float = 0.4
## ...and takes longer.
@export var open_duration: float = 0.5
@export var sneak_duration_factor: float = 2.0
## Sneaking eases the door: the creak is quieter (dB) and slower (pitch scale).
@export var sneak_volume_db: float = -9.0
@export var sneak_pitch_scale: float = 0.8

var panel: AnimatableBody3D
## Current swing around the hinge; 0 = closed. Tweened by open()/close().
var angle_degrees: float = 0.0:
	set = _apply_angle
var force_count: int = 0
## Plays the creak / thump / rattle at the middle of the doorway (Effects bus).
var sound: AudioStreamPlayer3D
## Id of the Building this door belongs to (empty outside a building, e.g. in tests):
## its noises are heard inside only by the people of that building (GDD §4.1).
var building_id: StringName = &""
var _tween: Tween
## Tinted plank materials shared by the doors of one colour.
static var _tinted: Dictionary = {}


func _init() -> void:
	super()
	add_to_group(DOOR_GROUP)


func _ready() -> void:
	if building_id.is_empty():
		building_id = find_building_id(self)
	_build()
	_apply_angle(open_angle_degrees if state == State.OPEN else 0.0)


func is_open() -> bool:
	return state == State.OPEN


func can_interact(_player: Node) -> bool:
	return true


func interact(player: Node) -> void:
	var sneaking: bool = _is_sneaking(player)
	match state:
		State.CLOSED:
			open(sneaking, _side_of(player))
		State.OPEN:
			close(sneaking)
		State.LOCKED:
			force()


func get_interact_duration(player: Node) -> float:
	return get_duration(_is_sneaking(player))


func get_prompt_key() -> String:
	match state:
		State.OPEN:
			return "PROMPT_CLOSE_DOOR"
		State.LOCKED:
			return "PROMPT_FORCE_DOOR"
		_:
			return "PROMPT_OPEN_DOOR"


func get_duration(sneaking: bool) -> float:
	return open_duration * (sneak_duration_factor if sneaking else 1.0)


func get_noise_radius(sneaking: bool) -> float:
	return noise_radius * ((1.0 - sneak_radius_reduction) if sneaking else 1.0)


## Opens away from `side` (-1 = player outside, +1 = inside). Returns false unless CLOSED.
func open(sneaking: bool = false, side: float = -1.0) -> bool:
	if state != State.CLOSED:
		return false
	_set_state(State.OPEN)
	_emit_noise(get_noise_radius(sneaking), noise_intensity, &"door_open")
	play_sound(OPEN_SOUNDS.pick_random(), sneaking)
	_swing(open_angle_degrees * (1.0 if side > 0.0 else -1.0), get_duration(sneaking))
	return true


## `source_type`: a resident shutting its own door uses one nobody finds suspicious.
func close(sneaking: bool = false, source_type: StringName = &"door_close") -> bool:
	if state != State.OPEN:
		return false
	_set_state(State.CLOSED)
	var factor: float = (1.0 - sneak_radius_reduction) if sneaking else 1.0
	_emit_noise(close_noise_radius * factor, close_noise_intensity, source_type)
	play_sound(CLOSE_SOUND, sneaking)
	_swing(0.0, get_duration(sneaking))
	return true


## Silent; for NPCs locking up at night (Stage 6).
func lock() -> bool:
	if state != State.CLOSED:
		return false
	force_count = 0
	_set_state(State.LOCKED)
	return true


func unlock() -> void:
	if state == State.LOCKED:
		_set_state(State.CLOSED)


## One loud attempt at a locked door; returns true when the lock gives (door becomes CLOSED).
func force() -> bool:
	if state != State.LOCKED:
		return false
	force_count += 1
	_emit_noise(force_noise_radius, force_noise_intensity, &"door_force")
	play_sound(FORCE_SOUND, false)
	if force_count >= force_attempts:
		force_count = 0
		_set_state(State.CLOSED)
		return true
	return false


## Plays `path` (quieter and slower when sneaking); silent outside the tree (tests).
func play_sound(path: String, sneaking: bool) -> void:
	if sound == null or not sound.is_inside_tree():
		return
	sound.stream = load(path) as AudioStream
	sound.volume_db = sneak_volume_db if sneaking else 0.0
	sound.pitch_scale = (sneak_pitch_scale if sneaking else 1.0) * randf_range(0.95, 1.05)
	sound.play()


func _set_state(value: State) -> void:
	state = value
	state_changed.emit(state)


func _emit_noise(radius: float, intensity: float, source_type: StringName) -> void:
	var origin: Vector3 = global_position if is_inside_tree() else position
	origin += Vector3.UP * height * 0.5
	if building_id.is_empty():
		EventBus.noise_emitted.emit(origin, radius, intensity, source_type)
	else:
		EventBus.building_noise_emitted.emit(origin, radius, intensity, source_type, building_id)


## Id of the nearest Building above `node`; empty when there is none.
static func find_building_id(node: Node) -> StringName:
	var current: Node = node.get_parent()
	while current != null:
		if current is Building:
			return (current as Building).building_id
		current = current.get_parent()
	return &""


func _swing(target_degrees: float, duration: float) -> void:
	if _tween != null:
		_tween.kill()
	if panel == null or not is_inside_tree() or duration <= 0.0:
		angle_degrees = target_degrees
		return
	_tween = create_tween()
	_tween.tween_property(self, ^"angle_degrees", target_degrees, duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _apply_angle(value: float) -> void:
	angle_degrees = value
	if panel == null:
		return
	var hinge: Vector3 = Vector3(-width / 2.0, 0.0, 0.0)
	var offset: Vector3 = Vector3(width / 2.0, _panel_size().y / 2.0, 0.0)
	var swing: Basis = Basis(Vector3.UP, deg_to_rad(value))
	panel.transform = Transform3D(swing, hinge + swing * offset)


func _panel_size() -> Vector3:
	return Vector3(maxf(width - 0.04, 0.1), maxf(height - 0.02, 0.1), PANEL_THICKNESS)


## -1 when the player stands outside (local -Z), +1 inside.
func _side_of(player: Node) -> float:
	var body: Node3D = player as Node3D
	if body == null or not body.is_inside_tree() or not is_inside_tree():
		return -1.0
	return 1.0 if to_local(body.global_position).z > 0.0 else -1.0


func _is_sneaking(player: Node) -> bool:
	return player != null and player.has_method(&"is_sneaking") and player.call(&"is_sneaking")


func _build() -> void:
	if sound == null:
		sound = AudioStreamPlayer3D.new()
		sound.name = "DoorSound"
		sound.bus = EFFECTS_BUS
		sound.unit_size = 6.0
		sound.max_distance = 35.0
		sound.position = Vector3(0.0, height * 0.5, 0.0)
		add_child(sound)
	if get_node_or_null(^"CollisionShape3D") == null:
		var area_shape: CollisionShape3D = CollisionShape3D.new()
		area_shape.name = "CollisionShape3D"
		var area_box: BoxShape3D = BoxShape3D.new()
		area_box.size = Vector3(width + 0.4, 2.0, 2.0)
		area_shape.shape = area_box
		area_shape.position = Vector3(0.0, 1.0, 0.0)
		add_child(area_shape)
	panel = get_node_or_null(^"Panel") as AnimatableBody3D
	if panel != null:
		return
	panel = AnimatableBody3D.new()
	panel.name = "Panel"
	panel.collision_layer = LAYER_INTERACTABLES
	panel.collision_mask = 0
	var size: Vector3 = _panel_size()
	add_child(panel)
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	panel.add_child(shape)
	var model: Node3D = (load(PANEL_SCENE) as PackedScene).instantiate() as Node3D
	model.name = "Mesh"
	model.position = Vector3(0.0, -size.y / 2.0, 0.0)
	model.scale = Vector3(size.x / DOOR_MODEL_SIZE.x, size.y / DOOR_MODEL_SIZE.y, 1.0)
	panel.add_child(model)
	_tint(model)


## Gives every `door_wood` surface under `model` the plank material tinted `panel_color`.
func _tint(model: Node) -> void:
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node
		for surface: int in mesh_instance.mesh.get_surface_count():
			var material: Material = mesh_instance.mesh.surface_get_material(surface)
			if material is StandardMaterial3D and material.resource_name == TINTED_MATERIAL:
				mesh_instance.set_surface_override_material(surface, _tinted_material(material))


func _tinted_material(base: StandardMaterial3D) -> StandardMaterial3D:
	var key: String = panel_color.to_html(false)
	if not _tinted.has(key):
		var material: StandardMaterial3D = base.duplicate() as StandardMaterial3D
		material.albedo_color = panel_color
		_tinted[key] = material
	return _tinted[key]
