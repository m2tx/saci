## One block of an NPC's daily agenda (GDD §8.4 D). Active from `start_hour`
## until the next block of the same routine starts.
class_name RoutineBlock
extends Resource

## New values go at the end: routines store them as integers.
enum Action { SLEEP, IDLE, WORK, PATROL, GATHER, DELIVER, SOCIALIZE, CUT_WOOD, LIGHT_TORCHES, FISH, SEARCH_FOREST }
enum Condition { NONE, FIREWOOD_LOW, TORCHES_DOUSED }

@export_range(0.0, 24.0, 0.25) var start_hour: float = 0.0
## Node name of the destination (a building `<name>_spot_*` marker or a world marker).
@export var target_marker: StringName
@export var action_state: Action = Action.IDLE
## Item the NPC needs for this block (e.g. &"lumberjack_axe"); empty = none.
## When it is missing the NPC brain switches to SEARCH_ITEM (Stage 6).
@export var required_item_id: StringName
## When the condition is not met, the NPC does the fallback instead.
@export var condition: Condition = Condition.NONE
@export var fallback_action: Action = Action.IDLE
@export var fallback_marker: StringName
## While the Capital Guards are in the village (max alert), a PATROL of this block (or its
## PATROL fallback) walks this route instead (GDD §4.3: rounds around the houses).
@export var max_alert_marker: StringName


## `world` is the WorldState (passed in to keep this testable).
func is_condition_met(world: Node) -> bool:
	match condition:
		Condition.FIREWOOD_LOW:
			return world.call(&"needs_firewood")
		Condition.TORCHES_DOUSED:
			return world.call(&"needs_torch_relight")
		_:
			return true
