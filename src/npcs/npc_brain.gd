## Villager decision making (GDD §5, §8.4 D). A finite state machine that runs the NPC's
## RoutineResource by the TimeManager clock and reacts to its senses.
##
## Routine states: WALK_TO (heading to the block's marker), then SLEEP / WORK / IDLE /
## SEARCH_ITEM on arrival. Blocks are resolved by RoutineDecision (conditions, missing
## items, bad nights). Interruptions: ALERT (woken up, or heard something), INVESTIGATE
## (walks to the noise), CHASE (saw the Saci), RETURN_ITEM (takes an item the Saci hid back
## to its owner, who then carries it to its place), CLOSE_DOOR (awake, saw its own house's
## door open: walks there and shuts it). When an interruption ends, the current
## block is planned again. At night villagers will not follow the Saci or a noise into the
## forest beyond their profile's `night_forest_reach`: they stop at its edge and look.
class_name NPCBrain
extends Node

enum State { SLEEP, WALK_TO, WORK, IDLE, ALERT, INVESTIGATE, SEARCH_ITEM, CHASE, RETURN_ITEM, CLOSE_DOOR }
## How hard this NPC is after the Saci (HUD noise ring): chasing it in sight, or searching
## where it was last seen after losing it.
enum Pursuit { NONE, SEARCHING, CHASING }

signal state_changed(state: State)
## Searching for an item nobody can replace, the NPC stopped at a spot to look, irritated.
signal search_paused()

const ROUTINE_STATES: Array[State] = [State.SLEEP, State.WALK_TO, State.WORK, State.IDLE, State.SEARCH_ITEM]
## Actions done with the block's required item in hand (it leaves its place meanwhile).
const TOOL_ACTIONS: Array[RoutineBlock.Action] = [RoutineBlock.Action.CUT_WOOD, RoutineBlock.Action.FISH]
## Centre of the village search for a lost item (GDD §4.3).
const WANDER_CENTER_MARKER: StringName = &"PlazaMarker"
## Chat circle radius when the NPC has no voice (matches NpcVoice.chat_distance).
const DEFAULT_CHAT_DISTANCE: float = 4.0
## Sounds of the NPC's own door: woken by one, it gets up to check (GDD §4.1).
const DOOR_SOUNDS: Array[StringName] = [&"door_open", &"door_close", &"door_force"]
## The Saci's stash: a forest search keeps away from it (GDD §4.3, the cave stays safe).
const CAVE_MARKER: StringName = &"cave_spot_drop_zone"
## Noise of a resident shutting its own door: not suspicious, not a door to go and check.
const DOOR_SHUT_SOUND: StringName = &"door_shut"

## Tiago: investigates what the guard post hears and keeps it listening while awake.
@export var responds_to_guard_alerts: bool = false
## Game minutes spent alert in place before investigating / going back.
@export var alert_minutes: float = 5.0
## Game minutes looking around at a noise's origin.
@export var investigate_minutes: float = 20.0
## Game minutes a resident woken by its door looks around there before going back to bed.
@export var door_check_minutes: float = 5.0
## How far (m) from the doorway, on its own side, a resident stands to shut its door.
@export var door_reach: float = 0.8
## Game minutes after which a walk to shut a door that got stuck is given up.
@export var close_door_timeout_minutes: float = 30.0
## Game minutes asking around at the smithy when an item is missing.
@export var search_minutes: float = 30.0
## Game minutes at each patrol point.
@export var patrol_pause_minutes: float = 10.0
## Game minutes spent relighting a torch (LIGHT_TORCHES route).
@export var light_torch_minutes: float = 3.0
## How close a route point must be to a doused torch to relight it.
@export var torch_reach: float = 3.0
## Game minutes a villager looks around where it lost the Saci before going back (GDD §4.4).
@export var player_search_minutes: float = 8.0
## Game minutes a guard searches the area at random before giving up.
@export var guard_search_minutes: float = 45.0
## How far (m) from where the Saci was lost a guard's random search goes.
@export var guard_search_radius: float = 10.0
## Game minutes a guard looks around at each random search point.
@export var guard_search_pause_minutes: float = 3.0
## Real seconds without seeing the Saci before a chase turns into an investigation.
## Noises that draw an awake NPC straight there, without the alert pause (a thrown
## stone, GDD §4.5): it looks around for `investigate_minutes`, then resumes the routine.
@export var distraction_sounds: Array[StringName] = [&"stone_impact"]
## Searching the village for a lost item: how far from the plaza (m) and how long (game
## minutes) the NPC looks around at each stop.
@export var wander_radius: float = 22.0
@export var wander_pause_minutes: float = 4.0
## Searching the forest for hidden items (a Capital Guard at max alert, GDD §4.3): how
## deep past the meadow's edge (m), game minutes looking around at each stop, and how far
## from the cave the search keeps.
@export var forest_search_min_depth: float = 3.0
@export var forest_search_depth: float = 18.0
@export var forest_search_pause_minutes: float = 4.0
@export var cave_avoid_radius: float = 15.0
@export var lose_sight_seconds: float = 3.0
## Close enough (m) to hand an item back to its owner.
@export var hand_over_distance: float = 1.8
## Real seconds between re-aiming at the (moving) owner while carrying an item back.
@export var return_retarget_seconds: float = 1.0
## Game minutes after which a return that got stuck counts as done.
@export var return_timeout_minutes: float = 120.0
@export var catch_distance: float = 1.0
## Real seconds the Saci is ignored after being caught (lets it run away).
@export var catch_cooldown_seconds: float = 5.0
## Tiredness multiplier on nights after cutting wood (GDD §5: Bento sleeps deep).
@export var cut_tiredness: float = 1.5
## Minimum game hours at the forest for a woodcutting block to count.
@export var min_cut_hours: float = 1.0
## While cutting: an axe blow every this many game minutes, heard this far (m).
@export var chop_minutes: float = 3.0
@export var chop_noise_radius: float = 14.0
@export_range(0.0, 1.0) var chop_noise_intensity: float = 0.45

