## Runs the GDD §7 walkthrough for tools/visual_tour.gd (see there). Developer tool:
## English output, not player-facing.
extends Node

const GAME_SCENE: String = "res://scenes/game.tscn"

var out_dir: String = "user://tour"
var game: Node3D
var saci: SaciController
var failed: int = 0


func _ready() -> void:
	var error: Error = DirAccess.make_dir_recursive_absolute(out_dir)
	if error != OK:
		push_error("cannot create %s: %s" % [out_dir, error_string(error)])
	_run.call_deferred()


func _run() -> void:
	TimeManager.paused = true
	game = (load(GAME_SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(game)
	saci = game.get_node(^"Saci")
	saci.input_enabled = false
	for i: int in 240:
		await get_tree().physics_frame
		if _npcs().all(func(npc: Npc) -> bool: return npc.brain.started):
			break
	_check(_npcs().all(func(npc: Npc) -> bool: return npc.brain.started), "all NPCs started")

	await _step_day_and_night()
	await _step_woodpile_and_glint()
	await _step_characters()
	await _step_camera_and_interiors()
	await _step_landscape()
	await _step_window_peek()
	await _step_doors_near_and_far()
	await _step_sabotage()

	print("TOUR DONE: %d failed; screenshots in %s" % [failed, ProjectSettings.globalize_path(out_dir)])
	get_tree().quit(1 if failed > 0 else 0)


# --- §7.1 firewood, day and night routines ---------------------------------------------


func _step_day_and_night() -> void:
	var plaza: Vector3 = _marker("PlazaMarker").global_position
	await _set_hour(10.0)
	await _place(plaza + Vector3(0, 0.1, 4))
	_report_npcs("day 10:00")
	print("  firewood %d, depot %s" % [WorldState.firewood_stock,
		FirewoodDepot.PileState.keys()[(game.get_node(^"FirewoodDepot") as FirewoodDepot).pile_state]])
	_check(_npc(&"joaquim").brain.state == NPCBrain.State.WORK, "day: Joaquim works at the fruit stand")
	_check(_npc(&"otto").brain.state == NPCBrain.State.WORK, "day: Otto works at the anvil")
	_check((game.get_node(^"Sound/AnvilNoise") as ContinuousNoiseEmitter).active, "day: anvil masking on")
	await _shot("01_day_plaza")

	await _set_hour(23.0)
	_report_npcs("night 23:00")
	var asleep: int = _npcs().filter(func(npc: Npc) -> bool: return npc.sleep.asleep).size()
	_check(asleep >= 5, "night: most villagers asleep (%d)" % asleep)
	_check(_npc(&"ze").brain.state == NPCBrain.State.WORK, "night: Zé runs the tavern")
	_check(_npc(&"tiago").brain.state == NPCBrain.State.WORK, "night: Tiago on guard duty")
	_check(not (game.get_node(^"Sound/AnvilNoise") as ContinuousNoiseEmitter).active, "night: anvil quiet")
	await _shot("02_night_plaza")


# --- Stage 22/23: the firewood at the lumberjack's house, an item's glint ---------------


func _step_woodpile_and_glint() -> void:
	await _set_hour(10.0)
	var pile: Node3D = _marker("LumberjackWoodpile1")
	var depot: FirewoodDepot = game.get_node(^"FirewoodDepot")
	_check(depot.piles.size() == 3 and depot.pile_state != FirewoodDepot.PileState.EMPTY,
		"woodpile: firewood stacked at the lumberjack's house")
	var camera: Camera3D = Camera3D.new()
	game.add_child(camera)
	camera.global_position = pile.global_position + Vector3(5.5, 2.6, 4.5)
	camera.look_at(pile.global_position + Vector3(-0.6, 0.6, 0))
	camera.current = true
	await _shot("01h_woodpile")

	var hammer: StealableItem = game.get_node(^"Items/SmithHammer")
	var into_room: Vector3 = (hammer.global_position.direction_to(_marker("smithy_spot_anvil").global_position) \
		* Vector3(1, 0, 1)).normalized()
	await _place(hammer.global_position + into_room * 1.3 + Vector3(0, -0.85, 0))
	var glint: ItemGlint = hammer.glint
	# Hold one twinkle at its peak for the screenshot.
	glint.period = 1000.0
	glint.flash_seconds = 200.0
	glint._time = 100.0
	camera.global_position = hammer.global_position + into_room * 2.0 + Vector3(0, 0.9, 0)
	camera.look_at(hammer.global_position)
	await _frames(2)
	_check(glint.near and glint.get_node(^"Star").visible, "item glint shows near the Saci")
	await _shot("01i_item_glint")
	camera.queue_free()
	saci.camera_rig.camera.current = true


# --- Stage 14/15 character models -------------------------------------------------------


func _step_characters() -> void:
	await _set_hour(10.0)
	# Every villager look in a row on the open meadow by the lake, facing a fixed camera.
	var lake: Node3D = game.find_child("Lake", true, false) as Node3D
	var origin: Vector3 = lake.global_position + Vector3(16, 0, -12)
	var lineup: Node3D = Node3D.new()
	game.add_child(lineup)
	var dir: DirAccess = DirAccess.open("res://assets/data/npcs")
	var files: PackedStringArray = dir.get_files()
	var profiles: Array[NpcProfile] = []
	for file_name: String in files:
		if file_name.ends_with(".tres"):
			profiles.append(load("res://assets/data/npcs/" + file_name) as NpcProfile)
	var appearances: Array[NpcAppearance] = []
	for i: int in profiles.size():
		var appearance: NpcAppearance = NpcAppearance.new()
		lineup.add_child(appearance)
		appearance.global_position = _ground(origin + Vector3((i - (profiles.size() - 1) / 2.0) * 0.95, 0, 0))
		appearance.apply(profiles[i])
		appearances.append(appearance)
	_check(appearances.all(func(a: NpcAppearance) -> bool: return a.model != null), "lineup: every villager model built")
	var camera: Camera3D = Camera3D.new()
	game.add_child(camera)
	camera.global_position = _ground(origin) + Vector3(0, 1.3, -6.8)
	camera.look_at(_ground(origin) + Vector3(0, 0.95, 0))
	camera.current = true
	await _shot("01b_villagers")
	var clips: Array[StringName] = [&"walk", &"run", &"work", &"alert", &"sleep", &"idle"]
	for i: int in appearances.size():
		appearances[i].animator.play(clips[i % clips.size()], 0.0)
	await get_tree().create_timer(0.35).timeout
	await _shot("01c_villager_clips")
	camera.global_position = _ground(origin) + Vector3(-1.2, 1.5, -2.2)
	camera.look_at(_ground(origin) + Vector3(-0.85, 1.0, 0))
	await _shot("01d_villager_clips_close")
	lineup.queue_free()

	# A real villager at work: Joaquim at his fruit stand.
	var joaquim: Npc = _npc(&"joaquim")
	_check(joaquim.appearance.get_current_clip() == &"work", "Joaquim's model plays work")
	var head: Vector3 = joaquim.global_position + Vector3(0, 1.2, 0)
	camera.global_position = _clear_view(head, joaquim.get_facing(), 2.4)
	camera.look_at(joaquim.global_position + Vector3(0, 1.0, 0))
	await _shot("01e_joaquim_working")

	# The Saci close up, from the front: idle, then crouched (sneak).
	await _place(origin + Vector3(0, 0.1, -3))
	var animator: SaciAnimator = saci.get_node(^"Animator")
	_check(animator.get_current_clip() == &"idle", "Saci's model idles")
	var front: Vector3 = -saci.visual.global_basis.z
	camera.global_position = saci.global_position + front * 1.9 + Vector3(0.5, 0.9, 0)
	camera.look_at(saci.global_position + Vector3(0, 0.65, 0))
	await _shot("01f_saci")
	saci.input_enabled = true
	Input.action_press(&"sneak")
	await _frames(20)
	_check(animator.get_current_clip() == &"sneak_idle", "Saci's model crouches when sneaking")
	await _shot("01g_saci_sneaking")
	Input.action_release(&"sneak")
	saci.input_enabled = false
	camera.queue_free()
	saci.camera_rig.camera.current = true

	# Otto asleep in his bed (Saci inside the smithy: roof hidden).
	await _set_hour(23.5)
	var otto: Npc = _npc(&"otto")
	await _place(otto.global_position + Vector3(1.0, 0.1, 0.6))
	await _frames(2)
	_check(otto.lying and otto.appearance.get_current_clip() == &"sleep", "Otto's model sleeps in bed")
	await _shot("02b_otto_sleeping")


## A camera spot `distance` from `target` with nothing in between, trying directions
## round from `preferred`.
func _clear_view(target: Vector3, preferred: Vector3, distance: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for i: int in 16:
		var direction: Vector3 = preferred.rotated(Vector3.UP, TAU * i / 16.0)
		direction = (Vector3(direction.x, 0.0, direction.z).normalized() + Vector3(0, 0.35, 0)).normalized()
		var candidate: Vector3 = target + direction * distance
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(target, candidate, 1)
		if space.intersect_ray(query).is_empty():
			return candidate
	return target + Vector3(0, distance, 0)


func _ground(point: Vector3) -> Vector3:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 20.0, point + Vector3.DOWN * 20.0, 1)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else point


# --- §7.2 camera, interiors, cave ------------------------------------------------------


func _step_camera_and_interiors() -> void:
	await _set_hour(10.0)
	var bakery: Building = game.find_child("Bakery", true, false) as Building
	# Just inside the front door, looking into the room (the centre is a counter).
	var door: Node3D = bakery.find_child("InteractiveDoor_0", true, false) as Node3D
	await _place(door.global_position + door.global_basis.z * 1.5 + Vector3(0, 0.1, 0))
	saci.camera_rig.yaw.global_rotation.y = door.global_rotation.y + PI
	_check(bakery.get_interior_zone().is_player_inside(), "bakery: Saci inside")
	_check(_hidden(bakery), "bakery, 3rd person: roof and E/W walls hidden")
	await _shot("03_bakery_third_person")
	saci.camera_rig.set_mode(CameraRig.Mode.FIRST_PERSON, false)
	await _frames(5)
	_check(not _hidden(bakery), "bakery, 1st person: normal view")
	await _shot("04_bakery_first_person")
	saci.camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, false)
	await _frames(5)
	_check(_hidden(bakery), "bakery, back to 3rd person: hidden again")

	var cave: Building = game.find_child("Cave", true, false) as Building
	# From the clearing: a mountain with a cave mouth, not a house.
	var mouth: Node3D = cave.find_child("cave_entrance_0", true, false) as Node3D
	await _place(mouth.global_position - mouth.global_basis.z * 9.0 + Vector3(0, 0.1, 0))
	saci.camera_rig.yaw.global_rotation.y = mouth.global_rotation.y + PI
	saci.camera_rig._set_pitch(-20.0)
	_check(not cave.get_interior_zone().is_player_inside(), "cave clearing: Saci outside")
	_check(not _hidden(cave), "cave, outside: mountain visible")
	await _shot("05a_cave_mountain")
	saci.camera_rig._set_pitch(saci.camera_rig.third_person_pitch)
	await _place(_interior_point(cave))
	_check(not _hidden(bakery), "bakery restored after leaving")
	_check(_hidden(cave), "cave, 3rd person: top removed")
	await _shot("05_cave_third_person")

	# Stage 53: Joselino's tent and camp from the lake side, then from inside.
	var tent: Building = game.find_child("FisherTent", true, false) as Building
	var opening: Vector3 = _interior_point(tent)
	var front: Vector3 = -tent.global_basis.z  # the open front (Blender +Y)
	await _place(opening + front * 5.0 + tent.global_basis.x * 2.0 + Vector3(0, 0.1, 0))
	saci.camera_rig.yaw.global_rotation.y = atan2(front.x, front.z)
	saci.camera_rig._set_pitch(-15.0)
	_check(not _hidden(tent), "tent, outside: canvas visible")
	await _shot("05c_fisher_tent")
	saci.camera_rig._set_pitch(saci.camera_rig.third_person_pitch)
	await _place(opening)
	_check(_hidden(tent), "tent, 3rd person inside: canvas hidden")
	await _shot("05d_fisher_tent_inside")


# --- Stage 12: lake, forest all round, closed map border, distant mountains --------------


func _step_landscape() -> void:
	await _set_hour(16.0)
	var lake: Node3D = game.find_child("Lake", true, false) as Node3D
	var lake_view: Vector3 = lake.global_position + Vector3(16, 0.1, -12)
	await _place(lake_view)
	var to_lake: Vector3 = lake.global_position - lake_view
	saci.camera_rig.yaw.global_rotation.y = atan2(-to_lake.x, -to_lake.z)
	saci.camera_rig._set_pitch(-20.0)
	await _shot("05b_lake")

	# Walk into the lake: the Saci climbs the bank (does not sink into it) and stops at
	# the water.
	var ground_y: float = saci.global_position.y
	var highest: float = ground_y
	for i: int in 480:
		saci.simulate(1.0 / 60.0, Vector2(0, -1), false, false)
		await get_tree().physics_frame
		highest = maxf(highest, saci.global_position.y)
	_check(saci.global_position.y - ground_y > 0.2,
		"Saci stands on the lake bank (%.2f m above the meadow, peak %.2f)"
		% [saci.global_position.y - ground_y, highest - ground_y])
	var outline: PackedVector2Array = PackedVector2Array()
	for point: Array in (JSON.parse_string(FileAccess.get_file_as_string(
			"res://assets/models/scenery/scenery.json")) as Dictionary)["lake"]["outline"]:
		var p: Vector3 = lake.global_transform * Vector3(point[0], 0.0, point[1])
		outline.append(Vector2(p.x, p.z))
	var feet: Vector2 = Vector2(saci.global_position.x, saci.global_position.z)
	_check(not Geometry2D.is_point_in_polygon(feet, outline), "the water stops the Saci")
	await _shot("05c_lake_bank")

	# Walk south through the thickening forest: the thicket and the wall stop the Saci.
	var south: CollisionShape3D = game.find_child("WorldBoundary", true, false).get_node(^"South")
	var wall_z: float = south.global_position.z - (south.shape as BoxShape3D).size.z / 2.0
	await _place(Vector3(4, 0.1, wall_z - 12.0))
	saci.camera_rig.yaw.global_rotation.y = PI
	for i: int in 600:
		saci.simulate(1.0 / 60.0, Vector2(0, -1), false, false)
		await get_tree().physics_frame
	print("  border: walked to z %.1f (wall at %.1f), %d fps" % [saci.global_position.z, wall_z,
		Engine.get_frames_per_second()])
	_check(saci.global_position.z < wall_z, "border: the Saci cannot pass the thicket")
	await _shot("05c_forest_border")
	saci.camera_rig._set_pitch(saci.camera_rig.third_person_pitch)

	# Across the meadow's long side, over the forest, to the mountains.
	var camera: Camera3D = Camera3D.new()
	game.add_child(camera)
	camera.global_position = Vector3(-50, 4.0, 8)
	camera.look_at(Vector3(200, 25, -40))
	camera.current = true
	await _shot("05d_mountains")
	camera.queue_free()
	saci.camera_rig.camera.current = true


func _step_window_peek() -> void:
	var tavern: Building = game.find_child("Tavern", true, false) as Building
	var window: Interactable = tavern.find_child("WindowArea_0", true, false) as Interactable
	# On the ground below the peek spot (the area node sits at the window's height).
	await _place(Vector3(window.global_position.x, 0.1, window.global_position.z))
	for i: int in 30:
		await get_tree().physics_frame
	_check(window.can_interact(saci), "tavern window: can peek")
	window.interact(saci)
	await _frames(20)
	_check(saci.camera_rig.peek_window == window and saci.is_first_person(), "tavern window: peeking in 1st person")
	var camera: Camera3D = get_viewport().get_camera_3d()
	var to_inside: Vector3 = _interior_point(tavern) - camera.global_position
	to_inside.y = 0.0
	var forward: Vector3 = -camera.global_basis.z
	print("  peek camera at %s looking %s; window at %s" % [camera.global_position, forward, window.global_position])
	_check(forward.dot(to_inside.normalized()) > 0.5, "tavern window: the camera looks into the tavern")
	_check(absf(camera.global_position.y - window.global_position.y) < 0.2, "tavern window: eye at window height")
	await _shot("06_tavern_window_peek")
	saci.camera_rig.end_peek()
	saci.camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, false)
	saci.camera_rig.yaw.rotation.y = 0.0  # default view: looking north


