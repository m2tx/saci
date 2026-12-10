## A villager's look (GDD §5, Stage 14): instances the profile's base body, tints its
## material slots with the profile's colours, shows only the profile's accessories and
## plays the clip that matches what the Npc is doing.
class_name NpcAppearance
extends Node3D

const BODY_SCENES: Dictionary = {
	&"male": "res://assets/models/characters/villager_male.glb",
	&"male_stout": "res://assets/models/characters/villager_male_stout.glb",
	&"female": "res://assets/models/characters/villager_female.glb",
	&"female_stout": "res://assets/models/characters/villager_female_stout.glb",
}
## Looping clips; `tired` (out of breath) plays once.
const CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"sleep", &"work", &"alert"]
const ACCESSORY_PREFIX: String = "acc_"
## Below this horizontal speed (m/s) the villager stands still.
const MOVING_SPEED: float = 0.1

## Ground speed (m/s) at which the walk and run clips play at speed 1 (no foot sliding):
## stride of the short cartoon legs (2 · 0.52 m · sin(thigh swing) per step) over the cycle.
@export var walk_clip_speed: float = 1.55
@export var run_clip_speed: float = 2.8

var npc: Npc
var model: Node3D
var animator: CharacterAnimator


## Builds the model for `profile`; the owning Npc drives the clips each frame.
func apply(profile: NpcProfile, owner_npc: Npc = null) -> void:
	npc = owner_npc
	if model != null:
		model.free()
	var path: String = BODY_SCENES.get(profile.body, BODY_SCENES[&"male"])
	model = (load(path) as PackedScene).instantiate() as Node3D
	model.name = &"Model"
	add_child(model)
	_tint(profile)
	for accessory: Node in get_accessories():
		(accessory as Node3D).visible = profile.accessories.has(String(accessory.name))
	animator = CharacterAnimator.new(CharacterAnimator.find_player(model), CLIPS)
	animator.play(&"idle", 0.0)


## Every accessory mesh of the model, shown or hidden.
func get_accessories() -> Array[Node]:
	if model == null:
		return []
	return model.find_children(ACCESSORY_PREFIX + "*", "MeshInstance3D", true, false)


func get_visible_accessories() -> PackedStringArray:
	var result: PackedStringArray = []
	for accessory: Node in get_accessories():
		if (accessory as Node3D).visible:
			result.append(String(accessory.name))
	return result


func get_current_clip() -> StringName:
	return animator.current if animator != null else &""


func _process(_delta: float) -> void:
	if npc != null and animator != null:
		update_clip()


## Picks and plays the clip for the Npc's current state (also called by tests).
func update_clip() -> void:
	var speed: float = Vector2(npc.velocity.x, npc.velocity.z).length()
	if npc.lying or npc.sleep.asleep:
		animator.play(&"sleep", 0.4)
	elif npc.is_catching_breath():
		# One-shot: two bows, from the start each time the stamina runs out.
		if animator.current != &"tired":
			animator.restart(&"tired", 0.15)
	elif speed > MOVING_SPEED:
		var sprinting: bool = npc.is_sprinting()
		var reference: float = run_clip_speed if sprinting else walk_clip_speed
		animator.play(&"run" if sprinting else &"walk", 0.2, clampf(speed / reference, 0.5, 1.6))
	else:
		match npc.brain.state if npc.brain != null else NPCBrain.State.IDLE:
			NPCBrain.State.WORK:
				animator.play(&"work", 0.3)
			NPCBrain.State.ALERT, NPCBrain.State.INVESTIGATE, NPCBrain.State.CHASE:
				animator.play(&"alert", 0.3)
			_:
				animator.play(&"idle", 0.3)


## One material per slot for this villager, tinted from the profile; fixed materials
## (eyes, straw, leather, metal) keep their texture colour.
func _tint(profile: NpcProfile) -> void:
	var colors: Dictionary = {
		"skin": profile.skin_color, "hair": profile.hair_color, "shirt": profile.color,
		"pants": profile.pants_color, "shoes": profile.shoes_color, "accent": profile.accent_color,
	}
	var tinted: Dictionary = {}
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node
		for surface: int in mesh_instance.mesh.get_surface_count():
			var source: Material = mesh_instance.mesh.surface_get_material(surface)
			if source == null or not colors.has(source.resource_name):
				continue
			if not tinted.has(source.resource_name):
				var material: StandardMaterial3D = source.duplicate() as StandardMaterial3D
				material.albedo_color = colors[source.resource_name]
				tinted[source.resource_name] = material
			mesh_instance.set_surface_override_material(surface, tinted[source.resource_name])
