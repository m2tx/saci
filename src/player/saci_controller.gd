## The Saci (GDD §2, §8.4 B): moves relative to the camera, sneaks, jumps, interacts,
## whistles and emits footstep / landing noise on the EventBus (quieter when sneaking).
class_name SaciController
extends CharacterBody3D

enum State { IDLE, WALK, SNEAK, JUMP, INTERACT, THROW }

signal state_changed(state: State)
signal camera_mode_changed(first_person: bool)

const PLAYER_GROUP: StringName = &"player"
const WHISTLE_NOISE: StringName = &"whistle"
const EFFECTS_BUS: StringName = &"Effects"
const WHISTLE_SOUNDS: Array[String] = [
	"res://assets/audio/saci_whistle_0.wav", "res://assets/audio/saci_whistle_1.wav",
	"res://assets/audio/saci_whistle_2.wav",
]

@export var walk_speed: float = 4.0
@export var sneak_speed: float = 1.8
@export var acceleration: float = 24.0
@export var jump_velocity: float = 5.0
@export var turn_speed: float = 12.0
## Metres walked between two footstep noises.
@export var footstep_distance: float = 0.9
@export var footstep_noise_radius: float = 6.0
@export var footstep_noise_intensity: float = 0.4
@export var landing_noise_radius: float = 9.0
@export var landing_noise_intensity: float = 0.6
## Multiplier applied to noise radius and intensity while sneaking.
@export_range(0.0, 1.0) var sneak_noise_factor: float = 0.35
## The Saci's whistle, to keep sleepers awake (GDD §4.1 sleep sabotage).
## Intentional, so sneaking does not soften it.
@export var whistle_noise_radius: float = 10.0
@export var whistle_noise_intensity: float = 0.8
## About the length of a whistle, so they never overlap.
@export var whistle_cooldown: float = 1.6
@export var whistle_duration: float = 0.3
## Seconds the throw gesture shows (movement is not locked).
@export var throw_duration: float = 0.5
## How far ahead (m) a dropped item lands.
@export var drop_distance: float = 0.5
## Movement is locked this long after an interaction.
@export var interact_duration: float = 0.4
@export var spawn_marker: StringName = &"SaciSpawn"

@onready var carry: CarryComponent = $CarryComponent
@onready var camera_rig: CameraRig = $CameraRig
@onready var interaction_area: Area3D = $InteractionArea
@onready var visual: Node3D = $Visual
## Smoke puffing from the pipe bowl (head bone attachment); hidden in first person.
@onready var pipe_smoke: GPUParticles3D = $Visual/Model/Armature/Skeleton3D/HeadBone/PipeSmoke

var state: State = State.IDLE
var input_enabled: bool = true
var _step_accumulator: float = 0.0
var _interact_timer: float = 0.0
var _whistle_timer: float = 0.0
## Aims and throws stones (created in _ready).
var stone_thrower: StoneThrower
var _throw_timer: float = 0.0
## Plays the whistle (created in _ready, a child at mouth height).
var whistle_voice: AudioStreamPlayer3D
var _whistles: Array[AudioStream] = []
var _sneaking: bool = false
var _was_on_floor: bool = true
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func _ready() -> void:
	add_to_group(PLAYER_GROUP)
	CharacterLook.polish(visual)
	_create_whistle_voice()
	stone_thrower = StoneThrower.new()
	stone_thrower.setup(self)
	add_child(stone_thrower)
	stone_thrower.stone_thrown.connect(func(_stone: ThrownStone) -> void: _throw_timer = throw_duration)
	camera_rig.mode_changed.connect(camera_mode_changed.emit)
	camera_rig.mode_changed.connect(_on_camera_mode_changed)
	if not spawn_marker.is_empty():
		MarkerLookup.place_at(self, spawn_marker)


