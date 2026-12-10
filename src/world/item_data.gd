## A stealable item (GDD §2 pillar 1, §4.3).
class_name ItemData
extends Resource

@export var id: StringName
## Translation key of the name shown to the player (pt-BR in strings.csv).
@export var display_name_key: String
## Weight for the security escalation (GDD §4.3):
## 1 = trivial (fruit), 5 = important tool, 10 = community-critical.
@export_range(1, 10) var relevance: int = 1
@export var owner_npc_id: StringName
@export var model: PackedScene
## Mestre Otto can forge a new one when it goes missing. Not so for Joselino's rod: he
## searches the village for it until someone gives it back (GDD §4.3).
@export var replaceable: bool = true

const DATA_PATH: String = "res://assets/data/items/%s.tres"


## The item's data resource, or null when there is none.
static func load_by_id(item_id: StringName) -> ItemData:
	var path: String = DATA_PATH % item_id
	return load(path) as ItemData if ResourceLoader.exists(path) else null
