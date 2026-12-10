## Stage 6: routine selection, Bento's decision tree, rest penalties, forge, senses, NPCs in game.
extends "res://tests/test_case.gd"

const GAME_SCENE: String = "res://scenes/game.tscn"
const NPC_IDS: Array[StringName] = [
	&"bento", &"joaquim", &"tiago", &"clara", &"otto", &"zulmira", &"tadeu", &"bia", &"ze", &"joselino",
]
const AXE: StringName = &"lumberjack_axe"


func _routine(id: String) -> RoutineResource:
	return (load("res://assets/data/npcs/%s.tres" % id) as NpcProfile).routine


func test_routine_block_selection_by_hour() -> void:
	var clara: RoutineResource = _routine("clara")
	check_eq(clara.get_block_at(4.5).target_marker, &"bakery_spot_oven", "Clara at the oven before dawn")
	check_eq(clara.get_block_at(3.0).action_state, RoutineBlock.Action.SLEEP, "Clara asleep at 03:00 (wraps)")
	check_eq(clara.get_sleep_marker(), &"bakery_spot_bed", "Clara's bed")
	var tiago: RoutineResource = _routine("tiago")
	check_eq(tiago.get_block_at(14.5).action_state, RoutineBlock.Action.SLEEP, "Tiago's afternoon nap")
	check_eq(tiago.get_block_at(10.0).action_state, RoutineBlock.Action.PATROL, "Tiago patrols by day")
	var ze: RoutineResource = _routine("ze")
	check_eq(ze.get_block_at(1.0).target_marker, &"tavern_spot_bar", "Zé still at the bar at 01:00")
	check_eq(ze.get_block_at(4.0).action_state, RoutineBlock.Action.SLEEP, "Zé asleep at 04:00")
	var bento: RoutineResource = _routine("bento")
	check_eq(bento.next_start_of(RoutineDecision.WORK_ACTIONS, 5.0), 7.0, "Bento's first work after dawn")
	check_eq(bento.next_start_of([RoutineBlock.Action.SLEEP], 5.0), 21.0, "Bento's next bedtime")

	WorldState.reset()
	var otto: RoutineResource = _routine("otto")
	var at_anvil: RoutineDecision = RoutineDecision.decide(otto.get_block_at(9.0), WorldState, false, otto.get_sleep_marker())
	check_eq(at_anvil.action, RoutineBlock.Action.WORK, "Otto works at 09:00")
	check_eq(at_anvil.marker, &"smithy_spot_anvil", "at the anvil")
	check_eq(at_anvil.reason, RoutineDecision.Reason.ROUTINE, "plain routine")
	check_eq(NPCBrain.state_for_action(RoutineBlock.Action.SLEEP), NPCBrain.State.SLEEP, "SLEEP → SLEEP")
	check_eq(NPCBrain.state_for_action(RoutineBlock.Action.SOCIALIZE), NPCBrain.State.IDLE, "SOCIALIZE → IDLE")
	check_eq(NPCBrain.state_for_action(RoutineBlock.Action.PATROL), NPCBrain.State.WORK, "PATROL → WORK")


func test_bento_decision_tree() -> void:
	await wait_frames(1)
	WorldState.reset()
	var routine: RoutineResource = _routine("bento")
	var block: RoutineBlock = routine.get_block_at(7.5)
	var bed: StringName = routine.get_sleep_marker()

	var enough_wood: RoutineDecision = RoutineDecision.decide(block, WorldState, false, bed)
	check_eq(enough_wood.action, RoutineBlock.Action.IDLE, "firewood ≥ 40: no cutting")
	check_eq(enough_wood.marker, &"lumberjack_house_spot_chopping_block", "idles at the chopping block")
	check_eq(enough_wood.reason, RoutineDecision.Reason.CONDITION_FALLBACK, "condition fallback")

	WorldState.firewood_stock = 30
	var cut: RoutineDecision = RoutineDecision.decide(block, WorldState, false, bed)
	check_eq(cut.action, RoutineBlock.Action.CUT_WOOD, "low firewood + axe: cuts")
	check_eq(cut.marker, &"ForestCutMarker", "at the forest")

	WorldState.mark_item_missing(AXE)
	var search: RoutineDecision = RoutineDecision.decide(block, WorldState, false, bed)
	check(search.is_search(), "axe missing: SEARCH_ITEM")
	check_eq(search.marker, RoutineDecision.REPLACEMENT_MARKER, "goes to the smithy")
	check_eq(search.missing_item_id, AXE, "reports the axe")
	check_eq(search.after_search_marker, &"lumberjack_house_spot_chopping_block", "then the fallback")

	var tired: RoutineDecision = RoutineDecision.decide(block, WorldState, true, bed)
	check_eq(tired.reason, RoutineDecision.Reason.TIRED, "a bad night beats everything")
	check_eq(tired.marker, bed, "stays home")

	WorldState.restore_item(AXE)
	check_eq(RoutineDecision.decide(block, WorldState, false, bed).action, RoutineBlock.Action.CUT_WOOD,
		"replacement axe: cuts again")
	WorldState.reset()


