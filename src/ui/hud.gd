## Minimal HUD (GDD §7, §8.2 `src/ui/`): clock and day phase, alert level, the carried item, the noise ring (coloured while villagers chase the Saci), the interaction prompt, control hints, event
## messages and the cave-exposed banner. The firewood stock is not shown: the player reads
## it from the piles at the lumberjack's house (GDD §4.2). Built in code; every text goes through tr().
## Reads the world every frame (refresh) and the Saci's noises from SoundSystem.
class_name Hud
extends CanvasLayer

## Noises whose origin is this close to the Saci are its own (steps, whistle, doors).
@export var own_noise_distance: float = 2.5

var player: SaciController
var clock_label: Label
var alert_label: Label
var carry_label: Label
var stance_label: Label
var prompt_label: Label
var hints_label: Label
var game_over_label: Label
var noise_ring: NoiseRing
var event_feed: EventFeed


func _ready() -> void:
	layer = 5
	_build()
	SoundSystem.noise_processed.connect(_on_noise_processed)
	refresh()


func _process(_delta: float) -> void:
	refresh()


## Styles a HUD label: readable over bright days and dark nights.
static func style_label(label: Label, font_size: int = 18) -> void:
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override(&"outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func get_player() -> SaciController:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(SaciController.PLAYER_GROUP) as SaciController
	return player


## Updates every text from TimeManager, WorldState and the Saci.
func refresh() -> void:
	clock_label.text = UiText.clock_text(TimeManager.get_day(), TimeManager.get_hour(),
		TimeManager.get_minute(), TimeManager.phase, WeatherManager.is_raining())
	alert_label.text = tr("HUD_ALERT") % UiText.alert_name(WorldState.security_alert_level)
	alert_label.modulate = _alert_color(WorldState.security_alert_level)
	noise_ring.pursuit = get_pursuit()
	game_over_label.visible = WorldState.is_cave_exposed()

	var saci: SaciController = get_player()
	var held: ItemData = saci.carry.held_item if saci != null and saci.carry != null else null
	carry_label.text = tr("HUD_CARRYING") % tr(held.display_name_key) if held != null else tr("HUD_HANDS_EMPTY")
	if held != null and held.throwable:
		carry_label.text += "   " + tr("HUD_THROW_HINT") % UiText.action_key_label(&"throw_stone")
	if held != null:
		carry_label.text += "   " + tr("HUD_DROP_HINT") % UiText.action_key_label(&"drop_item")
	stance_label.text = tr("HUD_SNEAKING") if saci != null and saci.is_sneaking() else ""
	var target: Interactable = saci.get_interaction_target() if saci != null and saci.is_inside_tree() else null
	prompt_label.text = UiText.prompt_text(target) if target != null else ""
	hints_label.text = tr("HUD_HINTS") % [
		UiText.action_key_label(&"whistle"), UiText.action_key_label(&"sneak"),
		UiText.action_key_label(&"toggle_camera"),
	]


## Strongest pursuit among the villagers (NPCBrain.Pursuit): drives the noise ring colour.
func get_pursuit() -> NPCBrain.Pursuit:
	var best: NPCBrain.Pursuit = NPCBrain.Pursuit.NONE
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc: Npc = node as Npc
		if npc != null and npc.brain != null:
			best = maxi(best, npc.brain.get_pursuit()) as NPCBrain.Pursuit
	return best


func _on_noise_processed(origin: Vector3, radius: float, intensity: float, _source_type: StringName) -> void:
	var saci: SaciController = get_player()
	if saci != null and saci.is_inside_tree() and origin.distance_to(saci.global_position) <= own_noise_distance:
		noise_ring.show_noise(radius, intensity)


func _alert_color(level: int) -> Color:
	match level:
		WorldState.AlertLevel.CAPITAL_GUARDS:
			return Color(1.0, 0.35, 0.3)
		WorldState.AlertLevel.HEIGHTENED:
			return Color(1.0, 0.8, 0.3)
		_:
			return Color.WHITE


func _build() -> void:
	var root: Control = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var status: VBoxContainer = VBoxContainer.new()
	status.name = "Status"
	status.position = Vector2(16, 12)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(status)
	clock_label = _label(status, "Clock", 22)
	alert_label = _label(status, "Alert", 18)

	event_feed = EventFeed.new()
	event_feed.name = "EventFeed"
	event_feed.set_anchors_preset(Control.PRESET_CENTER_TOP)
	event_feed.offset_left = -320
	event_feed.offset_right = 320
	event_feed.offset_top = 12
	root.add_child(event_feed)

	noise_ring = NoiseRing.new()
	noise_ring.name = "NoiseRing"
	noise_ring.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	noise_ring.offset_left = 16
	noise_ring.offset_top = -112
	noise_ring.offset_right = 112
	noise_ring.offset_bottom = -16
	root.add_child(noise_ring)
	stance_label = _label(root, "Stance", 16)
	stance_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stance_label.offset_left = 124
	stance_label.offset_top = -44
	stance_label.offset_bottom = -16

	var bottom: VBoxContainer = VBoxContainer.new()
	bottom.name = "Bottom"
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.offset_left = -360
	bottom.offset_right = 360
	bottom.offset_top = -84
	bottom.offset_bottom = -12
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	prompt_label = _label(bottom, "Prompt", 22)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hints_label = _label(bottom, "Hints", 14)
	hints_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hints_label.modulate = Color(1, 1, 1, 0.75)

	carry_label = _label(root, "Carry", 18)
	carry_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	carry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	carry_label.offset_left = -420
	carry_label.offset_right = -16
	carry_label.offset_top = -44
	carry_label.offset_bottom = -16

	game_over_label = _label(root, "GameOver", 34)
	game_over_label.text = tr("MSG_GAME_OVER_CAVE")
	game_over_label.set_anchors_preset(Control.PRESET_CENTER)
	game_over_label.offset_left = -420
	game_over_label.offset_right = 420
	game_over_label.offset_top = -40
	game_over_label.offset_bottom = 40
	game_over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_over_label.modulate = Color(1.0, 0.45, 0.35)
	game_over_label.visible = false


func _label(parent: Control, label_name: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.name = label_name
	style_label(label, font_size)
	parent.add_child(label)
	return label
