## Stage 32: Joselino the fisherman: his tent by the lake, day or night agenda, fishing with
## rod and bucket, and the irritated village search when his rod is gone.
extends "res://tests/test_case.gd"

const ROD: StringName = &"fishing_rod"
const JOSELINO_SCENE: String = "res://src/npcs/villagers/joselino.tscn"
## Markers his routines use, with a yaw (degrees) for the shore spots.
const MARKERS: Dictionary = {
	&"LakeFishingSpot": [Vector3(-27.5, 0, 18.0), 180.0],
	&"LakeFishingSpot2": [Vector3(-21.5, 0, 23.2), 90.0],
	&"fisher_tent_spot_idle": [Vector3(-18.5, 0, 26.4), 0.0],
	&"fisher_tent_spot_fire": [Vector3(-19.5, 0, 26.3), 0.0],
	&"fisher_tent_spot_bucket": [Vector3(-18.0, 0, 25.0), 0.0],
	&"fisher_tent_spot_bed": [Vector3(-17.0, 0.2, 26.4), 0.0],
	&"fisher_tent_spot_rack": [Vector3(-18.5, 1.0, 24.1), 0.0],
	&"PlazaMarker": [Vector3(-2, 0, 2), 0.0],
	&"tavern_spot_table_1": [Vector3(6, 0, 12), 0.0],
}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A small stage: markers, the rod on its rack and Joselino (day agenda unless told).
func _stage() -> Dictionary:
	WorldState.reset()
	TimeManager.reset()
	TimeManager.paused = true
	var root: Node3D = Node3D.new()
	root.name = "Stage"
	_tree().root.add_child(root)
	for marker_name: StringName in MARKERS:
		var marker: Marker3D = Marker3D.new()
		marker.name = String(marker_name)
		root.add_child(marker)
		marker.position = MARKERS[marker_name][0]
		marker.rotation_degrees.y = MARKERS[marker_name][1]
	var spawner: ItemSpawner = ItemSpawner.new()
	var rod: StealableItem = StealableItem.new()
	rod.name = "FishingRod"
	rod.item = ItemData.load_by_id(ROD)
	rod.anchor_marker = &"fisher_tent_spot_rack"
	spawner.add_child(rod)
	root.add_child(spawner)
	var joselino: Npc = (load(JOSELINO_SCENE) as PackedScene).instantiate()
	root.add_child(joselino)
	joselino.set_physics_process(false)
	joselino.perception.set_physics_process(false)
	joselino.brain.forced_night_routine = 0
	joselino.brain.started = true
	return {"root": root, "spawner": spawner, "rod": rod, "npc": joselino}


func _teardown(stage: Dictionary) -> void:
	(stage.root as Node).queue_free()
	await wait_frames(1)
	WorldState.reset()
	TimeManager.reset()


func test_profile_tent_and_gear() -> void:
	var profile: NpcProfile = load("res://assets/data/npcs/joselino.tres")
	check_eq(profile.home_building, &"fisher_tent", "lives in a tent")
	check(profile.night_routine != null and profile.night_routine_chance > 0.0, "has a night agenda")
	check_eq(profile.get_routines().size(), 2, "two agendas")
	var rod: ItemData = ItemData.load_by_id(ROD)
	check_eq(rod.owner_npc_id, &"joselino", "his rod")
	check(not rod.replaceable, "Otto does not make fishing rods")
	check(ItemData.load_by_id(&"lumberjack_axe").replaceable, "but he does make axes")
	check_eq(tr("NPC_JOSELINO"), "Joselino", "name")
	check_eq(tr("ROLE_FISHER"), "Pescador", "role")
	check_eq(tr("ITEM_FISHING_ROD"), "Vara de pesca", "rod name")
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/buildings/buildings.json"))
	check(metadata.has("fisher_tent"), "the tent is a building")
	if metadata.has("fisher_tent"):
		for spot: String in ["bed", "rack", "idle", "bucket", "fire"]:
			check("fisher_tent_spot_" + spot in metadata.fisher_tent.spots, "tent spot %s" % spot)
	var characters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/characters/characters.json"))
	for clip: String in ["fish", "irritated"]:
		check(clip in characters.villager_male.clips, "villager clip %s" % clip)
	check(&"fish" in NpcAppearance.CLIPS and not &"irritated" in NpcAppearance.CLIPS, "fish loops, irritated plays once")


