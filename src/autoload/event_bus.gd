## Global signal hub (GDD §8.4 A). Decouples sound, NPCs, items and world state.
## Only declares signals; emitters call `EventBus.<signal>.emit(...)`.
extends Node

## A sound was produced in the world (doors, footsteps, the whistle, anvil...).
@warning_ignore("unused_signal")
signal noise_emitted(origin: Vector3, radius: float, intensity: float, source_type: StringName)

## A sound made by part of a building (its doors): inside, only the people of that
## building hear it (GDD §4.1); `building_id` is the Building's id.
@warning_ignore("unused_signal")
signal building_noise_emitted(origin: Vector3, radius: float, intensity: float,
		source_type: StringName, building_id: StringName)

## The Saci picked an item up (it is now missing from its owner).
@warning_ignore("unused_signal")
signal item_stolen(item_id: StringName)

## The Saci dropped the carried item inside the cave.
@warning_ignore("unused_signal")
signal item_deposited(item_id: StringName)

## An NPC realised an item is missing.
@warning_ignore("unused_signal")
signal item_missing_noticed(item_id: StringName, npc_id: StringName)

@warning_ignore("unused_signal")
signal firewood_changed(stock: int, previous: int)

@warning_ignore("unused_signal")
signal forest_edge_changed(progress: float)

## The lumberjack's cutting reached the cave cover (GDD §4.2).
@warning_ignore("unused_signal")
signal cave_exposed()

@warning_ignore("unused_signal")
signal alert_level_changed(level: int, previous: int)

@warning_ignore("unused_signal")
signal npc_woke_up(npc_id: StringName, cause: StringName)

@warning_ignore("unused_signal")
signal player_spotted(npc_id: StringName, position: Vector3)

## The guard post heard a suspicious noise and entered alert mode (GDD §4.1).
@warning_ignore("unused_signal")
signal guard_alerted(origin: Vector3, source_type: StringName)

## A sleeper was evaluated at dawn (GDD §8.4 C); outcome is SleepComponent.DayOutcome.
@warning_ignore("unused_signal")
signal npc_rest_evaluated(npc_id: StringName, rest_quality: float, outcome: int)

## An NPC asked the smithy for a replacement of a missing item (Seu Bento → Mestre Otto).
@warning_ignore("unused_signal")
signal replacement_requested(item_id: StringName, npc_id: StringName)

## A missing item exists again (forged replacement); the game respawns it at its anchor.
@warning_ignore("unused_signal")
signal item_replaced(item_id: StringName)

## Someone took a hidden (dropped) item back to its owner: a guard (`by_npc_id`) who
## found it, or the owner itself (`by_npc_id == owner_id`). The game respawns it at its anchor.
@warning_ignore("unused_signal")
signal item_returned(item_id: StringName, by_npc_id: StringName, owner_id: StringName)

## The lumberjack finished a woodcutting block at the forest (Stage 7 applies the economy).
@warning_ignore("unused_signal")
signal wood_cut(npc_id: StringName, hours: float)

## An NPC reached the Saci while chasing it.
@warning_ignore("unused_signal")
signal player_caught(npc_id: StringName)

## An NPC's brain changed state (debug overlay, HUD).
@warning_ignore("unused_signal")
signal npc_state_changed(npc_id: StringName, state: int)

## The forest edge reached the warning threshold: the cave's cover is almost gone (GDD §4.2).
@warning_ignore("unused_signal")
signal cave_threatened(progress: float)

## The village's security attention changed (SecuritySystem, GDD §4.3).
@warning_ignore("unused_signal")
signal security_attention_changed(attention: float)

## The Capital Guards arrived in the village (alert level 2) / went back home.
@warning_ignore("unused_signal")
signal capital_guards_arrived(count: int)

@warning_ignore("unused_signal")
signal capital_guards_left()

## Bia told the village about a missing item (raises security attention).
@warning_ignore("unused_signal")
signal rumor_spread(item_id: StringName, npc_id: StringName)

## Dona Zulmira recognised a sign of the Saci; `sign` keys a flavour text (FOLK_SIGN_*).
@warning_ignore("unused_signal")
signal folk_sign_noticed(npc_id: StringName, sign: StringName)

## A Capital Guard went to search the forest for hidden items (max alert, GDD §4.3).
@warning_ignore("unused_signal")
signal forest_search_started(npc_id: StringName)
