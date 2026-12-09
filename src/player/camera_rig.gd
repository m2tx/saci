## Hybrid camera (GDD §3, §8.4 B): elevated orbital third person on a SpringArm3D, or
## first person at the Saci's eyes, blended by tweening the arm length and pitch.
## One Camera3D is used for both modes.
class_name CameraRig
extends Node3D

enum Mode { THIRD_PERSON, FIRST_PERSON }

signal mode_changed(first_person: bool)

@export var third_person_distance: float = 7.0
@export var third_person_pitch: float = -45.0
@export var third_person_pitch_range: Vector2 = Vector2(-70.0, -20.0)
@export var first_person_pitch_range: Vector2 = Vector2(-80.0, 80.0)
@export var mouse_sensitivity: float = 0.15
@export var transition_time: float = 0.25
@export var eye_height: float = 0.95

@onready var yaw: Node3D = $Yaw
@onready var pitch: Node3D = $Yaw/Pitch
@onready var spring_arm: SpringArm3D = $Yaw/Pitch/SpringArm3D
@onready var camera: Camera3D = $Yaw/Pitch/SpringArm3D/Camera3D

var mode: Mode = Mode.THIRD_PERSON
var pitch_degrees: float = -45.0
var peek_window: Node3D = null
var _tween: Tween


func _ready() -> void:
	yaw.position.y = eye_height
	spring_arm.spring_length = third_person_distance
	_set_pitch(third_person_pitch)
	camera.make_current()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if peek_window != null and is_instance_valid(peek_window):
		var flat: Vector3 = global_position - peek_window.global_position
		flat.y = 0.0
		if flat.length() > WindowArea.PEEK_MAX_DISTANCE:
			end_peek()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		yaw.rotate_y(deg_to_rad(-motion.relative.x * mouse_sensitivity))
		_set_pitch(pitch_degrees - motion.relative.y * mouse_sensitivity)
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.is_pressed() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_first_person() -> bool:
	return mode == Mode.FIRST_PERSON


func toggle_mode() -> void:
	set_mode(Mode.THIRD_PERSON if is_first_person() else Mode.FIRST_PERSON)


func set_mode(new_mode: Mode, animate: bool = true) -> void:
	if new_mode == mode:
		return
	mode = new_mode
	if mode == Mode.THIRD_PERSON:
		end_peek()
	var target_length: float = 0.0 if is_first_person() else third_person_distance
	var target_pitch: float = 0.0 if is_first_person() else third_person_pitch
	if _tween != null:
		_tween.kill()
	if animate and is_inside_tree():
		_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		_tween.tween_property(spring_arm, ^"spring_length", target_length, transition_time)
		_tween.tween_method(_set_pitch, pitch_degrees, target_pitch, transition_time)
	else:
		spring_arm.spring_length = target_length
		_set_pitch(target_pitch)
	mode_changed.emit(is_first_person())


## Horizontal movement basis: input is relative to where the camera looks.
func get_move_basis() -> Basis:
	return Basis(Vector3.UP, yaw.rotation.y)


## First person at the window's eye position, looking along the window's -Z.
func peek_through(window: Node3D) -> void:
	set_mode(Mode.FIRST_PERSON)
	peek_window = window
	yaw.global_position.y = window.global_position.y
	yaw.global_rotation.y = window.global_rotation.y
	_set_pitch(0.0)


func end_peek() -> void:
	if peek_window == null:
		return
	peek_window = null
	yaw.position.y = eye_height


func _set_pitch(degrees: float) -> void:
	var limits: Vector2 = first_person_pitch_range if is_first_person() else third_person_pitch_range
	# While blending from first person, the pitch may still be outside the third-person range.
	if _tween != null and _tween.is_running():
		limits = Vector2(minf(limits.x, degrees), maxf(limits.y, degrees))
	pitch_degrees = clampf(degrees, limits.x, limits.y)
	pitch.rotation_degrees.x = pitch_degrees
