## Stage 31 / 35: the Saci hides items anywhere; anyone who sees one carries it back to its
## owner, and the owner (given it or finding it) carries it back to its place.
extends "res://tests/test_case.gd"

const SACI_SCENE: String = "res://src/player/saci.tscn"
const NPC_SCENE: String = "res://src/npcs/npc.tscn"
const EGGS: String = "res://assets/data/items/egg_basket.tres"
const AXE: String = "res://assets/data/items/lumberjack_axe.tres"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## An ItemSpawner that knows the egg basket's place (no marker: the origin; with
## `anchor_marker`, that marker must exist under the spawner).
func _spawner(anchor_marker: StringName = &"") -> ItemSpawner:
	var spawner: ItemSpawner = ItemSpawner.new()
	if not anchor_marker.is_empty():
		var marker: Marker3D = Marker3D.new()
		marker.name = String(anchor_marker)
		marker.position = Vector3(0, 0, 30)
		spawner.add_child(marker)
	var eggs: StealableItem = StealableItem.new()
	eggs.name = "EggBasket"
	eggs.item = load(EGGS)
	eggs.anchor_marker = anchor_marker
	spawner.add_child(eggs)
	_tree().root.add_child(spawner)
	return spawner


## An NPC that only moves when the test says so.
func _npc(profile_id: String, position: Vector3) -> Npc:
	var npc: Npc = (load(NPC_SCENE) as PackedScene).instantiate()
	npc.profile = load("res://assets/data/npcs/%s.tres" % profile_id)
	_tree().root.add_child(npc)
	npc.global_position = position
	npc.set_physics_process(false)
	npc.brain.set_physics_process(false)
	npc.perception.set_physics_process(false)
	npc.brain.started = true
	return npc


## The Saci steals the eggs from the spawner and hides them at `point`.
func _hide_eggs(spawner: ItemSpawner, point: Vector3) -> StealableItem:
	WorldState.reset()
	spawner.find_item(&"egg_basket").queue_free()
	EventBus.item_stolen.emit(&"egg_basket")
	return spawner.spawn_dropped(load(EGGS), point)


func test_drop_and_take_again_is_one_theft() -> void:
	await wait_frames(1)
	WorldState.reset()
	var spawner: ItemSpawner = _spawner()
	var saci: SaciController = (load(SACI_SCENE) as PackedScene).instantiate()
	saci.spawn_marker = &""
	saci.input_enabled = false
	_tree().root.add_child(saci)
	saci.global_position = Vector3(5, 0, 5)
	var thefts: Array[StringName] = []
	var record: Callable = func(id: StringName) -> void: thefts.append(id)
	EventBus.item_stolen.connect(record)
	check(not saci.drop_item(), "nothing to drop with empty hands")
	var original: StealableItem = spawner.find_item(&"egg_basket")
	original.interact(saci)
	check(saci.carry.is_carrying(), "took the eggs")
	check(saci.drop_item(), "drops them")
	check(not saci.carry.is_carrying(), "hands empty again")
	await wait_frames(1)
	var hidden: Array[StealableItem] = spawner.find_dropped(&"egg_basket")
	check_eq(hidden.size(), 1, "the eggs lie hidden")
	if hidden.size() == 1:
		var flat: Vector2 = Vector2(hidden[0].global_position.x - 5.0, hidden[0].global_position.z - 5.0)
		check(flat.length() < 1.0, "just in front of the Saci")
		check(WorldState.is_item_missing(&"egg_basket"), "still missing for the village")
		check(not WorldState.is_item_stolen(&"egg_basket"), "not stashed in the cave")
		check(hidden[0].can_interact(saci), "the Saci can take them again")
		hidden[0].interact(saci)
	check(saci.carry.is_carrying(), "carrying them again")
	EventBus.item_stolen.disconnect(record)
	check_eq(thefts, [&"egg_basket"] as Array[StringName], "taking a hidden item again is not a new theft")
	saci.carry.deposit()
	saci.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	WorldState.reset()


