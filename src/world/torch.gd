## A fire torch (GDD §6.11): the village has no electricity, so its posts burn torches.
## Lit at dusk and night, out by day. Rain douses exposed torches; a doused torch stays
## dark, even at the next dusk, until the guard relights it (NPCBrain, LIGHT_TORCHES).
## The origin is the flame's base (the bowl of a torch_post). The light, the flame
## particles and the ember core are built at runtime.
class_name Torch
extends Node3D

const GROUP: StringName = &"torches"
const TimeManagerScript: GDScript = preload("res://src/autoload/time_manager.gd")
const FLAME_COLOR: Color = Color(1.0, 0.55, 0.15)
const LIGHT_COLOR: Color = Color(1.0, 0.62, 0.28)

signal doused_changed(doused: bool)

@export var light_range: float = 10.0
@export var light_energy: float = 1.6
@export var flame_scale: float = 1.0
## Out in the open: rain puts it out.
@export var exposed: bool = true
## How much the light energy wobbles (0 = steady).
@export_range(0.0, 1.0) var flicker: float = 0.25
## Lit at dusk and night only. Off: burns at any hour until doused (e.g. the cave fire).
@export var follows_day_night: bool = true
## In the guard's relighting round (group `torches`). Off for fires he never tends.
@export var in_village_round: bool = true

var light: OmniLight3D
var flame: GPUParticles3D
var ember: MeshInstance3D
var doused: bool = false
var lit: bool = false
var _night: bool = false
var _noise: FastNoiseLite
var _time: float = 0.0


func _ready() -> void:
	if in_village_round:
		add_to_group(GROUP)
	_build()
	_unshadow_post()
	TimeManager.day_phase_changed.connect(update_for_phase)
	WeatherManager.weather_changed.connect(_on_weather_changed)
	update_for_phase(TimeManager.phase)
	if WeatherManager.is_raining():
		_on_weather_changed(WeatherManager.weather)


## Night-time state from the day phase: burning at dusk and night unless doused.
func update_for_phase(phase: int) -> void:
	_night = phase == TimeManagerScript.DayPhase.DUSK or phase == TimeManagerScript.DayPhase.NIGHT
	_refresh()


## Puts the torch out until relight(). Returns false if it was already doused.
func douse() -> bool:
	if doused:
		return false
	doused = true
	_refresh()
	doused_changed.emit(true)
	return true


func relight() -> bool:
	if not doused:
		return false
	doused = false
	_refresh()
	doused_changed.emit(false)
	return true


## Rain puts out exposed torches, by day too: they stay dark until relit.
func _on_weather_changed(weather: int) -> void:
	if exposed and weather == WeatherManager.Weather.RAIN:
		douse()


func _refresh() -> void:
	lit = (_night or not follows_day_night) and not doused
	if light != null:
		light.visible = lit
		flame.emitting = lit
		flame.visible = lit
		ember.visible = lit
	set_process(lit)


func _process(delta: float) -> void:
	_time += delta
	var wobble: float = _noise.get_noise_1d(_time * 60.0)  # -1..1
	light.light_energy = light_energy * (1.0 + flicker * wobble)


func _build() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = int(absf(global_position.x * 73.0 + global_position.z * 31.0)) if is_inside_tree() else 0
	_noise.frequency = 0.08

	light = OmniLight3D.new()
	light.name = "Light"
	light.position = Vector3.UP * 0.35 * flame_scale
	light.omni_range = light_range
	light.light_color = LIGHT_COLOR
	light.light_energy = light_energy
	light.shadow_enabled = true
	add_child(light)

	ember = MeshInstance3D.new()
	ember.name = "Ember"
	var core: SphereMesh = SphereMesh.new()
	core.radius = 0.08 * flame_scale
	core.height = 0.12 * flame_scale
	var core_material: StandardMaterial3D = StandardMaterial3D.new()
	core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_material.albedo_color = Color(1.0, 0.75, 0.3)
	core_material.emission_enabled = true
	core_material.emission = FLAME_COLOR
	core_material.emission_energy_multiplier = 3.0
	core.material = core_material
	ember.mesh = core
	ember.position = Vector3.UP * 0.04
	ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ember)

	flame = GPUParticles3D.new()
	flame.name = "Flame"
	flame.amount = 24
	flame.lifetime = 0.55
	flame.local_coords = false
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.visibility_aabb = AABB(Vector3(-0.5, -0.2, -0.5), Vector3(1.0, 1.5, 1.0))
	var process: ParticleProcessMaterial = ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.07 * flame_scale
	process.direction = Vector3.UP
	process.spread = 12.0
	process.initial_velocity_min = 0.5 * flame_scale
	process.initial_velocity_max = 0.9 * flame_scale
	process.gravity = Vector3(0.0, 0.6, 0.0)
	process.damping_min = 0.5
	process.damping_max = 1.0
	process.scale_min = 0.7
	process.scale_max = 1.1
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.1))
	var shrink_texture: CurveTexture = CurveTexture.new()
	shrink_texture.curve = shrink
	process.scale_curve = shrink_texture
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	ramp.set_color(1, Color(0.8, 0.15, 0.02, 0.0))
	ramp.add_point(0.45, Color(1.0, 0.45, 0.08, 0.9))
	var ramp_texture: GradientTexture1D = GradientTexture1D.new()
	ramp_texture.gradient = ramp
	process.color_ramp = ramp_texture
	flame.process_material = process
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.22, 0.3) * flame_scale
	var quad_material: StandardMaterial3D = StandardMaterial3D.new()
	quad_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad_material.vertex_color_use_as_albedo = true
	quad_material.albedo_texture = _flame_texture()
	quad.material = quad_material
	flame.draw_pass_1 = quad
	add_child(flame)


## The post's bowl, right under the flame, would throw a dark disc on the ground: the
## meshes of the torch's parent (its post) cast no shadow.
func _unshadow_post() -> void:
	var post: Node = get_parent()
	if post == null:
		return
	for child: Node in post.get_children():
		var mesh: MeshInstance3D = child as MeshInstance3D
		if mesh != null:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Soft round sprite: bright centre fading to transparent.
static func _flame_texture() -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.6)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 32
	texture.height = 32
	return texture
