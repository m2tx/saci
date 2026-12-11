class_name CharacterLook
extends RefCounted
## Stage 39: close-range polish for the character materials. A soft rim light lifts the
## silhouettes from the background, and roughness per material makes eyes glossy and brass and
## metal shine. Fixed materials are shared by every instance of a model, so they are changed in
## place (the same values every time); tinted per-NPC duplicates are polished as they come.

const RIM: float = 0.25
const RIM_TINT: float = 0.5
## Roughness, and metallic for metals, per material name; anything else keeps the import's.
const ROUGHNESS: Dictionary = {
	"eye_white": 0.25, "eye_dark": 0.2, "skin": 0.7, "skin_shade": 0.8, "saci_skin": 0.65, "hair": 0.8,
	"brass": 0.4, "metal": 0.45, "beads_red": 0.35, "saci_pipe": 0.6, "button": 0.5,
	"saci_tongue": 0.35, "saci_skin_shade": 0.75,
}
const METALLIC: Dictionary = {"brass": 0.6, "metal": 0.7}


## Polishes every surface material (overrides first) of every mesh under `model`.
static func polish(model: Node) -> void:
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node
		for surface: int in mesh_instance.mesh.get_surface_count():
			var material: Material = mesh_instance.get_surface_override_material(surface)
			if material == null:
				material = mesh_instance.mesh.surface_get_material(surface)
			if material is StandardMaterial3D:
				polish_material(material)


static func polish_material(material: StandardMaterial3D) -> void:
	material.rim_enabled = true
	material.rim = RIM
	material.rim_tint = RIM_TINT
	var key: String = material.resource_name
	if ROUGHNESS.has(key):
		material.roughness = ROUGHNESS[key]
	if METALLIC.has(key):
		material.metallic = METALLIC[key]
