## Stage 2: item, NPC profile and routine resources.
extends "res://tests/test_case.gd"

const NPC_IDS: Array[StringName] = [
	&"bento", &"joaquim", &"tiago", &"clara", &"otto", &"zulmira", &"tadeu", &"bia", &"ze", &"joselino",
]
const ITEM_IDS: Array[StringName] = [
	&"lumberjack_axe", &"bread", &"fruit_crate", &"fruit_scale", &"guard_lantern",
	&"smith_hammer", &"herb_basket", &"egg_basket", &"cachaca_jug", &"errand_basket", &"fishing_rod",
]
## Outdoor markers Stage 3 must place in main_world.tscn.
const WORLD_MARKERS: Array[StringName] = [
	&"ForestCutMarker", &"ForestEdgeHerbsMarker", &"PlazaMarker", &"VillagePatrolRoute", &"HouseRoundsRoute", &"TorchRoute",
	&"LumberjackWoodpileCheck", &"LakeFishingSpot", &"LakeFishingSpot2",
]
const BUILDINGS_JSON: String = "res://assets/models/buildings/buildings.json"
const STRINGS_CSV: String = "res://assets/i18n/strings.csv"


func test_all_npc_profiles_and_routines_load() -> void:
	for id: StringName in NPC_IDS:
		var profile: NpcProfile = load("res://assets/data/npcs/%s.tres" % id) as NpcProfile
		check(profile != null, "%s: profile loads" % id)
		if profile == null:
			continue
		check_eq(profile.id, id, "%s: profile id" % id)
		check(profile.routine != null, "%s: has routine" % id)
		check(profile.time_to_deep_sleep_hours > 0.0, "%s: time_to_deep_sleep" % id)
		for routine: RoutineResource in profile.get_routines():
			check_eq(routine.npc_id, id, "%s: routine npc_id" % id)
			for error: String in routine.validate():
				check(false, error)


func test_routine_markers_exist() -> void:
	var known: Array[StringName] = WORLD_MARKERS.duplicate()
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_JSON))
	for building: String in metadata:
		for spot: String in metadata[building]["spots"]:
			known.append(StringName(spot))
	for id: StringName in NPC_IDS:
		var profile: NpcProfile = load("res://assets/data/npcs/%s.tres" % id) as NpcProfile
		check(profile.home_building in metadata, "%s: home %s exists" % [id, profile.home_building])
		for routine: RoutineResource in profile.get_routines():
			for marker: StringName in routine.get_marker_names():
				check(marker in known, "%s: unknown marker %s" % [id, marker])


func test_routine_block_lookup_wraps_midnight() -> void:
	var routine: RoutineResource = load("res://assets/data/routines/bento_routine.tres")
	check_eq(routine.get_block_at(3.0).action_state, RoutineBlock.Action.SLEEP, "03:00 asleep")
	check_eq(routine.get_block_at(7.5).action_state, RoutineBlock.Action.CUT_WOOD, "07:30 cut wood")
	check_eq(routine.get_block_at(21.0).action_state, RoutineBlock.Action.SLEEP, "21:00 asleep")
	check(not routine.is_sleep_time(12.0), "12:00 awake")


func test_bento_cut_block_depends_on_firewood() -> void:
	var routine: RoutineResource = load("res://assets/data/routines/bento_routine.tres")
	var block: RoutineBlock = routine.get_block_at(7.0)
	check_eq(block.required_item_id, &"lumberjack_axe", "cut block needs the axe")
	WorldState.reset()
	check(not block.is_condition_met(WorldState), "start stock does not trigger cutting")
	WorldState.firewood_stock = 30
	check(block.is_condition_met(WorldState), "low stock triggers cutting")
	WorldState.reset()


func test_items_load() -> void:
	for id: StringName in ITEM_IDS:
		var item: ItemData = load("res://assets/data/items/%s.tres" % id) as ItemData
		check(item != null, "%s: loads" % id)
		if item == null:
			continue
		check_eq(item.id, id, "%s: id" % id)
		check(item.model != null, "%s: has model" % id)
		check(item.relevance >= 1 and item.relevance <= 10, "%s: relevance range" % id)
		check(not item.owner_npc_id.is_empty(), "%s: owner" % id)


func test_display_keys_are_translated() -> void:
	var keys: PackedStringArray = []
	for line: String in FileAccess.get_file_as_string(STRINGS_CSV).split("\n"):
		keys.append(line.get_slice(",", 0))
	for id: StringName in NPC_IDS:
		var profile: NpcProfile = load("res://assets/data/npcs/%s.tres" % id)
		check(profile.display_name_key in keys, "missing key %s" % profile.display_name_key)
		check(profile.role_key in keys, "missing key %s" % profile.role_key)
	for id: StringName in ITEM_IDS:
		var item: ItemData = load("res://assets/data/items/%s.tres" % id)
		check(item.display_name_key in keys, "missing key %s" % item.display_name_key)