func test_low_rest_quality_skips_work() -> void:
	var routine: RoutineResource = _routine("bento")
	var dawn: float = TimeManager.MINUTES_PER_DAY + 5.0 * 60.0  # day 2, 05:00
	check_eq(NPCBrain.compute_blocked_until(routine, SleepComponent.DayOutcome.NORMAL, dawn, 2.0), -1.0,
		"good night: nothing blocked")
	var delayed: float = NPCBrain.compute_blocked_until(routine, SleepComponent.DayOutcome.DELAYED, dawn, 2.0)
	check(is_equal_approx(delayed, dawn + 4.0 * 60.0), "DELAYED: first work (07:00) + 2 h → 09:00")
	var failed: float = NPCBrain.compute_blocked_until(routine, SleepComponent.DayOutcome.FAILED, dawn, 2.0)
	check(is_equal_approx(failed, dawn + 16.0 * 60.0), "FAILED: no work until bedtime (21:00)")

	WorldState.reset()
	WorldState.firewood_stock = 30
	var bed: StringName = routine.get_sleep_marker()
	var skipped: RoutineDecision = RoutineDecision.decide(routine.get_block_at(7.0), WorldState, true, bed)
	check_eq(skipped.action, RoutineBlock.Action.IDLE, "tired Bento does not cut wood")
	var lunch: RoutineDecision = RoutineDecision.decide(routine.get_block_at(12.5), WorldState, true, bed)
	check_eq(lunch.reason, RoutineDecision.Reason.ROUTINE, "non-work blocks are unaffected")
	var sleep_block: RoutineDecision = RoutineDecision.decide(routine.get_block_at(22.0), WorldState, true, bed)
	check_eq(sleep_block.action, RoutineBlock.Action.SLEEP, "still goes to bed")

	var sleep: SleepComponent = SleepComponent.new()
	sleep.begin_rest()
	for i: int in 5:
		sleep.wake_up(&"whistle")
		sleep.fall_asleep()
	check_eq(sleep.evaluate_rest(), SleepComponent.DayOutcome.FAILED, "sleepless night")
	check(NPCBrain.compute_blocked_until(routine, sleep.day_outcome, dawn, sleep.delay_hours) > dawn,
		"rest quality < 0.5 blocks the work day")
	sleep.free()
	WorldState.reset()


func test_forge_replaces_missing_item_after_delay() -> void:
	await wait_frames(1)
	WorldState.reset()
	var forge: ReplacementForge = ReplacementForge.new()
	check(not forge.request(AXE), "nothing to forge while the axe is home")
	WorldState.mark_item_missing(AXE)
	check(forge.request(AXE, &"bento"), "order accepted")
	check(not forge.request(AXE), "duplicate order ignored")
	var replaced: Array[StringName] = []
	var record: Callable = func(id: StringName) -> void: replaced.append(id)
	EventBus.item_replaced.connect(record)
	forge.advance(600.0, false)
	check(forge.is_forging(AXE), "no progress while Otto is not working")
	forge.advance(forge.forge_hours * 60.0 - 1.0, true)
	check(forge.is_forging(AXE), "still forging just before the delay")
	forge.advance(1.0, true)
	EventBus.item_replaced.disconnect(record)
	check(not forge.is_forging(AXE), "done after forge_hours of work")
	check(not WorldState.is_item_missing(AXE), "axe available again")
	check_eq(replaced, [AXE] as Array[StringName], "item_replaced emitted once")
	forge.free()
	WorldState.reset()


