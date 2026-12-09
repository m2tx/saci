## Spot outside a window (GDD §3): interacting switches to first person and puts the
## eye at the window, looking in (this node's -Z points into the building).
## Generated per window into the building wrappers by tools/build_main_world.gd.
class_name WindowArea
extends Interactable

## Peeking ends when the player gets farther than this from the window.
const PEEK_MAX_DISTANCE: float = 1.6


func can_interact(player: Node) -> bool:
	return player.get(&"camera_rig") != null


func interact(player: Node) -> void:
	var rig: CameraRig = player.get(&"camera_rig")
	if rig != null:
		rig.peek_through(self)


func get_prompt_key() -> String:
	return "PROMPT_PEEK"
