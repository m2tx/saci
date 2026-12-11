## A stone the Saci threw (GDD §4.5): flies under physics and, where it first hits the
## world, clacks and emits a `stone_impact` noise that draws the villagers who hear it.
## It hits only the static world (layer 1): NPCs and the Saci do not stop it. Once it has come
## to rest it lies there as a stone to pick up again (StoneSpots.spawn_loose, Stage 44).
class_name ThrownStone
extends RigidBody3D

signal landed(point: Vector3)
## It came to rest and was replaced by a stone lying on the ground.
signal settled(stone: StealableItem)

const IMPACT_NOISE: StringName = &"stone_impact"
const LAYER_WORLD_STATIC: int = 1 << 0
const RADIUS: float = 0.06
const STONE_SCENE: String = "res://assets/models/props/stone.glb"
## The stone model's centre above its origin (generate_props.py STONE_CENTER_Z).
const MODEL_CENTER: float = 0.045
## Below this height it fell out of the world.
const LOST_BELOW: float = -10.0
const HIT_SOUNDS: Array[String] = ["res://assets/audio/stone_hit_0.wav", "res://assets/audio/stone_hit_1.wav"]

@export var impact_noise_radius: float = 14.0
@export_range(0.0, 1.0) var impact_noise_intensity: float = 0.7
## Real seconds a stone may fly without touching anything before it is lost.
@export var lifetime: float = 6.0
## Real seconds after the first touch before it lies still for good (if it has not gone to
## sleep earlier).
@export var settle_seconds: float = 1.5

var has_landed: bool = false
var impact_point: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _landed_age: float = 0.0
var _hit_player: AudioStreamPlayer3D


func _init() -> void:
	collision_layer = 0
	collision_mask = LAYER_WORLD_STATIC
	mass = 0.3
	# No drag, so it flies the arc StoneThrower.predict_path shows.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 1
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = RADIUS
	shape.shape = sphere
	add_child(shape)
	var mesh: Node3D = (load(STONE_SCENE) as PackedScene).instantiate()
	mesh.name = "Mesh"
	mesh.position.y = -MODEL_CENTER
	add_child(mesh)
	_hit_player = AudioStreamPlayer3D.new()
	_hit_player.name = "HitSound"
	_hit_player.bus = SaciController.EFFECTS_BUS
	_hit_player.unit_size = 6.0
	_hit_player.max_distance = 35.0
	add_child(_hit_player)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_age += delta
	if global_position.y < LOST_BELOW or (not has_landed and _age >= lifetime):
		queue_free()
		return
	if has_landed:
		_landed_age += delta
		if sleeping or _landed_age >= settle_seconds:
			settle()


## Lies down for good: a stone to pick up where it stopped (freed when there is no StoneSpots).
func settle() -> StealableItem:
	if is_queued_for_deletion():
		return null
	var spots: StoneSpots = StoneSpots.find_in(get_tree()) if is_inside_tree() else null
	var stone: StealableItem = null
	if spots != null:
		stone = spots.spawn_loose(_ground_below(), randf() * TAU)
	queue_free()
	settled.emit(stone)
	return stone


func _ground_below() -> Vector3:
	var from: Vector3 = global_position + Vector3.UP * 0.2
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.5, LAYER_WORLD_STATIC)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else global_position + Vector3.DOWN * RADIUS


## First touch of the world: the noise and the clack (later bounces are silent).
func land(point: Vector3) -> void:
	if has_landed:
		return
	has_landed = true
	impact_point = point
	EventBus.noise_emitted.emit(point, impact_noise_radius, impact_noise_intensity, IMPACT_NOISE)
	_hit_player.stream = load(HIT_SOUNDS.pick_random())
	_hit_player.pitch_scale = randf_range(0.9, 1.1)
	_hit_player.play()
	landed.emit(point)


func _on_body_entered(_body: Node) -> void:
	land(global_position)