func test_item_spawner_respawns_replaced_items() -> void:
	await wait_frames(1)
	var spawner: ItemSpawner = ItemSpawner.new()
	var axe: StealableItem = StealableItem.new()
	axe.item = load("res://assets/data/items/lumberjack_axe.tres")
	spawner.add_child(axe)
	_tree().root.add_child(spawner)
	check(spawner.has_item_in_world(AXE), "axe in the world")
	check(spawner.spawn(AXE) == null, "no duplicate while it is there")
	axe.queue_free()
	await wait_frames(1)
	check(not spawner.has_item_in_world(AXE), "axe taken")
	EventBus.item_replaced.emit(AXE)
	await wait_frames(1)
	check(spawner.has_item_in_world(AXE), "replacement spawned")
	spawner.queue_free()
	await wait_frames(1)


func test_vision_cone() -> void:
	var eye: Vector3 = Vector3(0, 1.5, 0)
	var forward: Vector3 = Vector3.FORWARD
	check(NpcPerception.is_in_cone(eye, forward, Vector3(0, 0.6, -5), 10.0, 110.0), "straight ahead")
	check(NpcPerception.is_in_cone(eye, forward, Vector3(4, 0.6, -5), 10.0, 110.0), "within the side angle")
	check(not NpcPerception.is_in_cone(eye, forward, Vector3(0, 0.6, 5), 10.0, 110.0), "not behind")
	check(not NpcPerception.is_in_cone(eye, forward, Vector3(8, 0.6, -1), 10.0, 110.0), "not far to the side")
	check(not NpcPerception.is_in_cone(eye, forward, Vector3(0, 0.6, -12), 10.0, 110.0), "not beyond the distance")
	var perception: NpcPerception = NpcPerception.new()
	var day: float = perception.view_distance_for(TimeManager.DayPhase.DAY, false)
	var night: float = perception.view_distance_for(TimeManager.DayPhase.NIGHT, false)
	check(night < day, "shorter sight at night")
	check(perception.view_distance_for(TimeManager.DayPhase.DAY, true) < day, "a sneaking Saci is harder to see")
	perception.free()


func test_npc_appearance_follows_profile() -> void:
	var metadata: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://assets/models/characters/characters.json"))
	var dir: DirAccess = DirAccess.open("res://assets/data/npcs")
	var looks: Array[String] = []
	for file_name: String in dir.get_files():
		if not file_name.ends_with(".tres"):
			continue
		var profile: NpcProfile = load("res://assets/data/npcs/" + file_name) as NpcProfile
		check(NpcAppearance.BODY_SCENES.has(profile.body), "%s: known body %s" % [profile.id, profile.body])
		var info: Dictionary = metadata.get("villager_%s" % profile.body, {})
		for accessory: String in profile.accessories:
			check(accessory in info.get("accessories", []), "%s: %s fits the %s body" % [profile.id, accessory, profile.body])
		var appearance: NpcAppearance = NpcAppearance.new()
		appearance.apply(profile)
		var shown: PackedStringArray = appearance.get_visible_accessories()
		shown.sort()
		var wanted: PackedStringArray = profile.accessories.duplicate()
		wanted.sort()
		check_eq(shown, wanted, "%s shows only its accessories" % profile.id)
		var body: MeshInstance3D = appearance.model.find_child("villager_%s" % profile.body, true, false) as MeshInstance3D
		var shirt_found: bool = false
		for surface: int in body.mesh.get_surface_count():
			if body.mesh.surface_get_material(surface).resource_name == "shirt":
				shirt_found = true
				var tinted: StandardMaterial3D = body.get_surface_override_material(surface) as StandardMaterial3D
				check(tinted != null and tinted.albedo_color == profile.color, "%s: shirt in its colour" % profile.id)
		check(shirt_found, "%s: body has a shirt slot" % profile.id)
		check_eq(appearance.get_current_clip(), &"idle", "%s starts idle" % profile.id)
		var look: String = "%s %s %s" % [profile.body, wanted, profile.color]
		check(look not in looks, "%s looks different from the others" % profile.id)
		looks.append(look)
		appearance.free()
	check_eq(looks.size(), 11, "every villager profile checked")


