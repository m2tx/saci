## An NPC's senses (GDD §8.4 D): a vision cone with line of sight (layer 1 blocks it),
## shorter at night and against a sneaking Saci, plus awake hearing as a sound listener.
## Sits at eye height under the NPC's Visual node, so it turns with the body.
## The brain turns it off while the NPC sleeps (the SleepComponent hears then).
class_name NpcPerception
extends Node3D

signal player_seen(player: Node3D)
signal noise_heard(noise: NoiseEvent)
## A hidden (dropped) item this NPC cares about came into view (GDD §4.3).
signal item_spotted(item: StealableItem)
## An open door of this NPC's own house came into view.
signal door_spotted(door: InteractiveDoor)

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
## Vision distance multiplier while the village is on alert (security level ≥ HEIGHTENED)
## and this NPC has been warned of it (see `warn`).
@export var alert_factor: float = 1.25
## Continuous sight needed before the Saci is noticed (real seconds).
@export var notice_seconds: float = 0.5
## How far a small item on the ground is noticed (day / night; twilight in between).
@export var item_view_distance_day: float = 6.0
@export var item_view_distance_night: float = 3.0
## Real seconds between two looks for dropped items.
@export var item_scan_seconds: float = 0.25
@export_range(0.0, 1.0) var hearing_threshold: float = 0.15
@export var suspicious_sounds: Array[StringName] = [
	&"door_open", &"door_close", &"door_force", &"whistle", &"landing", &"footstep",
	&"stone_impact",
]

var enabled: bool = true
## Heard that things are vanishing: noticed it, was told while chatting, or is Bia.
## Cleared when the village calms back to NORMAL.
var warned: bool = false
## Guards are always warned (the brain sets it).
var always_warned: bool = false
var seeing_player: bool = false
var last_seen_position: Vector3 = Vector3.ZERO
var _seen_time: float = 0.0
var _item_scan: float = 0.0
## Which dropped items this NPC notices (the brain sets it: any not already claimed).
var item_filter: Callable = func(_item: StealableItem) -> bool: return false
## Building this NPC is in now (empty outdoors); the brain sets it. Inside a building, the
## doors of another building are not heard (GDD §4.1).
var building_provider: Callable = func() -> String: return ""
## Building this NPC lives in (the brain sets it from the profile): its open doors are noticed.
var home_building: StringName = &""


func _init() -> void:
	add_to_group(LISTENER_GROUP)


func _ready() -> void:
	EventBus.alert_level_changed.connect(_on_alert_level_changed)


func warn() -> void:
	warned = true


func is_warned() -> bool:
	return warned or always_warned


func _physics_process(delta: float) -> void:
	_item_scan -= delta
	if enabled and _item_scan <= 0.0:
		_item_scan = item_scan_seconds
		var spotted: StealableItem = find_dropped_item()
		if spotted != null:
			item_spotted.emit(spotted)
		var door: InteractiveDoor = find_open_home_door()
		if door != null:
			door_spotted.emit(door)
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
	if WorldState.security_alert_level >= WorldState.AlertLevel.HEIGHTENED and is_warned():
		distance *= alert_factor
	# Rain hides the Saci a little (GDD §6.11).
	return distance * WeatherManager.get_view_factor()


func get_item_view_distance() -> float:
	var distance: float = item_view_distance_day
	match TimeManager.phase:
		TimeManager.DayPhase.NIGHT:
			distance = item_view_distance_night
		TimeManager.DayPhase.DAWN, TimeManager.DayPhase.DUSK:
			distance = (item_view_distance_day + item_view_distance_night) / 2.0
	return distance


## The nearest dropped item in view that `item_filter` accepts, or null.
func find_dropped_item() -> StealableItem:
	var best: StealableItem = null
	var best_distance: float = INF
	var distance_limit: float = get_item_view_distance()
	for node: Node in get_tree().get_nodes_in_group(StealableItem.ITEM_GROUP):
		var stealable: StealableItem = node as StealableItem
		if stealable == null or not stealable.dropped or stealable.is_queued_for_deletion() \
				or not stealable.is_inside_tree() or not item_filter.call(stealable):
			continue
		var target: Vector3 = stealable.global_position + Vector3.UP * 0.15
		if not is_in_cone(global_position, -global_basis.z, target, distance_limit, fov_degrees):
			continue
		var distance: float = global_position.distance_to(target)
		if distance < best_distance and has_line_of_sight(target):
			best = stealable
			best_distance = distance
	return best


## The nearest open door of `home_building` in view (middle of the doorway), or null.
func find_open_home_door() -> InteractiveDoor:
	if home_building.is_empty() or not is_inside_tree():
		return null
	var best: InteractiveDoor = null
	var best_distance: float = INF
	var distance_limit: float = get_view_distance(false)
	for node: Node in get_tree().get_nodes_in_group(InteractiveDoor.DOOR_GROUP):
		var door: InteractiveDoor = node as InteractiveDoor
		if door == null or not door.is_open() or door.building_id != home_building \
				or not door.is_inside_tree():
			continue
		var target: Vector3 = door.global_position + Vector3.UP * door.height * 0.5
		if not is_in_cone(global_position, -global_basis.z, target, distance_limit, fov_degrees):
			continue
		var distance: float = global_position.distance_to(target)
		if distance < best_distance and has_line_of_sight(target):
			best = door
			best_distance = distance
	return best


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
	if enabled and can_hear(noise) and noise.source_type in suspicious_sounds \
			and noise.perceived > hearing_threshold:
		noise_heard.emit(noise)


## Outdoors every noise carries; inside a building, another building's doors don't.
func can_hear(noise: NoiseEvent) -> bool:
	if noise.building_id.is_empty():
		return true
	var inside: String = building_provider.call()
	return inside.is_empty() or inside == String(noise.building_id)


func _on_alert_level_changed(level: int, _previous: int) -> void:
	if level == WorldState.AlertLevel.NORMAL:
		warned = false
