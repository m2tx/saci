## Stage 8: translation keys, no hard-coded player-facing text, HUD, prompts, event
## messages and the debug overlay.
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const STRINGS_CSV: String = "res://assets/i18n/strings.csv"
const SOURCE_DIRS: Array[String] = ["res://src", "res://scenes", "res://assets/data"]
## Developer-only text (English, not translated).
const EXEMPT_FILES: Array[String] = ["res://src/ui/debug_overlay.gd"]
## Lines that only talk to developers (logs, validation messages).
const DEV_LINE_MARKERS: Array[String] = [
	"push_warning(", "push_error(", "print(", "printerr(", "errors.append(", "assert(",
]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _read_csv() -> Dictionary:
	var rows: Dictionary = {}
	var file: FileAccess = FileAccess.open(STRINGS_CSV, FileAccess.READ)
	var header: PackedStringArray = file.get_csv_line()
	check_eq(header, PackedStringArray(["keys", "pt_BR"]), "csv header")
	while not file.eof_reached():
		var line: PackedStringArray = file.get_csv_line()
		if line.size() == 1 and line[0].is_empty():
			continue
		check_eq(line.size(), 2, "row %s has key and pt_BR" % [line])
		if line.size() >= 2:
			check(not rows.has(line[0]), "duplicate key %s" % line[0])
			check(not line[1].strip_edges().is_empty(), "%s has a text" % line[0])
			rows[line[0]] = line[1]
	return rows


func _files(dir_path: String, extensions: Array[String]) -> PackedStringArray:
	var result: PackedStringArray = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return result
	for file_name: String in dir.get_files():
		if file_name.get_extension() in extensions:
			result.append(dir_path.path_join(file_name))
	for sub: String in dir.get_directories():
		result.append_array(_files(dir_path.path_join(sub), extensions))
	return result


## Code without comments (a '#' outside a string starts one).
func _strip_comment(line: String) -> String:
	var in_string: bool = false
	for i: int in line.length():
		var c: String = line[i]
		if c == "\"" and (i == 0 or line[i - 1] != "\\"):
			in_string = not in_string
		elif c == "#" and not in_string:
			return line.left(i)
	return line


func _literals(line: String) -> PackedStringArray:
	var result: PackedStringArray = []
	var regex: RegEx = RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	for match_result: RegExMatch in regex.search_all(line):
		result.append(match_result.get_string(1))
	return result


func test_every_used_key_exists() -> void:
	var rows: Dictionary = _read_csv()
	var key_regex: RegEx = RegEx.create_from_string("^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$")
	var used: Dictionary = {}
	for path: String in _files("res://src", ["gd"]):
		if path in EXEMPT_FILES:
			continue
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			for literal: String in _literals(_strip_comment(line)):
				if key_regex.search(literal) != null:
					used[literal] = path
	var tres_regex: RegEx = RegEx.create_from_string("_key = \"([A-Z0-9_]+)\"")
	for path: String in _files("res://assets/data", ["tres"]):
		for match_result: RegExMatch in tres_regex.search_all(FileAccess.get_file_as_string(path)):
			used[match_result.get_string(1)] = path
	for item_path: String in _files("res://assets/data/items", ["tres"]):
		var item: ItemData = load(item_path) as ItemData
		if not item.theft:
			continue  # nobody misses a stone
		used[UiText.MISSING_MESSAGE_PREFIX + String(item.id).to_upper()] = item_path
	check(used.size() > 40, "found the keys used in code and data (%d)" % used.size())
	for key: String in used:
		check(rows.has(key), "%s (used in %s) is in strings.csv" % [key, used[key]])
		check(TranslationServer.translate(key) != key, "%s is translated at runtime" % key)


