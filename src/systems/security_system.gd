## Security escalation (GDD §4.3, §8.4 A). The village's `attention` grows with the
## relevance of every item a villager notices is missing (ItemData.relevance, once per
## disappearance; not when the Saci picks it up), Bia's rumors, Dona
## Zulmira's folk signs and the Saci being caught, and slowly decays. It sets
## WorldState.security_alert_level:
##   attention ≥ heightened_threshold      → HEIGHTENED (warned villagers see farther)
##   attention ≥ capital_guards_threshold  → CAPITAL_GUARDS: `guard_count` Capital Guards
##     come for `guard_duration_hours` (one searches the forest by day, the others walk the
##     rounds around the houses), then leave; attention drops back
##     to heightened_threshold and keeps decaying.
class_name SecuritySystem
extends Node3D

const GROUP: StringName = &"security_system"
const ITEM_DATA_PATH: String = "res://assets/data/items/%s.tres"

@export var heightened_threshold: float = 5.0
@export var capital_guards_threshold: float = 10.0
## Attention lost per game day (not while the Capital Guards are here).
@export var decay_per_day: float = 2.0
@export var guard_duration_hours: float = 24.0
## Share of an item's relevance a rumor adds.
@export var rumor_factor: float = 0.5
@export var folk_sign_attention: float = 1.0
@export var caught_attention: float = 2.0
@export var guard_scene: PackedScene
@export var guard_count: int = 2
## Guards start at evenly spread children of this marker (they patrol it).
@export var guard_marker: StringName = &"HouseRoundsRoute"
## The first `forest_searcher_count` guards follow this routine instead of the profile's:
## the forest by day, the house rounds by night (GDD §4.3). The others keep the rounds.
@export var forest_routine: RoutineResource
@export var forest_searcher_count: int = 1

var attention: float = 0.0
## Game hours the Capital Guards stay; 0 when they are not here.
var guard_hours_left: float = 0.0
var guards: Array[Node3D] = []
## Missing items whose relevance was already added (until they come back).
var _counted: Array[StringName] = []


func _ready() -> void:
	add_to_group(GROUP)
	TimeManager.time_advanced.connect(advance)
	EventBus.item_missing_noticed.connect(_on_item_missing_noticed)
	EventBus.item_replaced.connect(_on_item_back)
	EventBus.item_returned.connect(func(item_id: StringName, _by: StringName, _owner: StringName) -> void:
		_on_item_back(item_id))
	EventBus.rumor_spread.connect(_on_rumor_spread)
	EventBus.folk_sign_noticed.connect(_on_folk_sign_noticed)
	EventBus.player_caught.connect(_on_player_caught)


func has_capital_guards() -> bool:
	return guard_hours_left > 0.0


## WorldState.AlertLevel for an attention value.
func level_for(value: float) -> int:
	if value >= capital_guards_threshold:
		return WorldState.AlertLevel.CAPITAL_GUARDS
	if value >= heightened_threshold:
		return WorldState.AlertLevel.HEIGHTENED
	return WorldState.AlertLevel.NORMAL


## Relevance weight of an item id (1 when the item has no data).
static func relevance_of(item_id: StringName) -> int:
	var path: String = ITEM_DATA_PATH % item_id
	if not ResourceLoader.exists(path):
		return 1
	var item: ItemData = load(path) as ItemData
	return item.relevance if item != null else 1


func add_attention(amount: float) -> void:
	if amount <= 0.0:
		return
	_set_attention(attention + amount)
	if not has_capital_guards() and level_for(attention) == WorldState.AlertLevel.CAPITAL_GUARDS:
		call_capital_guards()
	_update_level()


## Time passes: attention decays, or the guards' stay runs out.
func advance(game_minutes: float) -> void:
	var hours: float = game_minutes / TimeManager.MINUTES_PER_HOUR
	if has_capital_guards():
		guard_hours_left -= hours
		if guard_hours_left <= 0.0:
			dismiss_capital_guards()
		return
	if attention > 0.0:
		_set_attention(maxf(attention - decay_per_day * hours / TimeManager.HOURS_PER_DAY, 0.0))
		_update_level()


func call_capital_guards() -> void:
	guard_hours_left = guard_duration_hours
	_spawn_guards()
	EventBus.capital_guards_arrived.emit(guards.size())


func dismiss_capital_guards() -> void:
	guard_hours_left = 0.0
	for guard: Node3D in guards:
		if is_instance_valid(guard):
			guard.queue_free()
	guards.clear()
	_set_attention(minf(attention, heightened_threshold))
	_update_level()
	EventBus.capital_guards_left.emit()


## Back to a calm village (new game, tests).
func reset() -> void:
	if has_capital_guards():
		dismiss_capital_guards()
	_counted.clear()
	_set_attention(0.0)
	_update_level()


func _update_level() -> void:
	if has_capital_guards():
		WorldState.security_alert_level = WorldState.AlertLevel.CAPITAL_GUARDS
	else:
		WorldState.security_alert_level = mini(level_for(attention), WorldState.AlertLevel.HEIGHTENED) as WorldState.AlertLevel


func _set_attention(value: float) -> void:
	if is_equal_approx(value, attention):
		return
	attention = value
	EventBus.security_attention_changed.emit(attention)


func _spawn_guards() -> void:
	if guard_scene == null or not is_inside_tree():
		return
	var route: Node3D = MarkerLookup.find(self, guard_marker)
	var points: Array[Node3D] = []
	if route != null:
		for child: Node in route.get_children():
			if child is Node3D:
				points.append(child)
	for i: int in guard_count:
		var guard: Node3D = guard_scene.instantiate() as Node3D
		guard.name = "CapitalGuard%d" % i
		add_child(guard)
		if not points.is_empty():
			guard.global_position = points[(i * points.size()) / guard_count].global_position
		var guard_id: StringName = StringName("capital_guard_%d" % i)
		guard.set(&"npc_id", guard_id)
		var sleep: Node = guard.get_node_or_null(^"SleepComponent")
		if sleep != null:
			sleep.set(&"npc_id", guard_id)
		var brain: NPCBrain = guard.get_node_or_null(^"NPCBrain") as NPCBrain
		if brain != null and i < forest_searcher_count and forest_routine != null:
			brain.routine_override = forest_routine
		guards.append(guard)


func _on_item_missing_noticed(item_id: StringName, _npc_id: StringName) -> void:
	if item_id in _counted:
		return
	_counted.append(item_id)
	add_attention(relevance_of(item_id))


func _on_item_back(item_id: StringName) -> void:
	_counted.erase(item_id)


func _on_rumor_spread(item_id: StringName, _npc_id: StringName) -> void:
	add_attention(relevance_of(item_id) * rumor_factor)


func _on_folk_sign_noticed(_npc_id: StringName, _sign: StringName) -> void:
	add_attention(folk_sign_attention)


func _on_player_caught(_npc_id: StringName) -> void:
	add_attention(caught_attention)
