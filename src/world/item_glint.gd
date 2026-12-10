## A subtle mark on stealable items (GDD §4.3): a small star that twinkles for an instant
## every few seconds, only while the Saci is close. It is not visible from across the
## village, so finding things still means looking around. Added by StealableItem; it is
## freed with the item when the Saci picks it up.
class_name ItemGlint
extends Node3D

## The Saci must be this close (m) for the glint to show.
@export var glint_distance: float = 7.0
## Seconds between twinkles, and how long one lasts.
@export var period: float = 3.0
@export var flash_seconds: float = 0.45
## Size (m) of the star at the peak of a twinkle.
@export var star_size: float = 0.32
@export var color: Color = Color(1.0, 0.95, 0.7)

## True while the Saci is near enough (the star may still be between twinkles).
var near: bool = false
var _time: float = 0.0
var _star: Node3D


func _ready() -> void:
	# Random phase: items never twinkle in step.
	_time = randf() * period
	_star = _build_star()
	add_child(_star)
	_star.visible = false


## Raises the glint above the top of `model` (its meshes' bounding box).
func fit_above(model: Node3D) -> void:
	var top: float = 0.2
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		var box: AABB = mesh.transform * mesh.get_aabb()
		top = maxf(top, box.end.y)
	position = Vector3(0.0, top + 0.05, 0.0)


## Brightness of the twinkle at `time` seconds (0 between twinkles, 1 at the peak).
func flash_at(time: float) -> float:
	var t: float = fposmod(time, period)
	if t >= flash_seconds:
		return 0.0
	return sin(t / flash_seconds * PI)


func is_player_near() -> bool:
	if not is_inside_tree():
		return false
	var player: Node3D = get_tree().get_first_node_in_group(SaciController.PLAYER_GROUP) as Node3D
	return player != null and player.global_position.distance_to(global_position) <= glint_distance


func _process(delta: float) -> void:
	_time += delta
	near = is_player_near()
	var flash: float = flash_at(_time) if near else 0.0
	_star.visible = flash > 0.0
	if _star.visible:
		_star.scale = Vector3.ONE * flash


func _build_star() -> Node3D:
	var star: Node3D = Node3D.new()
	star.name = "Star"
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 32
	texture.height = 32
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.no_depth_test = false
	material.albedo_texture = texture
	material.albedo_color = color
	# Two thin crossed streaks and a soft core make a four-pointed star.
	for size: Vector2 in [Vector2(star_size, star_size * 0.12), Vector2(star_size * 0.12, star_size),
			Vector2(star_size * 0.35, star_size * 0.35)]:
		var quad: QuadMesh = QuadMesh.new()
		quad.size = size
		var part: MeshInstance3D = MeshInstance3D.new()
		part.mesh = quad
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		star.add_child(part)
	return star