func test_no_hard_coded_player_facing_strings() -> void:
	# Player-facing text is a sentence: letters and a space. Anything like that in a
	# script (outside developer logs) or a scene `text` is hard-coded.
	var sentence: RegEx = RegEx.create_from_string("[A-Za-zÀ-ÿ]{2,}\\s+[A-Za-zÀ-ÿ]{2,}")
	var accent: RegEx = RegEx.create_from_string("[À-ÿ]")
	for path: String in _files("res://src", ["gd"]):
		if path in EXEMPT_FILES:
			continue
		var number: int = 0
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			number += 1
			var code: String = _strip_comment(line)
			if DEV_LINE_MARKERS.any(func(marker: String) -> bool: return code.contains(marker)):
				continue
			for literal: String in _literals(code):
				check(sentence.search(literal) == null and accent.search(literal) == null,
					"%s:%d hard-coded text \"%s\" (use a strings.csv key)" % [path, number, literal])
	var scene_text: RegEx = RegEx.create_from_string("(?m)^(text|placeholder_text|tooltip_text) = \"(.+)\"")
	for dir_path: String in SOURCE_DIRS:
		for path: String in _files(dir_path, ["tscn"]):
			for match_result: RegExMatch in scene_text.search_all(FileAccess.get_file_as_string(path)):
				check(false, "%s sets %s = \"%s\" in the scene" % [path, match_result.get_string(1),
					match_result.get_string(2)])


func test_text_helpers() -> void:
	check_eq(UiText.clock_text(2, 7, 5, TimeManager.DayPhase.DAY), "Dia 2 — 07:05 · Dia", "clock text")
	check_eq(UiText.clock_text(2, 7, 5, TimeManager.DayPhase.DAY, true), "Dia 2 — 07:05 · Dia · Chuva",
		"clock text in the rain")
	check_eq(UiText.phase_name(TimeManager.DayPhase.NIGHT), "Noite", "night")
	check_eq(UiText.alert_name(WorldState.AlertLevel.CAPITAL_GUARDS), "Guardas da Capital", "alert 2")
	check_eq(UiText.item_name(&"lumberjack_axe"), "Machado do lenhador", "item name")
	check_eq(UiText.item_name_in_sentence(&"bread"), "pão", "lower-case first letter keeps accents")
	check_eq(UiText.npc_name(&"bento"), "Seu Bento", "npc name from its profile")
	check_eq(UiText.npc_name(&"nobody"), "nobody", "unknown id falls back")
	check_eq(UiText.action_key_label(&"interact"), "E", "interact key")
	check_eq(UiText.action_key_label(&"whistle"), "Q", "whistle key")

	var door: InteractiveDoor = InteractiveDoor.new()
	check_eq(UiText.prompt_text(door), "[E] Abrir porta", "door prompt")
	door.free()
	var axe: StealableItem = StealableItem.new()
	axe.item = load("res://assets/data/items/lumberjack_axe.tres")
	check_eq(UiText.prompt_text(axe), "[E] Pegar machado do lenhador", "pick-up prompt names the item")
	axe.free()
	var window: WindowArea = WindowArea.new()
	check_eq(UiText.prompt_text(window), "[E] Espiar pela janela", "window prompt")
	window.free()


