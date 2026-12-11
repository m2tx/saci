## Bia's gossip (GDD §5): every item a villager notices is missing becomes a rumor she
## tells the next time she socialises (SOCIALIZE blocks at the plaza or tavern). Each rumor
## raises the village's security attention (SecuritySystem). Learning one warns her, so
## she warns her chat circle in turn (NpcPerception.warn). Child of Bia's Npc node.
class_name RumorSpreader
extends Node

signal rumor_spread(item_id: StringName)

## Items she knows are missing and has not talked about yet.
var pending: Array[StringName] = []
var spread_count: int = 0


func _ready() -> void:
	EventBus.item_missing_noticed.connect(func(item_id: StringName, _npc_id: StringName) -> void:
		learn(item_id))
	TimeManager.time_advanced.connect(_on_time_advanced)


func learn(item_id: StringName) -> void:
	if item_id not in pending:
		pending.append(item_id)
	var npc: Npc = get_parent() as Npc
	if npc != null and npc.perception != null:
		npc.perception.warn()


## True while the NPC is chatting: arrived at a SOCIALIZE block.
func is_socializing() -> bool:
	var npc: Npc = get_parent() as Npc
	return npc != null and npc.brain != null and npc.brain.is_socializing()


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
