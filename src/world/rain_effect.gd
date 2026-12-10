## Falling rain around the active camera while WeatherManager says it rains (GDD §6.11).
## The streaks are built at runtime; the node follows the camera so the shower is
## everywhere the player looks without covering the whole map.
class_name RainEffect
extends Node3D

const AREA_HALF_SIZE: float = 16.0
const HEIGHT_ABOVE_CAMERA: float = 9.0
const FALL_SPEED: float = 16.0

var rain: GPUParticles3D
var collision: GPUParticlesCollisionHeightField3D


func _ready() -> void:
	_build()
	WeatherManager.weather_changed.connect(_on_weather_changed)
	_on_weather_changed(WeatherManager.weather)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		global_position = camera.global_position + Vector3.UP * HEIGHT_ABOVE_CAMERA


func _on_weather_changed(weather: int) -> void:
	var raining: bool = weather == WeatherManager.Weather.RAIN
	rain.emitting = raining
	collision.visible = raining
	set_process(raining)
	if raining:
		_process(0.0)


func _build() -> void:
	rain = GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 4000
	rain.lifetime = 1.4
	rain.preprocess = 1.0
	rain.local_coords = false
	rain.emitting = false
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.visibility_aabb = AABB(Vector3(-AREA_HALF_SIZE - 4.0, -HEIGHT_ABOVE_CAMERA - 20.0, -AREA_HALF_SIZE - 4.0),
		Vector3(2.0 * AREA_HALF_SIZE + 8.0, HEIGHT_ABOVE_CAMERA + 24.0, 2.0 * AREA_HALF_SIZE + 8.0))
	var process: ParticleProcessMaterial = ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(AREA_HALF_SIZE, 0.5, AREA_HALF_SIZE)
	process.direction = Vector3(0.08, -1.0, 0.03)
	process.spread = 2.0
	process.initial_velocity_min = FALL_SPEED * 0.9
	process.initial_velocity_max = FALL_SPEED * 1.1
	process.gravity = Vector3.ZERO
	# Drops disappear when they reach the ground or a roof.
	process.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	rain.process_material = process
	var streak: QuadMesh = QuadMesh.new()
	streak.size = Vector2(0.015, 0.45)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	material.albedo_color = Color(0.75, 0.8, 0.88, 0.3)
	# Streaks right in front of the lens would read as white sticks: fade them in.
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 0.5
	material.distance_fade_max_distance = 4.0
	streak.material = material
	rain.draw_pass_1 = streak
	add_child(rain)
	# Heightfield of the ground and roofs under the camera, so drops stop there.
	collision = GPUParticlesCollisionHeightField3D.new()
	collision.name = "RainCollision"
	collision.size = Vector3(2.0 * AREA_HALF_SIZE + 8.0, 40.0, 2.0 * AREA_HALF_SIZE + 8.0)
	collision.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	collision.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	collision.follow_camera_enabled = true
	add_child(collision)