var npc: Npc
var state: State = State.IDLE
var current_block: RoutineBlock
var decision: RoutineDecision
var target_marker: StringName
var started: bool = false
## Absolute game minutes until which work blocks are skipped (bad night).
var work_blocked_until: float = -1.0
var investigate_point: Vector3 = Vector3.ZERO
var cut_hours: float = 0.0
var cut_wood_today: bool = false

var _arrival_state: State = State.IDLE
var _arrived: bool = false
var _state_minutes: float = 0.0
var _patrol_points: Array[Node3D] = []
var _patrol_index: int = 0
var _alert_in_bed: bool = false
var _has_investigate_point: bool = false
var _lost_sight_time: float = 0.0
var _catch_cooldown: float = 0.0
var _last_blocked: bool = false
## The current INVESTIGATE is the search after losing sight of the Saci.
var _searching_for_player: bool = false
## Where the current search for the Saci is centred, and its game minutes so far.
var _search_center: Vector3 = Vector3.ZERO
var _search_minutes: float = 0.0
## Missing items of this NPC it has already noticed (item_missing_noticed sent).
var _noticed_missing: Array[StringName] = []
## Edge tree the lumberjack is felling (CUT_WOOD); overrides the block's marker.
var _cut_target: Node3D
## Required item taken from its rack for this block (put back when the block ends).
var _held_item: StringName = &""
## RETURN_ITEM: the hidden item walked to, then the item carried and its owner.
var _return_target: StealableItem
var _carried_item: ItemData
var _return_owner: Npc
## The owner is walking its own item back to its place (the item's anchor marker).
var _return_place: bool = false
## Who found the item being returned (credited in item_returned).
var _returned_by: StringName = &""
var _return_retarget: float = 0.0
var _return_minutes: float = 0.0
## SEARCH_ITEM for an item nobody can replace: walking the village (no smithy).
var _wandering: bool = false
## -1: the night routine is rolled per day; 0 / 1 force the day / night agenda (tests).
var forced_night_routine: int = -1
## Replaces the profile's routine (the Capital Guard sent to search the forest).
var routine_override: RoutineResource
## The current INVESTIGATE is a resident checking its door after being woken by it.
var _checking_door: bool = false
## WORK of a SEARCH_FOREST block: walking from point to point in the forest.
var _forest_searching: bool = false
## The village was at max alert (Capital Guards) when the block was planned.
var _last_max_alert: bool = false
## The SEARCH_FOREST block already announced (EventBus.forest_search_started).
var _announced_forest_block: RoutineBlock
var _chop_minutes: float = 0.0
## CLOSE_DOOR: the open door of its house the NPC is walking to.
var _door_target: InteractiveDoor


## Called by the Npc once its components are ready (children are ready before parents).
func setup(owner_npc: Npc) -> void:
	npc = owner_npc
	TimeManager.time_advanced.connect(_on_time_advanced)
	npc.arrived.connect(_on_arrived)
	npc.sleep.woke_up.connect(_on_woke_up)
	npc.sleep.fell_asleep.connect(_on_fell_asleep)
	npc.sleep.rest_evaluated.connect(_on_rest_evaluated)
	npc.perception.player_seen.connect(_on_player_seen)
	npc.perception.noise_heard.connect(_on_noise_heard)
	npc.perception.item_spotted.connect(_on_item_spotted)
	npc.perception.door_spotted.connect(_on_door_spotted)
	if npc.profile != null:
		npc.perception.home_building = npc.profile.home_building
	npc.perception.item_filter = cares_about
	npc.perception.building_provider = current_building
	npc.perception.always_warned = is_guard()
	if responds_to_guard_alerts:
		EventBus.guard_alerted.connect(_on_guard_alerted)
	EventBus.item_replaced.connect(_on_item_back)
	EventBus.item_returned.connect(func(item_id: StringName, _by: StringName, _owner: StringName) -> void:
		_on_item_back(item_id))


func _physics_process(delta: float) -> void:
	if npc == null:
		return
	if not started:
		# Wait for the navmesh so the NPC can be snapped onto it.
		if npc.is_navigation_ready():
			start()
		return
	_catch_cooldown = maxf(_catch_cooldown - delta, 0.0)
	if state == State.CHASE:
		_update_chase(delta)
	elif state == State.RETURN_ITEM:
		_update_return(delta)
	if responds_to_guard_alerts:
		for zone: Node in get_tree().get_nodes_in_group(GuardHearingZone.GROUP):
			(zone as GuardHearingZone).enabled = not npc.sleep.asleep


## Places the NPC where its current block wants it (no walking) and starts the FSM.
func start() -> void:
	started = true
	replan(true)


func get_routine() -> RoutineResource:
	if routine_override != null:
		return routine_override
	if npc.profile == null:
		return null
	return npc.profile.night_routine if uses_night_routine() else npc.profile.routine


