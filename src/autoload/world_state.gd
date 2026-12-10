## Persistent world state (GDD §4.2, §4.3, §8.4 A). Changes are announced on EventBus.
extends Node

enum AlertLevel { NORMAL, HEIGHTENED, CAPITAL_GUARDS }
enum FirewoodLevel { LOW, MEDIUM, FULL }

const FIREWOOD_MAX: int = 100
const FIREWOOD_START: int = 70
## Below this the lumberjack goes to the forest (GDD §8.4 A).
const FIREWOOD_CUT_THRESHOLD: int = 40
const FIREWOOD_FULL_THRESHOLD: int = 70
## At this progress the cave's cover is gone (GDD §4.2).
const CAVE_EXPOSED_PROGRESS: float = 1.0
## From this progress on the cave is in danger (warning before the fail state).
const CAVE_WARNING_PROGRESS: float = 0.75

var firewood_stock: int = FIREWOOD_START:
	set = set_firewood_stock
var forest_edge_progress: float = 0.0:
	set = set_forest_edge_progress
var security_alert_level: AlertLevel = AlertLevel.NORMAL:
	set = set_security_alert_level
var stolen_items: Array[StringName] = []
## Items gone from their owners: picked up by the Saci (carried or stashed) and not
## replaced yet. NPCs check this, not stolen_items, to know an item is unavailable.
var missing_items: Array[StringName] = []


func _ready() -> void:
	EventBus.item_stolen.connect(mark_item_missing)


## Restores the start of a new game (emits change signals, so listeners refresh).
func reset() -> void:
	firewood_stock = FIREWOOD_START
	forest_edge_progress = 0.0
	security_alert_level = AlertLevel.NORMAL
	stolen_items.clear()
	missing_items.clear()


func set_firewood_stock(value: int) -> void:
	var previous: int = firewood_stock
	firewood_stock = clampi(value, 0, FIREWOOD_MAX)
	if firewood_stock != previous:
		EventBus.firewood_changed.emit(firewood_stock, previous)


func consume_firewood(amount: int) -> void:
	firewood_stock -= amount


func add_firewood(amount: int) -> void:
	firewood_stock += amount


func needs_firewood() -> bool:
	return firewood_stock < FIREWOOD_CUT_THRESHOLD


## Torches put out by rain (group `torches`, see Torch).
func get_doused_torches() -> Array[Node3D]:
	var doused: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(&"torches"):
		if node.get(&"doused"):
			doused.append(node as Node3D)
	return doused


## The guard relights doused torches, but only once the rain has stopped (GDD §6.11).
func needs_torch_relight() -> bool:
	return not WeatherManager.is_raining() and not get_doused_torches().is_empty()


func get_firewood_level() -> FirewoodLevel:
	if firewood_stock >= FIREWOOD_FULL_THRESHOLD:
		return FirewoodLevel.FULL
	if firewood_stock >= FIREWOOD_CUT_THRESHOLD:
		return FirewoodLevel.MEDIUM
	return FirewoodLevel.LOW


func set_forest_edge_progress(value: float) -> void:
	var was_exposed: bool = is_cave_exposed()
	var was_threatened: bool = is_cave_threatened()
	var previous: float = forest_edge_progress
	forest_edge_progress = clampf(value, 0.0, 1.0)
	if is_equal_approx(forest_edge_progress, previous):
		return
	EventBus.forest_edge_changed.emit(forest_edge_progress)
	if is_cave_threatened() and not was_threatened:
		EventBus.cave_threatened.emit(forest_edge_progress)
	if is_cave_exposed() and not was_exposed:
		EventBus.cave_exposed.emit()


func advance_forest_edge(amount: float) -> void:
	forest_edge_progress += amount


func is_cave_exposed() -> bool:
	return forest_edge_progress >= CAVE_EXPOSED_PROGRESS


func is_cave_threatened() -> bool:
	return forest_edge_progress >= CAVE_WARNING_PROGRESS


func set_security_alert_level(value: AlertLevel) -> void:
	var previous: AlertLevel = security_alert_level
	security_alert_level = clampi(value, AlertLevel.NORMAL, AlertLevel.CAPITAL_GUARDS) as AlertLevel
	if security_alert_level != previous:
		EventBus.alert_level_changed.emit(security_alert_level, previous)


func raise_alert() -> void:
	security_alert_level = (security_alert_level + 1) as AlertLevel


func lower_alert() -> void:
	security_alert_level = (security_alert_level - 1) as AlertLevel


func deposit_item(item_id: StringName) -> void:
	if item_id in stolen_items:
		return
	stolen_items.append(item_id)
	EventBus.item_deposited.emit(item_id)


func is_item_stolen(item_id: StringName) -> bool:
	return item_id in stolen_items


func mark_item_missing(item_id: StringName) -> void:
	if item_id not in missing_items:
		missing_items.append(item_id)


func is_item_missing(item_id: StringName) -> bool:
	return item_id in missing_items


## A hidden item was found and handed back to its owner (GDD §4.3).
func return_item(item_id: StringName, by_npc_id: StringName, owner_id: StringName) -> void:
	if item_id not in missing_items:
		return
	missing_items.erase(item_id)
	EventBus.item_returned.emit(item_id, by_npc_id, owner_id)


## A replacement exists again (e.g. Mestre Otto forged a new axe). stolen_items keeps
## the record of what was stashed.
func restore_item(item_id: StringName) -> void:
	if item_id not in missing_items:
		return
	missing_items.erase(item_id)
	EventBus.item_replaced.emit(item_id)
