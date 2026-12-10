## Stage 9: scripted headless scenarios on the real game scene. The clock is driven in
## 10-minute steps for 3 game days; NPCs that start walking are dropped at their
## destination (walks are simulated elsewhere), so routines, sleep, the firewood economy
## and security escalation play out as they would in a run.
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const STEP_MINUTES: float = 10.0
const DAYS: int = 3
const AXE: StringName = &"lumberjack_axe"
const VILLAGERS: Array[StringName] = [
	&"bento", &"joaquim", &"tiago", &"clara", &"otto", &"zulmira", &"tadeu", &"bia", &"ze", &"joselino",
]

var game: Node3D
var saci: SaciController
## Firewood stock at 07:00 of each day (Bento's decision time).
var stock_at_seven: Array[int] = []
## Absolute game minutes → [event, args...], for failure messages.
var timeline: PackedStringArray = []
var wood_cuts: Array = []
var rest_outcomes: Dictionary = {}  # npc_id → Array[DayOutcome]
var rumors: Array = []
var folk_signs: Array = []
var guards_arrived: Array = []
var guards_left: int = 0
var noticed: Array = []
var replaced: Array = []
var caught: int = 0
var wake_ups: Dictionary = {}  # npc_id → count
var state_entries: Dictionary = {}  # npc_id → {NPCBrain.State: times entered}
## Hook run before each clock step (the sabotage script).
var before_step: Callable = Callable()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _log(text: String) -> void:
	timeline.append("%s %s" % [_now(), text])


func _now() -> String:
	return "d%d %02d:%02d" % [TimeManager.get_day(), TimeManager.get_hour(), TimeManager.get_minute()]


func test_three_quiet_days() -> void:
	if not await _start():
		return
	await _run_days(DAYS)

	check_eq(stock_at_seven, [65, 50, 35] as Array[int], "firewood at 07:00 on days 1–3")
	check_eq(wood_cuts.size(), 1, "Bento cuts wood once, on day 3")
	if wood_cuts.size() == 1:
		check_eq(wood_cuts[0][0], 3, "the cut happens on day 3")
		check(absf(wood_cuts[0][1] - 5.0) < 0.2, "a full 07:00–12:00 shift (%.2f h)" % wood_cuts[0][1])
	# 35 + 40 from the cut, then day 4's 04:00–06:00 oven burns 10.
	check_eq(WorldState.firewood_stock, 65, "firewood at day 4 06:00")
	check(is_equal_approx(WorldState.forest_edge_progress, 0.25), "a quarter of the forest edge is gone")
	var edge: ForestEdge = game.find_child("ForestEdge", true, false) as ForestEdge
	check(edge != null and edge.get_cut_count() > 0, "edge trees became stumps")
	check(not WorldState.is_cave_threatened(), "the cave is still hidden")
	var depot: FirewoodDepot = game.get_node(^"FirewoodDepot")
	check_eq(depot.pile_state, FirewoodDepot.PileState.MEDIUM, "depot piles show the stock")
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.NORMAL, "nothing stolen: calm village")
	check(rumors.is_empty() and folk_signs.is_empty() and guards_arrived.is_empty(), "no rumors, signs or guards")
	for id: StringName in VILLAGERS:
		var outcomes: Array = rest_outcomes.get(id, [])
		check_eq(outcomes.size(), DAYS, "%s: rest evaluated at each dawn" % id)
		check(outcomes.all(func(o: int) -> bool: return o == SleepComponent.DayOutcome.NORMAL),
			"%s: undisturbed nights are good nights %s" % [id, outcomes])
	check(wake_ups.is_empty(), "nobody woke up %s" % wake_ups)
	# Routine transitions: every villager went to bed each night and left it each day.
	for id: StringName in VILLAGERS:
		var entries: Dictionary = state_entries.get(id, {})
		check(entries.get(NPCBrain.State.SLEEP, 0) >= DAYS, "%s went to sleep every night %s" % [id, entries])
		check(entries.get(NPCBrain.State.WALK_TO, 0) >= 2 * DAYS, "%s walked between blocks %s" % [id, entries])
		check(entries.get(NPCBrain.State.WORK, 0) + entries.get(NPCBrain.State.IDLE, 0) >= DAYS,
			"%s worked or idled every day %s" % [id, entries])
		check(not entries.has(NPCBrain.State.CHASE) and not entries.has(NPCBrain.State.ALERT),
			"%s was never alarmed %s" % [id, entries])
	await _finish()


