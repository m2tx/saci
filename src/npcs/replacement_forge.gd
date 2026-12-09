## Mestre Otto's replacement work (GDD §5): when an NPC reports a missing tool at the
## smithy, Otto forges a new one after `forge_hours` of his own work time in the smithy.
## Child of Otto's Npc node; when done, WorldState.restore_item → EventBus.item_replaced,
## and the game's ItemSpawner puts the new item back at its anchor.
class_name ReplacementForge
extends Node

signal item_forged(item_id: StringName)

@export var forge_hours: float = 4.0
## Otto only forges while working at markers with this prefix.
@export var workshop_prefix: String = "smithy_"

## item_id → game hours of work left.
var pending: Dictionary = {}


func _ready() -> void:
	EventBus.replacement_requested.connect(request)
	TimeManager.time_advanced.connect(_on_time_advanced)


func request(item_id: StringName, _npc_id: StringName = &"") -> bool:
	if pending.has(item_id) or not WorldState.is_item_missing(item_id):
		return false
	pending[item_id] = forge_hours
	return true


func is_forging(item_id: StringName) -> bool:
	return pending.has(item_id)


## Progresses every order by `game_minutes` when `working`.
func advance(game_minutes: float, working: bool) -> void:
	if not working:
		return
	for item_id: StringName in pending.keys():
		pending[item_id] -= game_minutes / 60.0
		if pending[item_id] <= 0.0:
			pending.erase(item_id)
			WorldState.restore_item(item_id)
			item_forged.emit(item_id)


func is_working() -> bool:
	var npc: Npc = get_parent() as Npc
	if npc == null or npc.brain == null:
		return false
	return npc.brain.state == NPCBrain.State.WORK and String(npc.brain.target_marker).begins_with(workshop_prefix)


func _on_time_advanced(game_minutes: float) -> void:
	advance(game_minutes, is_working())
