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
## Looping clips; `tired` (out of breath) and `irritated` (searching for a lost item) play once.
const CLIPS: Array[StringName] = [&"idle", &"walk", &"run", &"sleep", &"work", &"alert", &"fish",
	&"carry_idle", &"carry_walk"]
const ACCESSORY_PREFIX: String = "acc_"
## Below this horizontal speed (m/s) the villager stands still.
const MOVING_SPEED: float = 0.1

## Ground speed (m/s) at which the walk and run clips play at speed 1 (no foot sliding):
## stride of the short cartoon legs (2 · 0.52 m · sin(thigh swing) per step) over the cycle.
@export var walk_clip_speed: float = 1.55
@export var run_clip_speed: float = 2.8

## Hand bones items are held by.
const RIGHT_HAND: StringName = &"hand.R"
const LEFT_HAND: StringName = &"hand.L"
## Bone a two-handed item (crate, scale) rides on, between the hands.
const CHEST: StringName = &"chest"
## The rod's grip in its model (modelled along +X, see generate_props.py).
const ROD_GRIP: Vector3 = Vector3(-0.87, 0.0, 0.0)
## Where a two-handed item's grip point (its bottom) sits in the chest bone's space, on the
## hands of the `carry_*` clips (measured on each body: the fists meet ~0.36 m ahead).
const CHEST_CARRY_OFFSETS: Dictionary = {
	&"male": Vector3(0.0, -0.01, -0.37),
	&"male_stout": Vector3(0.0, -0.02, -0.39),
	&"female": Vector3(0.0, -0.01, -0.36),
	&"female_stout": Vector3(0.0, -0.02, -0.38),
}

## How an item's model sits in the hand bone (+Y runs along the hand to the fingers) while
## working with it, by item id; otherwise it is held by its ItemData grip (ItemGrip). Tuned on
## the clips: the rod points ahead and ~25° up in the `fish` pose; the axe is gripped near
## the end of its handle, the handle running out of the fist along the thumb (the chop raises
## and drops it with the arms).
var work_offsets: Dictionary = {
	&"fishing_rod": ItemGrip.grip_transform(Basis(Vector3.RIGHT, deg_to_rad(25.0)) * Basis(Vector3.BACK, PI / 2.0), ROD_GRIP),
	&"lumberjack_axe": ItemGrip.grip_transform(Basis.from_euler(Vector3(0.0, PI / 2.0, deg_to_rad(70.0))), Vector3(0.0, 0.1, 0.0)),
}
## hand bone → id of the item held there (for its grip).
var _held_ids: Dictionary = {}
## Hand bones whose item is held with both hands (crate, scale).
var _two_handed: Dictionary = {}
## Work state the held items' grips were last set for.
var _grips_working: bool = false
## Body kind of the profile (for CHEST_CARRY_OFFSETS).
var body: StringName = &"male"

var npc: Npc
var model: Node3D
var animator: CharacterAnimator
## hand bone → the BoneAttachment3D holding an item's model.
var _held: Dictionary = {}


## Builds the model for `profile`; the owning Npc drives the clips each frame.
func apply(profile: NpcProfile, owner_npc: Npc = null) -> void:
	npc = owner_npc
	body = profile.body if BODY_SCENES.has(profile.body) else &"male"
	if model != null:
		_clear_tint()
		model.free()
	var path: String = BODY_SCENES.get(profile.body, BODY_SCENES[&"male"])
	model = (load(path) as PackedScene).instantiate() as Node3D
	model.name = &"Model"
	add_child(model)
	_tint(profile)
	CharacterLook.polish(model)
	for accessory: Node in get_accessories():
		(accessory as Node3D).visible = profile.accessories.has(String(accessory.name))
	animator = CharacterAnimator.new(CharacterAnimator.find_player(model), CLIPS)
	animator.play(&"idle", 0.0)


## Shows `item_model` in a hand (a tool in use, an item carried back to its owner),
## replacing what that hand held. `offset` is in the bone's space; `bone` is the bone it rides
## on (the hand itself unless given: the chest for a two-handed item).
func hold_model(item_model: PackedScene, hand: StringName = RIGHT_HAND,
		offset: Transform3D = Transform3D.IDENTITY, bone: StringName = &"") -> Node3D:
	release_hand(hand)
	var skeleton: Skeleton3D = get_skeleton()
	var bone_name: StringName = hand if bone.is_empty() else bone
	if item_model == null or skeleton == null or skeleton.find_bone(bone_name) < 0:
		return null
	var attachment: BoneAttachment3D = BoneAttachment3D.new()
	attachment.name = "Held_" + String(hand).replace(".", "_")
	attachment.bone_name = bone_name
	skeleton.add_child(attachment)
	var visual: Node3D = item_model.instantiate() as Node3D
	visual.transform = offset
	attachment.add_child(visual)
	_held[hand] = attachment
	return visual


## Holds `item` the way it is carried (Stage 43): by its handle or in the palm of the right hand,
## or with both hands in front of the chest (it stays filed under the right hand: release_hand
## (RIGHT_HAND) lets it go).
func hold_item(item: ItemData, hand: StringName = RIGHT_HAND) -> Node3D:
	if item == null:
		return null
	_grips_working = _is_working()
	var visual: Node3D = hold_model(item.model, hand, grip_for(item.id, _grips_working),
		CHEST if ItemGrip.is_two_handed(item) else &"")
	if visual != null:
		_held_ids[hand] = item.id
		if ItemGrip.is_two_handed(item):
			_two_handed[hand] = true
	return visual


