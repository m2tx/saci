## Plays the Saci model's clips (Stage 15) from the SaciController's state, speed and
## carry slot: he hops on his one leg, crouches when sneaking, hugs a two-handed item (crate,
## scale) with both arms (one-hand items just swing in his right hand), holds the stone cocked behind his head while aiming, and plays one-shot
## jump / land / interact / throw clips.
class_name SaciAnimator
extends Node

const LOOPING: Array[StringName] = [
	&"idle", &"hop", &"sneak_idle", &"sneak_hop", &"fall", &"carry_idle", &"carry_hop",
	&"throw_aim", &"throw_aim_hop",
]
## Below this horizontal speed (m/s) the Saci stands still.
const MOVING_SPEED: float = 0.1
## Rising faster than this (m/s) plays `jump`; anything slower in the air is `fall`.
const RISING_SPEED: float = 0.5

## Ground speed (m/s) at which the hop clips play at speed 1 (1.2 m per hop).
@export var hop_clip_speed: float = 2.4
## Ground speed (m/s) at which sneak_hop plays at speed 1 (two 0.9 m hops a second).
@export var sneak_clip_speed: float = 1.8
## Seconds the landing crouch shows after touching down (unless he moves on).
@export var land_seconds: float = 0.25

var saci: SaciController
var animator: CharacterAnimator
var _land_timer: float = 0.0
var _was_on_floor: bool = true
var _last_state: SaciController.State = SaciController.State.IDLE


func _ready() -> void:
	saci = get_parent() as SaciController
	animator = CharacterAnimator.new(CharacterAnimator.find_player(saci.get_node(^"Visual/Model")), LOOPING)
	animator.play(&"idle", 0.0)


func _process(delta: float) -> void:
	update(delta)


func get_current_clip() -> StringName:
	return animator.current if animator != null else &""


## Clip for a controller state; `carrying` means a two-handed item (one-hand items use the
## free clips); `landing` is true just after touching down; `aiming` while the throw button is
## held (on the ground and not carrying, the arm stays cocked to throw).
static func choose_clip(state: SaciController.State, horizontal_speed: float, vertical_speed: float,
		carrying: bool, landing: bool, aiming: bool = false) -> StringName:
	var moving: bool = horizontal_speed > MOVING_SPEED
	match state:
		SaciController.State.INTERACT:
			return &"interact"
		SaciController.State.THROW:
			return &"throw"
		SaciController.State.JUMP:
			return &"jump" if vertical_speed > RISING_SPEED else &"fall"
	if aiming and not carrying:
		return &"throw_aim_hop" if moving else &"throw_aim"
	match state:
		SaciController.State.SNEAK:
			if carrying:
				return &"carry_hop" if moving else &"carry_idle"
			return &"sneak_hop" if moving else &"sneak_idle"
		SaciController.State.WALK:
			return &"carry_hop" if carrying else &"hop"
		_:
			if landing:
				return &"land"
			return &"carry_idle" if carrying else &"idle"


## Picks and plays the clip for this frame (also called by tests).
func update(delta: float) -> void:
	if animator == null or saci == null:
		return
	var on_floor: bool = saci.is_on_floor()
	if on_floor and not _was_on_floor:
		_land_timer = land_seconds
	_was_on_floor = on_floor
	_land_timer = maxf(_land_timer - delta, 0.0)

	var state: SaciController.State = saci.state
	var speed: float = Vector2(saci.velocity.x, saci.velocity.z).length()
	var carrying: bool = saci.carry != null and saci.carry.holds_with_both_hands()
	var aiming: bool = saci.stone_thrower != null and saci.stone_thrower.aiming
	var clip: StringName = choose_clip(state, speed, saci.velocity.y, carrying, _land_timer > 0.0, aiming)
	var entered: bool = state != _last_state
	_last_state = state
	match clip:
		&"interact", &"jump", &"throw":
			if entered:
				animator.restart(clip, 0.08)
		&"land":
			if animator.current != &"land":
				animator.restart(clip, 0.06)
		&"hop", &"carry_hop", &"throw_aim_hop":
			animator.play(clip, 0.12, clampf(speed / hop_clip_speed, 0.6, 1.8))
		&"throw_aim":
			animator.play(clip, 0.12)
		&"sneak_hop":
			animator.play(clip, 0.15, clampf(speed / sneak_clip_speed, 0.5, 1.5))
		&"fall":
			animator.play(clip, 0.2)
		_:
			animator.play(clip, 0.15)
