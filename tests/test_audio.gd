## Stage 24: synthesized sounds, the forest/village ambient mix and the villagers' voices.
extends "res://tests/test_case.gd"

const LOOPS: Array[String] = ["forest_day_loop", "forest_night_loop"]
const ONE_SHOTS: Array[String] = [
	"bird_call_a", "bird_call_b", "bird_call_c", "cricket_call",
	"babble_0", "babble_1", "babble_2", "babble_3", "snore_0", "snore_1", "axe_chop",
	"saci_whistle_0", "saci_whistle_1", "saci_whistle_2",
	"door_creak_0", "door_creak_1", "door_close", "door_force",
	"campfire_light", "campfire_out",
]


func test_sounds_load() -> void:
	for name: String in LOOPS + ONE_SHOTS:
		var stream: AudioStreamWAV = load("res://assets/audio/%s.wav" % name) as AudioStreamWAV
		check(stream != null, "%s loads" % name)
		if stream == null:
			continue
		check(stream.get_length() > 0.2, "%s has sound" % name)
		if name in LOOPS:
			check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s loops" % name)
			check(stream.get_length() >= 15.0, "%s is a long bed" % name)
		else:
			check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s plays once" % name)
	var crackle: AudioStreamWAV = load("res://assets/audio/campfire_crackle.wav") as AudioStreamWAV
	check(crackle != null and crackle.loop_mode == AudioStreamWAV.LOOP_FORWARD, "campfire_crackle loops")
	check(AudioServer.get_bus_index(&"Ambient") >= 0, "Ambient bus")
	check(AudioServer.get_bus_index(&"Voices") >= 0, "Voices bus")
	check(AudioServer.get_bus_index(&"Effects") >= 0, "Effects bus")


func test_ambient_mix_follows_forest_depth_and_time() -> void:
	var ambient: AmbientAudio = AmbientAudio.new()
	check_eq(ambient.target_weights(0.0, 12.0, false).keys().size(), 2, "only the forest beds")
	var plaza: Dictionary = ambient.target_weights(-40.0, 12.0, false)
	check(is_equal_approx(plaza[&"forest_day"], ambient.village_share), "plaza: the far forest, quieter")
	var edge: Dictionary = ambient.target_weights(0.0, 12.0, false)
	check(edge[&"forest_day"] > plaza[&"forest_day"], "louder at the forest edge")
	var deep: Dictionary = ambient.target_weights(40.0, 12.0, false)
	check(is_equal_approx(deep[&"forest_day"], 1.0), "deep forest: birds")
	check(edge[&"forest_day"] < deep[&"forest_day"], "loudest deep in the forest")
	var night: Dictionary = ambient.target_weights(40.0, 23.0, false)
	check(is_equal_approx(night[&"forest_night"], 1.0) and is_zero_approx(night[&"forest_day"]), "night forest")
	var rain: Dictionary = ambient.target_weights(40.0, 12.0, true)
	check(rain[&"forest_day"] < deep[&"forest_day"], "rain hushes the birds")
	check(is_equal_approx(AmbientAudio.night_amount(18.5), 0.5), "dusk crossfade")
	check(is_equal_approx(AmbientAudio.night_amount(5.5), 0.5), "dawn crossfade")
	ambient.free()


func test_voice_modes() -> void:
	check_eq(NpcVoice.mode_for(false, true, false), NpcVoice.Mode.SNORE, "asleep: snores")
	check_eq(NpcVoice.mode_for(true, true, true), NpcVoice.Mode.SNORE, "dozing at the plaza: snores")
	check_eq(NpcVoice.mode_for(true, false, true), NpcVoice.Mode.CHAT, "socializing with company: chats")
	check_eq(NpcVoice.mode_for(false, false, true), NpcVoice.Mode.SILENT, "not socializing: quiet")
	check_eq(NpcVoice.mode_for(true, false, false), NpcVoice.Mode.SILENT, "socializing alone: quiet")
	check_eq(NpcVoice.mode_for(false, false, false, true), NpcVoice.Mode.GRUMBLE, "irritated: grumbles")


func test_villagers_chat_and_snore() -> void:
	await wait_frames(1)
	var root: Node3D = Node3D.new()
	_tree().root.add_child(root)
	var clara: Npc = _npc("clara")
	var bia: Npc = _npc("bia")
	root.add_child(clara)
	root.add_child(bia)
	check(clara.voice != null and clara.voice.bus == &"Voices", "villagers have a voice")
	clara.global_position = Vector3(0, 0, 0)
	bia.global_position = Vector3(2, 0, 0)
	# Routine decisions set by hand (checked before any frame lets the brains replan).
	clara.brain.started = true
	bia.brain.started = true
	clara.brain.state = NPCBrain.State.IDLE
	bia.brain.state = NPCBrain.State.IDLE
	clara.brain.decision = _decision(RoutineBlock.Action.IDLE)
	bia.brain.decision = _decision(RoutineBlock.Action.IDLE)
	check_eq(clara.voice.current_mode(), NpcVoice.Mode.SILENT, "idle side by side, not meeting: quiet")
	clara.brain.state = NPCBrain.State.WORK
	bia.brain.state = NPCBrain.State.WORK
	clara.brain.decision = _decision(RoutineBlock.Action.WORK)
	bia.brain.decision = _decision(RoutineBlock.Action.WORK)
	check_eq(clara.voice.current_mode(), NpcVoice.Mode.SILENT, "working side by side: quiet")
	clara.brain.state = NPCBrain.State.IDLE
	bia.brain.state = NPCBrain.State.IDLE
	clara.brain.decision = _decision(RoutineBlock.Action.SOCIALIZE)
	check_eq(clara.voice.current_mode(), NpcVoice.Mode.SILENT, "only one of them socializing: quiet")
	bia.brain.decision = _decision(RoutineBlock.Action.SOCIALIZE)
	check_eq(clara.voice.current_mode(), NpcVoice.Mode.CHAT, "two villagers meeting to talk chat")
	bia.global_position = Vector3(10, 0, 0)
	check_eq(clara.voice.current_mode(), NpcVoice.Mode.SILENT, "alone again")
	clara.sleep.asleep = true
	check_eq(clara.voice.current_mode(), NpcVoice.Mode.SNORE, "asleep: snores")
	clara.voice._wait = 0.0
	clara.voice._check = 0.0
	clara.voice._process(0.016)
	check(clara.voice.playing, "a snore plays")
	check(clara.voice.stream.resource_path.contains("snore"), "it is a snore")
	clara.sleep.asleep = false
	clara.voice.play_chop()
	check(clara.voice.effects.playing, "axe sound plays")
	root.free()


func test_game_scene_has_ambient_audio() -> void:
	var game: Node = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	check(game.get_node_or_null(^"Sound/AmbientAudio") is AmbientAudio, "Sound/AmbientAudio")
	game.free()


func _decision(action: RoutineBlock.Action) -> RoutineDecision:
	var decision: RoutineDecision = RoutineDecision.new()
	decision.action = action
	return decision


func _npc(profile_id: String) -> Npc:
	var npc: Npc = (load("res://src/npcs/npc.tscn") as PackedScene).instantiate()
	npc.profile = load("res://assets/data/npcs/%s.tres" % profile_id)
	return npc


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
