## The Saci's stone throw (GDD §4.5). Hold `throw_stone` to aim: a dotted arc and a ring
## on the ground show where the stone will land along the camera's direction (in third person
## the camera's pitch sets the landing distance linearly); release to throw. The Saci must
## hold a stone (picked up like any item, in the right hand: Stage 44); the throw takes it out of
## the hand. A cooldown separates throws. Created by SaciController._ready as its child.
class_name StoneThrower
extends Node3D

signal stone_thrown(stone: ThrownStone)

const LAYER_WORLD_STATIC: int = 1 << 0
## Launch point above the Saci's feet and ahead of it.
const LAUNCH_HEIGHT: float = 0.9
const LAUNCH_FORWARD: float = 0.25
## Path simulation (seconds).
const PATH_STEP: float = 0.04
const PATH_MAX_TIME: float = 3.0
const MAX_DOTS: int = 40
const AIM_COLOR: Color = Color(1.0, 0.9, 0.55, 0.85)

## Launch speed (m/s): at 45° the stone flies about 15 m.
@export var throw_speed: float = 12.0
## Elevation of the throw (degrees): y is the steepest throw (first person); x is unused.
@export var elevation_range: Vector2 = Vector2(8.0, 45.0)
## Third person: horizontal landing distance (m, from the launch point, on ground level with
## the Saci's feet) at the lowest and highest camera pitch, linear in between.
@export var distance_range: Vector2 = Vector2(4.0, 15.0)
## Real seconds between two throws.
@export var cooldown: float = 3.0

var saci: SaciController
var aiming: bool = false
## Landing point of the current aim (valid while aiming).
var aim_point: Vector3 = Vector3.ZERO
var path: PackedVector3Array = PackedVector3Array()
var _cooldown_timer: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _dots: MultiMeshInstance3D
var _ring: MeshInstance3D


func setup(owner_saci: SaciController) -> void:
	saci = owner_saci
	name = "StoneThrower"
	_build_visuals()


func _physics_process(delta: float) -> void:
	_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)
	if aiming and not has_stone():
		cancel_aim()  # the stone left the hand (laid down, stashed...)
	if aiming:
		refresh_aim()


func is_ready() -> bool:
	return _cooldown_timer <= 0.0


## True while the Saci holds something to throw.
func has_stone() -> bool:
	return saci != null and saci.carry != null and saci.carry.holds_throwable()


## Called every physics frame with whether the throw input is held: press starts the aim,
## release throws.
func update_input(held: bool) -> void:
	if held and not aiming:
		begin_aim()
	elif not held and aiming:
		release()


func begin_aim() -> bool:
	if not is_ready() or not has_stone():
		return false
	aiming = true
	refresh_aim()
	return true


func cancel_aim() -> void:
	aiming = false
	_set_visuals_visible(false)


## Throws along the current aim. Returns the stone (null when not aiming).
func release() -> ThrownStone:
	if not aiming:
		return null
	cancel_aim()
	return throw_now()


## Throws the held stone at once along the camera's aim (tests and the release).
func throw_now() -> ThrownStone:
	if not is_ready() or saci == null or not saci.is_inside_tree() or not has_stone():
		return null
	_cooldown_timer = cooldown
	saci.carry.take_out()
	var stone: ThrownStone = ThrownStone.new()
	stone.name = "ThrownStone"
	saci.get_parent().add_child(stone)
	stone.global_position = get_launch_origin()
	stone.linear_velocity = get_launch_velocity()
	saci.face_direction(get_aim_forward())
	stone_thrown.emit(stone)
	return stone


func refresh_aim() -> void:
	path = predict_path(get_launch_origin(), get_launch_velocity(), _gravity, PATH_STEP, PATH_MAX_TIME)
	var landing: Dictionary = find_landing(path)
	aim_point = landing.point
	_draw_aim(landing.index, landing.normal)


## Horizontal direction the camera looks along.
func get_aim_forward() -> Vector3:
	var yaw: float = saci.camera_rig.yaw.global_rotation.y
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD


func get_launch_origin() -> Vector3:
	return saci.global_position + Vector3.UP * LAUNCH_HEIGHT + get_aim_forward() * LAUNCH_FORWARD


func get_launch_velocity() -> Vector3:
	var rig: CameraRig = saci.camera_rig
	var elevation: float = elevation_for(rig.pitch_degrees, rig.is_first_person(), rig.third_person_pitch_range)
	return velocity_for(get_aim_forward(), elevation, throw_speed)