func test_game_scene_npcs_run_routines() -> void:
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	await wait_frames(1)
	var game: Node3D = (load(GAME_SCENE) as PackedScene).instantiate()
	_tree().root.add_child(game)
	var npcs: Dictionary = {}
	for id: StringName in NPC_IDS:
		npcs[id] = game.get_node_or_null("NPCs/%s" % String(id).capitalize())
		check(npcs[id] is Npc, "%s in the game scene" % id)
	if npcs.values().has(null):
		game.queue_free()
		return
	for i: int in 120:
		await _tree().physics_frame
		if npcs.values().all(func(npc: Npc) -> bool: return npc.brain.started):
			break
	var colors: Array[Color] = []
	for id: StringName in NPC_IDS:
		var npc: Npc = npcs[id]
		check(npc.brain.started, "%s started" % id)
		check_eq(npc.collision_layer, 1 << 2, "%s on the npcs layer" % id)
		check(npc.profile.color not in colors, "%s has a distinct colour" % id)
		colors.append(npc.profile.color)
		var target: Node3D = npc.brain.get_target_node()
		check(target != null, "%s has a target" % id)
		if target != null:
			var flat: float = Vector2(npc.global_position.x, npc.global_position.z).distance_to(
				Vector2(target.global_position.x, target.global_position.z))
			check(flat < 1.5, "%s starts at %s (%.1f m)" % [id, target.name, flat])
	check_eq(npcs[&"otto"].brain.state, NPCBrain.State.SLEEP, "Otto sleeps at 06:00")
	check(npcs[&"otto"].sleep.asleep and npcs[&"otto"].lying, "Otto lies in bed")
	check_eq(npcs[&"joaquim"].brain.state, NPCBrain.State.WORK, "Joaquim works at 06:00")
	# Stage 14: the model plays the clip for what each villager is doing.
	var otto: Npc = npcs[&"otto"]
	otto.appearance.update_clip()
	check_eq(otto.appearance.get_current_clip(), &"sleep", "Otto's model sleeps")
	check(otto.visual.global_basis.y.dot(Vector3.UP) < 0.1, "Otto's model lies flat")
	check((-otto.visual.global_basis.z).dot(Vector3.UP) > 0.9, "Otto lies on his back, face up")
	var joaquim: Npc = npcs[&"joaquim"]
	joaquim.appearance.update_clip()
	check_eq(joaquim.appearance.get_current_clip(), &"work", "Joaquim's model works")
	joaquim.velocity = Vector3(joaquim.walk_speed, 0.0, 0.0)
	joaquim.appearance.update_clip()
	check_eq(joaquim.appearance.get_current_clip(), &"walk", "a moving villager walks")
	joaquim.running = true
	joaquim.appearance.update_clip()
	check_eq(joaquim.appearance.get_current_clip(), &"run", "a running villager runs")
	joaquim.running = false
	joaquim.velocity = Vector3.ZERO

	# Bento: low firewood and a stolen axe → asks Otto for a new one at 07:00.
	var bento: Npc = npcs[&"bento"]
	WorldState.firewood_stock = 30
	game.get_node(^"Items/LumberjackAxe").queue_free()
	WorldState.mark_item_missing(AXE)
	TimeManager.skip_to_hour(7.0)
	check(bento.brain.decision.is_search(), "Bento searches for the axe")
	check_eq(bento.brain.target_marker, RoutineDecision.REPLACEMENT_MARKER, "heading to the smithy")
	check(bento.moving, "Bento walks")
	var noticed: Array = []
	var record: Callable = func(item_id: StringName, npc_id: StringName) -> void: noticed.append([item_id, npc_id])
	EventBus.item_missing_noticed.connect(record)
	# Skip the walk: drop him at the destination while the move is still active.
	bento.global_position = bento.floor_point(bento.brain.get_target_node().global_position)
	for i: int in 30:
		await _tree().physics_frame
		if bento.brain.state == NPCBrain.State.SEARCH_ITEM:
			break
	EventBus.item_missing_noticed.disconnect(record)
	check_eq(bento.brain.state, NPCBrain.State.SEARCH_ITEM, "Bento asks at the smithy")
	check_eq(noticed, [[AXE, &"bento"]], "item_missing_noticed")
	var forge: ReplacementForge = npcs[&"otto"].get_node(^"ReplacementForge")
	check(forge.is_forging(AXE), "Otto took the order")
	TimeManager.advance_minutes(bento.brain.search_minutes)
	check_eq(bento.brain.target_marker, &"lumberjack_house_spot_chopping_block", "then back to the chopping block")
	forge.advance(forge.forge_hours * 60.0, true)
	await wait_frames(2)
	var spawner: ItemSpawner = game.get_node(^"Items")
	check(spawner.has_item_in_world(AXE), "a new axe on the rack")
	var axe: Node3D = game.get_node_or_null(^"Items/LumberjackAxe")
	var rack: Node3D = game.find_child("lumberjack_house_spot_axe_rack", true, false)
	check(axe != null and axe.global_position.distance_to(rack.global_position) < 0.01, "respawned at its anchor")

	# A sleepless night keeps Bento home the next day.
	TimeManager.skip_to_hour(21.0)
	check_eq(bento.brain.state, NPCBrain.State.WALK_TO, "Bento heads to bed")
	# Skip the walk: drop him at the destination while the move is still active.
	bento.global_position = bento.floor_point(bento.brain.get_target_node().global_position)
	for i: int in 30:
		await _tree().physics_frame
		if bento.brain.state == NPCBrain.State.SLEEP:
			break
	check(bento.sleep.asleep, "Bento asleep")
	for i: int in 5:
		bento.sleep.wake_up(&"whistle")
		bento.sleep.fall_asleep()
	TimeManager.skip_to_hour(7.5)
	check_eq(bento.sleep.day_outcome, SleepComponent.DayOutcome.FAILED, "sleepless night evaluated at dawn")
	check(bento.brain.is_work_blocked(), "work blocked")
	check_eq(bento.brain.decision.reason, RoutineDecision.Reason.TIRED, "stays home instead of working")

	# Senses: Joaquim spots a Saci standing in front of him and gives chase.
	joaquim = npcs[&"joaquim"]
	var saci: SaciController = game.get_node(^"Saci")
	saci.input_enabled = false
	joaquim.brain.replan(true)
	var plaza: Node3D = game.find_child("PlazaMarker", true, false)
	joaquim.teleport_to(plaza.global_position)
	joaquim.visual.rotation.y = 0.0  # facing -Z, across the open plaza
	var spotted: Array = []
	var on_spotted: Callable = func(npc_id: StringName, _position: Vector3) -> void: spotted.append(npc_id)
	EventBus.player_spotted.connect(on_spotted)
	saci.global_position = joaquim.global_position + joaquim.get_facing() * 3.0
	saci.velocity = Vector3.ZERO
	for i: int in 60:
		await _tree().physics_frame
		if joaquim.brain.state == NPCBrain.State.CHASE:
			break
	EventBus.player_spotted.disconnect(on_spotted)
	check_eq(joaquim.brain.state, NPCBrain.State.CHASE, "Joaquim chases the Saci")
	check(spotted.has(&"joaquim"), "player_spotted on the EventBus")
	check_eq(joaquim.brain.get_pursuit(), NPCBrain.Pursuit.CHASING, "pursuit: chasing")

	# Losing sight: he searches where the Saci was last seen, then gives up.
	joaquim.brain.lose_sight_seconds = 0.05
	saci.global_position = Vector3(0, -50, 0)
	for i: int in 30:
		await _tree().physics_frame
		if joaquim.brain.state == NPCBrain.State.INVESTIGATE:
			break
	check_eq(joaquim.brain.state, NPCBrain.State.INVESTIGATE, "lost sight: investigates")
	check_eq(joaquim.brain.get_pursuit(), NPCBrain.Pursuit.SEARCHING, "pursuit: searching")
	joaquim.brain.resume_routine()
	check_eq(joaquim.brain.get_pursuit(), NPCBrain.Pursuit.NONE, "pursuit over")

	# Hearing: a whistle behind awake Clara puts her on alert.
	var clara: Npc = npcs[&"clara"]
	clara.brain.replan(true)
	saci.global_position = Vector3(0, -50, 0)  # out of everyone's sight
	EventBus.noise_emitted.emit(clara.global_position - clara.get_facing() * 2.0, 10.0, 0.8, &"whistle")
	check_eq(clara.brain.state, NPCBrain.State.ALERT, "Clara hears the whistle")
	TimeManager.advance_minutes(clara.brain.alert_minutes)
	check_eq(clara.brain.state, NPCBrain.State.INVESTIGATE, "and goes to look")

	game.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
