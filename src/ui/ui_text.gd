## Player-facing text helpers (GDD §7, §8.2 `src/ui/`). Every string shown to the player
## comes from a translation key in assets/i18n/strings.csv; these helpers only pick keys
## and fill in names. Call tr() through `translate` so the helpers also work from static
## contexts.
class_name UiText

const ITEM_DATA_PATH: String = "res://assets/data/items/%s.tres"
const NPC_DATA_PATH: String = "res://assets/data/npcs/%s.tres"
## Prefix of the per-item "item went missing" messages (MSG_MISSING_<ITEM_ID>).
const MISSING_MESSAGE_PREFIX: String = "MSG_MISSING_"

## Indexed by TimeManager.DayPhase (DAWN, DAY, DUSK, NIGHT).
const PHASE_KEYS: Array[String] = ["PHASE_DAWN", "PHASE_DAY", "PHASE_DUSK", "PHASE_NIGHT"]
## Indexed by WorldState.AlertLevel (NORMAL, HEIGHTENED, CAPITAL_GUARDS).
const ALERT_KEYS: Array[String] = ["ALERT_NORMAL", "ALERT_HEIGHTENED", "ALERT_CAPITAL_GUARDS"]
## Indexed by FirewoodDepot.PileState (LOW, MEDIUM, FULL, EMPTY).
const FIREWOOD_KEYS: Array[String] = ["FIREWOOD_LOW", "FIREWOOD_MEDIUM", "FIREWOOD_FULL", "FIREWOOD_EMPTY"]


static func translate(key: String) -> String:
	return TranslationServer.translate(key)


static func phase_name(phase: int) -> String:
	return translate(PHASE_KEYS[clampi(phase, 0, PHASE_KEYS.size() - 1)])


static func alert_name(level: int) -> String:
	return translate(ALERT_KEYS[clampi(level, 0, ALERT_KEYS.size() - 1)])


static func firewood_state_name(stock: int) -> String:
	return translate(FIREWOOD_KEYS[FirewoodDepot.state_for_stock(stock)])


## "Dia 2 — 07:30" plus the phase name.
static func clock_text(day: int, hour: int, minute: int, phase: int) -> String:
	return translate("HUD_CLOCK") % [day, hour, minute, phase_name(phase)]


static func item_data(item_id: StringName) -> ItemData:
	var path: String = ITEM_DATA_PATH % item_id
	return load(path) as ItemData if ResourceLoader.exists(path) else null


## Translated item name ("Machado do lenhador"); the id when there is no data.
static func item_name(item_id: StringName) -> String:
	var item: ItemData = item_data(item_id)
	return translate(item.display_name_key) if item != null else String(item_id)


## Item name for the middle of a sentence ("machado do lenhador").
static func item_name_in_sentence(item_id: StringName) -> String:
	return lower_first(item_name(item_id))


## Translated NPC name: a live NPC's profile (Capital Guards have numbered ids), else the
## profile file, else the id.
static func npc_name(npc_id: StringName, context: Node = null) -> String:
	if context != null and context.is_inside_tree():
		for node: Node in context.get_tree().get_nodes_in_group(&"npcs"):
			var npc: Npc = node as Npc
			if npc != null and npc.npc_id == npc_id and npc.profile != null:
				return translate(npc.profile.display_name_key)
	var path: String = NPC_DATA_PATH % npc_id
	if ResourceLoader.exists(path):
		var profile: NpcProfile = load(path) as NpcProfile
		if profile != null:
			return translate(profile.display_name_key)
	return String(npc_id)


static func lower_first(text: String) -> String:
	if text.is_empty():
		return text
	return text.left(1).to_lower() + text.substr(1)


## Key name of the first keyboard event bound to `action` ("E", "Ctrl", "F3").
static func action_key_label(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "?"
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		if key != null:
			var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			return OS.get_keycode_string(code)
	return "?"


## Prompt for an interactable: "[E] Abrir porta", "[E] Pegar machado do lenhador".
static func prompt_text(target: Interactable) -> String:
	var key: String = target.get_prompt_key()
	if key.is_empty():
		return ""
	var action_text: String = translate(key)
	var args: Array = target.get_prompt_args()
	if not args.is_empty() and action_text.contains("%"):
		action_text = action_text % args
	return translate("HUD_PROMPT") % [action_key_label(&"interact"), action_text]
