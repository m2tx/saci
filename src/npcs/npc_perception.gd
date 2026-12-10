## An NPC's senses (GDD §8.4 D): a vision cone with line of sight (layer 1 blocks it),
## shorter at night and against a sneaking Saci, plus awake hearing as a sound listener.
## Sits at eye height under the NPC's Visual node, so it turns with the body.
## The brain turns it off while the NPC sleeps (the SleepComponent hears then).
class_name NpcPerception
extends Node3D

signal player_seen(player: Node3D)
signal noise_heard(noise: NoiseEvent)

const LISTENER_GROUP: StringName = &"sound_listeners"
const PLAYER_GROUP: StringName = &"player"
const LAYER_WORLD_STATIC: int = 1 << 0
## Height of the Saci's chest above its origin (line-of-sight target).
const PLAYER_CHEST: float = 0.6

@export var view_distance_day: float = 14.0
@export var view_distance_twilight: float = 10.0
@export var view_distance_night: float = 6.0
@export var fov_degrees: float = 110.0
## Vision distance multiplier against a sneaking Saci.
@export_range(0.0, 1.0) var sneak_factor: float = 0.6
## Vision distance multiplier while the village is on alert (security level ≥ HEIGHTENED).
@export var alert_factor: float = 1.25
## Continuous sight needed before the Saci is noticed (real seconds).
@export var notice_seconds: float = 0.5
@export_range(0.0, 1.0) var hearing_threshold: float = 0.15
@export var suspicious_sounds: Array[StringName] = [
	&"door_open", &"door_close", &"door_force", &"whistle", &"landing", &"footstep",
	&"stone_impact",
]

var enabled: bool = true
var seeing_player: bool = false
var last_seen_position: Vector3 = Vector3.ZERO
var _seen_time: float = 0.0


func _init() -> void:
	add_to_group(LISTENER_GROUP)


func _physics_process(delta: float) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
	seeing_player = enabled and player != null and can_see(player)
	if not seeing_player:
		_seen_time = 0.0
		return
	last_seen_position = player.global_position
	_seen_time += delta
	if _seen_time >= notice_seconds:
		player_seen.emit(player)


func get_view_distance(sneaking: bool) -> float:
	var distance: float = view_distance_for(TimeManager.phase, sneaking)
	if WorldState.security_alert_level >= WorldState.AlertLevel.HEIGHTENED:
		distance *= alert_factor
	# Rain hides the Saci a little (GDD §6.11).
	return distance * WeatherManager.get_view_factor()


func view_distance_for(phase: int, sneaking: bool) -> float:
	var distance: float = view_distance_day
	match phase:
		TimeManager.DayPhase.NIGHT:
			distance = view_distance_night
		TimeManager.DayPhase.DAWN, TimeManager.DayPhase.DUSK:
			distance = view_distance_twilight
	return distance * (sneak_factor if sneaking else 1.0)


func can_see(player: Node3D) -> bool:
	var sneaking: bool = player.has_method(&"is_sneaking") and player.call(&"is_sneaking")
	var target: Vector3 = player.global_position + Vector3.UP * PLAYER_CHEST
	if not is_in_cone(global_position, -global_basis.z, target, get_view_distance(sneaking), fov_degrees):
		return false
	return has_line_of_sight(target)


## Pure cone test (horizontal angle, 3D distance).
static func is_in_cone(eye: Vector3, forward: Vector3, point: Vector3, distance: float, fov: float) -> bool:
	var to_point: Vector3 = point - eye
	if to_point.length() > distance:
		return false
	var flat_to: Vector2 = Vector2(to_point.x, to_point.z)
	var flat_forward: Vector2 = Vector2(forward.x, forward.z)
	if flat_to.length_squared() < 0.0001:
		return true
	if flat_forward.length_squared() < 0.0001:
		return false
	return flat_forward.normalized().dot(flat_to.normalized()) >= cos(deg_to_rad(fov / 2.0))


func has_line_of_sight(point: Vector3) -> bool:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, point, LAYER_WORLD_STATIC)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## SoundSystem listener callback (awake hearing).
func hear_noise(noise: NoiseEvent) -> void:
	if enabled and noise.source_type in suspicious_sounds and noise.perceived > hearing_threshold:
		noise_heard.emit(noise)
