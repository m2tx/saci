## Stage 7: firewood consumption and restock, forest edge threat, depot visuals,
## security escalation, Capital Guards timeout, Bia's rumors and Zulmira's folk signs.
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const STRINGS_CSV: String = "res://assets/i18n/strings.csv"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Async: waits a frame so nodes added to the root get _ready (the tree is not live
## during the runner's first synchronous tests).
func _fresh_clock() -> void:
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true


## Leaves a running clock and a new world for the next tests.
func _restore() -> void:
	WorldState.reset()
	TimeManager.reset()


func _add(node: Node) -> Node:
	_tree().root.add_child(node)
	return node


func test_scheduled_oven_minutes() -> void:
	var day: float = TimeManager.MINUTES_PER_DAY
	var shift: Vector2 = Vector2(4.0, 7.0)
	check_eq(FirewoodEconomy.scheduled_minutes_between(6.0 * 60.0, 7.0 * 60.0, shift), 60.0, "06:00–07:00")
	check_eq(FirewoodEconomy.scheduled_minutes_between(0.0, day, shift), 180.0, "one whole day")
	check_eq(FirewoodEconomy.scheduled_minutes_between(8.0 * 60.0, day + 5.0 * 60.0, shift), 60.0,
		"08:00 to next day 05:00")
	check_eq(FirewoodEconomy.scheduled_minutes_between(day + 23.0 * 60.0, 2.0 * day + 60.0, Vector2(22.0, 2.0)),
		120.0, "a shift that wraps midnight")
	check_eq(FirewoodEconomy.scheduled_minutes_between(100.0, 50.0, shift), 0.0, "empty interval")


func test_oven_consumption_over_days_triggers_cutting() -> void:
	await _fresh_clock()
	var economy: FirewoodEconomy = _add(FirewoodEconomy.new())
	check(economy.get_baker() == null, "no baker in the tree: schedule mode")
	var bento: RoutineResource = (load("res://assets/data/npcs/bento.tres") as NpcProfile).routine
	var cut_block: RoutineBlock = bento.get_block_at(7.0)
	var decisions: Array = []
	# Day 1 starts at 06:00: only one hour of oven (5 units).
	TimeManager.advance_minutes(60.0)
	check_eq(WorldState.firewood_stock, 65, "day 1: 06:00–07:00 burns 5")
	decisions.append(RoutineDecision.decide(cut_block, WorldState, false, &"bed").action)
	# Walk the clock in 10-minute steps, checking Bento's 07:00 decision each day.
	for day: int in 2:
		for step: int in 144:
			TimeManager.advance_minutes(10.0)
		decisions.append(RoutineDecision.decide(cut_block, WorldState, false, &"bed").action)
	check_eq(WorldState.firewood_stock, 35, "15 a day: 65 → 50 → 35")
	check_eq(decisions, [RoutineBlock.Action.IDLE, RoutineBlock.Action.IDLE, RoutineBlock.Action.CUT_WOOD],
		"Bento cuts on day 3, when the stock fell below 40")

	# A single long jump burns the same as small steps.
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	economy.burn_carry = 0.0
	TimeManager.advance_minutes(3.0 * TimeManager.MINUTES_PER_DAY)
	check_eq(WorldState.firewood_stock, 70 - 5 - 15 - 15 - 10, "72 h jump: day 4 04:00–06:00 included")
	economy.free()
	_restore()


func test_wood_cut_restocks_and_clears_the_edge() -> void:
	await _fresh_clock()
	var economy: FirewoodEconomy = _add(FirewoodEconomy.new())
	var edge: ForestEdge = ForestEdge.new()
	for i: int in 8:
		var slot: Node3D = Node3D.new()
		var tree: Node3D = Node3D.new()
		tree.name = "Tree"
		var stump: Node3D = Node3D.new()
		stump.name = "Stump"
		slot.add_child(tree)
		slot.add_child(stump)
		edge.add_child(slot)
	_add(edge)
	var threatened: Array = []
	var exposed: Array = []
	var on_threat: Callable = func(progress: float) -> void: threatened.append(progress)
	var on_exposed: Callable = func() -> void: exposed.append(true)
	EventBus.cave_threatened.connect(on_threat)
	EventBus.cave_exposed.connect(on_exposed)

	WorldState.firewood_stock = 30
	EventBus.wood_cut.emit(&"bento", 5.0)
	check_eq(WorldState.firewood_stock, 70, "5 h of cutting brings 40 units")
	check(is_equal_approx(WorldState.forest_edge_progress, 0.25), "and fells a quarter of the edge")
	check_eq(edge.get_cut_count(), 2, "2 of 8 edge trees are stumps")
	check(threatened.is_empty() and exposed.is_empty(), "cave still safe")
	EventBus.wood_cut.emit(&"bento", 5.0)
	EventBus.wood_cut.emit(&"bento", 5.0)
	check(WorldState.is_cave_threatened(), "three cuts threaten the cave")
	check_eq(threatened.size(), 1, "cave_threatened once")
	check_eq(WorldState.firewood_stock, 100, "stock clamps at 100")
	EventBus.wood_cut.emit(&"bento", 5.0)
	check(WorldState.is_cave_exposed(), "four cuts expose the cave")
	check_eq(exposed.size(), 1, "cave_exposed once")
	check_eq(edge.get_cut_count(), 8, "every edge tree is down")
	EventBus.wood_cut.emit(&"bento", 0.0)
	check_eq(exposed.size(), 1, "no repeated fail signal")

	EventBus.cave_threatened.disconnect(on_threat)
	EventBus.cave_exposed.disconnect(on_exposed)
	edge.free()
	economy.free()
	_restore()


func test_depot_state_for_stock() -> void:
	check_eq(FirewoodDepot.state_for_stock(100), FirewoodDepot.PileState.FULL, "100 full")
	check_eq(FirewoodDepot.state_for_stock(70), FirewoodDepot.PileState.FULL, "70 full")
	check_eq(FirewoodDepot.state_for_stock(69), FirewoodDepot.PileState.MEDIUM, "69 medium")
	check_eq(FirewoodDepot.state_for_stock(40), FirewoodDepot.PileState.MEDIUM, "40 medium")
	check_eq(FirewoodDepot.state_for_stock(39), FirewoodDepot.PileState.LOW, "39 low")
	check_eq(FirewoodDepot.state_for_stock(1), FirewoodDepot.PileState.LOW, "1 low")
	check_eq(FirewoodDepot.state_for_stock(0), FirewoodDepot.PileState.EMPTY, "0 empty")


func test_relevance_raises_alert_level_and_guards_time_out() -> void:
	await _fresh_clock()
	var security: SecuritySystem = _add(SecuritySystem.new())
	var arrived: Array = []
	var left: Array = []
	var on_arrived: Callable = func(count: int) -> void: arrived.append(count)
	var on_left: Callable = func() -> void: left.append(true)
	EventBus.capital_guards_arrived.connect(on_arrived)
	EventBus.capital_guards_left.connect(on_left)

	check_eq(SecuritySystem.relevance_of(&"lumberjack_axe"), 7, "axe relevance from ItemData")
	check_eq(SecuritySystem.relevance_of(&"no_such_item"), 1, "unknown items weigh 1")
	EventBus.item_stolen.emit(&"bread")
	check_eq(security.attention, 0.0, "nothing until someone notices")
	EventBus.item_missing_noticed.emit(&"bread", &"bento")
	EventBus.item_missing_noticed.emit(&"bread", &"bia")
	EventBus.item_missing_noticed.emit(&"fruit_crate", &"joaquim")
	check_eq(security.attention, 3.0, "bread + crate = 3 (each item counted once)")
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.NORMAL, "trivial items: normal")
	EventBus.item_missing_noticed.emit(&"guard_lantern", &"tiago")
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.HEIGHTENED, "the lantern: heightened")
	check(not security.has_capital_guards(), "no guards yet")
	EventBus.rumor_spread.emit(&"guard_lantern", &"bia")
	check_eq(security.attention, 10.5, "Bia's rumor adds half the lantern's relevance")
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.CAPITAL_GUARDS, "rumor brings the Capital Guards")
	check_eq(arrived.size(), 1, "capital_guards_arrived")
	check_eq(security.guard_hours_left, security.guard_duration_hours, "for a limited period")

	EventBus.item_missing_noticed.emit(&"lumberjack_axe", &"bento")
	check_eq(arrived.size(), 1, "no second call while they are here")
	var before: float = security.attention
	TimeManager.advance_minutes((security.guard_duration_hours - 1.0) * 60.0)
	check(security.has_capital_guards(), "still here an hour before leaving")
	check_eq(security.attention, before, "no decay while they patrol")
	TimeManager.advance_minutes(61.0)
	check(not security.has_capital_guards(), "gone after their period")
	check_eq(left.size(), 1, "capital_guards_left")
	check_eq(security.attention, security.heightened_threshold, "attention drops to the heightened threshold")
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.HEIGHTENED, "village stays heightened")
	TimeManager.advance_minutes(TimeManager.MINUTES_PER_DAY)
	check(is_equal_approx(security.attention, security.heightened_threshold - security.decay_per_day),
		"decays by decay_per_day")
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.NORMAL, "back to normal")

	EventBus.player_caught.emit(&"joaquim")
	EventBus.folk_sign_noticed.emit(&"zulmira", FolkSignWatcher.SIGN_NIGHT_WHISTLE)
	check(is_equal_approx(security.attention, 3.0 + security.caught_attention + security.folk_sign_attention),
		"catching and folk signs add attention")
	security.reset()
	check_eq(security.attention, 0.0, "reset")
	EventBus.item_missing_noticed.emit(&"bread", &"bento")
	EventBus.item_returned.emit(&"bread", &"tiago", &"bento")
	EventBus.item_missing_noticed.emit(&"bread", &"bento")
	check_eq(security.attention, 2.0, "a returned item counts again when it vanishes again")
	security.reset()

	EventBus.capital_guards_arrived.disconnect(on_arrived)
	EventBus.capital_guards_left.disconnect(on_left)
	security.free()
	_restore()


