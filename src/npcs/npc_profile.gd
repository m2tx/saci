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
## Game hours asleep until sleep_depth reaches 1.0 (GDD §8.4 C formula).
@export_range(0.25, 24.0, 0.25) var time_to_deep_sleep_hours: float = 3.0
## Base multiplier of sleep depth; Stage 5/6 raise it after tiring days.
@export_range(0.1, 3.0, 0.05) var tiredness_factor: float = 1.0
## Whitebox body colour.
@export var color: Color = Color.WHITE
