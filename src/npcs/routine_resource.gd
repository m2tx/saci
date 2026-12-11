## Daily agenda of one NPC (GDD §5, §8.4 D). Blocks must be sorted by start_hour;
## the last block wraps around midnight until the first one starts.
class_name RoutineResource
extends Resource

@export var npc_id: StringName
@export var blocks: Array[RoutineBlock] = []


## Block active at `hour` (0–24, fractional).
func get_block_at(hour: float) -> RoutineBlock:
	if blocks.is_empty():
		return null
	var active: RoutineBlock = blocks[-1]
	for block: RoutineBlock in blocks:
		if block.start_hour <= hour:
			active = block
		else:
			break
	return active


func is_sleep_time(hour: float) -> bool:
	var block: RoutineBlock = get_block_at(hour)
	return block != null and block.action_state == RoutineBlock.Action.SLEEP


## Marker of the (first) SLEEP block: the NPC's bed or resting seat.
func get_sleep_marker() -> StringName:
	for block: RoutineBlock in blocks:
		if block.action_state == RoutineBlock.Action.SLEEP:
			return block.target_marker
	return &""


## Start hour of the first block at or after `hour` (wrapping) whose action is in
## `actions`; -1 when none. Returned hours may be < `hour` (next day).
func next_start_of(actions: Array, hour: float) -> float:
	if blocks.is_empty():
		return -1.0
	var best: float = -1.0
	var best_delta: float = INF
	for block: RoutineBlock in blocks:
		if block.action_state not in actions:
			continue
		var delta: float = fposmod(block.start_hour - hour, 24.0)
		if delta < best_delta:
			best_delta = delta
			best = block.start_hour
	return best


## Every marker name this routine can send the NPC to.
func get_marker_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for block: RoutineBlock in blocks:
		for marker: StringName in [block.target_marker, block.fallback_marker, block.max_alert_marker]:
			if not marker.is_empty() and marker not in names:
				names.append(marker)
	return names


## Returns a list of problems; empty when the routine is usable.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if npc_id.is_empty():
		errors.append("missing npc_id")
	if blocks.is_empty():
		errors.append("%s: no blocks" % npc_id)
		return errors
	var previous: float = -1.0
	var has_sleep: bool = false
	for block: RoutineBlock in blocks:
		if block == null:
			errors.append("%s: null block" % npc_id)
			continue
		if block.start_hour < 0.0 or block.start_hour >= 24.0:
			errors.append("%s: start_hour %s out of range" % [npc_id, block.start_hour])
		if block.start_hour <= previous:
			errors.append("%s: blocks not sorted at %s" % [npc_id, block.start_hour])
		if block.target_marker.is_empty() and block.action_state != RoutineBlock.Action.SEARCH_FOREST:
			errors.append("%s: block at %s has no target_marker" % [npc_id, block.start_hour])
		previous = block.start_hour
		has_sleep = has_sleep or block.action_state == RoutineBlock.Action.SLEEP
	if not has_sleep:
		errors.append("%s: no SLEEP block" % npc_id)
	return errors