func test_alert_extends_warned_villagers_sight() -> void:
	WorldState.reset()
	var perception: NpcPerception = _add(NpcPerception.new())
	var guard: NpcPerception = _add(NpcPerception.new())
	guard.always_warned = true
	var calm: float = perception.get_view_distance(false)
	WorldState.security_alert_level = WorldState.AlertLevel.HEIGHTENED
	check_eq(perception.get_view_distance(false), calm, "not warned: sees as before")
	check(guard.get_view_distance(false) > calm, "guards are always warned")
	perception.warn()
	check(perception.get_view_distance(false) > calm, "warned: sees farther")
	WorldState.security_alert_level = WorldState.AlertLevel.NORMAL
	check(not perception.warned, "warnings fade when the village calms down")
	check(guard.is_warned(), "guards stay warned")
	WorldState.security_alert_level = WorldState.AlertLevel.HEIGHTENED
	check_eq(perception.get_view_distance(false), calm, "a new scare needs a new warning")
	perception.free()
	guard.free()
	WorldState.reset()


func test_word_of_mouth_warns_the_chat_circle() -> void:
	WorldState.reset()
	var root: Node3D = _add(Node3D.new())
	var talkers: Array[Npc] = []
	for profile_id: String in ["clara", "bia", "bento"]:
		var npc: Npc = (load("res://src/npcs/npc.tscn") as PackedScene).instantiate()
		npc.profile = load("res://assets/data/npcs/%s.tres" % profile_id)
		root.add_child(npc)
		npc.brain.started = true
		npc.brain.state = NPCBrain.State.IDLE
		var decision: RoutineDecision = RoutineDecision.new()
		decision.action = RoutineBlock.Action.SOCIALIZE
		npc.brain.decision = decision
		talkers.append(npc)
	talkers[0].global_position = Vector3(0, 0, 0)
	talkers[1].global_position = Vector3(2, 0, 0)
	talkers[2].global_position = Vector3(30, 0, 0)
	check(not talkers[1].perception.is_warned(), "nobody warned yet")
	talkers[0].brain.notice_missing(&"bread")
	check(talkers[0].perception.is_warned(), "noticing the loss warns the owner")
	talkers[0].brain.share_warning()
	check(talkers[1].perception.is_warned(), "the chat partner hears about it")
	check(not talkers[2].perception.is_warned(), "too far from the chat: not warned")
	talkers[2].brain.decision.action = RoutineBlock.Action.WORK
	talkers[2].global_position = Vector3(1, 0, 1)
	talkers[0].brain.share_warning()
	check(not talkers[2].perception.is_warned(), "working nearby, not chatting: not warned")
	root.free()
	WorldState.reset()