## Whether `day` follows the profile's night agenda: a roll per NPC and day, the same every
## time it is asked (Joselino fishes at night on some days, GDD §5).
func uses_night_routine(day: int = TimeManager.get_day()) -> bool:
	if npc.profile == null or npc.profile.night_routine == null:
		return false
	if forced_night_routine >= 0:
		return forced_night_routine == 1
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [npc.profile.id, day])
	return rng.randf() < npc.profile.night_routine_chance


func get_home_marker() -> StringName:
	var routine: RoutineResource = get_routine()
	return routine.get_sleep_marker() if routine != null else &""


func is_work_blocked() -> bool:
	return TimeManager.total_minutes < work_blocked_until


func is_in_routine() -> bool:
	return state in ROUTINE_STATES


func get_pursuit() -> Pursuit:
	if state == State.CHASE:
		return Pursuit.CHASING
	if state == State.INVESTIGATE and _searching_for_player:
		return Pursuit.SEARCHING
	return Pursuit.NONE


## Resolves the block active now and heads there (or appears there with `snap`).
func replan(snap: bool = false) -> void:
	var routine: RoutineResource = get_routine()
	if routine == null:
		return
	_finish_block()
	current_block = routine.get_block_at(TimeManager.get_hour_float())
	_last_blocked = is_work_blocked()
	_last_max_alert = is_max_alert()
	decision = RoutineDecision.decide(current_block, WorldState, _last_blocked, get_home_marker())
	if decision.is_search():
		go_to(decision.marker, State.SEARCH_ITEM, snap)
	elif decision.is_wander_search():
		_start_wander_search()
	elif decision.action == RoutineBlock.Action.SEARCH_FOREST:
		_start_forest_search(snap)
	else:
		go_to(decision.marker, state_for_action(decision.action), snap)


static func state_for_action(action: RoutineBlock.Action) -> State:
	match action:
		RoutineBlock.Action.SLEEP:
			return State.SLEEP
		RoutineBlock.Action.IDLE, RoutineBlock.Action.SOCIALIZE:
			return State.IDLE
		_:
			return State.WORK


func go_to(marker: StringName, arrival_state: State, snap: bool = false) -> void:
	_leave_bed()
	target_marker = marker
	_arrival_state = arrival_state
	_patrol_points.clear()
	_cut_target = _find_cut_target() if _is_cutting(arrival_state) else null
	if _uses_tool(arrival_state) and not decision.block.required_item_id.is_empty():
		_take_item(decision.block.required_item_id)
	var target: Node3D = MarkerLookup.find(npc, marker)
	if target != null and target.get_child_count() > 0 and target is not Building:
		for child: Node in target.get_children():
			if child is Marker3D:
				_patrol_points.append(child)
		_patrol_index = _nearest_patrol_index() if snap else _patrol_index % maxi(_patrol_points.size(), 1)
		if _is_lighting_torches(arrival_state):
			var doused_index: int = _next_doused_point(-1)
			if doused_index >= 0:
				_patrol_index = doused_index
	var destination: Node3D = get_target_node()
	if snap or destination == null:
		if destination != null and arrival_state != State.SLEEP:
			npc.teleport_to(destination.global_position)
		_set_state(State.WALK_TO)
		_on_arrived()
		return
	_set_state(State.WALK_TO)
	npc.navigate_to(destination.global_position)


## The marker node the NPC is heading to (current patrol point for routes).
func get_target_node() -> Node3D:
	if is_instance_valid(_cut_target):
		return _cut_target
	if not _patrol_points.is_empty():
		return _patrol_points[_patrol_index % _patrol_points.size()]
	return MarkerLookup.find(npc, target_marker)


func _on_arrived() -> void:
	_arrived = true
	_state_minutes = 0.0
	match state:
		State.WALK_TO:
			_enter_arrival_state()
		State.INVESTIGATE:
			_state_minutes = 0.0
		State.SEARCH_ITEM:
			if _wandering:
				search_paused.emit()
		State.RETURN_ITEM:
			_on_return_arrived()
		State.CLOSE_DOOR:
			_shut_door()


func _enter_arrival_state() -> void:
	var destination: Node3D = get_target_node()
	match _arrival_state:
		State.SLEEP:
			_set_state(State.SLEEP)
			if destination != null:
				npc.lie_down(destination)
			npc.sleep.tiredness_factor = npc.profile.tiredness_factor * (cut_tiredness if cut_wood_today else 1.0)
			cut_wood_today = false
			npc.perception.enabled = false
			npc.sleep.begin_rest()
		State.SEARCH_ITEM:
			_set_state(State.SEARCH_ITEM)
			notice_missing(decision.missing_item_id)
			EventBus.replacement_requested.emit(decision.missing_item_id, npc.npc_id)
		_:
			_set_state(_arrival_state)
			if is_fishing() and destination != null:
				# Over the water: the shore marker's -Z.
				npc.face_direction(-destination.global_basis.z)
				if _held_item.is_empty() and not decision.block.required_item_id.is_empty():
					_take_item(decision.block.required_item_id)  # back on its rack just now
			elif destination != null:
				npc.face_point(destination.global_position)
			if _is_lighting_torches(state):
				_relight_torch_near(npc.global_position)
			notice_owned_missing_at(target_marker)


