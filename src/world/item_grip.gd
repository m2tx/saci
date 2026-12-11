## Where an item's model sits on whoever holds it (Stage 43), shared by the villagers
## (NpcAppearance) and the Saci (CarryComponent): one-hand items on the right hand bone, held
## at their `grip_point`; two-handed items on a carry anchor in front of the chest.
class_name ItemGrip
extends RefCounted

## From the wrist (the hand bone's origin) to the middle of the closed fist.
const FIST_OFFSET: Vector3 = Vector3(0.0, 0.05, 0.0)


static func is_two_handed(item: ItemData) -> bool:
	return item != null and item.hold == ItemData.Hold.TWO_HANDS


static func rotation_of(item: ItemData) -> Basis:
	var degrees: Vector3 = item.grip_rotation_degrees
	return Basis.from_euler(Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y), deg_to_rad(degrees.z)))


## Hand-bone transform of a model held at `grip` (a point of the model), turned by `basis`.
static func grip_transform(basis: Basis, grip: Vector3) -> Transform3D:
	return Transform3D(basis, -(basis * grip) + FIST_OFFSET)


## The item's transform in the right hand bone.
static func hand_transform(item: ItemData) -> Transform3D:
	if item == null:
		return Transform3D.IDENTITY
	return grip_transform(rotation_of(item), item.grip_point)


## The item's transform on a two-handed carry anchor (its grip point on the anchor).
static func anchor_transform(item: ItemData) -> Transform3D:
	if item == null:
		return Transform3D.IDENTITY
	var basis: Basis = rotation_of(item)
	return Transform3D(basis, -(basis * item.grip_point))


## Where the item sits on whoever holds it: the anchor for two-handed items, the hand otherwise.
static func transform_for(item: ItemData) -> Transform3D:
	return anchor_transform(item) if is_two_handed(item) else hand_transform(item)
