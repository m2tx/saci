## Firewood economy (GDD §2 pillar 4, §4.2): the bakery oven burns firewood every day,
## the lumberjack restocks it after cutting, and every cut pushes the forest edge
## toward the cave (ForestEdge swaps trees for stumps; WorldState warns at
## CAVE_WARNING_PROGRESS and exposes the cave at 1.0).
##
## The oven burns while the baker (Dona Clara) works at the oven marker, so a baker kept
## awake at night burns less. Her time at the oven is timestamped from her state changes,
## so the result does not depend on the clock step or on which `time_advanced` handler
## runs first (she may leave the oven in the same step that ends her shift). Without a baker in the scene (tests), or for clock jumps
## longer than `max_live_minutes` (NPCs do not simulate those), the oven follows
## `oven_hours` instead.
class_name FirewoodEconomy
extends Node

## Firewood units a full oven shift burns (one shift a day).
@export var oven_daily_consumption: int = 15
## Usual oven shift (start, end hours); the rate is consumption / shift length.
@export var oven_hours: Vector2 = Vector2(4.0, 7.0)
@export var baker_npc_id: StringName = &"clara"
@export var oven_marker: StringName = &"bakery_spot_oven"
## Firewood units brought back per game hour of cutting.
@export var firewood_per_cut_hour: float = 8.0
## Forest edge progress per game hour of cutting (0.05 → a 5 h cut fells a quarter).
@export var forest_progress_per_cut_hour: float = 0.05
## Longer advances than this use the schedule instead of the baker's live state.
@export var max_live_minutes: float = 60.0

## Fraction of a firewood unit burnt but not yet taken from the stock.
var burn_carry: float = 0.0
var _baker: Node
## Absolute game minutes since which the baker works at the oven (NAN: not there).
var _oven_start: float = NAN
## Oven minutes of spans that ended since the last clock step.
var _closed_oven_minutes: float = 0.0
## Absolute game minutes up to which oven time has been counted.
var _counted_until: float = -INF


func _ready() -> void:
	TimeManager.time_advanced.connect(_on_time_advanced)
	EventBus.wood_cut.connect(on_wood_cut)
	EventBus.npc_state_changed.connect(_on_npc_state_changed)


## Firewood units the oven burns per game minute while lit.
func burn_rate() -> float:
	var shift_hours: float = fposmod(oven_hours.y - oven_hours.x, 24.0)
	if shift_hours <= 0.0:
		return 0.0
	return oven_daily_consumption / (shift_hours * TimeManager.MINUTES_PER_HOUR)


## Burns `minutes` of oven time (fractions carry over to the next call).
func burn(minutes: float) -> void:
	if minutes <= 0.0:
		return
	burn_carry += burn_rate() * minutes
	# Epsilon: many small steps must add up to the same units as one big step.
	var whole: int = floori(burn_carry + 1e-6)
	if whole > 0:
		burn_carry = maxf(burn_carry - whole, 0.0)
		WorldState.consume_firewood(whole)


## The lumberjack's cut: restock the depot and advance the forest edge.
func on_wood_cut(_npc_id: StringName, hours: float) -> void:
	if hours <= 0.0:
		return
	WorldState.add_firewood(roundi(hours * firewood_per_cut_hour))
	WorldState.advance_forest_edge(hours * forest_progress_per_cut_hour)


func get_baker() -> Node:
	if is_instance_valid(_baker):
		return _baker
	_baker = null
	if not is_inside_tree():
		return null
	for node: Node in get_tree().get_nodes_in_group(&"npcs"):
		if node.get(&"npc_id") == baker_npc_id:
			_baker = node
			break
	return _baker


## True while the baker works at the oven (live NPC state).
func is_baker_at_oven(baker: Node) -> bool:
	var brain: NPCBrain = baker.get(&"brain") as NPCBrain
	return brain != null and brain.started and brain.state == NPCBrain.State.WORK \
		and brain.target_marker == oven_marker


## Game minutes of the oven shift `window` (start, end hours; may wrap midnight)
## between absolute game minutes `from` and `to`.
static func scheduled_minutes_between(from: float, to: float, window: Vector2) -> float:
	if to <= from:
		return 0.0
	var day_minutes: float = TimeManager.MINUTES_PER_DAY
	var start: float = window.x * TimeManager.MINUTES_PER_HOUR
	var length: float = fposmod(window.y - window.x, 24.0) * TimeManager.MINUTES_PER_HOUR
	var total: float = 0.0
	# A shift that starts the day before can reach into `from`'s day.
	for day: int in range(floori(from / day_minutes) - 1, floori(to / day_minutes) + 1):
		var shift_start: float = day * day_minutes + start
		var overlap: float = minf(to, shift_start + length) - maxf(from, shift_start)
		if overlap > 0.0:
			total += overlap
	return total


func _on_time_advanced(game_minutes: float) -> void:
	var now: float = TimeManager.total_minutes
	var baker: Node = get_baker()
	if baker != null and is_nan(_oven_start) and is_zero_approx(_closed_oven_minutes) \
			and is_baker_at_oven(baker):
		# Already at the oven when this economy started following her.
		_oven_start = now - game_minutes
	var live_minutes: float = _take_oven_minutes(now)
	if baker != null and game_minutes <= max_live_minutes:
		burn(live_minutes)
		return
	burn(scheduled_minutes_between(now - game_minutes, now, oven_hours))


func _on_npc_state_changed(npc_id: StringName, _state: int) -> void:
	if npc_id != baker_npc_id:
		return
	var baker: Node = get_baker()
	var at_oven: bool = baker != null and is_baker_at_oven(baker)
	var now: float = TimeManager.total_minutes
	if at_oven and is_nan(_oven_start):
		_oven_start = now
	elif not at_oven and not is_nan(_oven_start):
		_closed_oven_minutes += maxf(now - maxf(_oven_start, _counted_until), 0.0)
		_oven_start = NAN


## Oven minutes since the last call, up to `now`.
func _take_oven_minutes(now: float) -> float:
	var minutes: float = _closed_oven_minutes
	if not is_nan(_oven_start):
		minutes += maxf(now - maxf(_oven_start, _counted_until), 0.0)
	_closed_oven_minutes = 0.0
	_counted_until = now
	return minutes
