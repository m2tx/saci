## On-screen event messages (GDD §7): turns EventBus events into short pt-BR lines
## ("O machado de Seu Bento sumiu!", "Guardas da Capital chegaram ao vilarejo!") that
## fade after `message_seconds`. Every text comes from strings.csv.
class_name EventFeed
extends VBoxContainer

signal message_shown(text: String)

## Wake-up causes the Saci is behind (its whistle and doors).
const SACI_NOISES: Array[StringName] = [&"whistle", &"door_open", &"door_close", &"door_force"]

@export var message_seconds: float = 6.0
@export var max_messages: int = 5

## Texts on screen, oldest first (mirrors the labels).
var messages: PackedStringArray = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.item_missing_noticed.connect(func(item_id: StringName, _npc_id: StringName) -> void:
		push(missing_message(item_id)))
	EventBus.item_deposited.connect(func(item_id: StringName) -> void:
		push(tr("MSG_ITEM_STASHED") % UiText.item_name(item_id)))
	EventBus.item_replaced.connect(func(item_id: StringName) -> void:
		push(tr("MSG_ITEM_REPLACED") % UiText.item_name(item_id)))
	EventBus.item_returned.connect(func(item_id: StringName, by_npc_id: StringName, owner_id: StringName) -> void:
		push(returned_message(item_id, by_npc_id, owner_id)))
	EventBus.rumor_spread.connect(func(item_id: StringName, npc_id: StringName) -> void:
		push(tr("MSG_RUMOR") % [UiText.npc_name(npc_id, self), UiText.item_name(item_id)]))
	EventBus.folk_sign_noticed.connect(func(_npc_id: StringName, sign: StringName) -> void:
		push(tr(FolkSignWatcher.text_key_for(sign))))
	EventBus.capital_guards_arrived.connect(func(_count: int) -> void: push(tr("MSG_GUARDS_ARRIVED")))
	EventBus.capital_guards_left.connect(func() -> void: push(tr("MSG_GUARDS_LEFT")))
	EventBus.forest_search_started.connect(func(_npc_id: StringName) -> void:
		push(tr("MSG_GUARD_FOREST_SEARCH")))
	EventBus.alert_level_changed.connect(func(level: int, previous: int) -> void:
		push(alert_message(level, previous)))
	EventBus.cave_threatened.connect(func(_progress: float) -> void: push(tr("MSG_CAVE_THREATENED")))
	EventBus.cave_exposed.connect(func() -> void: push(tr("MSG_CAVE_EXPOSED")))
	EventBus.player_spotted.connect(func(npc_id: StringName, _position: Vector3) -> void:
		push(tr("MSG_SPOTTED") % UiText.npc_name(npc_id, self)))
	EventBus.player_caught.connect(func(npc_id: StringName) -> void:
		push(tr("MSG_CAUGHT") % UiText.npc_name(npc_id, self)))
	EventBus.guard_alerted.connect(func(_origin: Vector3, _type: StringName) -> void:
		push(tr("MSG_GUARD_ALERTED")))
	EventBus.npc_woke_up.connect(func(npc_id: StringName, cause: StringName) -> void:
		if cause in SACI_NOISES:
			push(tr("MSG_WOKE_UP") % UiText.npc_name(npc_id, self)))
	EventBus.npc_rest_evaluated.connect(func(npc_id: StringName, _quality: float, outcome: int) -> void:
		push(rest_message(npc_id, outcome)))
	EventBus.wood_cut.connect(func(npc_id: StringName, _hours: float) -> void:
		push(tr("MSG_WOOD_CUT") % UiText.npc_name(npc_id, self)))


func _process(delta: float) -> void:
	for label: Node in get_children():
		var age: float = label.get_meta(&"age", 0.0) + delta
		label.set_meta(&"age", age)
		var remaining: float = message_seconds - age
		(label as Label).modulate.a = clampf(remaining, 0.0, 1.0)
		if remaining <= 0.0:
			_remove(label as Label)


## Shows `text` (ignored when empty or the same as the newest line).
func push(text: String) -> void:
	if text.is_empty() or (not messages.is_empty() and messages[-1] == text):
		return
	while messages.size() >= max_messages and get_child_count() > 0:
		_remove(get_child(0) as Label)
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_meta(&"age", 0.0)
	Hud.style_label(label, 18)
	add_child(label)
	messages.append(text)
	message_shown.emit(text)


## "Vigia Tiago achou e devolveu a Joselino: vara de pesca." / "Joselino achou de volta: vara de pesca."
func returned_message(item_id: StringName, by_npc_id: StringName, owner_id: StringName) -> String:
	var item: String = UiText.item_name_in_sentence(item_id)
	if by_npc_id == owner_id:
		return tr("MSG_ITEM_FOUND") % [UiText.npc_name(owner_id, self), item]
	return tr("MSG_ITEM_RETURNED") % [UiText.npc_name(by_npc_id, self), UiText.npc_name(owner_id, self), item]


func missing_message(item_id: StringName) -> String:
	var key: String = UiText.MISSING_MESSAGE_PREFIX + String(item_id).to_upper()
	# Items without their own line use the generic one.
	return tr(key) if tr(key) != key else tr("MSG_ITEM_MISSING") % UiText.item_name(item_id)


func alert_message(level: int, previous: int) -> String:
	if level == WorldState.AlertLevel.HEIGHTENED and previous < level:
		return tr("MSG_ALERT_HEIGHTENED")
	if level == WorldState.AlertLevel.NORMAL:
		return tr("MSG_ALERT_NORMAL")
	return ""


func rest_message(npc_id: StringName, outcome: int) -> String:
	match outcome:
		SleepComponent.DayOutcome.DELAYED:
			return tr("MSG_REST_DELAYED") % UiText.npc_name(npc_id, self)
		SleepComponent.DayOutcome.FAILED:
			return tr("MSG_REST_FAILED") % UiText.npc_name(npc_id, self)
	return ""


func _remove(label: Label) -> void:
	var index: int = label.get_index()
	if index >= 0 and index < messages.size():
		messages.remove_at(index)
	remove_child(label)
	label.queue_free()
