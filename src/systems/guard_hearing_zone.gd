## Hearing area of the guard post (GDD §4.1, §6.6). Layer 5 `triggers`; a sound listener
## with its own reach: suspicious noises (doors, the whistle) whose origin is within
## min(hearing_radius, noise radius × reach_multiplier) put the post in alert mode for
## `alert_minutes` game minutes. Footsteps never alert it. Masking applies.
## Placed at `anchor_marker` (guard_post_spot_hearing_center) when it enters the tree;
## Stage 6 can tie `enabled` to Tiago being on duty.
class_name GuardHearingZone
extends Area3D

signal alert_started(origin: Vector3, source_type: StringName)
signal alert_ended()

const LISTENER_GROUP: StringName = &"sound_listeners"
const GROUP: StringName = &"guard_hearing_zones"
const LAYER_TRIGGERS: int = 1 << 4

## Farthest a noise can be heard from. Measured from the hearing centre: tavern doors
## 12 m, farm front 19.6 m, smithy 21.9 m are heard; bakery front 24.2 m, farm side 25 m,
## fruit stand 29.8 m, lumberjack 44 m and healer 65 m are not.
@export var hearing_radius: float = 23.5
## A noise is heard up to its own radius × this (a quiet, sneaky door carries less).
@export var reach_multiplier: float = 2.0
## Perceived loudness (after falloff over the reach and masking) needed to alert.
@export_range(0.0, 1.0) var alert_threshold: float = 0.02
@export var alert_minutes: float = 60.0
@export var alert_source_types: Array[StringName] = [&"door_open", &"door_close", &"door_force", &"whistle"]
@export var enabled: bool = true
@export var anchor_marker: StringName = &"guard_post_spot_hearing_center"

var alert_mode: bool = false
var last_alert_origin: Vector3 = Vector3.ZERO
var _alert_minutes_left: float = 0.0


func _init() -> void:
	collision_layer = LAYER_TRIGGERS
	collision_mask = 0
	monitoring = false
	monitorable = false
	add_to_group(LISTENER_GROUP)
	add_to_group(GROUP)


func _ready() -> void:
	if get_node_or_null(^"CollisionShape3D") == null:
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.name = "CollisionShape3D"
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = hearing_radius
		shape.shape = sphere
		add_child(shape)
	if not anchor_marker.is_empty():
		MarkerLookup.place_at(self, anchor_marker)
	TimeManager.time_advanced.connect(advance)


## Loudness of `noise` as the guard post hears it (0 = not heard).
func perceive(noise: NoiseEvent) -> float:
	if not enabled or not alert_source_types.has(noise.source_type):
		return 0.0
	var reach: float = minf(hearing_radius, noise.radius * reach_multiplier)
	return clampf(SoundSystem.attenuate(noise.intensity, noise.distance, reach) - noise.masking, 0.0, 1.0)


## SoundSystem listener callback.
func hear_noise(noise: NoiseEvent) -> void:
	if perceive(noise) > alert_threshold:
		raise_alert(noise.origin, noise.source_type)


func raise_alert(origin: Vector3, source_type: StringName) -> void:
	last_alert_origin = origin
	_alert_minutes_left = alert_minutes
	if not alert_mode:
		alert_mode = true
		alert_started.emit(origin, source_type)
	EventBus.guard_alerted.emit(origin, source_type)


func advance(game_minutes: float) -> void:
	if not alert_mode:
		return
	_alert_minutes_left -= game_minutes
	if _alert_minutes_left <= 0.0:
		alert_mode = false
		alert_ended.emit()