func _on_time_advanced(game_minutes: float) -> void:
	if not started or npc == null:
		return
	_state_minutes += game_minutes
	if is_socializing():
		share_warning()
	match state:
		State.WORK:
			if decision != null and decision.action == RoutineBlock.Action.CUT_WOOD and _arrived:
				cut_hours += game_minutes / 60.0
				_chop_minutes += game_minutes
				if _chop_minutes >= chop_minutes:
					_chop_minutes = fmod(_chop_minutes, chop_minutes)
					EventBus.noise_emitted.emit(npc.global_position, chop_noise_radius,
						chop_noise_intensity, &"axe_chop")
					if npc.voice != null:
						npc.voice.play_chop()
			if _forest_searching:
				if _arrived and _state_minutes >= forest_search_pause_minutes:
					_walk_to_forest_point()
			elif _is_lighting_torches(state):
				if _arrived and _state_minutes >= light_torch_minutes:
					_next_torch()
			elif not _patrol_points.is_empty() and _state_minutes >= patrol_pause_minutes:
				_patrol_index = (_patrol_index + 1) % _patrol_points.size()
				_set_state(State.WALK_TO)
				_arrival_state = State.WORK
				npc.navigate_to(get_target_node().global_position)
		State.SEARCH_ITEM:
			if _wandering:
				if _arrived and _state_minutes >= wander_pause_minutes:
					_walk_to_wander_point()
			elif _state_minutes >= search_minutes:
				go_to(decision.after_search_marker, state_for_action(decision.after_search_action))
		State.ALERT:
			if _alert_in_bed:
				if _routine_changed():
					resume_routine()
			elif _state_minutes >= alert_minutes:
				if _has_investigate_point:
					investigate(investigate_point)
				else:
					resume_routine()
		State.INVESTIGATE:
			if _searching_for_player:
				_update_player_search(game_minutes)
			elif _arrived and _state_minutes >= (door_check_minutes if _checking_door else investigate_minutes):
				resume_routine()
		State.CLOSE_DOOR:
			if _state_minutes >= close_door_timeout_minutes:
				resume_routine()
		State.RETURN_ITEM:
			_return_minutes += game_minutes
			if _return_minutes >= return_timeout_minutes:
				if _carried_item != null:
					_hand_over()
				else:
					_abandon_return()
					resume_routine()
	if is_in_routine() and _routine_changed():
		replan()


func _routine_changed() -> bool:
	var routine: RoutineResource = get_routine()
	return routine.get_block_at(TimeManager.get_hour_float()) != current_block \
		or is_work_blocked() != _last_blocked or is_max_alert() != _last_max_alert


## Capital Guards are in the village: patrols may take their max-alert route.
static func is_max_alert() -> bool:
	return WorldState.security_alert_level == WorldState.AlertLevel.CAPITAL_GUARDS


func resume_routine() -> void:
	_abandon_return()
	_door_target = null
	_has_investigate_point = false
	_searching_for_player = false
	_checking_door = false
	_search_minutes = 0.0
	npc.perception.enabled = true
	replan()


## Walks to `point` and looks around there.
func investigate(point: Vector3) -> void:
	_leave_bed()
	_searching_for_player = false
	_checking_door = false
	_search_minutes = 0.0
	_walk_to_investigate(point)


## Searches for the Saci from `point` (where it was lost): pursuit SEARCHING. Villagers look
## around for `player_search_minutes`; guards walk between random points around it for
## `guard_search_minutes` (GDD §4.4).
func start_player_search(point: Vector3) -> void:
	investigate(point)
	_searching_for_player = true
	_search_center = point
	_search_minutes = 0.0


## Woken by its own door: gets up, walks there and looks around for `door_check_minutes`,
## then goes back to its routine (to bed at night). The lost rest is not given back.
func check_door(origin: Vector3) -> void:
	investigate(origin)
	_checking_door = true


func is_checking_door() -> bool:
	return state == State.INVESTIGATE and _checking_door


## Building the NPC is in: the building of the spot it has reached in its routine; empty
## while walking or outdoors (world markers, routes, the forest).
func current_building() -> String:
	if not started or not is_in_routine() or state == State.WALK_TO or not _arrived:
		return ""
	if not _patrol_points.is_empty() or _forest_searching or _wandering or is_instance_valid(_cut_target):
		return ""
	return building_of(target_marker)


func is_guard() -> bool:
	return npc.profile != null and npc.profile.is_guard


## Random walkable point within `guard_search_radius` of the search centre (kept out of the
## forest at night like any investigation).
func pick_search_point() -> Vector3:
	var angle: float = randf() * TAU
	var distance: float = sqrt(randf()) * guard_search_radius
	var point: Vector3 = _search_center + Vector3(cos(angle), 0.0, sin(angle)) * distance
	return npc.floor_point(point)


func _update_player_search(game_minutes: float) -> void:
	_search_minutes += game_minutes
	if not is_guard():
		if _arrived and _state_minutes >= player_search_minutes:
			resume_routine()
		return
	if _search_minutes >= guard_search_minutes:
		resume_routine()
	elif _arrived and _state_minutes >= guard_search_pause_minutes:
		_walk_to_investigate(pick_search_point())


func _walk_to_investigate(point: Vector3) -> void:
	if forest_forbids(point):
		point = npc.get_clearing().edge_point_towards(point)
	investigate_point = point
	_has_investigate_point = true
	_arrived = false
	_state_minutes = 0.0
	_set_state(State.INVESTIGATE)
	npc.navigate_to(point)


