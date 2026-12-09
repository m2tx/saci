## Stage 2: TimeManager clock, phases and signals.
extends "res://tests/test_case.gd"

const TimeManagerScript: GDScript = preload("res://src/autoload/time_manager.gd")
const DayPhase = TimeManagerScript.DayPhase


func test_phase_for_hour() -> void:
	var expected: Dictionary = {
		0.0: DayPhase.NIGHT, 4.99: DayPhase.NIGHT, 5.0: DayPhase.DAWN, 6.5: DayPhase.DAWN,
		7.0: DayPhase.DAY, 16.9: DayPhase.DAY, 17.0: DayPhase.DUSK, 18.9: DayPhase.DUSK,
		19.0: DayPhase.NIGHT, 23.5: DayPhase.NIGHT,
	}
	for hour: float in expected:
		check_eq(TimeManagerScript.phase_for_hour(hour), expected[hour], "phase at %s" % hour)


func test_starts_at_day_one_morning() -> void:
	var clock: Node = _new_clock()
	check_eq(clock.get_day(), 1, "start day")
	check_eq(clock.get_hour(), 6, "start hour")
	check_eq(clock.phase, DayPhase.DAWN, "start phase")
	clock.free()


func test_advance_emits_every_hour_and_phase() -> void:
	var clock: Node = _new_clock()
	var hours: Array[int] = []
	var phases: Array = []
	var days: Array[int] = []
	clock.hour_changed.connect(func(h: int) -> void: hours.append(h))
	clock.day_phase_changed.connect(func(p: int) -> void: phases.append(p))
	clock.day_changed.connect(func(d: int) -> void: days.append(d))
	clock.advance_minutes(24 * 60)  # 06:00 day 1 -> 06:00 day 2 in one call
	check_eq(hours.size(), 24, "hour signals in a skipped day")
	check_eq(hours[0], 7, "first hour signal")
	check_eq(phases, [DayPhase.DAY, DayPhase.DUSK, DayPhase.NIGHT, DayPhase.DAWN], "phase order")
	check_eq(days, [2], "day change")
	check_eq(clock.get_day(), 2, "day after advance")
	clock.free()


func test_scale_and_pause() -> void:
	var clock: Node = _new_clock()
	clock._process(60.0)  # default: 60 real seconds = 1 game hour
	check_eq(clock.get_hour(), 7, "one real minute advances one hour")
	clock.real_seconds_per_game_hour = 30.0
	clock._process(30.0)
	check_eq(clock.get_hour(), 8, "custom time scale")
	clock.paused = true
	clock._process(600.0)
	check_eq(clock.get_hour(), 8, "paused clock does not move")
	clock.free()


func test_skip_to_hour() -> void:
	var clock: Node = _new_clock()
	clock.skip_to_hour(22.0)
	check_eq(clock.get_hour(), 22, "skip forward same day")
	check_eq(clock.get_day(), 1, "same day")
	clock.skip_to_hour(4.5)
	check_eq(clock.get_day(), 2, "skip wraps to next day")
	check_eq(clock.get_hour(), 4, "hour after wrap")
	check_eq(clock.get_minute(), 30, "minute after wrap")
	clock.free()


func _new_clock() -> Node:
	var clock: Node = TimeManagerScript.new()
	clock.reset()
	return clock
