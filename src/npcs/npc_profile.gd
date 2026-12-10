## Static data of one villager (GDD §5): identity, home, routine and sleep profile.
class_name NpcProfile
extends Resource

@export var id: StringName
## Translation keys (pt-BR in strings.csv).
@export var display_name_key: String
@export var role_key: String
## Building model name from assets/models/buildings/buildings.json.
@export var home_building: StringName
@export var routine: RoutineResource
## Optional second agenda for some days (Joselino fishes at night and sleeps by day): each
## game day uses it with `night_routine_chance` (NPCBrain.uses_night_routine).
@export var night_routine: RoutineResource
@export_range(0.0, 1.0, 0.05) var night_routine_chance: float = 0.0
## Game hours asleep until sleep_depth reaches 1.0 (GDD §8.4 C formula).
@export_range(0.25, 24.0, 0.25) var time_to_deep_sleep_hours: float = 3.0
## Base multiplier of sleep depth; Stage 5/6 raise it after tiring days.
@export_range(0.1, 3.0, 0.05) var tiredness_factor: float = 1.0
## At night, how far (m) into the forest this NPC follows the Saci or a noise before
## turning back to the edge (GDD §4 "fuga pela mata"): 0 for villagers, a few metres for guards.
@export_range(0.0, 50.0, 0.5) var night_forest_reach: float = 0.0
## Real seconds this NPC can run on a full stamina bar before it has to walk (GDD §4.4).
@export_range(0.5, 60.0, 0.5) var stamina_seconds: float = 5.0
## Guards search the area at random after losing the Saci; villagers soon give up.
@export var is_guard: bool = false
## Look (Stage 14, NpcAppearance). `color` is the shirt: each villager's own colour.
@export var color: Color = Color.WHITE
## Base model: &"male", &"male_stout", &"female" or &"female_stout" (NpcAppearance.BODY_SCENES).
@export var body: StringName = &"male"
@export var skin_color: Color = Color(0.78, 0.56, 0.4)
@export var hair_color: Color = Color(0.15, 0.1, 0.06)
@export var pants_color: Color = Color(0.3, 0.25, 0.2)
@export var shoes_color: Color = Color(0.2, 0.13, 0.08)
## Belt, hats, scarves and vests.
@export var accent_color: Color = Color(0.35, 0.22, 0.12)
## Accessory meshes shown on the body (`acc_*` names from characters.json).
@export var accessories: PackedStringArray = []


## Every agenda this NPC can follow.
func get_routines() -> Array[RoutineResource]:
	var result: Array[RoutineResource] = []
	for candidate: RoutineResource in [routine, night_routine]:
		if candidate != null:
			result.append(candidate)
	return result