func chase(player: Node3D) -> void:
	_leave_bed()
	_drop_carried()
	_lost_sight_time = 0.0
	if state != State.CHASE:
		_set_state(State.CHASE)
		EventBus.player_spotted.emit(npc.npc_id, player.global_position)
	npc.navigate_to(player.global_position, true)


## A warned villager chatting warns everyone in its chat circle (word of mouth).
func share_warning() -> void:
	if not npc.perception.is_warned():
		return
	var radius: float = npc.voice.chat_distance if npc.voice != null else DEFAULT_CHAT_DISTANCE
	for other: Npc in npc.socializing_neighbours(radius):
		other.perception.warn()


## Reports a missing item once (event feed, GDD §4.3); noticing it warns this NPC.
func notice_missing(item_id: StringName) -> void:
	if item_id in _noticed_missing:
		return
	_noticed_missing.append(item_id)
	npc.perception.warn()
	EventBus.item_missing_noticed.emit(item_id, npc.npc_id)


## On arriving at `marker`: notices this NPC's missing items that belong in the same building.
func notice_owned_missing_at(marker: StringName) -> void:
	var building: String = building_of(marker)
	if building.is_empty():
		return
	var spawner: ItemSpawner = get_tree().get_first_node_in_group(ItemSpawner.GROUP) as ItemSpawner
	if spawner == null:
		return
	for item_id: StringName in WorldState.missing_items:
		var item: ItemData = ItemData.load_by_id(item_id)
		if item != null and item.owner_npc_id == npc.npc_id \
				and building_of(spawner.anchor_marker_of(item_id)) == building:
			notice_missing(item_id)


## Building id of a `<building>_spot_<name>` marker; empty for world markers.
static func building_of(marker: StringName) -> String:
	var text: String = String(marker)
	var at: int = text.find("_spot_")
	return text.substr(0, at) if at > 0 else ""


# --- senses -------------------------------------------------------------------------


## True when `point` lies deeper in the forest than this NPC dares to go now (night only).
func forest_forbids(point: Vector3) -> bool:
	if not TimeManager.is_night():
		return false
	var clearing: VillageClearing = npc.get_clearing()
	if clearing == null:
		return false
	var reach: float = npc.profile.night_forest_reach if npc.profile != null else 0.0
	return clearing.forest_depth(point) > reach


func _on_player_seen(player: Node3D) -> void:
	if _catch_cooldown > 0.0 or npc.sleep.asleep:
		return
	if state != State.CHASE and forest_forbids(player.global_position):
		# Seen among the trees at night: not worth following in there.
		npc.face_point(player.global_position)
		return
	chase(player)


func _update_chase(delta: float) -> void:
	var player: Node3D = get_tree().get_first_node_in_group(NpcPerception.PLAYER_GROUP) as Node3D
	if player == null:
		resume_routine()
		return
	if forest_forbids(player.global_position):
		# Fled into the forest at night: give up at the edge and look into the trees.
		start_player_search(player.global_position)
		return
	if npc.perception.seeing_player:
		_lost_sight_time = 0.0
		npc.navigate_to(player.global_position, true)
		if npc.global_position.distance_to(player.global_position) <= catch_distance:
			_catch_cooldown = catch_cooldown_seconds
			EventBus.player_caught.emit(npc.npc_id)
			_alert_in_bed = false
			_has_investigate_point = false
			_set_state(State.ALERT)
			npc.stop()
	else:
		_lost_sight_time += delta
		if _lost_sight_time >= lose_sight_seconds:
			start_player_search(npc.perception.last_seen_position)


func _on_noise_heard(noise: NoiseEvent) -> void:
	if state == State.CHASE or state == State.SLEEP or state == State.RETURN_ITEM:
		return
	if noise.source_type in distraction_sounds and not (state == State.INVESTIGATE and _searching_for_player):
		investigate(noise.origin)
		return
	_alert_at(noise.origin)


func _on_guard_alerted(origin: Vector3, _source_type: StringName) -> void:
	if npc.sleep.asleep or state == State.CHASE or state == State.RETURN_ITEM:
		return
	investigate(origin)


func _alert_at(origin: Vector3) -> void:
	if state == State.INVESTIGATE:
		if _searching_for_player:
			# A noise while searching for the Saci is a new lead: still searching, now there.
			_search_center = origin
			_walk_to_investigate(origin)
		else:
			investigate(origin)
		return
	_alert_in_bed = false
	investigate_point = origin
	_has_investigate_point = true
	_leave_bed()
	npc.stop()
	npc.face_point(origin)
	_state_minutes = 0.0
	_set_state(State.ALERT)


# --- hidden items (GDD §4.3) ----------------------------------------------------------


## Dropped items this NPC takes back: anyone's, unless another NPC is already fetching it.
func cares_about(stealable: StealableItem) -> bool:
	return stealable != null and stealable.item != null and stealable.item.theft \
		and stealable.is_free_for(npc)


func is_returning_item() -> bool:
	return state == State.RETURN_ITEM


## The item being carried back (null while still walking to it).
func get_carried_item() -> ItemData:
	return _carried_item


func _on_item_spotted(stealable: StealableItem) -> void:
	if state in [State.CHASE, State.SLEEP, State.RETURN_ITEM] or npc.sleep.asleep:
		return
	if not cares_about(stealable) or forest_forbids(stealable.global_position):
		return
	fetch_item(stealable)