func _step_doors_near_and_far() -> void:
	await _set_hour(23.0)
	var zone: GuardHearingZone = game.get_node(^"Sound/GuardHearingZone")
	_check(zone.enabled, "guard post listening while Tiago is awake")
	var near: InteractiveDoor = game.find_child("Tavern", true, false).find_child("InteractiveDoor_0", true, false)
	var far: InteractiveDoor = game.find_child("LumberjackHouse", true, false).find_child("InteractiveDoor_0", true, false)
	await _place(near.global_position - near.global_basis.z * 1.2)
	near.open(false, -1.0)
	await _frames(30)
	_check(near.is_open(), "tavern door opens")
	_check(zone.alert_mode, "tavern door (near the guard post): guard alerted")
	await _shot("07_tavern_door_open")
	zone.advance(zone.alert_minutes + 1.0)
	_check(not zone.alert_mode, "guard alert times out")
	await _place(far.global_position - far.global_basis.z * 1.2)
	far.open(true, -1.0)
	await _frames(30)
	_check(far.is_open(), "lumberjack door opens")
	_check(not zone.alert_mode, "lumberjack door (far from the guard post): no alert")
	await _shot("08_lumberjack_door_open")


# --- §7.3 sabotage: sleep and theft ----------------------------------------------------


func _step_sabotage() -> void:
	var bento: Npc = _npc(&"bento")
	await _set_hour(21.5)
	_check(bento.sleep.asleep, "Bento asleep at 21:30 (depth %.2f)" % bento.sleep.sleep_depth)
	await _place(bento.global_position + Vector3(0.6, 0.1, 0.0))
	var woken: Array = []
	var record: Callable = func(npc_id: StringName, _cause: StringName) -> void: woken.append(npc_id)
	EventBus.npc_woke_up.connect(record)
	saci.whistle()
	EventBus.npc_woke_up.disconnect(record)
	_check(woken.has(&"bento"), "whistle next to Bento's bed wakes him (rest %.1f)" % bento.sleep.rest_quality)
	await _shot("09_bento_woken")

	await _set_hour(10.0)
	var bread: StealableItem = game.get_node(^"Items/Bread")
	await _place(bread.global_position + Vector3(0, 0.1, 0))
	bread.interact(saci)
	_check(saci.carry.is_carrying(), "bread picked up")
	var crate: StealableItem = game.get_node(^"Items/FruitCrate")
	_check(not crate.can_interact(saci), "second item refused while carrying")
	await _shot("10_carrying_bread")
	var zone: Node3D = game.get_node(^"CaveDropZone")
	await _place(zone.global_position + Vector3(0, 0.1, 0))
	await _frames(10)
	_check(WorldState.is_item_stolen(&"bread"), "bread stashed in the cave")
	print("  attention %.1f, alert level %d" % [
		(game.get_node(^"Systems/SecuritySystem") as SecuritySystem).attention, WorldState.security_alert_level])
	await _shot("11_cave_stash")

	# Stage 44: a stone by the fruit stand, picked up, aimed (cocked in the right hand), thrown,
	# and lying where it came to rest.
	var stones: StoneSpots = game.get_node(^"Stones")
	_check(stones.get_stones().size() >= 25, "stones lie around (%d)" % stones.get_stones().size())
	await _place(stones.spots[6] + Vector3(0.0, 0.1, 0.5))
	var thrower: StoneThrower = saci.stone_thrower
	_check(not thrower.begin_aim(), "no aiming with empty hands")
	var stone_target: Interactable = saci.get_interaction_target()
	_check(stone_target != null and saci.try_interact() and saci.carry.holds_throwable(), "stone picked up")
	await _frames(20)
	var thrown_stones: Array = []
	thrower.stone_thrown.connect(func(stone: ThrownStone) -> void: thrown_stones.append(stone))
	saci.input_enabled = true  # the controller reads the button every frame
	Input.action_press(&"throw_stone")
	await _frames(20)
	_check(thrower.aiming, "aims with the stone")
	await _shot("12_stone_aim")
	Input.action_release(&"throw_stone")
	await _frames(2)
	saci.input_enabled = false
	var thrown: ThrownStone = thrown_stones[0] if thrown_stones.size() == 1 else null
	_check(thrown != null and not saci.carry.is_carrying(), "stone thrown, hand empty")
	var before: int = stones.get_stones().size()
	for i: int in 300:
		await get_tree().physics_frame
		if not is_instance_valid(thrown):
			break
	_check(stones.get_stones().size() == before + 1, "the thrown stone lies where it stopped")


