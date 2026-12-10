## Stage 22: the stealable item set, their consequences and the glint that marks them.
extends "res://tests/test_case.gd"

const ITEM_IDS: Array[StringName] = [
	&"lumberjack_axe", &"bread", &"fruit_crate", &"fruit_scale", &"guard_lantern",
	&"smith_hammer", &"herb_basket", &"egg_basket", &"cachaca_jug", &"errand_basket", &"fishing_rod",
]
const HAMMER: StringName = &"smith_hammer"
const AXE: StringName = &"lumberjack_axe"


func test_every_item_is_defined() -> void:
	var owners: Array[StringName] = []
	for item_id: StringName in ITEM_IDS:
		var item: ItemData = ItemData.load_by_id(item_id)
		check(item != null, "%s has data" % item_id)
		if item == null:
			continue
		check_eq(item.id, item_id, "%s id" % item_id)
		check(item.model != null, "%s has a model" % item_id)
		check(item.relevance >= 1 and item.relevance <= 10, "%s relevance" % item_id)
		check(ResourceLoader.exists("res://assets/data/npcs/%s.tres" % item.owner_npc_id),
			"%s owner %s exists" % [item_id, item.owner_npc_id])
		check(tr(item.display_name_key) != item.display_name_key, "%s name translated" % item_id)
		var missing_key: String = UiText.MISSING_MESSAGE_PREFIX + String(item_id).to_upper()
		check(tr(missing_key) != missing_key, "%s missing message" % item_id)
		if item.owner_npc_id not in owners:
			owners.append(item.owner_npc_id)
	for npc_id: StringName in [&"bento", &"joaquim", &"tiago", &"clara", &"otto", &"zulmira", &"tadeu", &"bia", &"ze", &"joselino"]:
		check(npc_id in owners, "%s owns something worth stealing" % npc_id)
	check(ItemData.load_by_id(&"nothing") == null, "unknown id")

	var game: Node = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	var placed: Array[StringName] = []
	for child: Node in game.get_node(^"Items").get_children():
		var stealable: StealableItem = child as StealableItem
		if stealable != null and stealable.item != null:
			placed.append(stealable.item.id)
			check(not stealable.anchor_marker.is_empty(), "%s is anchored" % stealable.item.id)
	for item_id: StringName in ITEM_IDS:
		check(item_id in placed, "%s placed in the game" % item_id)
	game.free()


func test_glint_only_near_the_saci() -> void:
	await wait_frames(1)
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var stealable: StealableItem = StealableItem.new()
	stealable.item = ItemData.load_by_id(&"bread")
	root.add_child(stealable)
	var glint: ItemGlint = stealable.glint
	check(glint != null, "items get a glint")
	check(glint.position.y > 0.1, "above the item")
	var star: Node3D = glint.get_node(^"Star")
	var saci: Node3D = Node3D.new()
	saci.add_to_group(SaciController.PLAYER_GROUP)
	root.add_child(saci)

	saci.global_position = Vector3(glint.glint_distance + 5.0, 0, 0)
	glint._time = 0.0
	glint._process(glint.flash_seconds * 0.5)
	check(not glint.near, "far away")
	check(not star.visible, "no twinkle from afar")

	saci.global_position = Vector3(2, 0, 0)
	glint._time = 0.0
	glint._process(glint.flash_seconds * 0.5)
	check(glint.near, "close")
	check(star.visible, "twinkles up close")
	check(is_equal_approx(star.scale.x, 1.0), "peak of the twinkle")
	glint._process(glint.flash_seconds)
	check(not star.visible, "only for an instant")
	check_eq(glint.flash_at(glint.period + glint.flash_seconds * 0.5), 1.0, "again next period")
	root.free()


func test_stolen_hammer_silences_the_anvil_and_the_forge() -> void:
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	var emitter: ContinuousNoiseEmitter = ContinuousNoiseEmitter.new()
	emitter.active_periods = [Vector2(0, 24)]
	emitter.required_item_id = HAMMER
	_tree().root.add_child(emitter)
	check(emitter.active, "anvil rings with the hammer")
	EventBus.item_stolen.emit(HAMMER)
	check(not emitter.active, "no hammer, no anvil")
	WorldState.restore_item(HAMMER)
	check(emitter.active, "rings again with a new hammer")
	emitter.free()

	var forge: ReplacementForge = ReplacementForge.new()
	_tree().root.add_child(forge)
	WorldState.mark_item_missing(AXE)
	check(forge.request(AXE), "axe ordered")
	WorldState.mark_item_missing(HAMMER)
	forge.advance(forge.forge_hours * 60.0, true)
	check(forge.is_forging(AXE), "no axe without a hammer")
	EventBus.item_missing_noticed.emit(HAMMER, &"otto")
	check(forge.is_forging(HAMMER), "Otto makes himself a new hammer first")
	forge.advance(forge.forge_hours * 60.0, true)
	check(forge.is_forging(HAMMER), "slowly")
	forge.advance(forge.forge_hours * 60.0, true)
	check(not WorldState.is_item_missing(HAMMER), "new hammer")
	check(forge.is_forging(AXE), "the axe still waits")
	forge.advance(forge.forge_hours * 60.0, true)
	check(not WorldState.is_item_missing(AXE), "then the axe")
	forge.free()
	WorldState.reset()
	TimeManager.reset()


func test_owner_notices_missing_item_in_its_building() -> void:
	await wait_frames(1)
	WorldState.reset()
	check_eq(NPCBrain.building_of(&"smithy_spot_workbench"), "smithy", "building of a spot")
	check_eq(NPCBrain.building_of(&"PlazaMarker"), "", "world markers have none")
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var marker: Marker3D = Marker3D.new()
	marker.name = "smithy_spot_workbench"
	root.add_child(marker)
	var spawner: ItemSpawner = ItemSpawner.new()
	var hammer: StealableItem = StealableItem.new()
	hammer.item = ItemData.load_by_id(HAMMER)
	hammer.anchor_marker = &"smithy_spot_workbench"
	spawner.add_child(hammer)
	root.add_child(spawner)
	var otto: Npc = (load("res://src/npcs/npc.tscn") as PackedScene).instantiate()
	otto.profile = load("res://assets/data/npcs/otto.tres")
	root.add_child(otto)
	var noticed: Array = []
	var record: Callable = func(item_id: StringName, npc_id: StringName) -> void: noticed.append([item_id, npc_id])
	EventBus.item_missing_noticed.connect(record)
	otto.brain.notice_owned_missing_at(&"smithy_spot_anvil")
	check(noticed.is_empty(), "nothing missing yet")
	WorldState.mark_item_missing(HAMMER)
	otto.brain.notice_owned_missing_at(&"tavern_spot_table_2")
	check(noticed.is_empty(), "not noticed away from the smithy")
	otto.brain.notice_owned_missing_at(&"smithy_spot_anvil")
	otto.brain.notice_owned_missing_at(&"smithy_spot_forge")
	EventBus.item_missing_noticed.disconnect(record)
	check_eq(noticed, [[HAMMER, &"otto"]], "noticed once at the smithy")
	root.free()
	WorldState.reset()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