## Walks to a hidden item to take it back (RETURN_ITEM).
func fetch_item(stealable: StealableItem) -> void:
	_leave_bed()
	_finish_block()
	_has_investigate_point = false
	_searching_for_player = false
	stealable.claimed_by = npc
	_return_target = stealable
	_carried_item = null
	_return_owner = null
	_return_place = false
	_returned_by = npc.npc_id
	_return_minutes = 0.0
	_set_state(State.RETURN_ITEM)
	_arrived = false
	npc.navigate_to(stealable.global_position)


## Another NPC hands this owner its item (found by `by_npc_id`): it takes it in hand and
## carries it to its place. False when it can't (asleep, chasing, already carrying one).
func receive_item(item: ItemData, by_npc_id: StringName) -> bool:
	if npc.sleep.asleep or state in [State.CHASE, State.SLEEP, State.RETURN_ITEM]:
		return false
	_leave_bed()
	_finish_block()
	_has_investigate_point = false
	_searching_for_player = false
	_return_target = null
	_carried_item = item
	_return_owner = null
	_return_place = false
	_returned_by = by_npc_id
	_return_minutes = 0.0
	_set_state(State.RETURN_ITEM)
	npc.stop()
	npc.appearance.hold_item(item)
	_carry_to_place()
	return true


func _on_return_arrived() -> void:
	if _carried_item != null:
		if _return_place:
			_hand_over()  # the owner put it back at its place
		return  # otherwise _update_return hands it over when the owner is close
	if not is_instance_valid(_return_target) or _return_target.is_queued_for_deletion():
		# The Saci took it again first.
		_return_target = null
		resume_routine()
		return
	_carried_item = _return_target.item
	_return_target.queue_free()
	_return_target = null
	npc.appearance.hold_item(_carried_item)
	_return_owner = find_npc(_carried_item.owner_npc_id)
	if _return_owner == null or _return_owner == npc:
		_return_owner = null
		_carry_to_place()
		return
	_return_retarget = 0.0
	_update_return(0.0)


func _update_return(delta: float) -> void:
	if _carried_item == null or not is_instance_valid(_return_owner):
		return
	if _flat_distance(npc.global_position, _return_owner.global_position) <= hand_over_distance:
		_give_to_owner()
		return
	_return_retarget -= delta
	if _return_retarget <= 0.0:
		_return_retarget = return_retarget_seconds
		npc.navigate_to(_return_owner.global_position)


## The owner found its own item: walks it to its anchor marker (handed over at once if the
## item has no known place).
func _carry_to_place() -> void:
	var spawner: ItemSpawner = _item_spawner()
	var place: Node3D = null
	if spawner != null:
		place = MarkerLookup.find(spawner, spawner.anchor_marker_of(_carried_item.id))
	if place == null:
		_hand_over()
		return
	_return_place = true
	_arrived = false
	npc.navigate_to(place.global_position)


## Next to the owner: puts the item in its hands, or returns it at once when the owner
## can't take it now.
func _give_to_owner() -> void:
	var owner_npc: Npc = _return_owner
	var item: ItemData = _carried_item
	_carried_item = null
	_return_owner = null
	_return_place = false
	npc.appearance.release_hand(NpcAppearance.RIGHT_HAND)
	if not owner_npc.brain.receive_item(item, _returned_by):
		WorldState.return_item(item.id, _returned_by, item.owner_npc_id)
	resume_routine()


## Gives the carried item back: it is no longer missing and reappears at its place.
func _hand_over() -> void:
	var item: ItemData = _carried_item
	var owner_id: StringName = item.owner_npc_id
	_carried_item = null
	_return_owner = null
	_return_place = false
	npc.appearance.release_hand(NpcAppearance.RIGHT_HAND)
	WorldState.return_item(item.id, _returned_by if not _returned_by.is_empty() else npc.npc_id, owner_id)
	resume_routine()


func _abandon_return() -> void:
	if is_instance_valid(_return_target) and _return_target.claimed_by == npc:
		_return_target.claimed_by = null
	_return_target = null


## Interrupted while carrying an item back (the Saci shows up): it falls where it is.
func _drop_carried() -> void:
	_abandon_return()
	if _carried_item == null:
		return
	var item: ItemData = _carried_item
	_carried_item = null
	_return_owner = null
	_return_place = false
	npc.appearance.release_hand(NpcAppearance.RIGHT_HAND)
	var spawner: ItemSpawner = _item_spawner()
	if spawner != null:
		spawner.spawn_dropped(item, npc.floor_point(npc.global_position + npc.get_facing() * 0.4))


## The live NPC with `npc_id`, or null.
func find_npc(npc_id: StringName) -> Npc:
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var other: Npc = node as Npc
		if other != null and other.npc_id == npc_id:
			return other
	return null


func _on_woke_up(cause: StringName) -> void:
	if state != State.SLEEP:
		return
	if cause in DOOR_SOUNDS:
		check_door(npc.sleep.last_wake_origin)
		return
	# Light sleeper woke: alert in bed, eyes open; dozes off again or gets up when rest ends.
	_alert_in_bed = true
	_has_investigate_point = false
	npc.perception.enabled = true
	_state_minutes = 0.0
	_set_state(State.ALERT)


func _on_fell_asleep() -> void:
	if state == State.ALERT and _alert_in_bed:
		_alert_in_bed = false
		npc.perception.enabled = false
		_set_state(State.SLEEP)


func _on_rest_evaluated(_quality: float, outcome: SleepComponent.DayOutcome) -> void:
	work_blocked_until = compute_blocked_until(get_routine(), outcome, TimeManager.total_minutes,
		npc.sleep.delay_hours)