func test_hud_shows_world_state() -> void:
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	var hud: Hud = (load("res://src/ui/hud.tscn") as PackedScene).instantiate()
	_tree().root.add_child(hud)
	hud.refresh()
	check_eq(hud.clock_label.text, "Dia 1 — 06:00 · Amanhecer", "clock and phase")
	check(hud.find_child("Firewood*", true, false) == null, "no firewood level on the HUD")
	check_eq(hud.alert_label.text, "Alerta: Normal", "alert")
	check_eq(hud.carry_label.text, "Mãos vazias", "empty hands without a Saci")
	check_eq(hud.prompt_label.text, "", "no prompt")
	check(hud.hints_label.text.contains("[Q] Assobiar"), "whistle hint: %s" % hud.hints_label.text)
	check(not hud.game_over_label.visible, "no game over")

	WorldState.firewood_stock = 12
	WorldState.security_alert_level = WorldState.AlertLevel.HEIGHTENED
	WorldState.forest_edge_progress = 1.0
	TimeManager.skip_to_hour(21.5)
	hud.refresh()
	check_eq(hud.clock_label.text, "Dia 1 — 21:30 · Noite", "night clock")
	check_eq(hud.alert_label.text, "Alerta: Vigilância aumentada", "heightened")
	check(hud.game_over_label.visible, "cave exposed banner")
	check_eq(hud.game_over_label.text, "A caverna do Saci foi descoberta!", "banner text")

	var ring: NoiseRing = hud.noise_ring
	ring.show_noise(10.0, 0.8)
	check_eq(ring.strength, 1.0, "ring flashes")
	ring.show_noise(2.0, 0.1)
	check_eq(ring.noise_radius, 10.0, "a quiet step does not hide a loud ring")
	ring._process(ring.fade_seconds * 0.5)
	check(is_equal_approx(ring.strength, 0.5), "ring fades")
	ring._process(ring.fade_seconds)
	check_eq(ring.strength, 0.0, "ring gone")
	ring.show_noise(2.0, 0.1)
	check_eq(ring.noise_radius, 2.0, "next noise shows")
	check(ring.ring_pixels(2.0) < ring.ring_pixels(10.0), "bigger noise, bigger ring")

	check_eq(hud.get_pursuit(), NPCBrain.Pursuit.NONE, "nobody after the Saci")
	check_eq(ring.dot_color(), NoiseRing.DOT_COLOR, "plain dot")
	check_eq(ring.outer_color(), NoiseRing.OUTER_COLOR, "plain outer ring")
	ring.pursuit = NPCBrain.Pursuit.SEARCHING
	check_eq(ring.outer_color(), ring.searching_color, "amber while searched for")
	ring.pursuit = NPCBrain.Pursuit.CHASING
	check_eq(ring.outer_color(), ring.chasing_color, "red while chased")
	check_eq(ring.dot_color(), ring.chasing_color, "red dot while chased")
	hud.refresh()
	check_eq(ring.pursuit, NPCBrain.Pursuit.NONE, "the HUD resets it from the villagers")

	hud.free()
	WorldState.reset()
	TimeManager.reset()


func test_event_messages() -> void:
	await wait_frames(1)
	WorldState.reset()
	var feed: EventFeed = EventFeed.new()
	_tree().root.add_child(feed)
	EventBus.item_missing_noticed.emit(&"lumberjack_axe", &"bento")
	EventBus.capital_guards_arrived.emit(2)
	EventBus.npc_rest_evaluated.emit(&"bento", 0.0, SleepComponent.DayOutcome.FAILED)
	EventBus.npc_rest_evaluated.emit(&"clara", 1.0, SleepComponent.DayOutcome.NORMAL)
	EventBus.rumor_spread.emit(&"fruit_scale", &"bia")
	EventBus.folk_sign_noticed.emit(&"zulmira", FolkSignWatcher.SIGN_NIGHT_WHISTLE)
	check_eq(Array(feed.messages), [
		"O machado de Seu Bento sumiu!",
		"Guardas da Capital chegaram ao vilarejo!",
		"Seu Bento não pregou o olho e não vai trabalhar hoje.",
		"Bia anda espalhando pela vila: “Balança da quitanda sumiu!”",
		"Dona Zulmira ouviu um assobio na noite... é o Saci rondando o vilarejo.",
	], "event lines")
	EventBus.firewood_changed.emit(39, 40)
	EventBus.firewood_changed.emit(0, 5)
	check_eq(feed.messages[-1], "Dona Zulmira ouviu um assobio na noite... é o Saci rondando o vilarejo.",
		"no firewood lines: the stock is read at the lumberjack's house")
	EventBus.wood_cut.emit(&"bento", 3.0)
	check_eq(feed.messages[-1], "Seu Bento voltou da mata com lenha.", "wood cut line")
	check_eq(feed.messages.size(), feed.max_messages, "oldest lines drop out")
	check_eq(feed.get_child_count(), feed.max_messages, "labels follow")
	feed.push("Seu Bento voltou da mata com lenha.")
	check_eq(feed.messages.size(), feed.max_messages, "no immediate repeat")
	EventBus.npc_woke_up.emit(&"otto", &"whistle")
	check_eq(feed.messages[-1], "Mestre Otto acordou com o barulho.", "whistle wake-up")
	var count: int = feed.messages.size()
	EventBus.npc_woke_up.emit(&"otto", &"footstep")
	EventBus.alert_level_changed.emit(WorldState.AlertLevel.CAPITAL_GUARDS, WorldState.AlertLevel.HEIGHTENED)
	check_eq(feed.messages.size(), count, "footsteps and level 2 (guards message instead) add nothing")
	check_eq(feed.missing_message(&"unknown_thing"), "unknown_thing sumiu!", "generic missing line")
	feed._process(feed.message_seconds + 0.1)
	check(feed.messages.is_empty(), "messages expire")
	feed.free()
	await wait_frames(1)


