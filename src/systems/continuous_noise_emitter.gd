## A steady sound source (anvil by day, tavern at night) that masks other noises
## around it (GDD §8.4 C). Toggled by a schedule of game-hour periods, or by hand.
## Placed at `anchor_marker` when it enters the tree. With `required_item_id` it stays
## silent while that item is missing (no hammer, no anvil).
class_name ContinuousNoiseEmitter
extends Node3D

const GROUP: StringName = &"continuous_noise_emitters"

signal active_changed(active: bool)

@export var radius: float = 12.0
## Attenuation subtracted from noises at the emitter; falls off linearly to 0 at `radius`.
@export_range(0.0, 1.0) var masking_strength: float = 0.4
## Active periods in game hours: x = start, y = end (end < start wraps past midnight).
@export var active_periods: Array[Vector2] = []
## When false, `active` is only changed through set_active (e.g. by an NPC brain).
@export var follow_schedule: bool = true
@export var anchor_marker: StringName
@export var anchor_offset: Vector3 = Vector3.ZERO
## Tool the sound needs (e.g. &"smith_hammer"); empty = none.
@export var required_item_id: StringName

var active: bool = false


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	if not anchor_marker.is_empty():
		MarkerLookup.place_at(self, anchor_marker, anchor_offset)
	TimeManager.hour_changed.connect(_on_hour_changed)
	if not required_item_id.is_empty():
		EventBus.item_stolen.connect(func(_id: StringName) -> void: refresh())
		EventBus.item_replaced.connect(func(_id: StringName) -> void: refresh())
		EventBus.item_returned.connect(func(_id: StringName, _by: StringName, _owner: StringName) -> void: refresh())
	refresh()


## Follows the schedule (when `follow_schedule`) and the required tool.
func refresh() -> void:
	if follow_schedule:
		set_active(is_scheduled_at(TimeManager.get_hour_float()) and not is_tool_missing())
	elif is_tool_missing():
		set_active(false)


func is_tool_missing() -> bool:
	return not required_item_id.is_empty() and WorldState.is_item_missing(required_item_id)


func set_active(value: bool) -> void:
	if value == active:
		return
	active = value
	active_changed.emit(active)


func is_scheduled_at(hour: float) -> bool:
	for period: Vector2 in active_periods:
		if period.x <= period.y:
			if hour >= period.x and hour < period.y:
				return true
		elif hour >= period.x or hour < period.y:
			return true
	return false


## Masking this emitter applies at `point` (0 when inactive or out of range).
func masking_at(point: Vector3) -> float:
	if not active or radius <= 0.0:
		return 0.0
	var distance: float = global_position.distance_to(point) if is_inside_tree() else position.distance_to(point)
	return masking_strength * clampf(1.0 - distance / radius, 0.0, 1.0)


func _on_hour_changed(_hour: int) -> void:
	refresh()