## Absolute game minutes until which work is skipped after the dawn evaluation:
## DELAYED → the first work block starts `delay_hours` late; FAILED → no work until the
## next sleep block; NORMAL → -1.
static func compute_blocked_until(routine: RoutineResource, outcome: SleepComponent.DayOutcome,
		now_minutes: float, delay_hours: float) -> float:
	if routine == null or outcome == SleepComponent.DayOutcome.NORMAL:
		return -1.0
	var hour: float = fposmod(now_minutes, TimeManager.MINUTES_PER_DAY) / TimeManager.MINUTES_PER_HOUR
	var until_hour: float
	var extra: float = 0.0
	if outcome == SleepComponent.DayOutcome.DELAYED:
		until_hour = routine.next_start_of(RoutineDecision.WORK_ACTIONS, hour)
		extra = delay_hours
	else:
		until_hour = routine.next_start_of([RoutineBlock.Action.SLEEP], hour)
	if until_hour < 0.0:
		return -1.0
	return now_minutes + (fposmod(until_hour - hour, 24.0) + extra) * TimeManager.MINUTES_PER_HOUR


# --- its own open door ---------------------------------------------------------------


func is_closing_door() -> bool:
	return state == State.CLOSE_DOOR


## Only awake, and not while chasing the Saci, searching for it or carrying an item back.
func _on_door_spotted(door: InteractiveDoor) -> void:
	if npc.sleep.asleep or state in [State.SLEEP, State.CHASE, State.RETURN_ITEM, State.CLOSE_DOOR]:
		return
	if state == State.INVESTIGATE and _searching_for_player:
		return
	close_door(door)


## Walks to the doorway, on the side it is on, to shut its own open door.
func close_door(door: InteractiveDoor) -> void:
	_leave_bed()
	_finish_block()
	_has_investigate_point = false
	_checking_door = false
	_door_target = door
	_state_minutes = 0.0
	_set_state(State.CLOSE_DOOR)
	_arrived = false
	npc.navigate_to(door_stand_point(door))


## A point `door_reach` m in front of the doorway on the NPC's side of it.
func door_stand_point(door: InteractiveDoor) -> Vector3:
	var side: float = 1.0 if door.to_local(npc.global_position).z > 0.0 else -1.0
	return npc.floor_point(door.to_global(Vector3(0.0, 0.0, side * door_reach)))


## At the doorway: shuts the door calmly (unless someone already did) and goes back.
func _shut_door() -> void:
	var door: InteractiveDoor = _door_target
	_door_target = null
	if is_instance_valid(door):
		npc.face_point(door.global_position)
		if door.is_open():
			door.close(true, DOOR_SHUT_SOUND)
	resume_routine()


# --- helpers ------------------------------------------------------------------------


func _set_state(value: State) -> void:
	if value != State.INVESTIGATE:
		_arrived = value != State.WALK_TO and value != State.CHASE
	if value == state:
		return
	state = value
	state_changed.emit(state)
	EventBus.npc_state_changed.emit(npc.npc_id, state)


func _leave_bed() -> void:
	_alert_in_bed = false
	if npc.lying:
		npc.get_up()
	if npc.sleep.resting:
		npc.sleep.end_rest()
	npc.perception.enabled = true


## Called before a new plan: reports a finished woodcutting block and puts the tool back.
func _finish_block() -> void:
	if cut_hours >= min_cut_hours:
		cut_wood_today = true
		EventBus.wood_cut.emit(npc.npc_id, cut_hours)
	cut_hours = 0.0
	_chop_minutes = 0.0
	_wandering = false
	_forest_searching = false
	_cut_target = null
	if not _held_item.is_empty():
		var spawner: ItemSpawner = _item_spawner()
		if spawner != null:
			spawner.set_held_by_owner(_held_item, false)
		npc.appearance.release_hand(NpcAppearance.RIGHT_HAND)
		_held_item = &""


# --- a lost item nobody can replace (GDD §4.3, Joselino's rod) -------------------------


func is_wandering() -> bool:
	return state == State.SEARCH_ITEM and _wandering


## True while the NPC is chatting: arrived at a SOCIALIZE block (plaza, tavern).
func is_socializing() -> bool:
	return started and decision != null and state == State.IDLE \
		and decision.action == RoutineBlock.Action.SOCIALIZE


## Walks the village from stop to stop looking for the lost item, irritated, until it is
## given back (or the block ends).
func _start_wander_search() -> void:
	_leave_bed()
	target_marker = decision.marker
	_patrol_points.clear()
	_cut_target = null
	_wandering = true
	notice_missing(decision.missing_item_id)
	_set_state(State.SEARCH_ITEM)
	_walk_to_wander_point()


func _walk_to_wander_point() -> void:
	_arrived = false
	_state_minutes = 0.0
	npc.navigate_to(pick_wander_point())


## A random walkable point around the plaza, out of the forest.
func pick_wander_point() -> Vector3:
	var center_node: Node3D = MarkerLookup.find(npc, WANDER_CENTER_MARKER)
	var center: Vector3 = center_node.global_position if center_node != null else npc.global_position
	var clearing: VillageClearing = npc.get_clearing()
	var point: Vector3 = center
	for attempt: int in 8:
		var angle: float = randf() * TAU
		point = center + Vector3(cos(angle), 0.0, sin(angle)) * sqrt(randf()) * wander_radius
		if clearing == null or not clearing.is_in_forest(point):
			break
	return npc.floor_point(point)


