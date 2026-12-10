## A villager's voice (GDD §4.1): gibberish chatter while it is idle or working near
## another awake villager, snoring while asleep (louder in deep sleep), grumbling to itself
## while it searches the village for a lost item, and the thud of the axe for the lumberjack. Positional and purely cosmetic: NPCs never hear it.
## Created by Npc._ready as its child.
class_name NpcVoice
extends AudioStreamPlayer3D

enum Mode { SILENT, CHAT, SNORE, GRUMBLE }

const BUS: StringName = &"Voices"
const LOW_VOICES: Array[String] = ["res://assets/audio/babble_0.wav", "res://assets/audio/babble_1.wav"]
const HIGH_VOICES: Array[String] = ["res://assets/audio/babble_2.wav", "res://assets/audio/babble_3.wav"]
const SNORES: Array[String] = ["res://assets/audio/snore_0.wav", "res://assets/audio/snore_1.wav"]
const AXE_CHOP: String = "res://assets/audio/axe_chop.wav"
## Brain states in which a villager may chat.
const CHAT_STATES: Array[NPCBrain.State] = [
	NPCBrain.State.IDLE, NPCBrain.State.WORK, NPCBrain.State.WALK_TO, NPCBrain.State.SEARCH_ITEM,
]

## Another awake villager this close (m) makes a conversation.
@export var chat_distance: float = 4.0
## Real seconds between lines (random in range).
@export var chat_interval: Vector2 = Vector2(3.0, 8.0)
@export var chat_volume_db: float = -8.0
## Snore volume from light to deep sleep.
@export var snore_volume_db: Vector2 = Vector2(-18.0, -6.0)
## Real seconds between snores (random in range).
@export var snore_gap: Vector2 = Vector2(0.3, 1.0)
## Grumbles: lower, louder and more often than chatter, even alone.
@export var grumble_interval: Vector2 = Vector2(2.0, 5.0)
@export var grumble_volume_db: float = -4.0
@export_range(0.5, 1.0) var grumble_pitch: float = 0.85
## Real seconds between mode checks.
@export var check_seconds: float = 0.5

var npc: Npc
var mode: Mode = Mode.SILENT
var effects: AudioStreamPlayer3D
var _voices: Array[AudioStream] = []
var _snores: Array[AudioStream] = []
var _wait: float = 0.0
var _check: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pitch: float = 1.0


func setup(owner_npc: Npc) -> void:
	npc = owner_npc
	_rng.randomize()
	bus = BUS
	unit_size = 3.0
	max_distance = 22.0
	position = Vector3(0.0, 1.5, 0.0)
	var high: bool = npc.profile != null and String(npc.profile.body).begins_with("female")
	for path: String in (HIGH_VOICES if high else LOW_VOICES):
		_voices.append(load(path))
	for path: String in SNORES:
		_snores.append(load(path))
	# Each villager has a slightly different voice.
	_pitch = _rng.randf_range(0.9, 1.1)
	effects = AudioStreamPlayer3D.new()
	effects.name = "Effects"
	effects.bus = BUS
	effects.unit_size = 6.0
	effects.max_distance = 40.0
	add_child(effects)
	_wait = _rng.randf_range(0.0, chat_interval.y)


## What the voice does for a brain state (pure, for tests).
static func mode_for(state: NPCBrain.State, asleep: bool, has_neighbour: bool,
		irritated: bool = false) -> Mode:
	if asleep:
		return Mode.SNORE
	if irritated:
		return Mode.GRUMBLE
	if has_neighbour and state in CHAT_STATES:
		return Mode.CHAT
	return Mode.SILENT


## True when another awake, calm villager stands within chat_distance.
func has_neighbour() -> bool:
	if npc == null or not npc.is_inside_tree():
		return false
	for node: Node in npc.get_tree().get_nodes_in_group(Npc.GROUP):
		var other: Npc = node as Npc
		if other == null or other == npc or other.sleep.asleep or other.brain == null:
			continue
		if other.brain.state in CHAT_STATES \
				and other.global_position.distance_to(npc.global_position) <= chat_distance:
			return true
	return false


func current_mode() -> Mode:
	if npc == null or npc.brain == null:
		return Mode.SILENT
	var asleep: bool = npc.sleep.asleep
	return mode_for(npc.brain.state, asleep, not asleep and has_neighbour(), npc.brain.is_wandering())


func play_chop() -> void:
	if effects == null:
		return
	effects.stream = load(AXE_CHOP)
	effects.pitch_scale = _rng.randf_range(0.92, 1.08)
	effects.play()


func _process(delta: float) -> void:
	if npc == null:
		return
	_check -= delta
	if _check <= 0.0:
		_check = check_seconds
		mode = current_mode()
	if playing:
		if mode == Mode.SNORE:
			volume_db = _snore_db()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	match mode:
		Mode.CHAT:
			stream = _voices[_rng.randi() % _voices.size()]
			pitch_scale = _pitch * _rng.randf_range(0.95, 1.05)
			volume_db = chat_volume_db
			play()
			_wait = _rng.randf_range(chat_interval.x, chat_interval.y)
		Mode.GRUMBLE:
			stream = _voices[_rng.randi() % _voices.size()]
			pitch_scale = _pitch * grumble_pitch * _rng.randf_range(0.95, 1.05)
			volume_db = grumble_volume_db
			play()
			_wait = _rng.randf_range(grumble_interval.x, grumble_interval.y)
		Mode.SNORE:
			stream = _snores[_rng.randi() % _snores.size()]
			pitch_scale = _pitch * _rng.randf_range(0.97, 1.03)
			volume_db = _snore_db()
			play()
			_wait = _rng.randf_range(snore_gap.x, snore_gap.y)
		_:
			_wait = 0.0


func _snore_db() -> float:
	return lerpf(snore_volume_db.x, snore_volume_db.y, clampf(npc.sleep.sleep_depth, 0.0, 1.0))