func test_tent_by_the_lake() -> void:
	var world: Node3D = (load("res://scenes/main_world.tscn") as PackedScene).instantiate()
	var tent: Node3D = world.get_node_or_null(^"Buildings/FisherTent")
	check(tent != null, "the tent is in the world")
	var lake: Node3D = world.get_node(^"Lake")
	for spot_name: String in ["LakeFishingSpot", "LakeFishingSpot2"]:
		var spot: Node3D = world.find_child(spot_name, true, false)
		check(spot != null, spot_name)
		if spot == null:
			continue
		var to_lake: Vector3 = lake.position - spot.position
		var looking: Vector3 = -spot.basis.z
		check(Vector2(to_lake.x, to_lake.z).normalized().dot(Vector2(looking.x, looking.z)) > 0.3,
			"%s looks over the water" % spot_name)
		check(Vector2(to_lake.x, to_lake.z).length() < 16.0, "%s on the shore" % spot_name)
	if tent != null:
		var to_lake: Vector3 = lake.position - tent.position
		check(Vector2(to_lake.x, to_lake.z).length() < 25.0, "the tent stands near the lake")
		var front: Vector3 = -tent.basis.z
		check(Vector2(front.x, front.z).dot(Vector2(to_lake.x, to_lake.z).normalized()) > 0.5,
			"its open front faces the water")
	world.free()


func test_night_agenda_is_rolled_per_day() -> void:
	await wait_frames(1)
	var stage: Dictionary = _stage()
	var brain: NPCBrain = stage.npc.brain
	brain.forced_night_routine = -1
	var nights: int = 0
	for day: int in range(1, 41):
		var night: bool = brain.uses_night_routine(day)
		check_eq(brain.uses_night_routine(day), night, "day %d rolls the same every time" % day)
		if night:
			nights += 1
	check(nights > 6 and nights < 26, "some days at night, most by day (%d of 40)" % nights)
	brain.forced_night_routine = 1
	var profile: NpcProfile = stage.npc.profile
	check_eq(brain.get_routine(), profile.night_routine, "night agenda")
	TimeManager.skip_to_hour(23.5)
	brain.replan()
	check_eq(brain.decision.action, RoutineBlock.Action.FISH, "fishing at midnight")
	TimeManager.skip_to_hour(10.0)
	brain.replan()
	check_eq(brain.decision.action, RoutineBlock.Action.SLEEP, "asleep at 10 in the morning")
	brain.forced_night_routine = 0
	check_eq(brain.get_routine(), profile.routine, "day agenda")
	brain.replan()
	check_eq(brain.decision.action, RoutineBlock.Action.FISH, "by day he fishes in the morning")
	var bento: NpcProfile = load("res://assets/data/npcs/bento.tres")
	check(bento.night_routine == null and bento.get_routines().size() == 1, "the others keep one agenda")
	await _teardown(stage)