func test_rumors_and_folk_signs() -> void:
	await _fresh_clock()
	var rumors: Array = []
	var signs: Array = []
	var on_rumor: Callable = func(item_id: StringName, _npc_id: StringName) -> void: rumors.append(item_id)
	var on_sign: Callable = func(_npc_id: StringName, sign: StringName) -> void: signs.append(sign)
	EventBus.rumor_spread.connect(on_rumor)
	EventBus.folk_sign_noticed.connect(on_sign)

	var spreader: RumorSpreader = _add(RumorSpreader.new())
	EventBus.item_stolen.emit(&"bread")
	check(spreader.pending.is_empty(), "nobody noticed yet")
	EventBus.item_missing_noticed.emit(&"bread", &"bento")
	EventBus.item_missing_noticed.emit(&"bread", &"bento")
	check_eq(spreader.pending, [&"bread"] as Array[StringName], "one rumor per item")
	check(not spreader.is_socializing(), "not socialising without an NPC")
	TimeManager.advance_minutes(10.0)
	check(rumors.is_empty(), "rumors wait for a chat")
	spreader.spread_all()
	check_eq(rumors, [&"bread"], "rumor_spread")
	check(spreader.pending.is_empty(), "told once")

	var watcher: FolkSignWatcher = _add(FolkSignWatcher.new())
	signs.clear()
	EventBus.npc_woke_up.emit(&"bento", &"door_open")
	TimeManager.advance_minutes(1.0)
	check(signs.is_empty(), "a door is no folk sign")
	EventBus.npc_woke_up.emit(&"bento", &"whistle")
	EventBus.item_missing_noticed.emit(&"fruit_scale", &"joaquim")
	TimeManager.advance_minutes(1.0)
	check_eq(signs, [FolkSignWatcher.SIGN_NIGHT_WHISTLE], "the Saci's whistle in the night")
	TimeManager.advance_minutes(60.0)
	check_eq(signs.size(), 1, "one sign per half day")
	TimeManager.advance_minutes(watcher.min_hours_between * 60.0)
	check_eq(signs, [FolkSignWatcher.SIGN_NIGHT_WHISTLE, FolkSignWatcher.SIGN_VANISHED_OBJECT],
		"later she connects the missing object")
	var csv: String = FileAccess.get_file_as_string(STRINGS_CSV)
	for sign: StringName in FolkSignWatcher.SIGN_TEXT_KEYS:
		check(csv.contains(FolkSignWatcher.text_key_for(sign) + ","), "%s has a translation" % sign)

	EventBus.rumor_spread.disconnect(on_rumor)
	EventBus.folk_sign_noticed.disconnect(on_sign)
	spreader.free()
	watcher.free()
	_restore()


