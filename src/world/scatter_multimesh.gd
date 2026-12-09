## Many copies of one mesh (thicket trees, bushes, distant canopy) drawn as a MultiMesh
## (Stage 12). tools/build_main_world.gd runs headless, where a MultiMesh's instance data
## lives in a dummy renderer and is not saved, so the instances are stored here and the
## MultiMesh is filled when the node enters the tree.
class_name ScatterMultiMesh
extends MultiMeshInstance3D

## Model whose first MeshInstance3D is drawn (a glb); empty to use `mesh` instead.
@export_file("*.glb") var source_scene: String = ""
@export var mesh: Mesh
## MultiMesh.buffer layout: per instance a 3x4 row-major transform (12 floats), then
## RGBA when `use_colors` is on.
@export var buffer: PackedFloat32Array = PackedFloat32Array()
@export var use_colors: bool = false

static var _scene_meshes: Dictionary[String, Mesh] = {}


func _ready() -> void:
	var data: MultiMesh = MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_colors = use_colors
	data.mesh = get_mesh()
	data.instance_count = get_instance_count()
	data.buffer = buffer
	multimesh = data


func get_mesh() -> Mesh:
	if source_scene.is_empty():
		return mesh
	if not _scene_meshes.has(source_scene):
		var instance: Node = (load(source_scene) as PackedScene).instantiate()
		var found: Array[Node] = instance.find_children("*", "MeshInstance3D", true, false)
		_scene_meshes[source_scene] = (found[0] as MeshInstance3D).mesh
		instance.free()
	return _scene_meshes[source_scene]


func get_instance_count() -> int:
	return buffer.size() / (16 if use_colors else 12)


func get_instance_transform(index: int) -> Transform3D:
	var o: int = index * (16 if use_colors else 12)
	var b: PackedFloat32Array = buffer
	return Transform3D(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]),
		Vector3(b[o + 2], b[o + 6], b[o + 10]), Vector3(b[o + 3], b[o + 7], b[o + 11]))


## One instance's floats in the `buffer` layout (append them to a buffer).
static func instance_floats(xform: Transform3D, color: Variant = null) -> PackedFloat32Array:
	var b: Basis = xform.basis
	var floats: PackedFloat32Array = PackedFloat32Array([
		b.x.x, b.y.x, b.z.x, xform.origin.x, b.x.y, b.y.y, b.z.y, xform.origin.y,
		b.x.z, b.y.z, b.z.z, xform.origin.z])
	if color is Color:
		var c: Color = color
		floats.append_array(PackedFloat32Array([c.r, c.g, c.b, c.a]))
	return floats