func _on_item_back(item_id: StringName) -> void:
	_noticed_missing.erase(item_id)
	if is_wandering() and decision != null and decision.missing_item_id == item_id:
		resume_routine()


# --- the forest search (a Capital Guard at max alert, GDD §4.3) -------------------------


func is_searching_forest() -> bool:
	return state == State.WORK and _forest_searching


## Walks the forest from point to point by day looking for items the Saci hid there; what
## it spots is taken back to its owner (RETURN_ITEM), then the search goes on.
func _start_forest_search(snap: bool = false) -> void:
	_leave_bed()
	target_marker = decision.marker
	_patrol_points.clear()
	_cut_target = null
	_forest_searching = true
	_set_state(State.WORK)
	if _announced_forest_block != current_block:  # once per block, not after each return
		_announced_forest_block = current_block
		EventBus.forest_search_started.emit(npc.npc_id)
	if snap:
		npc.teleport_to(pick_forest_point())
		_arrived = true
		_state_minutes = 0.0
		return
	_walk_to_forest_point()


func _walk_to_forest_point() -> void:
	_arrived = false
	_state_minutes = 0.0
	npc.navigate_to(pick_forest_point())


## A random walkable point in the forest, `forest_search_min_depth`–`forest_search_depth`
## past the meadow's edge and at least `cave_avoid_radius` from the cave. Falls back to the
## NPC's own position without a clearing (scenes without the main world).
func pick_forest_point() -> Vector3:
	var clearing: VillageClearing = npc.get_clearing()
	if clearing == null or clearing.polygon.size() < 3:
		return npc.global_position
	var cave: Node3D = MarkerLookup.find(npc, CAVE_MARKER)
	var point: Vector3 = npc.global_position
	for attempt: int in 16:
		point = npc.floor_point(clearing.random_forest_point(forest_search_min_depth, forest_search_depth))
		var depth: float = clearing.forest_depth(point)
		var near_cave: bool = cave != null and _flat_distance(point, cave.global_position) < cave_avoid_radius
		if depth >= forest_search_min_depth * 0.5 and not near_cave:
			break
	return point


func is_fishing() -> bool:
	return state == State.WORK and decision != null and decision.action == RoutineBlock.Action.FISH


func _uses_tool(arrival_state: State) -> bool:
	return arrival_state == State.WORK and decision != null and decision.action in TOOL_ACTIONS


func is_cutting_wood() -> bool:
	return state == State.WORK and decision != null and decision.action == RoutineBlock.Action.CUT_WOOD


func _is_cutting(arrival_state: State) -> bool:
	return arrival_state == State.WORK and decision != null and decision.action == RoutineBlock.Action.CUT_WOOD


## The next standing edge tree (GDD §4.2); null without a ForestEdge (falls back to the marker).
func _find_cut_target() -> Node3D:
	var edge: ForestEdge = get_tree().get_first_node_in_group(ForestEdge.GROUP) as ForestEdge
	return edge.get_next_standing_slot() if edge != null else null


func _take_item(item_id: StringName) -> void:
	var spawner: ItemSpawner = _item_spawner()
	if spawner != null and spawner.set_held_by_owner(item_id, true):
		_held_item = item_id
		npc.appearance.hold_item(ItemData.load_by_id(item_id))


func _item_spawner() -> ItemSpawner:
	return get_tree().get_first_node_in_group(ItemSpawner.GROUP) as ItemSpawner


func _is_lighting_torches(arrival_state: State) -> bool:
	return arrival_state == State.WORK and decision != null \
		and decision.action == RoutineBlock.Action.LIGHT_TORCHES and not _patrol_points.is_empty()


## Index of the first route point after `after` that has a doused torch in reach; -1 if none.
func _next_doused_point(after: int) -> int:
	var torches: Array[Node3D] = WorldState.get_doused_torches()
	var count: int = _patrol_points.size()
	for step: int in count:
		var index: int = (after + 1 + step) % count
		var point: Vector3 = _patrol_points[index].global_position
		for torch: Node3D in torches:
			if _flat_distance(point, torch.global_position) <= torch_reach:
				return index
	return -1


## Relights the nearest doused torch in reach of `point` (not while it rains). Returns it.
func _relight_torch_near(point: Vector3) -> Node3D:
	if WeatherManager.is_raining():
		return null
	var best: Node3D = null
	var best_distance: float = torch_reach
	for torch: Node3D in WorldState.get_doused_torches():
		var distance: float = _flat_distance(point, torch.global_position)
		if distance <= best_distance:
			best = torch
			best_distance = distance
	if best != null:
		best.call(&"relight")
	return best


## Walks to the next doused torch, or goes back to the routine when none are left.
func _next_torch() -> void:
	var index: int = _next_doused_point(_patrol_index)
	if index < 0 or WeatherManager.is_raining():
		replan()
		return
	_patrol_index = index
	_set_state(State.WALK_TO)
	_arrival_state = State.WORK
	_arrived = false
	npc.navigate_to(get_target_node().global_position)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func _nearest_patrol_index() -> int:
	var best: int = 0
	var best_distance: float = INF
	for i: int in _patrol_points.size():
		var distance: float = npc.global_position.distance_squared_to(_patrol_points[i].global_position)
		if distance < best_distance:
			best = i
			best_distance = distance
	return best
