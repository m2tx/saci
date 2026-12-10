## A stone the Saci threw (GDD §4.5): flies under physics and, where it first hits the
## world, clacks and emits a `stone_impact` noise that draws the villagers who hear it.
## It hits only the static world (layer 1): NPCs and the Saci do not stop it.
class_name ThrownStone
extends RigidBody3D

signal landed(point: Vector3)

const IMPACT_NOISE: StringName = &"stone_impact"
const LAYER_WORLD_STATIC: int = 1 << 0
const RADIUS: float = 0.06
const HIT_SOUNDS: Array[String] = ["res://assets/audio/stone_hit_0.wav", "res://assets/audio/stone_hit_1.wav"]

@export var impact_noise_radius: float = 14.0
@export_range(0.0, 1.0) var impact_noise_intensity: float = 0.7
## Real seconds before the stone disappears.
@export var lifetime: float = 6.0

var has_landed: bool = false
var impact_point: Vector3 = Vector3.ZERO
var _age: float = 0.0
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
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.name = "Mesh"
	var sphere_mesh: SphereMesh = SphereMesh.new()
	sphere_mesh.radius = RADIUS * 1.15
	sphere_mesh.height = RADIUS * 1.6
	sphere_mesh.radial_segments = 8
	sphere_mesh.rings = 4
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.43, 0.4)
	material.roughness = 0.95
	sphere_mesh.material = material
	mesh.mesh = sphere_mesh
	mesh.scale = Vector3(1.0, 1.0, 0.85)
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
	if _age >= lifetime:
		queue_free()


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
