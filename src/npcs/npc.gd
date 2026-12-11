## A villager's body (GDD §5): the profile's rigged model (NpcAppearance), moved along
## the navmesh by a NavigationAgent3D. Decisions live in the NPCBrain child.
## Layer 3 `npcs`, mask 1 `world_static`: NPCs ignore door panels (layer 4) and each other.
class_name Npc
extends CharacterBody3D

signal arrived()

const GROUP: StringName = &"npcs"
const FLOOR_Y: float = 0.05
const MAX_STUCK_WARPS: int = 5
const NAV_PROBE: Vector3 = Vector3(1000.0, 0.0, 1000.0)
## Depth of the model behind its origin: raises the lying body so its back rests on the spot.
const LYING_BACK_HEIGHT: float = 0.2
## Half the villager's height: from the feet (model origin) to the middle of the body.
const LYING_CENTER_OFFSET: float = 0.8

@export var profile: NpcProfile
@export var walk_speed: float = 2.2
@export var run_speed: float = 3.8
@export var turn_speed: float = 10.0
## Stamina seconds regained per real second while not running (GDD §4.4).
@export var stamina_recovery_rate: float = 0.5
## Real seconds an NPC stands still, bent over twice (the `tired` clip), when its stamina
## runs out; then it follows at walk speed.
@export var catch_breath_seconds: float = 2.0
## Moving this long without covering `stuck_distance` warps to the next path point;
## after MAX_STUCK_WARPS the move counts as arrived.
@export var stuck_seconds: float = 4.0
@export var stuck_distance: float = 0.3

@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var visual: Node3D = $Visual
@onready var body_shape: CollisionShape3D = $CollisionShape3D
@onready var sleep: SleepComponent = $SleepComponent
@onready var perception: NpcPerception = $Visual/Perception
@onready var appearance: NpcAppearance = $Visual/Appearance
@onready var brain: NPCBrain = $NPCBrain

var npc_id: StringName = &""
var moving: bool = false
var running: bool = false
var lying: bool = false
## Real seconds of running left (full = profile.stamina_seconds).
var stamina: float = 5.0
## Out of breath: walks even when running, until stamina is full again.
var winded: bool = false
## Seconds left of the out-of-breath pause (0 = not catching breath).
var _catching_breath: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _stuck_timer: float = 0.0
var _stuck_origin: Vector3 = Vector3.ZERO
var _stuck_warps: int = 0
var _clearing: VillageClearing
## Chatter, snoring and work sounds (created in _ready).
var voice: NpcVoice


func _ready() -> void:
	add_to_group(GROUP)
	if profile != null:
		npc_id = profile.id
		stamina = profile.stamina_seconds
		sleep.profile = profile
		sleep.npc_id = profile.id
		appearance.apply(profile, self)
	voice = NpcVoice.new()
	voice.name = "Voice"
	add_child(voice)
	voice.setup(self)
	brain.setup(self)
	brain.search_paused.connect(appearance.play_irritated)