func _physics_process(delta: float) -> void:
	var input_dir: Vector2 = Vector2.ZERO
	var sneaking: bool = false
	var jump_pressed: bool = false
	if input_enabled:
		input_dir = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		sneaking = Input.is_action_pressed(&"sneak")
		jump_pressed = Input.is_action_just_pressed(&"jump")
	stone_thrower.update_input(input_enabled and Input.is_action_pressed(&"throw_stone"))
	simulate(delta, input_dir, sneaking, jump_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event.is_action_pressed(&"interact"):
		try_interact()
	elif event.is_action_pressed(&"whistle"):
		whistle()
	elif event.is_action_pressed(&"drop_item"):
		drop_item()
	elif event.is_action_pressed(&"toggle_camera"):
		camera_rig.toggle_mode()


## One movement step; separated from input so tests can drive it.
func simulate(delta: float, input_dir: Vector2, sneaking: bool, jump_pressed: bool) -> void:
	_sneaking = sneaking
	_whistle_timer = maxf(_whistle_timer - delta, 0.0)
	_throw_timer = maxf(_throw_timer - delta, 0.0)
	if _interact_timer > 0.0:
		_interact_timer -= delta
		input_dir = Vector2.ZERO
		jump_pressed = false
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif jump_pressed:
		velocity.y = jump_velocity
	var direction: Vector3 = camera_rig.get_move_basis() * Vector3(input_dir.x, 0.0, input_dir.y)
	direction = direction.normalized() * minf(input_dir.length(), 1.0)
	var speed: float = sneak_speed if sneaking else walk_speed
	velocity.x = move_toward(velocity.x, direction.x * speed, acceleration * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, acceleration * delta)
	move_and_slide()
	if camera_rig.is_first_person():
		# The camera is in the head: the body always faces where the player looks.
		visual.rotation.y = camera_rig.yaw.rotation.y
	else:
		# While aiming a stone the body turns to the target, so the throw goes where it faces.
		var facing: Vector3 = stone_thrower.get_aim_forward() if stone_thrower.aiming else direction
		if facing.length_squared() > 0.0001:
			var target_yaw: float = atan2(-facing.x, -facing.z)
			visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))
	_update_noise(delta, sneaking)
	_update_state(sneaking)


func is_first_person() -> bool:
	return camera_rig != null and camera_rig.is_first_person()


## Sneak flag of the last movement step (doors read it to open quietly).
func is_sneaking() -> bool:
	return _sneaking


func get_noise_radius(base_radius: float, sneaking: bool) -> float:
	return base_radius * (sneak_noise_factor if sneaking else 1.0)


func emit_noise(radius: float, intensity: float, source_type: StringName) -> void:
	EventBus.noise_emitted.emit(global_position, radius, intensity, source_type)


