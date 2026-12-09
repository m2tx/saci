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
