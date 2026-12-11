## Stage 43: every item is held the way it is carried, by the villagers and by the Saci.
extends "res://tests/test_case.gd"

const NPC_SCENE: String = "res://src/npcs/npc.tscn"
const SACI_SCENE: String = "res://src/player/saci.tscn"
const HOLDS: Dictionary = {
	&"fruit_crate": ItemData.Hold.TWO_HANDS, &"fruit_scale": ItemData.Hold.TWO_HANDS,
	&"lumberjack_axe": ItemData.Hold.HANDLE, &"smith_hammer": ItemData.Hold.HANDLE,
	&"fishing_rod": ItemData.Hold.HANDLE, &"guard_lantern": ItemData.Hold.HANDLE,
	&"herb_basket": ItemData.Hold.HANDLE, &"egg_basket": ItemData.Hold.HANDLE,
	&"errand_basket": ItemData.Hold.HANDLE, &"cachaca_jug": ItemData.Hold.HANDLE,
	&"bread": ItemData.Hold.PALM,
}


func _npc(profile_id: String) -> Npc:
	var npc: Npc = (load(NPC_SCENE) as PackedScene).instantiate()
	npc.profile = load("res://assets/data/npcs/%s.tres" % profile_id)
	_tree().root.add_child(npc)
	npc.set_physics_process(false)
	npc.brain.set_physics_process(false)
	npc.perception.set_physics_process(false)
	npc.appearance.set_process(false)
	npc.brain.started = true
	return npc


## Bounding box of every mesh in a model, in the model's space.
func _model_aabb(model: Node3D) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node
		var relative: Transform3D = Transform3D.IDENTITY
		var walk: Node = mesh_instance
		while walk != model:
			relative = (walk as Node3D).transform * relative
			walk = walk.get_parent()
		var part: AABB = relative * mesh_instance.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func test_every_item_has_a_grip() -> void:
	for item_id: StringName in HOLDS:
		var item: ItemData = ItemData.load_by_id(item_id)
		check_eq(item.hold, HOLDS[item_id], "%s hold" % item_id)
		var model: Node3D = item.model.instantiate()
		var box: AABB = _model_aabb(model).grow(0.03)
		check(box.has_point(item.grip_point), "%s grip point %s on the model %s" % [item_id, item.grip_point, box])
		model.free()
		if item.hold != ItemData.Hold.TWO_HANDS:
			var in_hand: Transform3D = ItemGrip.hand_transform(item)
			check((in_hand * item.grip_point).is_equal_approx(ItemGrip.FIST_OFFSET), "%s grip in the fist" % item_id)
	check(ItemGrip.anchor_transform(ItemData.load_by_id(&"fruit_crate")).is_equal_approx(Transform3D.IDENTITY),
		"the crate sits on the carry anchor by its bottom")


func test_villagers_hold_items_by_their_grip() -> void:
	await wait_frames(1)
	var joaquim: Npc = _npc("joaquim")
	var appearance: NpcAppearance = joaquim.appearance
	var crate: Node3D = appearance.hold_item(ItemData.load_by_id(&"fruit_crate"))
	check_eq((crate.get_parent() as BoneAttachment3D).bone_name, NpcAppearance.CHEST, "crate at the chest")
	check(appearance.is_carrying_two_handed(), "both hands under the crate")
	appearance.update_clip()
	check_eq(appearance.get_current_clip(), &"carry_idle", "stands holding it")
	joaquim.velocity = Vector3(1.4, 0.0, 0.0)
	appearance.update_clip()
	check_eq(appearance.get_current_clip(), &"carry_walk", "walks holding it")
	var skeleton: Skeleton3D = appearance.get_skeleton()
	var chest: Transform3D = skeleton.get_bone_global_rest(skeleton.find_bone(NpcAppearance.CHEST))
	var local: Vector3 = chest * crate.transform.origin
	check(local.z < -0.25 and local.y > 0.7 and local.y < 1.1, "crate in front of the belly (%s)" % local)
	appearance.release_hand(NpcAppearance.RIGHT_HAND)
	check(not appearance.is_holding() and not appearance.is_carrying_two_handed(), "crate handed over")

	var axe: Node3D = appearance.hold_item(ItemData.load_by_id(&"lumberjack_axe"))
	check_eq((axe.get_parent() as BoneAttachment3D).bone_name, NpcAppearance.RIGHT_HAND, "axe in the right hand")
	check(axe.transform.is_equal_approx(ItemGrip.hand_transform(ItemData.load_by_id(&"lumberjack_axe"))),
		"axe held by its handle")
	check(not appearance.is_carrying_two_handed(), "one hand")
	appearance.update_clip()
	check_eq(appearance.get_current_clip(), &"walk", "walks swinging the free arm")
	check(not appearance.grip_for(&"lumberjack_axe", true).is_equal_approx(axe.transform),
		"another grip to chop with")
	appearance.release_hand()
	joaquim.queue_free()
	await wait_frames(1)


func test_saci_holds_one_hand_items_in_the_right_hand() -> void:
	await wait_frames(1)
	WorldState.reset()
	var saci: SaciController = (load(SACI_SCENE) as PackedScene).instantiate()
	saci.spawn_marker = &""
	saci.input_enabled = false
	_tree().root.add_child(saci)
	var animator: SaciAnimator = saci.get_node(^"Animator")
	animator.set_process(false)
	var bread: ItemData = ItemData.load_by_id(&"bread")
	saci.carry.pick_up(bread)
	check_eq(saci.carry.held_visual.get_parent(), saci.carry.hand_anchor, "bread in the hand")
	check_eq((saci.carry.hand_anchor.get_parent() as BoneAttachment3D).bone_name, &"hand.R",
		"the right hand, the throwing hand")
	check(saci.carry.held_visual.transform.is_equal_approx(ItemGrip.hand_transform(bread)), "held by its grip")
	check(not saci.carry.holds_with_both_hands(), "one hand")
	animator.update(0.016)
	check_eq(animator.get_current_clip(), &"idle", "no hugging pose for the bread")
	for mesh: MeshInstance3D in saci.get_body_meshes():
		check(not saci.carry.hand_anchor.is_ancestor_of(mesh), "the bread is not part of the body")
	saci.carry.drop()

	saci.carry.pick_up(ItemData.load_by_id(&"fruit_crate"))
	check_eq(saci.carry.held_visual.get_parent(), saci.carry.anchor, "crate at the chest")
	check(saci.carry.holds_with_both_hands(), "both hands")
	animator.update(0.016)
	check_eq(animator.get_current_clip(), &"carry_idle", "hugs the crate")
	saci.carry.drop()
	saci.queue_free()
	await wait_frames(1)
	WorldState.reset()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