func test_who_notices_hidden_items() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var spawner: ItemSpawner = _spawner()
	var tiago: Npc = _npc("tiago", Vector3(20, 0, 0))
	var joaquim: Npc = _npc("joaquim", Vector3(-20, 0, 0))
	var tadeu: Npc = _npc("tadeu", Vector3(0, 0, 20))
	var hidden: StealableItem = _hide_eggs(spawner, tiago.global_position + tiago.get_facing() * 3.0)
	check(tiago.brain.cares_about(hidden), "guards take back anyone's items")
	check(tadeu.brain.cares_about(hidden), "the owner takes back its own")
	check(joaquim.brain.cares_about(hidden), "any villager takes it back too")
	check_eq(tiago.perception.find_dropped_item(), hidden, "Tiago sees the eggs in front of him")
	hidden.global_position = tiago.global_position - tiago.get_facing() * 3.0
	check(tiago.perception.find_dropped_item() == null, "not behind his back")
	hidden.global_position = tiago.global_position + tiago.get_facing() * 9.0
	check(tiago.perception.find_dropped_item() == null, "too small to notice 9 m away")
	hidden.claimed_by = tadeu
	check(not tiago.brain.cares_about(hidden), "someone else is already fetching it")
	for npc: Npc in [tiago, joaquim, tadeu]:
		npc.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func test_guard_carries_the_item_to_its_owner() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var spawner: ItemSpawner = _spawner(&"farm_spot_eggs_test")
	var tiago: Npc = _npc("tiago", Vector3(20, 0, 0))
	var tadeu: Npc = _npc("tadeu", Vector3(0, 0, 20))
	var hidden: StealableItem = _hide_eggs(spawner, Vector3(22, 0, 0))
	var returns: Array = []
	var record: Callable = func(id: StringName, by: StringName, owner_id: StringName) -> void:
		returns.append([id, by, owner_id])
	EventBus.item_returned.connect(record)

	tiago.brain._on_item_spotted(hidden)
	check_eq(tiago.brain.state, NPCBrain.State.RETURN_ITEM, "walks to the eggs")
	check_eq(hidden.claimed_by, tiago, "claims them")
	check(not tiago.brain.is_in_routine(), "out of the routine meanwhile")
	tiago.brain._on_arrived()
	check_eq(tiago.brain.get_carried_item(), load(EGGS), "picked them up")
	check(hidden.is_queued_for_deletion(), "no longer on the ground")
	check(tiago.appearance.is_holding(), "the eggs are in his hand")
	tiago.brain._update_return(0.1)
	check(returns.is_empty(), "Tadeu is still far away")
	tiago.global_position = tadeu.global_position + Vector3(1.0, 0, 0)
	tiago.brain._update_return(0.1)
	check(tiago.brain.is_in_routine(), "back to his rounds")
	check(not tiago.appearance.is_holding(), "hands empty")
	check(tadeu.appearance.is_holding(), "Tadeu has the eggs in hand")
	check_eq(tadeu.brain.get_carried_item(), load(EGGS), "Tadeu carries them")
	check_eq(tadeu.brain.state, NPCBrain.State.RETURN_ITEM, "Tadeu takes them home")
	check(returns.is_empty(), "not at their place yet")
	check(WorldState.is_item_missing(&"egg_basket"), "still missing on the way")
	tadeu.brain._on_arrived()
	EventBus.item_returned.disconnect(record)
	check_eq(returns, [[&"egg_basket", &"tiago", &"tadeu"]], "Tiago credited once they are back")
	check(not WorldState.is_item_missing(&"egg_basket"), "not missing any more")
	check(tadeu.brain.is_in_routine(), "Tadeu back to his day")
	check(not tadeu.appearance.is_holding(), "Tadeu's hands empty")
	await wait_frames(2)
	var back: StealableItem = spawner.find_item(&"egg_basket")
	check(back != null and not back.dropped, "the eggs are back at their place")
	check(spawner.find_dropped(&"egg_basket").is_empty(), "no hidden copy left")
	tiago.queue_free()
	tadeu.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func test_owner_takes_back_its_own_item() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var spawner: ItemSpawner = _spawner()
	var tadeu: Npc = _npc("tadeu", Vector3(0, 0, 20))
	var hidden: StealableItem = _hide_eggs(spawner, Vector3(0, 0, 23))
	var returns: Array = []
	var record: Callable = func(id: StringName, by: StringName, owner_id: StringName) -> void:
		returns.append([id, by, owner_id])
	EventBus.item_returned.connect(record)
	tadeu.brain._on_item_spotted(hidden)
	tadeu.brain._on_arrived()
	EventBus.item_returned.disconnect(record)
	check_eq(returns, [[&"egg_basket", &"tadeu", &"tadeu"]], "no known place: back at once")
	check(not WorldState.is_item_missing(&"egg_basket"), "not missing")
	check(tadeu.brain.is_in_routine(), "back to the routine")
	var feed: EventFeed = EventFeed.new()
	check_eq(feed.returned_message(&"egg_basket", &"tadeu", &"tadeu"), "Seu Tadeu achou de volta: cesto de ovos.", "found message")
	check_eq(feed.returned_message(&"egg_basket", &"tiago", &"tadeu"),
		"Vigia Tiago achou e devolveu a Seu Tadeu: cesto de ovos.", "returned message")
	feed.free()
	tadeu.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func test_owner_carries_its_item_back_to_its_place() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var spawner: ItemSpawner = _spawner(&"farm_spot_eggs_test")
	var tadeu: Npc = _npc("tadeu", Vector3(0, 0, 20))
	var hidden: StealableItem = _hide_eggs(spawner, Vector3(0, 0, 23))
	var returns: Array = []
	var record: Callable = func(id: StringName, by: StringName, owner_id: StringName) -> void:
		returns.append([id, by, owner_id])
	EventBus.item_returned.connect(record)
	tadeu.brain._on_item_spotted(hidden)
	tadeu.brain._on_arrived()
	check(returns.is_empty(), "picked up, not back yet")
	check_eq(tadeu.brain.state, NPCBrain.State.RETURN_ITEM, "walking them home")
	check_eq(tadeu.brain.get_carried_item(), load(EGGS), "eggs in hand")
	check(tadeu.appearance.is_holding(), "holding them")
	check(WorldState.is_item_missing(&"egg_basket"), "still missing on the way")
	tadeu.brain._on_arrived()
	EventBus.item_returned.disconnect(record)
	check_eq(returns, [[&"egg_basket", &"tadeu", &"tadeu"]], "put back at their place")
	check(not WorldState.is_item_missing(&"egg_basket"), "not missing")
	check(tadeu.brain.is_in_routine(), "back to the routine")
	check(not tadeu.appearance.is_holding(), "hands empty")
	tadeu.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func test_villager_carries_the_item_to_its_owner() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var spawner: ItemSpawner = _spawner()
	var joaquim: Npc = _npc("joaquim", Vector3(-20, 0, 0))
	var tadeu: Npc = _npc("tadeu", Vector3(0, 0, 20))
	var hidden: StealableItem = _hide_eggs(spawner, Vector3(-18, 0, 0))
	var returns: Array = []
	var record: Callable = func(id: StringName, by: StringName, owner_id: StringName) -> void:
		returns.append([id, by, owner_id])
	EventBus.item_returned.connect(record)
	joaquim.brain._on_item_spotted(hidden)
	check_eq(joaquim.brain.state, NPCBrain.State.RETURN_ITEM, "goes for the eggs")
	joaquim.brain._on_arrived()
	check(joaquim.appearance.is_holding(), "carries them")
	joaquim.brain._update_return(0.1)
	check(returns.is_empty(), "Tadeu is still far away")
	joaquim.global_position = tadeu.global_position + Vector3(1.0, 0, 0)
	joaquim.brain._update_return(0.1)
	EventBus.item_returned.disconnect(record)
	check_eq(returns, [[&"egg_basket", &"joaquim", &"tadeu"]], "handed back to Tadeu")
	check(joaquim.brain.is_in_routine(), "back to his day")
	check(not tadeu.appearance.is_holding(), "no place known: back at once")
	joaquim.queue_free()
	tadeu.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func test_sleeping_owner_gets_it_back_at_once() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var spawner: ItemSpawner = _spawner(&"farm_spot_eggs_test")
	var tiago: Npc = _npc("tiago", Vector3(20, 0, 0))
	var tadeu: Npc = _npc("tadeu", Vector3(0, 0, 20))
	var hidden: StealableItem = _hide_eggs(spawner, Vector3(22, 0, 0))
	tadeu.brain.state = NPCBrain.State.SLEEP
	tiago.brain._on_item_spotted(hidden)
	tiago.brain._on_arrived()
	tiago.global_position = tadeu.global_position + Vector3(1.0, 0, 0)
	tiago.brain._update_return(0.1)
	check(not WorldState.is_item_missing(&"egg_basket"), "back at their place")
	check(not tadeu.appearance.is_holding(), "Tadeu sleeps on")
	tiago.queue_free()
	tadeu.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func test_chase_makes_the_guard_drop_it() -> void:
	await wait_frames(1)
	TimeManager.reset()
	TimeManager.paused = true
	TimeManager.skip_to_hour(10.0)
	var spawner: ItemSpawner = _spawner()
	var tiago: Npc = _npc("tiago", Vector3(20, 0, 0))
	var tadeu: Npc = _npc("tadeu", Vector3(0, 0, 20))
	var hidden: StealableItem = _hide_eggs(spawner, Vector3(22, 0, 0))
	tiago.brain._on_item_spotted(hidden)
	tiago.brain._on_arrived()
	var saci: Node3D = Node3D.new()
	_tree().root.add_child(saci)
	saci.global_position = Vector3(25, 0, 0)
	tiago.brain.chase(saci)
	check_eq(tiago.brain.state, NPCBrain.State.CHASE, "chases the Saci")
	check(tiago.brain.get_carried_item() == null, "let go of the eggs")
	check(not tiago.appearance.is_holding(), "hands free to run")
	check_eq(spawner.find_dropped(&"egg_basket").size(), 1, "the eggs lie where he dropped them")
	check(WorldState.is_item_missing(&"egg_basket"), "still missing")
	saci.queue_free()
	tiago.queue_free()
	tadeu.queue_free()
	spawner.queue_free()
	await wait_frames(1)
	TimeManager.reset()
	WorldState.reset()


func test_otto_stops_forging_a_returned_tool() -> void:
	WorldState.reset()
	var forge: ReplacementForge = ReplacementForge.new()
	_tree().root.add_child(forge)
	EventBus.item_stolen.emit(&"lumberjack_axe")
	check(forge.request(&"lumberjack_axe"), "Otto starts a new axe")
	WorldState.return_item(&"lumberjack_axe", &"tiago", &"bento")
	check(not forge.is_forging(&"lumberjack_axe"), "the old axe came back: no new one")
	forge.free()
	WorldState.reset()


func test_tools_show_in_hand() -> void:
	await wait_frames(1)
	var bento: Npc = _npc("bento", Vector3.ZERO)
	var visual: Node3D = bento.appearance.hold_item(load(AXE))
	check(visual != null, "the axe model is created")
	check(bento.appearance.is_holding(), "held")
	check((visual.get_parent() as BoneAttachment3D).bone_name == NpcAppearance.RIGHT_HAND, "in the right hand")
	bento.appearance.release_hand()
	check(not bento.appearance.is_holding(), "put away")
	bento.queue_free()
	await wait_frames(1)
