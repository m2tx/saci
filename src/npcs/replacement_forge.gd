## Mestre Otto's replacement work (GDD §5): when an NPC reports a missing tool at the
## smithy, Otto forges a new one after `forge_hours` of his own work time in the smithy.
## Child of Otto's Npc node; when done, WorldState.restore_item → EventBus.item_replaced,
## and the game's ItemSpawner puts the new item back at its anchor.
## Without his own hammer (`tool_item_id`) Otto cannot forge anything else: when he notices
## it is gone he makes himself a new one first, at `improvised_factor` speed.
class_name ReplacementForge
extends Node

signal item_forged(item_id: StringName)

@export var forge_hours: float = 4.0
## Otto only forges while working at markers with this prefix.
@export var workshop_prefix: String = "smithy_"
@export var tool_item_id: StringName = &"smith_hammer"
@export_range(0.05, 1.0) var improvised_factor: float = 0.5

## item_id → game hours of work left.
var pending: Dictionary = {}


func _ready() -> void:
	EventBus.replacement_requested.connect(request)
	EventBus.item_missing_noticed.connect(_on_item_missing_noticed)
	TimeManager.time_advanced.connect(_on_time_advanced)
	# A hidden tool handed back needs no new one.
	EventBus.item_returned.connect(func(item_id: StringName, _by: StringName, _owner: StringName) -> void:
		pending.erase(item_id))


func request(item_id: StringName, _npc_id: StringName = &"") -> bool:
	if pending.has(item_id) or not WorldState.is_item_missing(item_id):
		return false
	pending[item_id] = forge_hours
	return true


func is_forging(item_id: StringName) -> bool:
	return pending.has(item_id)


func is_tool_missing() -> bool:
	return not tool_item_id.is_empty() and WorldState.is_item_missing(tool_item_id)


## Progresses every order by `game_minutes` when `working`; without the hammer only the
## hammer itself, slowly.
func advance(game_minutes: float, working: bool) -> void:
	if not working:
		return
	var no_tool: bool = is_tool_missing()
	for item_id: StringName in pending.keys():
		if no_tool and item_id != tool_item_id:
			continue
		pending[item_id] -= game_minutes / 60.0 * (improvised_factor if no_tool else 1.0)
		if pending[item_id] <= 0.0:
			pending.erase(item_id)
			WorldState.restore_item(item_id)
			item_forged.emit(item_id)


func is_working() -> bool:
	var npc: Npc = get_parent() as Npc
	if npc == null or npc.brain == null:
		return false
	return npc.brain.state == NPCBrain.State.WORK and String(npc.brain.target_marker).begins_with(workshop_prefix)


func _on_item_missing_noticed(item_id: StringName, _npc_id: StringName) -> void:
	if item_id == tool_item_id:
		request(item_id)


func _on_time_advanced(game_minutes: float) -> void:
	advance(game_minutes, is_working())