## Turns the body towards a horizontal direction at once (e.g. the throw).
func face_direction(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001 and not is_first_person():
		visual.rotation.y = atan2(-direction.x, -direction.z)


## Nearest interactable in reach that accepts the player, or null.
func get_interaction_target() -> Interactable:
	var best: Interactable = null
	var best_distance: float = INF
	for area: Area3D in interaction_area.get_overlapping_areas():
		var target: Interactable = area as Interactable
		if target == null or not target.can_interact(self):
			continue
		var distance: float = global_position.distance_squared_to(target.global_position)
		if distance < best_distance:
			best = target
			best_distance = distance
	return best


func try_interact() -> bool:
	var target: Interactable = get_interaction_target()
	if target == null:
		return false
	var duration: float = target.get_interact_duration(self)
	_interact_timer = duration if duration >= 0.0 else interact_duration
	target.interact(self)
	_update_state(false)
	return true


## Whistles where the Saci stands (heard by sleepers, villagers and the guard post).
## False while cooling down.
func whistle() -> bool:
	if _whistle_timer > 0.0:
		return false
	_whistle_timer = whistle_cooldown
	_interact_timer = maxf(_interact_timer, whistle_duration)
	emit_noise(whistle_noise_radius, whistle_noise_intensity, WHISTLE_NOISE)
	if whistle_voice != null and not _whistles.is_empty():
		whistle_voice.stream = _whistles.pick_random()
		whistle_voice.pitch_scale = randf_range(0.95, 1.05)
		whistle_voice.play()
	_update_state(_sneaking)
	return true


## Hides the carried item on the ground just in front (GDD §4.3): it stays missing, and
## guards or its owner who see it take it back (a stone is simply laid down). False with
## empty hands.
func drop_item() -> bool:
	if carry == null or not carry.is_carrying():
		return false
	var forward: Vector3 = Basis(Vector3.UP, visual.rotation.y) * Vector3.FORWARD
	var point: Vector3 = _floor_below(global_position + forward * drop_distance)
	var item: ItemData = carry.drop()
	var spawner: ItemSpawner = get_tree().get_first_node_in_group(ItemSpawner.GROUP) as ItemSpawner
	var stones: StoneSpots = StoneSpots.find_in(get_tree())
	if not item.theft and stones != null:
		stones.spawn_loose(point, visual.rotation.y)  # a stone is just laid down
	elif spawner != null:
		spawner.spawn_dropped(item, point, visual.rotation.y)
	else:
		var stealable: StealableItem = StealableItem.new()
		stealable.item = item
		stealable.dropped = item.theft
		get_parent().add_child(stealable)
		stealable.global_position = point
	_interact_timer = maxf(_interact_timer, interact_duration)
	_update_state(_sneaking)
	return true


## Ground (layer 1) under `point`, or the Saci's own height when there is none close.
func _floor_below(point: Vector3) -> Vector3:
	var from: Vector3 = Vector3(point.x, global_position.y + 1.0, point.z)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else Vector3(point.x, global_position.y, point.z)


func _create_whistle_voice() -> void:
	for path: String in WHISTLE_SOUNDS:
		_whistles.append(load(path))
	whistle_voice = AudioStreamPlayer3D.new()
	whistle_voice.name = "WhistleVoice"
	whistle_voice.bus = EFFECTS_BUS
	whistle_voice.unit_size = 8.0
	whistle_voice.max_distance = 40.0
	whistle_voice.position = Vector3(0.0, 0.9, 0.0)
	add_child(whistle_voice)


## In first person the camera is inside the head: keep only the body's shadow and hide the
## pipe smoke. The carried item (under a carry anchor) stays visible in the hands.
func _on_camera_mode_changed(first_person: bool) -> void:
	pipe_smoke.visible = not first_person
	for mesh: MeshInstance3D in get_body_meshes():
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
			if first_person else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## The Saci's own meshes (the model under Visual), without the carried item.
func get_body_meshes() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	var anchors: Array[Node] = []
	if carry != null:
		for anchor: Node in [carry.anchor, carry.hand_anchor]:
			if anchor != null:
				anchors.append(anchor)
	for node: Node in visual.find_children("*", "MeshInstance3D", true, false):
		if not anchors.any(func(anchor: Node) -> bool: return anchor.is_ancestor_of(node)):
			result.append(node as MeshInstance3D)
	return result


func _update_noise(delta: float, sneaking: bool) -> void:
	var on_floor: bool = is_on_floor()
	if on_floor:
		_step_accumulator += Vector2(velocity.x, velocity.z).length() * delta
		if _step_accumulator >= footstep_distance:
			_step_accumulator = 0.0
			emit_noise(get_noise_radius(footstep_noise_radius, sneaking),
				footstep_noise_intensity * (sneak_noise_factor if sneaking else 1.0), &"footstep")
		if not _was_on_floor:
			emit_noise(get_noise_radius(landing_noise_radius, sneaking),
				landing_noise_intensity * (sneak_noise_factor if sneaking else 1.0), &"landing")
	_was_on_floor = on_floor


func _update_state(sneaking: bool) -> void:
	var new_state: State
	if _interact_timer > 0.0:
		new_state = State.INTERACT
	elif _throw_timer > 0.0:
		new_state = State.THROW
	elif not is_on_floor():
		new_state = State.JUMP
	elif sneaking:
		new_state = State.SNEAK
	elif Vector2(velocity.x, velocity.z).length() > 0.1:
		new_state = State.WALK
	else:
		new_state = State.IDLE
	if new_state != state:
		state = new_state
		state_changed.emit(state)
