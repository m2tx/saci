## Stage 2: WorldState values, thresholds and EventBus notifications.
## Uses the real autoloads (available in headless --script mode).
extends "res://tests/test_case.gd"

const AlertLevel = preload("res://src/autoload/world_state.gd").AlertLevel
const FirewoodLevel = preload("res://src/autoload/world_state.gd").FirewoodLevel


func test_firewood_clamps_and_signals() -> void:
	WorldState.reset()
	var events: Array = []
	var record: Callable = func(stock: int, previous: int) -> void: events.append([stock, previous])
	EventBus.firewood_changed.connect(record)
	WorldState.consume_firewood(500)
	check_eq(WorldState.firewood_stock, 0, "firewood clamps at 0")
	WorldState.add_firewood(500)
	check_eq(WorldState.firewood_stock, 100, "firewood clamps at 100")
	WorldState.add_firewood(10)
	EventBus.firewood_changed.disconnect(record)
	check_eq(events, [[0, 70], [100, 0]], "signals only on real changes")
	WorldState.reset()


func test_firewood_thresholds() -> void:
	WorldState.reset()
	WorldState.firewood_stock = 40
	check(not WorldState.needs_firewood(), "40 does not trigger cutting")
	check_eq(WorldState.get_firewood_level(), FirewoodLevel.MEDIUM, "40 is medium")
	WorldState.firewood_stock = 39
	check(WorldState.needs_firewood(), "39 triggers cutting")
	check_eq(WorldState.get_firewood_level(), FirewoodLevel.LOW, "39 is low")
	WorldState.firewood_stock = 70
	check_eq(WorldState.get_firewood_level(), FirewoodLevel.FULL, "70 is full")
	WorldState.reset()


func test_alert_level_transitions() -> void:
	WorldState.reset()
	var events: Array = []
	var record: Callable = func(level: int, previous: int) -> void: events.append([level, previous])
	EventBus.alert_level_changed.connect(record)
	WorldState.lower_alert()
	check_eq(WorldState.security_alert_level, AlertLevel.NORMAL, "cannot go below NORMAL")
	WorldState.raise_alert()
	WorldState.raise_alert()
	WorldState.raise_alert()
	check_eq(WorldState.security_alert_level, AlertLevel.CAPITAL_GUARDS, "caps at CAPITAL_GUARDS")
	WorldState.lower_alert()
	EventBus.alert_level_changed.disconnect(record)
	check_eq(events, [[1, 0], [2, 1], [1, 2]], "alert signals")
	WorldState.reset()


func test_forest_edge_exposes_cave_once() -> void:
	WorldState.reset()
	var exposed: Array[int] = [0]
	var record: Callable = func() -> void: exposed[0] += 1
	EventBus.cave_exposed.connect(record)
	WorldState.advance_forest_edge(0.6)
	check(not WorldState.is_cave_exposed(), "0.6 keeps cave hidden")
	WorldState.advance_forest_edge(0.6)
	WorldState.advance_forest_edge(0.1)
	EventBus.cave_exposed.disconnect(record)
	check_eq(WorldState.forest_edge_progress, 1.0, "progress clamps at 1")
	check_eq(exposed[0], 1, "cave_exposed emitted once")
	WorldState.reset()


func test_deposit_item_is_unique() -> void:
	WorldState.reset()
	WorldState.deposit_item(&"lumberjack_axe")
	WorldState.deposit_item(&"lumberjack_axe")
	check_eq(WorldState.stolen_items, [&"lumberjack_axe"] as Array[StringName], "no duplicates")
	check(WorldState.is_item_stolen(&"lumberjack_axe"), "axe is stolen")
	WorldState.reset()