## Throw elevation (degrees) for a camera pitch. Third person: the pitch picks the landing
## distance (looking down steeply throws close, towards the horizon far) and the elevation is
## solved to reach it. First person: a little above the gaze.
func elevation_for(pitch: float, first_person: bool, third_person_range: Vector2) -> float:
	if first_person:
		return clampf(pitch + 12.0, -10.0, elevation_range.y)
	var t: float = clampf(inverse_lerp(third_person_range.x, third_person_range.y, pitch), 0.0, 1.0)
	var distance: float = lerpf(distance_range.x, distance_range.y, t)
	var elevation: float = elevation_for_distance(distance, LAUNCH_HEIGHT, throw_speed, _gravity)
	return clampf(elevation, -10.0, elevation_range.y)


## Low-arc elevation (degrees) that lands `distance` m away horizontally on ground `height` m
## below the launch point. Out of reach: 45° (the farthest throw).
static func elevation_for_distance(distance: float, height: float, speed: float, gravity: float) -> float:
	if distance <= 0.0:
		return 0.0
	# y(x) = x·tanθ − a·(1 + tan²θ) with a = g·x² / (2v²); solve y = −height for tanθ.
	var a: float = gravity * distance * distance / (2.0 * speed * speed)
	var discriminant: float = distance * distance - 4.0 * a * (a - height)
	if discriminant < 0.0:
		return 45.0
	return rad_to_deg(atan((distance - sqrt(discriminant)) / (2.0 * a)))


static func velocity_for(forward: Vector3, elevation_degrees: float, speed: float) -> Vector3:
	var flat: Vector3 = Vector3(forward.x, 0.0, forward.z).normalized()
	var angle: float = deg_to_rad(elevation_degrees)
	return (flat * cos(angle) + Vector3.UP * sin(angle)) * speed


## Ballistic positions every `step` seconds for up to `max_time` (no drag, like the body).
static func predict_path(origin: Vector3, velocity: Vector3, gravity: float, step: float,
		max_time: float) -> PackedVector3Array:
	var points: PackedVector3Array = PackedVector3Array()
	var t: float = 0.0
	while t <= max_time:
		points.append(origin + velocity * t + Vector3.DOWN * (0.5 * gravity * t * t))
		t += step
	return points


## First hit of the path against the static world: {point, normal, index} (index = last
## path point before the hit). Without a hit, the end of the path.
func find_landing(points: PackedVector3Array) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = saci.get_world_3d().direct_space_state
	for i: int in range(1, points.size()):
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(points[i - 1], points[i], LAYER_WORLD_STATIC)
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			return {"point": hit.position, "normal": hit.normal, "index": i - 1}
	return {"point": points[-1], "normal": Vector3.UP, "index": points.size() - 1}


func _build_visuals() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = AIM_COLOR
	var dot: SphereMesh = SphereMesh.new()
	dot.radius = 0.07
	dot.height = 0.14
	dot.radial_segments = 6
	dot.rings = 3
	dot.material = material
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = dot
	multimesh.instance_count = MAX_DOTS
	multimesh.visible_instance_count = 0
	_dots = MultiMeshInstance3D.new()
	_dots.name = "AimDots"
	_dots.multimesh = multimesh
	_dots.top_level = true
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dots)
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.6
	torus.rings = 24
	torus.ring_segments = 6
	torus.material = material
	_ring = MeshInstance3D.new()
	_ring.name = "AimRing"
	_ring.mesh = torus
	_ring.top_level = true
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_set_visuals_visible(false)


func _set_visuals_visible(value: bool) -> void:
	if _dots != null:
		_dots.visible = value
		_ring.visible = value


## Every other path point up to the landing as a dot; the ring flat on the hit surface.
func _draw_aim(last_index: int, normal: Vector3) -> void:
	if _dots == null:
		return
	_set_visuals_visible(true)
	var count: int = 0
	var i: int = 2
	while i <= last_index and count < MAX_DOTS:
		_dots.multimesh.set_instance_transform(count, Transform3D(Basis.IDENTITY, path[i]))
		count += 1
		i += 2
	_dots.multimesh.visible_instance_count = count
	var up: Vector3 = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var side: Vector3 = up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	_ring.global_transform = Transform3D(Basis(side, up, side.cross(up)), aim_point + up * 0.03)