# --- helpers ---------------------------------------------------------------------------


func _check(condition: bool, label: String) -> void:
	print("%s %s" % ["PASS" if condition else "FAIL", label])
	if not condition:
		failed += 1


func _npcs() -> Array[Npc]:
	var result: Array[Npc] = []
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		result.append(node as Npc)
	return result


func _npc(id: StringName) -> Npc:
	for npc: Npc in _npcs():
		if npc.npc_id == id:
			return npc
	return null


func _marker(marker_name: String) -> Node3D:
	return game.find_child(marker_name, true, false) as Node3D


func _report_npcs(label: String) -> void:
	print("  NPCs at %s:" % label)
	for npc: Npc in _npcs():
		print("    %-8s %-11s %s%s" % [npc.npc_id, NPCBrain.State.keys()[npc.brain.state],
			npc.brain.target_marker, " (asleep)" if npc.sleep.asleep else ""])


## Skips to `hour` and drops walking NPCs at their destinations.
func _set_hour(hour: float) -> void:
	TimeManager.skip_to_hour(hour)
	for attempt: int in 60:
		var walking: Array[Npc] = _npcs().filter(func(npc: Npc) -> bool: return npc.moving)
		if walking.is_empty():
			break
		for npc: Npc in walking:
			npc.global_position = npc.floor_point(npc.agent.target_position)
		await get_tree().physics_frame


func _place(point: Vector3) -> void:
	saci.global_position = point
	saci.velocity = Vector3.ZERO
	for i: int in 8:
		await get_tree().physics_frame


func _interior_point(building: Building) -> Vector3:
	var shape: CollisionShape3D = building.get_interior_zone().get_node(^"CollisionShape3D")
	var point: Vector3 = shape.global_position
	return Vector3(point.x, 0.2, point.z)


func _hidden(building: Building) -> bool:
	return building.get_hideable_meshes().all(func(mesh: MeshInstance3D) -> bool:
		return mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await _frames(12)
	if DisplayServer.get_name() == "headless":
		print("  (headless: no screenshot %s)" % shot_name)
		return
	var path: String = out_dir.path_join(shot_name + ".png")
	var error: Error = get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("cannot save %s: %s" % [path, error_string(error)])