func test_three_days_of_sabotage() -> void:
	if not await _start():
		return
	before_step = _sabotage
	var security: SecuritySystem = game.get_node(^"Systems/SecuritySystem")
	var bento: Npc = _npc(&"bento")
	await _run_days(DAYS)

	# Firewood: the same oven, but Bento never cuts (enough wood on day 2, a sleepless
	# night on day 3), so the stock keeps falling and the forest edge stays untouched.
	check_eq(stock_at_seven, [65, 50, 35] as Array[int], "firewood at 07:00 on days 1–3")
	check(wood_cuts.is_empty(), "Bento never cuts wood")
	check_eq(WorldState.firewood_stock, 25, "firewood at day 4 06:00")
	check_eq(WorldState.forest_edge_progress, 0.0, "forest edge untouched")
	check_eq((game.get_node(^"FirewoodDepot") as FirewoodDepot).pile_state, FirewoodDepot.PileState.LOW,
		"depot piles run low")
	# The stolen axe stays stashed: nobody asks Otto for a new one.
	check(WorldState.is_item_stolen(AXE), "axe in the cave stash")
	check(WorldState.is_item_missing(AXE), "axe still missing for Bento")
	# He sees the empty axe rack at breakfast (once), but never goes to ask Otto.
	check_eq(noticed, [[2, AXE, &"bento"]], "Bento notices the empty rack at home")
	check(replaced.is_empty(), "a tired Bento never goes looking for it")
	# Sleep sabotage: only Bento was woken, and his day 3 failed.
	check_eq(wake_ups.keys(), [&"bento"], "only Bento was woken")
	var bento_nights: Array = rest_outcomes.get(&"bento", [])
	check_eq(bento_nights, [SleepComponent.DayOutcome.NORMAL, SleepComponent.DayOutcome.FAILED,
		SleepComponent.DayOutcome.NORMAL], "Bento's nights: good, sleepless, good")
	for id: StringName in VILLAGERS:
		if id != &"bento":
			var outcomes: Array = rest_outcomes.get(id, [])
			check(outcomes.size() == DAYS and outcomes.all(
				func(o: int) -> bool: return o == SleepComponent.DayOutcome.NORMAL), "%s slept well %s" % [id, outcomes])
	# Security: axe (7) → heightened; Zulmira's sign (+1) and Bia's rumor (+3.5) on day 2
	# bring the Capital Guards for 24 h; after they leave the village calms down.
	check_eq(folk_signs.size(), 3, "Zulmira: vanished object, then the night whistle (twice)")
	if not folk_signs.is_empty():
		check_eq(folk_signs[0], [2, FolkSignWatcher.SIGN_VANISHED_OBJECT], "the vanished axe, on day 2")
	check_eq(rumors, [[2, AXE]], "Bia gossips about the axe on day 2")
	check_eq(guards_arrived.size(), 1, "the Capital Guards come once")
	check_eq(guards_left, 1, "and leave")
	if guards_arrived.size() == 1:
		var arrival: float = guards_arrived[0]
		check(arrival >= TimeManager.MINUTES_PER_DAY + 10.0 * 60.0 and arrival <= TimeManager.MINUTES_PER_DAY + 12.0 * 60.0,
			"they arrive while Bia chats at the plaza on day 2 (10:00–12:00)")
	check(security.guards.is_empty(), "no guards left in the scene")
	check(security.attention > 0.0 and security.attention < security.heightened_threshold,
		"attention decays below heightened (%.2f)" % security.attention)
	check_eq(WorldState.security_alert_level, WorldState.AlertLevel.NORMAL, "calm again by day 4")
	check_eq(caught, 0, "the Saci was never caught")
	check(bento.brain.started, "Bento still running")
	await _finish()


## Night 1: the Saci steals the axe and stashes it. Night 2: it keeps Bento awake.
func _sabotage() -> void:
	var day: int = TimeManager.get_day()
	var hour: float = TimeManager.get_hour_float()
	if day == 1 and is_equal_approx(hour, 23.0):
		var axe: StealableItem = game.get_node_or_null(^"Items/LumberjackAxe")
		check(axe != null and axe.can_interact(saci), "the axe can be taken")
		if axe != null:
			axe.interact(saci)
		check(saci.carry.is_carrying(), "the Saci carries the axe")
		var zone: CaveDropZone = game.get_node(^"CaveDropZone")
		check(zone.try_deposit(saci.carry), "stashed in the cave")
		_log("axe stolen and stashed")
	var night_two: bool = (day == 2 and hour >= 22.0) or (day == 3 and hour < 5.0)
	if night_two and fmod(hour * 60.0, 30.0) < 0.5:
		var bento: Npc = _npc(&"bento")
		saci.global_position = bento.global_position + Vector3(0.5, 0.0, 0.0)
		saci.emit_noise(saci.whistle_noise_radius, saci.whistle_noise_intensity, &"whistle")
		saci.global_position = _hideout()


# --- scenario driver ------------------------------------------------------------------


func _start() -> bool:
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	game = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	saci = game.get_node(^"Saci")
	saci.input_enabled = false
	_connect_events(true)
	for i: int in 120:
		await _tree().physics_frame
		if _villagers().all(func(npc: Npc) -> bool: return npc.brain.started):
			break
	var ready: bool = _villagers().size() == VILLAGERS.size() \
		and _villagers().all(func(npc: Npc) -> bool: return npc.brain.started)
	check(ready, "all villagers started")
	saci.global_position = _hideout()
	if not ready:
		await _finish()
	return ready