## Hand transform of a model held at `grip` (a point of the model), a little past the wrist.
static func grip_transform(basis: Basis, grip: Vector3) -> Transform3D:
	return ItemGrip.grip_transform(basis, grip)


## Where the item's model sits on its bone: the work grip while working with it (the rod over
## the water), else its ItemData grip; two-handed items on the hands of the carry pose.
func grip_for(item_id: StringName, working: bool) -> Transform3D:
	if working and work_offsets.has(item_id):
		return work_offsets[item_id]
	var item: ItemData = ItemData.load_by_id(item_id)
	if item == null:
		return Transform3D.IDENTITY
	if ItemGrip.is_two_handed(item):
		var offset: Transform3D = ItemGrip.anchor_transform(item)
		offset.origin += CHEST_CARRY_OFFSETS.get(body, CHEST_CARRY_OFFSETS[&"male"])
		return offset
	return ItemGrip.hand_transform(item)


## True while it hugs a two-handed item (crate, scale): the `carry_*` clips play.
func is_carrying_two_handed() -> bool:
	for hand: StringName in _two_handed:
		if is_holding(hand):
			return true
	return false


## The model held in `hand`, or null.
func get_held_visual(hand: StringName = RIGHT_HAND) -> Node3D:
	if not is_holding(hand) or _held[hand].get_child_count() == 0:
		return null
	return _held[hand].get_child(0) as Node3D


func _is_working() -> bool:
	return npc != null and npc.brain != null and npc.brain.state == NPCBrain.State.WORK


## Switches held items between their work and carry grips (when the work state flips; hold_item
## already uses the current one).
func _update_grips() -> void:
	var working: bool = _is_working()
	if working == _grips_working:
		return
	_grips_working = working
	for hand: StringName in _held_ids:
		var visual: Node3D = get_held_visual(hand)
		if visual != null:
			visual.transform = grip_for(_held_ids[hand], working)


func release_hand(hand: StringName = RIGHT_HAND) -> void:
	var attachment: Node = _held.get(hand)
	_held.erase(hand)
	_held_ids.erase(hand)
	_two_handed.erase(hand)
	if attachment != null and is_instance_valid(attachment):
		attachment.queue_free()


func is_holding(hand: StringName = RIGHT_HAND) -> bool:
	return _held.has(hand) and is_instance_valid(_held[hand])


func get_skeleton() -> Skeleton3D:
	if model == null:
		return null
	var found: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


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


## The NPC stopped while searching for a lost item: shakes its fist (one-shot).
func play_irritated() -> void:
	if animator != null:
		animator.restart(&"irritated", 0.15)


func get_current_clip() -> StringName:
	return animator.current if animator != null else &""


func _process(_delta: float) -> void:
	if npc != null and animator != null:
		update_clip()


## Picks and plays the clip for the Npc's current state (also called by tests).
func update_clip() -> void:
	_update_grips()
	var speed: float = Vector2(npc.velocity.x, npc.velocity.z).length()
	if animator.current == &"irritated" and animator.player.is_playing() and speed <= MOVING_SPEED:
		return  # let the fist shake finish
	if npc.lying or npc.sleep.asleep:
		animator.play(&"sleep", 0.4)
	elif npc.is_catching_breath():
		# One-shot: two bows, from the start each time the stamina runs out.
		if animator.current != &"tired":
			animator.restart(&"tired", 0.15)
	elif is_carrying_two_handed():
		# Arms locked under the load; it walks (or hurries) with it, never runs.
		if speed > MOVING_SPEED:
			animator.play(&"carry_walk", 0.2, clampf(speed / walk_clip_speed, 0.5, 1.6))
		else:
			animator.play(&"carry_idle", 0.3)
	elif speed > MOVING_SPEED:
		var sprinting: bool = npc.is_sprinting()
		var reference: float = run_clip_speed if sprinting else walk_clip_speed
		animator.play(&"run" if sprinting else &"walk", 0.2, clampf(speed / reference, 0.5, 1.6))
	else:
		match npc.brain.state if npc.brain != null else NPCBrain.State.IDLE:
			NPCBrain.State.WORK:
				animator.play(&"fish" if npc.brain.is_fishing() else &"work", 0.3)
			NPCBrain.State.ALERT, NPCBrain.State.INVESTIGATE, NPCBrain.State.CHASE:
				animator.play(&"alert", 0.3)
			_:
				animator.play(&"idle", 0.3)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_clear_tint()


## Drops the tinted override materials before the meshes go away: freeing a MeshInstance3D
## that still has overrides while its (shared, cached) mesh lives on makes the headless
## renderer print "Parameter "material" is null" errors.
func _clear_tint() -> void:
	if model == null or not is_instance_valid(model):
		return
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node
		for surface: int in mesh_instance.get_surface_override_material_count():
			mesh_instance.set_surface_override_material(surface, null)


## How much darker than the skin the ear hollows and nostrils are (`skin_shade`, Stage 40).
const SKIN_SHADE_DARKEN: float = 0.3


## One material per slot for this villager, tinted from the profile; fixed materials
## (eyes, straw, leather, metal) keep their texture colour.
func _tint(profile: NpcProfile) -> void:
	var colors: Dictionary = {
		"skin": profile.skin_color, "hair": profile.hair_color, "shirt": profile.color,
		"pants": profile.pants_color, "shoes": profile.shoes_color, "accent": profile.accent_color,
		"accent_knit": profile.accent_color,
		"skin_shade": profile.skin_color.darkened(SKIN_SHADE_DARKEN),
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