func test_game_scene_hud_and_debug_overlay() -> void:
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	var hud: Hud = game.get_node_or_null(^"Hud")
	var overlay: DebugOverlay = game.get_node_or_null(^"DebugOverlay")
	check(hud != null and overlay != null, "HUD and debug overlay in the game scene")
	if hud == null or overlay == null:
		game.queue_free()
		return
	var saci: SaciController = game.get_node(^"Saci")
	saci.input_enabled = false
	for i: int in 120:
		await _tree().physics_frame
		if (game.get_node(^"NPCs/Bento") as Npc).brain.started:
			break
	check(hud.get_player() == saci, "HUD follows the Saci")

	# Prompt next to the axe, carried item after picking it up.
	var axe: Node3D = game.get_node(^"Items/LumberjackAxe")
	saci.global_position = axe.global_position + Vector3(0.3, -0.5, 0.0)
	saci.velocity = Vector3.ZERO
	for i: int in 4:
		await _tree().physics_frame
	hud.refresh()
	check_eq(hud.prompt_label.text, "[E] Pegar machado do lenhador", "pick-up prompt")
	check(saci.try_interact(), "picks the axe up")
	hud.refresh()
	check_eq(hud.carry_label.text, "Carregando: Machado do lenhador   [G] Largar aqui", "carried item and the drop key")
	# Stage 44: a stone in hand shows the throw key; throwing is no longer a general hint.
	saci.carry.drop()
	saci.carry.pick_up(ItemData.load_by_id(&"stone"))
	hud.refresh()
	check_eq(hud.carry_label.text, "Carregando: Pedra   [R] Jogar   [G] Largar aqui", "stone: throw and drop keys")
	check(not hud.hints_label.text.contains("Jogar"), "no throw hint with nothing to throw (%s)" % hud.hints_label.text)
	saci.carry.drop()

	# Own noises flash the ring; far noises do not.
	hud.noise_ring.strength = 0.0
	EventBus.noise_emitted.emit(saci.global_position + Vector3(40, 0, 0), 10.0, 0.8, &"door_open")
	check_eq(hud.noise_ring.strength, 0.0, "someone else's noise")
	saci.whistle()
	check_eq(hud.noise_ring.strength, 1.0, "the Saci's whistle")
	check_eq(hud.noise_ring.noise_radius, saci.whistle_noise_radius, "ring radius = noise radius")

	# Debug overlay: hidden, F3 shows it, clock controls work.
	check(not overlay.visible, "overlay hidden by default")
	var press: InputEventAction = InputEventAction.new()
	press.action = &"toggle_debug"
	press.pressed = true
	overlay._unhandled_input(press)
	check(overlay.visible, "F3 shows the overlay")
	var before: float = TimeManager.total_minutes
	press.action = &"debug_skip_hour"
	overlay._unhandled_input(press)
	check_eq(TimeManager.total_minutes, before + 60.0, "F4 skips an hour")
	press.action = &"debug_speed"
	overlay._unhandled_input(press)
	check_eq(TimeManager.real_seconds_per_game_hour, DebugOverlay.SPEEDS[1], "F6 speeds up")
	press.action = &"debug_pause"
	overlay._unhandled_input(press)
	check(not TimeManager.paused, "F5 toggles pause")
	TimeManager.paused = true
	var text: String = overlay.build_text()
	check(text.contains("firewood %d" % WorldState.firewood_stock), "world state line")
	for id: String in ["bento", "clara", "tiago", "ze"]:
		check(text.contains(id), "NPC %s listed" % id)
	check(text.contains("depth"), "sleepers show their depth")
	check(text.contains("SLEEP") and text.contains("WORK"), "NPC states listed")

	game.queue_free()
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