func test_game_scene_economy_and_security() -> void:
	await _fresh_clock()
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	var economy: FirewoodEconomy = game.get_node_or_null(^"Systems/FirewoodEconomy")
	var security: SecuritySystem = game.get_node_or_null(^"Systems/SecuritySystem")
	var depot: FirewoodDepot = game.get_node_or_null(^"FirewoodDepot")
	check(economy != null and security != null and depot != null, "Stage 7 nodes in the game scene")
	if economy == null or security == null or depot == null:
		game.queue_free()
		return
	var clara: Npc = game.get_node(^"NPCs/Clara")
	var bia: Npc = game.get_node(^"NPCs/Bia")
	for i: int in 120:
		await _tree().physics_frame
		if clara.brain.started and bia.brain.started:
			break

	# Depot piles follow the stock.
	check_eq(depot.piles.size(), 3, "three piles at the lumberjack's woodpile")
	check_eq(depot.pile_state, FirewoodDepot.PileState.FULL, "70 at start: full piles")
	var pile: Node3D = depot.piles[0]
	var marker: Node3D = game.find_child("LumberjackWoodpile0", true, false)
	check(pile.global_position.distance_to(marker.global_position) < 0.01, "pile on its marker")
	WorldState.firewood_stock = 50
	check_eq(depot.pile_state, FirewoodDepot.PileState.MEDIUM, "50: medium")
	check((pile.get_node(^"Medium") as Node3D).visible and not (pile.get_node(^"Full") as Node3D).visible,
		"medium model shown, full hidden")
	check_eq(pile.get_node(^"Full").process_mode, Node.PROCESS_MODE_DISABLED, "hidden pile disabled")

	# Clara fires the oven at 06:00 (her 04:00–07:00 block).
	check(economy.get_baker() == clara, "economy follows Dona Clara")
	check(economy.is_baker_at_oven(clara), "Clara at the oven")
	TimeManager.advance_minutes(30.0)
	check_eq(WorldState.firewood_stock, 48, "30 min of oven burn 2.5 units")
	clara.brain.work_blocked_until = TimeManager.total_minutes + 600.0
	TimeManager.advance_minutes(1.0)
	check(not economy.is_baker_at_oven(clara), "a tired Clara stays away from the oven")
	var stock: int = WorldState.firewood_stock
	TimeManager.advance_minutes(20.0)
	check_eq(WorldState.firewood_stock, stock, "no baker, no burning")

	# Bia gossips about a missing item at the plaza (10:00 SOCIALIZE).
	var spreader: RumorSpreader = bia.get_node(^"RumorSpreader")
	var rumors: Array = []
	var on_rumor: Callable = func(item_id: StringName, npc_id: StringName) -> void: rumors.append([item_id, npc_id])
	EventBus.rumor_spread.connect(on_rumor)
	EventBus.item_missing_noticed.emit(&"fruit_crate", &"joaquim")
	check(bia.perception.is_warned(), "learning the rumor warns Bia")
	TimeManager.skip_to_hour(10.0)
	check(rumors.is_empty(), "no rumor on the way")
	bia.global_position = bia.floor_point(bia.brain.get_target_node().global_position)
	for i: int in 30:
		await _tree().physics_frame
		if bia.brain.state == NPCBrain.State.IDLE:
			break
	check(spreader.is_socializing(), "Bia chats at the plaza")
	TimeManager.advance_minutes(1.0)
	check_eq(rumors, [[&"fruit_crate", &"bia"]], "Bia spreads the rumor")
	EventBus.rumor_spread.disconnect(on_rumor)

	# Capital Guards spawn, patrol and leave.
	security.add_attention(security.capital_guards_threshold)
	check_eq(security.guards.size(), security.guard_count, "guards spawned")
	for i: int in 60:
		await _tree().physics_frame
		if security.guards.all(func(guard: Npc) -> bool: return guard.brain.started):
			break
	var ids: Array[StringName] = []
	for i: int in security.guards.size():
		var npc: Npc = security.guards[i] as Npc
		check(npc.is_in_group(Npc.GROUP), "guard is an NPC")
		check(npc.brain.started, "guard brain running")
		if i < security.forest_searcher_count:
			check(npc.brain.is_searching_forest(), "the first guard searches the forest by day")
		else:
			check_eq(npc.brain.target_marker, &"HouseRoundsRoute", "the other guard walks round the houses")
		ids.append(npc.npc_id)
	check(ids.size() == 2 and ids[0] != ids[1], "guards have distinct ids")
	var guards: Array[Node3D] = security.guards.duplicate()
	check(guards[0].global_position.distance_to(guards[1].global_position) > 2.0, "guards start apart")
	security.advance(security.guard_duration_hours * 60.0)
	await wait_frames(1)
	var remaining: int = 0
	for guard: Variant in guards:
		if is_instance_valid(guard):
			remaining += 1
	check_eq(remaining, 0, "guards removed")
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.HEIGHTENED, "heightened after they leave")

	game.queue_free()
	await wait_frames(1)
	_restore()
