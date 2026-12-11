## Developer overlay (F3): clock controls and live NPC / world state. Developer-only,
## so its text is English and not translated (the strings test exempts this file).
##   F3 toggle overlay · F4 skip 1 game hour · F5 pause/resume clock · F6 cycle speed
## The clock keys only work while the overlay is open.
class_name DebugOverlay
extends CanvasLayer

## Real seconds per game hour for each speed step (F6).
const SPEEDS: Array[float] = [60.0, 6.0, 1.0]
const REFRESH_SECONDS: float = 0.25

var label: Label
var speed_index: int = 0
var _refresh_timer: float = 0.0


func _ready() -> void:
	layer = 20
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.position = Vector2(16, 140)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.6)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override(&"panel", style)
	add_child(panel)
	label = Label.new()
	label.name = "Text"
	label.add_theme_font_size_override(&"font_size", 13)
	var mono: SystemFont = SystemFont.new()
	mono.font_names = PackedStringArray(["monospace"])
	label.add_theme_font_override(&"font", mono)
	panel.add_child(label)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		toggle()
	elif visible and event.is_action_pressed(&"debug_skip_hour"):
		skip_hour()
	elif visible and event.is_action_pressed(&"debug_pause"):
		TimeManager.paused = not TimeManager.paused
	elif visible and event.is_action_pressed(&"debug_speed"):
		cycle_speed()
	else:
		return
	refresh()
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		_refresh_timer = REFRESH_SECONDS
		refresh()


func toggle() -> void:
	visible = not visible
	if visible:
		refresh()


func skip_hour() -> void:
	TimeManager.advance_minutes(TimeManager.MINUTES_PER_HOUR)


func cycle_speed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	TimeManager.real_seconds_per_game_hour = SPEEDS[speed_index]


func refresh() -> void:
	label.text = build_text()


func build_text() -> String:
	var lines: PackedStringArray = []
	lines.append("Day %d %02d:%02d  %s%s  x%.0f" % [TimeManager.get_day(), TimeManager.get_hour(),
		TimeManager.get_minute(), TimeManager.DayPhase.keys()[TimeManager.phase],
		"  PAUSED" if TimeManager.paused else "",
		TimeManager.DEFAULT_REAL_SECONDS_PER_GAME_HOUR / maxf(TimeManager.real_seconds_per_game_hour, 0.001)])
	var security: SecuritySystem = _find_security()
	lines.append("firewood %d  forest %.2f  alert %d  attention %.1f  guards %d" % [
		WorldState.firewood_stock, WorldState.forest_edge_progress, WorldState.security_alert_level,
		security.attention if security != null else 0.0, security.guards.size() if security != null else 0])
	lines.append("missing %s  stashed %s" % [WorldState.missing_items, WorldState.stolen_items])
	lines.append("F4 +1h  F5 pause  F6 speed")
	lines.append("")
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc: Npc = node as Npc
		if npc != null:
			lines.append(npc_line(npc))
	return "\n".join(lines)


static func npc_line(npc: Npc) -> String:
	var brain: NPCBrain = npc.brain
	var sleep: SleepComponent = npc.sleep
	var state_name: String = NPCBrain.State.keys()[brain.state] if brain != null else "-"
	var target: String = String(brain.target_marker) if brain != null else ""
	var sleep_text: String = "awake"
	if sleep != null and sleep.asleep:
		sleep_text = "asleep depth %.2f" % sleep.sleep_depth
	elif sleep != null and sleep.resting:
		sleep_text = "resting (woken)"
	var blocked: String = "  BLOCKED" if brain != null and brain.is_work_blocked() else ""
	var warned: String = "  WARNED" if npc.perception != null and npc.perception.is_warned() else ""
	return "%-16s %-11s %-34s %s  rest %.1f%s%s" % [npc.npc_id, state_name, target, sleep_text,
		sleep.rest_quality if sleep != null else 1.0, blocked, warned]


func _find_security() -> SecuritySystem:
	return get_tree().get_first_node_in_group(SecuritySystem.GROUP) as SecuritySystem
