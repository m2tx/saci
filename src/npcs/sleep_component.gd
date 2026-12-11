## Sleep of one NPC (GDD §4.1, §8.4 C). A sound listener placed at the sleeper's head.
##
## While asleep: sleep_depth = clamp(hours_asleep / time_to_deep_sleep × tiredness, 0, 1),
## never below LIGHT_SLEEP_MIN. A noise wakes the sleeper when it beats the depth
## (`perceived > sleep_depth`): a light sleeper wakes at a door, a deep sleeper does not.
## Each awakening costs `wake_penalty` of rest_quality and restarts the depth curve.
## At dawn rest_quality is evaluated: < 0.5 delays or cancels the next day's routine.
##
## The NPC brain (Stage 6) calls begin_rest() when its SLEEP block starts and end_rest()
## when it gets up; while resting, a woken sleeper dozes off again after a while.
class_name SleepComponent
extends Node3D

enum DayOutcome { NORMAL, DELAYED, FAILED }

signal fell_asleep()
signal woke_up(cause: StringName)
signal rest_evaluated(rest_quality: float, outcome: DayOutcome)

const LISTENER_GROUP: StringName = &"sound_listeners"
## Depth of someone who just fell asleep (GDD: light sleep = 0.1–0.4).
const LIGHT_SLEEP_MIN: float = 0.1
## Depths from here on count as deep sleep (GDD: 0.5–1.0).
const DEEP_SLEEP_MIN: float = 0.5
const REST_OK_THRESHOLD: float = 0.5
const REST_FAILED_THRESHOLD: float = 0.2

@export var profile: NpcProfile:
	set(value):
		profile = value
		if profile != null:
			home_building = profile.home_building
			time_to_deep_sleep_hours = profile.time_to_deep_sleep_hours
			tiredness_factor = profile.tiredness_factor
@export var time_to_deep_sleep_hours: float = 3.0
## > 1 after tiring days (e.g. Bento after cutting wood): deep sleep comes sooner.
@export var tiredness_factor: float = 1.0
@export_range(0.0, 1.0) var wake_penalty: float = 0.2
## Game minutes a woken sleeper needs to doze off again while still resting.
@export var fall_asleep_delay_minutes: float = 20.0
## Routine delay (game hours) when the dawn outcome is DELAYED.
@export var delay_hours: float = 2.0

var npc_id: StringName = &""
## Building the sleeper lives in (from the profile): noises from another building's doors
## don't reach it (GDD §4.1).
var home_building: StringName = &""
## Where the noise that last woke the sleeper came from.
var last_wake_origin: Vector3 = Vector3.ZERO
var resting: bool = false
var asleep: bool = false
var hours_asleep: float = 0.0
var sleep_depth: float = 0.0
var rest_quality: float = 1.0
var awakenings: int = 0
var day_outcome: DayOutcome = DayOutcome.NORMAL
var _awake_minutes: float = 0.0
## Set at dawn: the next begin_rest starts a fresh night.
var _new_night: bool = true


func _init() -> void:
	add_to_group(LISTENER_GROUP)


func _ready() -> void:
	if profile != null and npc_id.is_empty():
		npc_id = profile.id
	TimeManager.time_advanced.connect(advance)
	TimeManager.day_phase_changed.connect(_on_day_phase_changed)


## Starts the rest period and falls asleep right away.
func begin_rest() -> void:
	if _new_night:
		rest_quality = 1.0
		awakenings = 0
		_new_night = false
	resting = true
	fall_asleep()


func end_rest() -> void:
	resting = false
	if asleep:
		_set_awake()


func fall_asleep() -> void:
	if asleep:
		return
	asleep = true
	hours_asleep = 0.0
	_awake_minutes = 0.0
	sleep_depth = depth_for(0.0)
	fell_asleep.emit()


## Wakes up because of `cause`; costs rest quality. Returns false if already awake.
func wake_up(cause: StringName) -> bool:
	if not asleep:
		return false
	_set_awake()
	awakenings += 1
	rest_quality = maxf(rest_quality - wake_penalty, 0.0)
	woke_up.emit(cause)
	EventBus.npc_woke_up.emit(npc_id, cause)
	return true


## Advances the clock by `game_minutes` (connected to TimeManager.time_advanced).
func advance(game_minutes: float) -> void:
	if asleep:
		hours_asleep += game_minutes / 60.0
		sleep_depth = depth_for(hours_asleep)
	elif resting:
		_awake_minutes += game_minutes
		if _awake_minutes >= fall_asleep_delay_minutes:
			fall_asleep()


## GDD §8.4 C depth curve, floored at LIGHT_SLEEP_MIN while asleep.
func depth_for(hours: float) -> float:
	if time_to_deep_sleep_hours <= 0.0:
		return 1.0
	return clampf(hours / time_to_deep_sleep_hours * tiredness_factor, LIGHT_SLEEP_MIN, 1.0)


func is_deep_sleep() -> bool:
	return asleep and sleep_depth >= DEEP_SLEEP_MIN


## Wake rule: the perceived noise must beat the current depth.
func would_wake(perceived: float) -> bool:
	return asleep and perceived > sleep_depth


## Whether a noise reaches the bed at all: a building's door is heard only by the people
## who live in that building.
func can_hear(noise: NoiseEvent) -> bool:
	return noise.building_id.is_empty() or noise.building_id == home_building


## SoundSystem listener callback.
func hear_noise(noise: NoiseEvent) -> void:
	if can_hear(noise) and would_wake(noise.perceived):
		last_wake_origin = noise.origin
		wake_up(noise.source_type)


## Dawn evaluation; also callable directly (tests, debug).
func evaluate_rest() -> DayOutcome:
	day_outcome = outcome_for(rest_quality)
	_new_night = true
	rest_evaluated.emit(rest_quality, day_outcome)
	EventBus.npc_rest_evaluated.emit(npc_id, rest_quality, day_outcome)
	return day_outcome


## Hours the day routine starts late (0 = normal; FAILED skips the work blocks).
func get_routine_delay_hours() -> float:
	return delay_hours if day_outcome == DayOutcome.DELAYED else 0.0


static func outcome_for(quality: float) -> DayOutcome:
	if quality >= REST_OK_THRESHOLD:
		return DayOutcome.NORMAL
	if quality >= REST_FAILED_THRESHOLD:
		return DayOutcome.DELAYED
	return DayOutcome.FAILED


func _set_awake() -> void:
	asleep = false
	hours_asleep = 0.0
	sleep_depth = 0.0
	_awake_minutes = 0.0


func _on_day_phase_changed(phase: int) -> void:
	if phase == TimeManager.DayPhase.DAWN:
		evaluate_rest()
