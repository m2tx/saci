## Firewood economy (GDD §2 pillar 4, §4.2): the bakery oven burns firewood every day,
## the lumberjack restocks it after cutting, and every cut pushes the forest edge
## toward the cave (ForestEdge swaps trees for stumps; WorldState warns at
## CAVE_WARNING_PROGRESS and exposes the cave at 1.0).
##
## The oven burns while the baker (Dona Clara) works at the oven marker, so a baker kept
## awake at night burns less. Without a baker in the scene (tests), or for clock jumps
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


func _ready() -> void:
	TimeManager.time_advanced.connect(_on_time_advanced)
	EventBus.wood_cut.connect(on_wood_cut)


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
	var baker: Node = get_baker()
	if baker != null and game_minutes <= max_live_minutes:
		if is_baker_at_oven(baker):
			burn(game_minutes)
		return
	var now: float = TimeManager.total_minutes
	burn(scheduled_minutes_between(now - game_minutes, now, oven_hours))