func _finish() -> void:
	_connect_events(false)
	if not failures.is_empty():
		failures.append("timeline:\n  " + "\n  ".join(timeline))
	game.queue_free()
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()


## The cave, where no villager goes and no one can see the Saci.
func _hideout() -> Vector3:
	return (game.find_child("SaciSpawn", true, false) as Node3D).global_position


func _run_days(days: int) -> void:
	var steps: int = roundi(days * TimeManager.MINUTES_PER_DAY / STEP_MINUTES)
	for step: int in steps:
		if before_step.is_valid():
			before_step.call()
		TimeManager.advance_minutes(STEP_MINUTES)
		if is_equal_approx(TimeManager.get_hour_float(), 7.0):
			stock_at_seven.append(WorldState.firewood_stock)
		await _arrive_all()


## Drops every walking NPC at its destination and waits until they have all arrived.
func _arrive_all() -> void:
	for attempt: int in 40:
		var walking: Array[Npc] = []
		for node: Node in _tree().get_nodes_in_group(Npc.GROUP):
			var npc: Npc = node as Npc
			if npc.moving:
				walking.append(npc)
		if walking.is_empty():
			return
		for npc: Npc in walking:
			npc.global_position = npc.floor_point(npc.agent.target_position)
			npc.velocity = Vector3.ZERO
		await _tree().physics_frame
	check(false, "NPCs still walking at %s" % _now())


func _villagers() -> Array[Npc]:
	var result: Array[Npc] = []
	for id: StringName in VILLAGERS:
		var npc: Npc = _npc(id)
		if npc != null:
			result.append(npc)
	return result


func _npc(id: StringName) -> Npc:
	return game.get_node_or_null("NPCs/%s" % String(id).capitalize()) as Npc


# --- event recording ------------------------------------------------------------------


func _connect_events(connect: bool) -> void:
	var pairs: Array = [
		[EventBus.wood_cut, _on_wood_cut],
		[EventBus.npc_rest_evaluated, _on_rest_evaluated],
		[EventBus.rumor_spread, _on_rumor],
		[EventBus.folk_sign_noticed, _on_folk_sign],
		[EventBus.capital_guards_arrived, _on_guards_arrived],
		[EventBus.capital_guards_left, _on_guards_left],
		[EventBus.item_missing_noticed, _on_noticed],
		[EventBus.item_replaced, _on_replaced],
		[EventBus.player_caught, _on_caught],
		[EventBus.npc_woke_up, _on_woke_up],
		[EventBus.alert_level_changed, _on_alert_changed],
		[EventBus.npc_state_changed, _on_npc_state_changed],
	]
	for pair: Array in pairs:
		var sig: Signal = pair[0]
		if connect:
			sig.connect(pair[1])
		elif sig.is_connected(pair[1]):
			sig.disconnect(pair[1])


func _on_wood_cut(npc_id: StringName, hours: float) -> void:
	wood_cuts.append([TimeManager.get_day(), hours])
	_log("wood_cut %s %.2f h" % [npc_id, hours])


func _on_rest_evaluated(npc_id: StringName, quality: float, outcome: int) -> void:
	if not rest_outcomes.has(npc_id):
		rest_outcomes[npc_id] = []
	rest_outcomes[npc_id].append(outcome)
	if outcome != SleepComponent.DayOutcome.NORMAL:
		_log("rest %s %.1f outcome %d" % [npc_id, quality, outcome])


func _on_rumor(item_id: StringName, npc_id: StringName) -> void:
	rumors.append([TimeManager.get_day(), item_id])
	_log("rumor %s by %s" % [item_id, npc_id])


func _on_folk_sign(npc_id: StringName, sign: StringName) -> void:
	folk_signs.append([TimeManager.get_day(), sign])
	_log("folk sign %s by %s" % [sign, npc_id])


func _on_guards_arrived(count: int) -> void:
	guards_arrived.append(TimeManager.total_minutes)
	_log("capital guards arrived (%d)" % count)


func _on_guards_left() -> void:
	guards_left += 1
	_log("capital guards left")


func _on_noticed(item_id: StringName, npc_id: StringName) -> void:
	noticed.append([TimeManager.get_day(), item_id, npc_id])
	_log("%s noticed %s missing" % [npc_id, item_id])


func _on_replaced(item_id: StringName) -> void:
	replaced.append([TimeManager.get_day(), item_id])
	_log("%s replaced" % item_id)


func _on_caught(npc_id: StringName) -> void:
	caught += 1
	_log("caught by %s" % npc_id)


func _on_woke_up(npc_id: StringName, cause: StringName) -> void:
	wake_ups[npc_id] = wake_ups.get(npc_id, 0) + 1
	_log("%s woke up (%s)" % [npc_id, cause])


func _on_alert_changed(level: int, previous: int) -> void:
	_log("alert %d → %d" % [previous, level])


func _on_npc_state_changed(npc_id: StringName, state: int) -> void:
	if not state_entries.has(npc_id):
		state_entries[npc_id] = {}
	state_entries[npc_id][state] = state_entries[npc_id].get(state, 0) + 1