func test_fishing_with_rod_and_bucket() -> void:
	await wait_frames(1)
	var stage: Dictionary = _stage()
	var npc: Npc = stage.npc
	var rod: StealableItem = stage.rod
	var gear: FisherGear = npc.get_node(^"FisherGear")
	await wait_frames(2)
	TimeManager.skip_to_hour(5.0)
	npc.brain.replan()
	await wait_frames(1)
	check_eq(npc.brain.decision.action, RoutineBlock.Action.FISH, "goes fishing")
	check(rod.held_by_owner and not rod.visible, "took the rod from its rack")
	check(npc.appearance.is_holding(NpcAppearance.RIGHT_HAND), "rod in his right hand")
	check_eq(gear.place, FisherGear.Place.HAND, "bucket in his left hand on the way")
	check(npc.appearance.is_holding(NpcAppearance.LEFT_HAND), "the bucket is in his hand")

	npc.global_position = MARKERS[&"LakeFishingSpot"][0]
	npc.brain._on_arrived()
	await wait_frames(1)
	check(npc.brain.is_fishing(), "fishing at the shore")
	var facing: Vector3 = npc.get_facing()
	check(facing.z > 0.9, "looks over the water (%s)" % facing)
	check_eq(gear.place, FisherGear.Place.SHORE, "bucket set down")
	check(gear.ground_bucket.visible and not npc.appearance.is_holding(NpcAppearance.LEFT_HAND), "beside him")
	check(gear.ground_bucket.global_position.distance_to(npc.global_position) < 1.0, "next to his feet")
	npc.velocity = Vector3.ZERO
	npc.appearance.update_clip()
	check_eq(npc.appearance.get_current_clip(), &"fish", "fishing clip")
	var held: Node3D = npc.appearance.get_held_visual()
	check(held.transform.is_equal_approx(npc.appearance.grip_for(ROD, true)), "rod held out over the water")

	TimeManager.skip_to_hour(11.5)
	await wait_frames(1)
	check(not rod.held_by_owner and rod.visible, "rod back on the rack after fishing")
	check(not npc.appearance.is_holding(NpcAppearance.RIGHT_HAND), "right hand free")
	npc.brain._on_arrived()
	await wait_frames(1)
	check_eq(gear.place, FisherGear.Place.TENT, "the bucket stays by the tent")
	await _teardown(stage)


func test_lost_rod_irritated_search() -> void:
	await wait_frames(1)
	var stage: Dictionary = _stage()
	var npc: Npc = stage.npc
	var brain: NPCBrain = npc.brain
	(stage.rod as Node).queue_free()
	EventBus.item_stolen.emit(ROD)
	var noticed: Array = []
	var requests: Array = []
	var on_noticed: Callable = func(id: StringName, by: StringName) -> void: noticed.append([id, by])
	var on_request: Callable = func(id: StringName, _by: StringName) -> void: requests.append(id)
	EventBus.item_missing_noticed.connect(on_noticed)
	EventBus.replacement_requested.connect(on_request)
	var pauses: Array[int] = []
	brain.search_paused.connect(func() -> void: pauses.append(1))
	TimeManager.skip_to_hour(6.0)
	brain.replan()
	check(brain.decision.is_wander_search(), "no rod: searches the village")
	check(brain.is_wandering(), "wandering")
	check_eq(noticed, [[ROD, &"joselino"]], "he noticed it is gone")
	check(brain.target_marker != RoutineDecision.REPLACEMENT_MARKER, "not off to the smithy")
	check_eq(npc.voice.current_mode(), NpcVoice.Mode.GRUMBLE, "grumbling to himself")
	var plaza: Vector3 = MARKERS[&"PlazaMarker"][0]
	var stops: Array[Vector3] = []
	for stop: int in 4:
		stops.append(npc.agent.target_position)
		brain._on_arrived()
		check_eq(pauses.size(), stop + 1, "stops to look around, irritated (%d)" % stop)
		npc.velocity = Vector3.ZERO
		npc.appearance.update_clip()
		check_eq(npc.appearance.get_current_clip(), &"irritated", "shakes his fist")
		brain._on_time_advanced(brain.wander_pause_minutes + 0.5)
		check(brain.is_wandering(), "keeps searching")
	for point: Vector3 in stops:
		check(Vector2(point.x - plaza.x, point.z - plaza.z).length() <= brain.wander_radius + 0.01,
			"searches around the village (%s)" % point)
	check(stops.any(func(point: Vector3) -> bool: return not point.is_equal_approx(stops[0])), "from place to place")
	check(requests.is_empty(), "never asks Otto for a rod")

	WorldState.return_item(ROD, &"tiago", &"joselino")
	await wait_frames(2)
	check(not brain.is_wandering(), "rod returned: the search is over")
	check_eq(brain.decision.action, RoutineBlock.Action.FISH, "back to fishing")
	check(npc.voice.current_mode() != NpcVoice.Mode.GRUMBLE, "calm again")
	EventBus.item_missing_noticed.disconnect(on_noticed)
	EventBus.replacement_requested.disconnect(on_request)
	await _teardown(stage)
