## The Saci's fire in the cave (GDD §6.1): he lights it or puts it out with `interact`.
## Ambience only: warm flickering light, flames and a crackle loop; nobody notices it and
## it changes no rule. It burns at any hour, rain cannot reach it and the guard never
## tends it (its Torch stays out of the `torches` group).
## Placed at `anchor_marker` (the ring of stones in the cave model); the trigger sphere,
## the Torch and the sound players are built at runtime.
class_name Campfire
extends Interactable

signal lit_changed(lit: bool)

const EFFECTS_BUS: StringName = &"Effects"
const CRACKLE_SOUND: String = "res://assets/audio/campfire_crackle.wav"
const LIGHT_SOUND: String = "res://assets/audio/campfire_light.wav"
const OUT_SOUND: String = "res://assets/audio/campfire_out.wav"
const REACH_RADIUS: float = 1.1

@export var lit: bool = true
@export var anchor_marker: StringName = &"cave_spot_fire"
@export var flame_scale: float = 1.8
@export var light_range: float = 8.0
@export var light_energy: float = 2.0
@export_range(0.0, 1.0) var flicker: float = 0.35
## Height of the flame's base above the stones' ground.
@export var flame_height: float = 0.12

var torch: Torch
## Looping crackle while the fire burns.
var crackle: AudioStreamPlayer3D
## One-shots: the whoosh of lighting, the hiss of putting out.
var sound: AudioStreamPlayer3D


func _ready() -> void:
	if not anchor_marker.is_empty():
		MarkerLookup.place_at(self, anchor_marker)
	_build()
	_apply(false)


func interact(_player: Node) -> void:
	set_lit(not lit)


func get_prompt_key() -> String:
	return "PROMPT_PUT_OUT_FIRE" if lit else "PROMPT_LIGHT_FIRE"


func set_lit(value: bool) -> void:
	if value == lit:
		return
	lit = value
	_apply(true)
	lit_changed.emit(lit)


func is_lit() -> bool:
	return lit


func _apply(with_sound: bool) -> void:
	if lit:
		torch.relight()
	else:
		torch.douse()
	if not crackle.is_inside_tree():
		return
	if lit:
		crackle.play()
	else:
		crackle.stop()
	if with_sound:
		sound.stream = load(LIGHT_SOUND if lit else OUT_SOUND) as AudioStream
		sound.pitch_scale = randf_range(0.95, 1.05)
		sound.play()


func _build() -> void:
	if get_node_or_null(^"CollisionShape3D") == null:
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.name = "CollisionShape3D"
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = REACH_RADIUS
		shape.shape = sphere
		shape.position.y = 0.4
		add_child(shape)

	torch = Torch.new()
	torch.name = "Torch"
	torch.exposed = false
	torch.follows_day_night = false
	torch.in_village_round = false
	torch.flame_scale = flame_scale
	torch.light_range = light_range
	torch.light_energy = light_energy
	torch.flicker = flicker
	torch.position.y = flame_height
	add_child(torch)

	crackle = AudioStreamPlayer3D.new()
	crackle.name = "Crackle"
	crackle.bus = EFFECTS_BUS
	crackle.stream = load(CRACKLE_SOUND) as AudioStream
	crackle.unit_size = 2.0
	crackle.max_distance = 14.0
	crackle.volume_db = -4.0
	crackle.position.y = 0.3
	add_child(crackle)

	sound = AudioStreamPlayer3D.new()
	sound.name = "FireSound"
	sound.bus = EFFECTS_BUS
	sound.unit_size = 3.0
	sound.max_distance = 18.0
	sound.position.y = 0.3
	add_child(sound)
