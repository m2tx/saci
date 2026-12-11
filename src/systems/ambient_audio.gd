## Ambient sound (GDD §3): one forest bed, birds only by day and crickets only by night
## (crossfading with the clock, birds hushed by rain). The village has no bed of its own:
## it hears the same forest, quieter, as the listener (the Saci) is farther from the trees
## (VillageClearing.forest_depth). Once in a while a single bird or cricket calls from the
## trees around a listener in the forest. Purely cosmetic: it never emits noises that NPCs
## hear.
class_name AmbientAudio
extends Node3D

const BUS: StringName = &"Ambient"
const LOOPS: Dictionary = {
	&"forest_day": "res://assets/audio/forest_day_loop.wav",
	&"forest_night": "res://assets/audio/forest_night_loop.wav",
}
const DAY_CALLS: Array[String] = [
	"res://assets/audio/bird_call_a.wav", "res://assets/audio/bird_call_b.wav",
	"res://assets/audio/bird_call_c.wav",
]
const NIGHT_CALL: String = "res://assets/audio/cricket_call.wav"

@export var volume_db: float = -6.0
## Forest depth (m, VillageClearing) where the forest bed starts rising / is full.
@export var forest_fade: Vector2 = Vector2(-14.0, 16.0)
## Share of the forest bed heard in the village, away from the trees (≈ -10 dB).
@export_range(0.0, 1.0) var village_share: float = 0.3
## Animal calls only where the forest amount (0..1, before village_share) is above this.
@export_range(0.0, 1.0) var call_min_forest: float = 0.5
## How fast (per second) the mix follows its target.
@export var follow_speed: float = 1.5
## Real seconds between animal calls (random in range) and their distance from the listener.
@export var call_interval: Vector2 = Vector2(30.0, 70.0)
@export var call_distance: Vector2 = Vector2(10.0, 25.0)
## Birds left while it rains (share of their volume).
@export_range(0.0, 1.0) var rain_bird_share: float = 0.3

var players: Dictionary = {}  # StringName → AudioStreamPlayer
## Current mix weight (0..1) of each loop.
var weights: Dictionary = {}
var _call_timer: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_call_timer = _rng.randf_range(call_interval.x, call_interval.y)
	for key: StringName in LOOPS:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = String(key).to_pascal_case()
		player.stream = load(LOOPS[key])
		player.bus = BUS
		player.volume_db = -80.0
		add_child(player)
		players[key] = player
		weights[key] = 0.0
	apply_weights(target_weights(_listener_depth(), TimeManager.get_hour_float(), WeatherManager.is_raining()))
	for key: StringName in players:
		(players[key] as AudioStreamPlayer).play()


## Mix weights (0..1) for a forest depth, an hour of the day and the weather.
func target_weights(depth: float, hour: float, raining: bool) -> Dictionary:
	var forest: float = lerpf(village_share, 1.0, forest_amount(depth))
	var night: float = night_amount(hour)
	var birds: float = rain_bird_share if raining else 1.0
	return {
		&"forest_day": forest * (1.0 - night) * birds,
		&"forest_night": forest * night,
	}


## How deep in the forest a depth is: 0 in the village, 1 among the trees.
func forest_amount(depth: float) -> float:
	return smoothstep(forest_fade.x, forest_fade.y, depth)


## 0 by day, 1 by night, with an hour's crossfade at dusk (18–19 h) and dawn (5–6 h).
static func night_amount(hour: float) -> float:
	if hour >= 19.0 or hour < 5.0:
		return 1.0
	if hour >= 18.0:
		return hour - 18.0
	if hour < 6.0:
		return 6.0 - hour
	return 0.0


func apply_weights(target: Dictionary) -> void:
	for key: StringName in target:
		weights[key] = target[key]
		(players[key] as AudioStreamPlayer).volume_db = volume_db + linear_to_db(maxf(target[key], 0.0001))


func get_listener() -> Node3D:
	var saci: Node3D = get_tree().get_first_node_in_group(SaciController.PLAYER_GROUP) as Node3D
	if saci != null:
		return saci
	return get_viewport().get_camera_3d()


func _listener_depth() -> float:
	var listener: Node3D = get_listener() if is_inside_tree() else null
	var clearing: VillageClearing = VillageClearing.find(self)
	if listener == null or clearing == null:
		return -INF
	return clearing.forest_depth(listener.global_position)


func _process(delta: float) -> void:
	var target: Dictionary = target_weights(_listener_depth(), TimeManager.get_hour_float(),
		WeatherManager.is_raining())
	var step: float = clampf(follow_speed * delta, 0.0, 1.0)
	for key: StringName in target:
		target[key] = lerpf(weights[key], target[key], step)
	apply_weights(target)
	_call_timer -= delta
	if _call_timer <= 0.0:
		_call_timer = _rng.randf_range(call_interval.x, call_interval.y)
		_play_animal_call()


## A bird (day) or cricket (night) call from the trees around the listener (forest only).
func _play_animal_call() -> void:
	var listener: Node3D = get_listener()
	if listener == null or forest_amount(_listener_depth()) < call_min_forest:
		return
	var night: float = night_amount(TimeManager.get_hour_float())
	var path: String
	if night > 0.5:
		path = NIGHT_CALL
	else:
		path = DAY_CALLS[_rng.randi() % DAY_CALLS.size()]
	var angle: float = _rng.randf() * TAU
	var offset: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(call_distance.x, call_distance.y)
	var call: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	call.stream = load(path)
	call.bus = BUS
	call.unit_size = 12.0
	call.volume_db = volume_db - 4.0
	call.pitch_scale = _rng.randf_range(0.92, 1.08)
	add_child(call)
	call.global_position = listener.global_position + offset + Vector3.UP * _rng.randf_range(4.0, 8.0)
	call.finished.connect(call.queue_free)
	call.play()
