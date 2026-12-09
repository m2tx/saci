## Continuous game clock (GDD §2 pillar 2, §8.4 A).
## Time is stored as game minutes since day 1, 00:00.
extends Node

enum DayPhase { DAWN, DAY, DUSK, NIGHT }

signal hour_changed(hour: int)
signal day_phase_changed(phase: DayPhase)
signal day_changed(day: int)
## Emitted on every advance, with the game minutes that passed (for sleep, consumption...).
signal time_advanced(game_minutes: float)

const MINUTES_PER_HOUR: int = 60
const HOURS_PER_DAY: int = 24
const MINUTES_PER_DAY: int = MINUTES_PER_HOUR * HOURS_PER_DAY
const DEFAULT_REAL_SECONDS_PER_GAME_HOUR: float = 60.0
const START_DAY: int = 1
const START_HOUR: float = 6.0

const DAWN_START: float = 5.0
const DAY_START: float = 7.0
const DUSK_START: float = 17.0
const NIGHT_START: float = 19.0

## Real seconds for one game hour (default: 1 real minute = 1 game hour).
var real_seconds_per_game_hour: float = DEFAULT_REAL_SECONDS_PER_GAME_HOUR
var paused: bool = false
var total_minutes: float = 0.0
var phase: DayPhase = DayPhase.NIGHT


func _ready() -> void:
	reset()


func _process(delta: float) -> void:
	if paused or real_seconds_per_game_hour <= 0.0:
		return
	advance_minutes(delta * MINUTES_PER_HOUR / real_seconds_per_game_hour)


## Restores the start of a new game without emitting signals.
func reset() -> void:
	real_seconds_per_game_hour = DEFAULT_REAL_SECONDS_PER_GAME_HOUR
	paused = false
	total_minutes = (START_DAY - 1) * MINUTES_PER_DAY + START_HOUR * MINUTES_PER_HOUR
	phase = phase_for_hour(get_hour_float())


## Advances the clock, emitting hour/day/phase signals for every boundary crossed,
## so skipping time never skips routine blocks.
func advance_minutes(minutes: float) -> void:
	if minutes <= 0.0:
		return
	var target: float = total_minutes + minutes
	var next_hour_mark: float = (floorf(total_minutes / MINUTES_PER_HOUR) + 1.0) * MINUTES_PER_HOUR
	while next_hour_mark <= target:
		total_minutes = next_hour_mark
		_on_hour_reached()
		next_hour_mark += MINUTES_PER_HOUR
	total_minutes = target
	time_advanced.emit(minutes)


## Debug helper: jumps forward to the next occurrence of `hour` (0–24).
func skip_to_hour(hour: float) -> void:
	var delta_hours: float = fposmod(hour - get_hour_float(), HOURS_PER_DAY)
	if is_zero_approx(delta_hours):
		delta_hours = HOURS_PER_DAY
	advance_minutes(delta_hours * MINUTES_PER_HOUR)


func get_day() -> int:
	return int(total_minutes / MINUTES_PER_DAY) + 1


func get_hour() -> int:
	return int(get_hour_float())


func get_minute() -> int:
	return int(fposmod(total_minutes, MINUTES_PER_HOUR))


## Hour of the day with fraction, e.g. 7.5 for 07:30.
func get_hour_float() -> float:
	return fposmod(total_minutes, MINUTES_PER_DAY) / MINUTES_PER_HOUR


func is_night() -> bool:
	return phase == DayPhase.NIGHT


static func phase_for_hour(hour: float) -> DayPhase:
	if hour >= NIGHT_START or hour < DAWN_START:
		return DayPhase.NIGHT
	if hour < DAY_START:
		return DayPhase.DAWN
	if hour < DUSK_START:
		return DayPhase.DAY
	return DayPhase.DUSK


func _on_hour_reached() -> void:
	var hour: int = get_hour()
	if hour == 0:
		day_changed.emit(get_day())
	hour_changed.emit(hour)
	var new_phase: DayPhase = phase_for_hour(float(hour))
	if new_phase != phase:
		phase = new_phase
		day_phase_changed.emit(phase)
