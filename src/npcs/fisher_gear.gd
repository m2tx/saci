## Joselino's bucket (GDD §5, §6.12): set down beside him while he fishes, left by the tent
## while he is there, and carried in his left hand on the way. It is not stealable (the
## rod is). Child of Joselino's Npc node; follows the brain's state changes.
class_name FisherGear
extends Node

enum Place { HAND, SHORE, TENT }

const BUCKET_SCENE: String = "res://assets/models/props/fish_bucket.glb"
const TENT_PREFIX: String = "fisher_tent_"
const TENT_BUCKET_MARKER: StringName = &"fisher_tent_spot_bucket"
## Where the bucket stands while he fishes, in his local space (right of his feet).
const SHORE_OFFSET: Vector3 = Vector3(0.55, 0.0, -0.1)

var npc: Npc
var place: Place = Place.HAND
## The bucket when it is on the ground (top-level, so it stays put).
var ground_bucket: Node3D


func _ready() -> void:
	npc = get_parent() as Npc
	if npc != null:
		# Children are ready before the Npc: its brain exists only after its own _ready.
		npc.ready.connect(_setup, CONNECT_ONE_SHOT)


func _setup() -> void:
	ground_bucket = (load(BUCKET_SCENE) as PackedScene).instantiate() as Node3D
	ground_bucket.name = "Bucket"
	ground_bucket.top_level = true
	npc.add_child.call_deferred(ground_bucket)
	npc.brain.state_changed.connect(func(_state: NPCBrain.State) -> void: refresh())
	refresh.call_deferred()


## Where the bucket belongs for what Joselino is doing now.
func wanted_place() -> Place:
	var brain: NPCBrain = npc.brain
	if brain.is_fishing():
		return Place.SHORE
	var at_tent: bool = String(brain.target_marker).begins_with(TENT_PREFIX)
	if at_tent and brain.state in [NPCBrain.State.SLEEP, NPCBrain.State.IDLE, NPCBrain.State.WORK]:
		return Place.TENT
	return Place.HAND


func refresh() -> void:
	if npc == null or not is_instance_valid(ground_bucket):
		return
	place = wanted_place()
	match place:
		Place.HAND:
			ground_bucket.visible = false
			if not npc.appearance.is_holding(NpcAppearance.LEFT_HAND):
				npc.appearance.hold_model(load(BUCKET_SCENE), NpcAppearance.LEFT_HAND)
		Place.SHORE:
			_put_down(npc.global_transform * _facing_offset())
		Place.TENT:
			var marker: Node3D = MarkerLookup.find(npc, TENT_BUCKET_MARKER)
			_put_down(marker.global_position if marker != null else npc.global_position)


func _put_down(point: Vector3) -> void:
	npc.appearance.release_hand(NpcAppearance.LEFT_HAND)
	ground_bucket.visible = true
	if ground_bucket.is_inside_tree():
		ground_bucket.global_position = point
	else:
		ground_bucket.position = point


## SHORE_OFFSET turned with the body (the Visual node faces the way he looks).
func _facing_offset() -> Vector3:
	return npc.visual.transform.basis * SHORE_OFFSET
