## What an NPC does for one routine block (GDD §8.4 D), resolved from the block, the
## world and the NPC's rest. Pure logic, so the decision tree is testable without a scene.
##
## Order of checks:
## 1. Work blocked by a bad night (SleepComponent DELAYED / FAILED) → IDLE at home.
## 2. Block condition not met (e.g. firewood not low) → the block's fallback.
## 3. Required item missing → SEARCH_ITEM at the smithy, then the fallback; an item Otto
##    cannot make (ItemData.replaceable false) → the owner wanders the village searching.
## 4. Otherwise the block itself.
## Then, at max alert (Capital Guards here), a PATROL takes the block's `max_alert_marker`.
class_name RoutineDecision
extends RefCounted

enum Reason { ROUTINE, CONDITION_FALLBACK, ITEM_MISSING, TIRED, ITEM_MISSING_WANDER }

## Where NPCs go to ask for a replacement of a missing tool (GDD §5: Mestre Otto).
const REPLACEMENT_MARKER: StringName = &"smithy_spot_anvil"
const WORK_ACTIONS: Array[RoutineBlock.Action] = [
	RoutineBlock.Action.WORK, RoutineBlock.Action.PATROL, RoutineBlock.Action.GATHER,
	RoutineBlock.Action.DELIVER, RoutineBlock.Action.CUT_WOOD, RoutineBlock.Action.LIGHT_TORCHES,
	RoutineBlock.Action.FISH, RoutineBlock.Action.SEARCH_FOREST,
]

var block: RoutineBlock
var action: RoutineBlock.Action = RoutineBlock.Action.IDLE
var marker: StringName
var reason: Reason = Reason.ROUTINE
## Set with ITEM_MISSING: the item to report at REPLACEMENT_MARKER.
var missing_item_id: StringName
## Where to go after the search (the block's fallback).
var after_search_action: RoutineBlock.Action = RoutineBlock.Action.IDLE
var after_search_marker: StringName


## `world` is the WorldState (needs_firewood, is_item_missing); `home_marker` is where a
## tired NPC stays (its bed).
static func decide(p_block: RoutineBlock, world: Node, work_blocked: bool, home_marker: StringName) -> RoutineDecision:
	var decision: RoutineDecision = RoutineDecision.new()
	decision.block = p_block
	if p_block == null:
		decision.marker = home_marker
		return decision
	decision.action = p_block.action_state
	decision.marker = p_block.target_marker
	var fallback_marker: StringName = p_block.fallback_marker if not p_block.fallback_marker.is_empty() else home_marker
	if work_blocked and is_work(p_block.action_state):
		decision.action = RoutineBlock.Action.IDLE
		decision.marker = home_marker
		decision.reason = Reason.TIRED
	elif not p_block.is_condition_met(world):
		decision.action = p_block.fallback_action
		decision.marker = fallback_marker
		decision.reason = Reason.CONDITION_FALLBACK
	elif not p_block.required_item_id.is_empty() and world.call(&"is_item_missing", p_block.required_item_id):
		decision.marker = REPLACEMENT_MARKER
		decision.reason = Reason.ITEM_MISSING
		var item: ItemData = ItemData.load_by_id(p_block.required_item_id)
		if item != null and not item.replaceable:
			decision.marker = fallback_marker
			decision.reason = Reason.ITEM_MISSING_WANDER
		decision.missing_item_id = p_block.required_item_id
		decision.after_search_action = p_block.fallback_action
		decision.after_search_marker = fallback_marker
	if decision.action == RoutineBlock.Action.PATROL and not p_block.max_alert_marker.is_empty() \
			and int(world.get(&"security_alert_level")) == WorldState.AlertLevel.CAPITAL_GUARDS:
		decision.marker = p_block.max_alert_marker
	return decision


static func is_work(p_action: RoutineBlock.Action) -> bool:
	return p_action in WORK_ACTIONS


func is_search() -> bool:
	return reason == Reason.ITEM_MISSING


## Searching the village for an item nobody can replace (no smithy visit).
func is_wander_search() -> bool:
	return reason == Reason.ITEM_MISSING_WANDER