func _physics_process(delta: float) -> void:
	if lying:
		velocity = Vector3.ZERO
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	update_stamina(delta)
	var pausing: bool = is_catching_breath()
	_catching_breath = maxf(_catching_breath - delta, 0.0)
	var horizontal: Vector3 = Vector3.ZERO
	if moving and is_navigation_ready():
		# Query the next point first: it (re)builds the path after a new target, so
		# is_navigation_finished() is not stale.
		var next_point: Vector3 = agent.get_next_path_position()
		if agent.is_navigation_finished():
			_finish_move()
		else:
			var to_next: Vector3 = next_point - global_position
			to_next.y = 0.0
			if to_next.length_squared() > 0.0001:
				if not pausing:
					horizontal = to_next.normalized() * get_move_speed()
				face_direction(to_next, delta)
			if not pausing:
				_update_stuck(delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()


## Current ground speed: run while there is stamina, otherwise walk.
func get_move_speed() -> float:
	return run_speed if is_sprinting() else walk_speed


## Running and not out of breath.
func is_sprinting() -> bool:
	return running and not winded


func get_max_stamina() -> float:
	return profile.stamina_seconds if profile != null else 5.0


## Drains stamina while sprinting; refills it otherwise. Empty → winded until full again.
func update_stamina(delta: float) -> void:
	var max_stamina: float = get_max_stamina()
	if moving and is_sprinting():
		stamina = maxf(stamina - delta, 0.0)
		if stamina <= 0.0:
			winded = true
			_catching_breath = catch_breath_seconds
	else:
		stamina = minf(stamina + stamina_recovery_rate * delta, max_stamina)
		if stamina >= max_stamina:
			winded = false


## Standing still, bent over, right after the stamina ran out.
func is_catching_breath() -> bool:
	return _catching_breath > 0.0


func get_clearing() -> VillageClearing:
	if not is_instance_valid(_clearing):
		_clearing = VillageClearing.find(self)
	return _clearing


## Other awake villagers chatting (socializing) within `radius` of this one.
func socializing_neighbours(radius: float) -> Array[Npc]:
	var found: Array[Npc] = []
	if not is_inside_tree():
		return found
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other: Npc = node as Npc
		if other == null or other == self or other.sleep.asleep or other.brain == null:
			continue
		if other.brain.is_socializing() and other.global_position.distance_to(global_position) <= radius:
			found.append(other)
	return found


func is_in_forest() -> bool:
	var clearing: VillageClearing = get_clearing()
	return clearing != null and clearing.is_in_forest(global_position)


## True once the map has synced a region: before that, closest-point queries return
## Vector3.ZERO even for a far probe.
func is_navigation_ready() -> bool:
	if not is_inside_tree():
		return false
	var map: RID = agent.get_navigation_map()
	return NavigationServer3D.map_get_iteration_id(map) > 0 \
		and NavigationServer3D.map_get_closest_point(map, NAV_PROBE) != Vector3.ZERO


## Walks (or runs) to the navmesh point nearest to `point` (markers may sit on furniture).
func navigate_to(point: Vector3, run: bool = false) -> void:
	running = run
	agent.target_position = Vector3(point.x, FLOOR_Y, point.z)
	if not moving:
		_stuck_timer = 0.0
		_stuck_warps = 0
		_stuck_origin = global_position
	moving = true


func stop() -> void:
	moving = false
	running = false
	_catching_breath = 0.0
	velocity.x = 0.0
	velocity.z = 0.0


## Nearest walkable point (the point itself when the navigation map is not ready).
func floor_point(point: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(point.x, FLOOR_Y, point.z)
	if not is_navigation_ready():
		return flat
	return NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), flat)


func teleport_to(point: Vector3) -> void:
	stop()
	global_position = floor_point(point)
	velocity = Vector3.ZERO


## Lies on a bed (or sits on the guard's seat) at `spot`: no physics, body on its back
## with the head towards the spot's -Z (the pillow end) and the back on the mattress.
func lie_down(spot: Node3D) -> void:
	stop()
	lying = true
	body_shape.disabled = true
	global_position = spot.global_position + Vector3.UP * 0.1
	visual.rotation = Vector3(PI / 2.0, spot.global_rotation.y + PI, 0.0)
	# The model's origin is at its feet: slide it so the middle of the body is on the spot.
	var to_feet: Vector3 = Vector3(spot.global_basis.z.x, 0.0, spot.global_basis.z.z).normalized()
	visual.position = Vector3(0.0, LYING_BACK_HEIGHT, 0.0) + to_feet * LYING_CENTER_OFFSET


func get_up() -> void:
	if not lying:
		return
	lying = false
	body_shape.disabled = false
	visual.rotation = Vector3(0.0, visual.rotation.y, 0.0)
	visual.position = Vector3.ZERO
	global_position = floor_point(global_position)


func face_direction(direction: Vector3, delta: float = 1.0) -> void:
	if direction.length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-direction.x, -direction.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func face_point(point: Vector3) -> void:
	face_direction(point - global_position)


func get_facing() -> Vector3:
	return -visual.global_basis.z


func _finish_move() -> void:
	stop()
	arrived.emit()


func _update_stuck(delta: float) -> void:
	_stuck_timer += delta
	if _stuck_timer < stuck_seconds:
		return
	var progress: float = global_position.distance_to(_stuck_origin)
	_stuck_timer = 0.0
	_stuck_origin = global_position
	if progress < stuck_distance:
		# Snagged on a corner: hop to the next path point rather than give up.
		_stuck_warps += 1
		if _stuck_warps > MAX_STUCK_WARPS:
			_finish_move()
		else:
			global_position = floor_point(agent.get_next_path_position())
