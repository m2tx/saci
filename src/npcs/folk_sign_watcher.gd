## Dona Zulmira reads the Saci's signs (GDD §5): vanished objects (once someone notices
## one is missing) and villagers woken by
## its whistle in the night. While she is awake she recognises at most one sign every
## `min_hours_between` game hours; each one is a flavour message (FOLK_SIGN_* keys) and a
## small rise of the security attention (SecuritySystem). Child of Zulmira's Npc node.
class_name FolkSignWatcher
extends Node

signal sign_noticed(sign: StringName)

const SIGN_VANISHED_OBJECT: StringName = &"vanished_object"
const SIGN_NIGHT_WHISTLE: StringName = &"night_whistle"
## Translation key of each sign's message (Stage 8 shows them).
const SIGN_TEXT_KEYS: Dictionary = {
	SIGN_VANISHED_OBJECT: "FOLK_SIGN_VANISHED_OBJECT",
	SIGN_NIGHT_WHISTLE: "FOLK_SIGN_NIGHT_WHISTLE",
}
## Wake-up causes that betray the Saci (its whistle).
const MISCHIEF_WAKE_CAUSES: Array[StringName] = [&"whistle"]

@export var min_hours_between: float = 12.0

## Signs seen but not recognised yet (oldest first, no duplicates).
var pending: Array[StringName] = []
var noticed_count: int = 0
## Absolute game minutes of the last recognised sign (-INF = never).
var last_noticed_minutes: float = -INF


func _ready() -> void:
	EventBus.item_missing_noticed.connect(_on_item_missing_noticed)
	EventBus.npc_woke_up.connect(_on_npc_woke_up)
	TimeManager.time_advanced.connect(_on_time_advanced)


func observe(sign: StringName) -> void:
	if sign not in pending:
		pending.append(sign)


static func text_key_for(sign: StringName) -> String:
	return SIGN_TEXT_KEYS.get(sign, "")


## Recognises the oldest pending sign when she is awake and not too soon after the last.
func try_notice() -> bool:
	if pending.is_empty() or not _is_awake():
		return false
	if TimeManager.total_minutes - last_noticed_minutes < min_hours_between * TimeManager.MINUTES_PER_HOUR:
		return false
	var sign: StringName = pending.pop_front()
	last_noticed_minutes = TimeManager.total_minutes
	noticed_count += 1
	sign_noticed.emit(sign)
	EventBus.folk_sign_noticed.emit(_npc_id(), sign)
	return true


func _is_awake() -> bool:
	var npc: Npc = get_parent() as Npc
	return npc == null or not npc.sleep.asleep


func _npc_id() -> StringName:
	var value: Variant = get_parent().get(&"npc_id") if get_parent() != null else null
	return value if value is StringName else &""


func _on_item_missing_noticed(_item_id: StringName, _npc_id: StringName) -> void:
	observe(SIGN_VANISHED_OBJECT)


func _on_npc_woke_up(_npc_id_woken: StringName, cause: StringName) -> void:
	if cause in MISCHIEF_WAKE_CAUSES:
		observe(SIGN_NIGHT_WHISTLE)


func _on_time_advanced(_game_minutes: float) -> void:
	try_notice()
