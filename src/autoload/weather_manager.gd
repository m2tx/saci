## Village weather (GDD §6.11). Autoload `WeatherManager`.
## Every game day there is a small chance (`rain_chance_per_day`) of one shower of a few
## hours. Rain douses the exposed torches (Torch), hides the Saci's noise a little
## (SoundSystem masking) and shortens NPC sight (NpcPerception).
## The shower of each day is rolled at midnight (and for the first day at reset), then
## starts and stops on the TimeManager's hour signals.
extends Node

enum Weather { CLEAR, RAIN }

signal weather_changed(weather: Weather)

const MINUTES_PER_HOUR: float = 60.0
const MINUTES_PER_DAY: float = 1440.0
## Masking added to every noise while it rains (SoundSystem.masking_at).
const RAIN_NOISE_MASKING: float = 0.15
## NPC view distance multiplier while it rains.
const RAIN_VIEW_FACTOR: float = 0.8
const DEFAULT_RAIN_CHANCE: float = 0.08

## Chance that a given day has a shower (minimal: rain is rare).
@export_range(0.0, 1.0) var rain_chance_per_day: float = DEFAULT_RAIN_CHANCE
@export var min_rain_hours: int = 2
@export var max_rain_hours: int = 5
## Off: no rain is rolled (the test runner turns it off; tests force rain with start_rain()).
var random_weather: bool = true
var weather: Weather = Weather.CLEAR
## Absolute game minutes of the scheduled (or forced) shower; start < 0 = none.
var rain_start_minutes: float = -1.0
var rain_end_minutes: float = -1.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	TimeManager.day_changed.connect(_on_day_changed)
	TimeManager.hour_changed.connect(_on_hour_changed)
	reset()


## Clear sky and a fresh roll for the rest of the current day, without signals.
func reset() -> void:
	weather = Weather.CLEAR
	rain_start_minutes = -1.0
	rain_end_minutes = -1.0
	# Never in the first hour of a new game.
	_roll_day(TimeManager.get_hour() + 2)


func set_seed(value: int) -> void:
	_rng.seed = value


func is_raining() -> bool:
	return weather == Weather.RAIN


func get_noise_masking() -> float:
	return RAIN_NOISE_MASKING if is_raining() else 0.0


func get_view_factor() -> float:
	return RAIN_VIEW_FACTOR if is_raining() else 1.0


## Debug / tests: rains from now for `hours` game hours.
func start_rain(hours: float) -> void:
	rain_start_minutes = TimeManager.total_minutes
	rain_end_minutes = TimeManager.total_minutes + hours * MINUTES_PER_HOUR
	_set_weather(Weather.RAIN)


func stop_rain() -> void:
	rain_start_minutes = -1.0
	rain_end_minutes = -1.0
	_set_weather(Weather.CLEAR)


## Rolls today's shower, starting no earlier than `earliest_hour`. Returns true if it rains.
func _roll_day(earliest_hour: int) -> bool:
	if not random_weather or earliest_hour > 22 or _rng.randf() >= rain_chance_per_day:
		return false
	var day_start: float = (TimeManager.get_day() - 1) * MINUTES_PER_DAY
	var start_hour: int = _rng.randi_range(earliest_hour, 22)
	rain_start_minutes = day_start + start_hour * MINUTES_PER_HOUR
	rain_end_minutes = rain_start_minutes + _rng.randi_range(min_rain_hours, max_rain_hours) * MINUTES_PER_HOUR
	return true


func _on_day_changed(_day: int) -> void:
	# A shower from yesterday may still be falling: keep it.
	if rain_end_minutes > TimeManager.total_minutes:
		return
	_roll_day(0)


func _on_hour_changed(_hour: int) -> void:
	var now: float = TimeManager.total_minutes
	var raining: bool = rain_start_minutes >= 0.0 and now >= rain_start_minutes and now < rain_end_minutes
	_set_weather(Weather.RAIN if raining else Weather.CLEAR)


func _set_weather(value: Weather) -> void:
	if weather == value:
		return
	weather = value
	weather_changed.emit(weather)
