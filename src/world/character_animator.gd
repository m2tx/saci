## Plays a character model's clips (Stage 14; used by NpcAppearance and the Saci).
## Wraps the AnimationPlayer the glTF importer creates: crossfades between clips,
## loops the cyclic ones and scales playback speed. Bones a clip does not key fall
## back to the model's RESET animation (imported with `import_rest_as_RESET`).
class_name CharacterAnimator
extends RefCounted

const DEFAULT_BLEND: float = 0.2

var player: AnimationPlayer
var current: StringName = &""


## `looping`: clips that cycle; every other clip plays once and holds its last frame.
func _init(animation_player: AnimationPlayer, looping: Array[StringName] = []) -> void:
	player = animation_player
	if player == null:
		return
	for clip: StringName in looping:
		if player.has_animation(clip):
			# The imported Animation is shared by every instance of the model: same value for all.
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


## Finds the AnimationPlayer of an instanced model.
static func find_player(model: Node) -> AnimationPlayer:
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return null
	return players[0] as AnimationPlayer


func has_clip(clip: StringName) -> bool:
	return player != null and player.has_animation(clip)


## Crossfades to `clip` (no restart if it is already playing); `speed` scales playback.
func play(clip: StringName, blend: float = DEFAULT_BLEND, speed: float = 1.0) -> void:
	if player == null or not player.has_animation(clip):
		return
	player.speed_scale = speed
	if clip == current and player.is_playing():
		return
	current = clip
	player.play(clip, blend)


## Plays `clip` from its start even if it is already the current one (one-shot clips).
func restart(clip: StringName, blend: float = DEFAULT_BLEND, speed: float = 1.0) -> void:
	if player == null or not player.has_animation(clip):
		return
	current = &""
	play(clip, blend, speed)
	player.seek(0.0, true)
