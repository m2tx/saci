## Bia's gossip (GDD §5): every item that goes missing becomes a rumor she tells the
## next time she socialises (SOCIALIZE blocks at the plaza or tavern). Each rumor raises
## the village's security attention (SecuritySystem). Child of Bia's Npc node.
class_name RumorSpreader
extends Node

signal rumor_spread(item_id: StringName)

## Items she knows are missing and has not talked about yet.
var pending: Array[StringName] = []
var spread_count: int = 0


func _ready() -> void:
	EventBus.item_stolen.connect(learn)
	TimeManager.time_advanced.connect(_on_time_advanced)


func learn(item_id: StringName) -> void:
	if item_id not in pending:
		pending.append(item_id)


## True while the NPC is chatting: arrived at a SOCIALIZE block.
func is_socializing() -> bool:
	var npc: Npc = get_parent() as Npc
	if npc == null or npc.brain == null or not npc.brain.started or npc.brain.decision == null:
		return false
	return npc.brain.state == NPCBrain.State.IDLE \
		and npc.brain.decision.action == RoutineBlock.Action.SOCIALIZE


## Tells every pending rumor (EventBus.rumor_spread for each).
func spread_all() -> void:
	var npc_id: StringName = _npc_id()
	for item_id: StringName in pending:
		spread_count += 1
		rumor_spread.emit(item_id)
		EventBus.rumor_spread.emit(item_id, npc_id)
	pending.clear()


func _on_time_advanced(_game_minutes: float) -> void:
	if not pending.is_empty() and is_socializing():
		spread_all()


func _npc_id() -> StringName:
	var value: Variant = get_parent().get(&"npc_id") if get_parent() != null else null
	return value if value is StringName else &""
