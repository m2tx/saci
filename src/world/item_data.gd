## A stealable item (GDD §2 pillar 1, §4.3).
class_name ItemData
extends Resource

## How the item is held (Stage 43): hugged with both hands in front of the chest, by a handle
## in one hand (tools, baskets, the lantern) or in one palm. One-hand items go in the right hand.
enum Hold { TWO_HANDS, HANDLE, PALM }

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
## Taking it is a theft (GDD §4.3): the owner misses it, security escalates and it can be
## stashed in the cave. Stones (Stage 44) are not: nobody owns them and nobody looks for them.
@export var theft: bool = true
## The Saci can throw it (GDD §4.5): aiming needs one in hand.
@export var throwable: bool = false
@export var hold: Hold = Hold.PALM
## The point of the model the hand closes on (handle end, basket handle, jug loop); for
## two-handed items the point that rests on the hands (bottom centre). Model space.
@export var grip_point: Vector3 = Vector3.ZERO
## How the model turns in the hand (Euler degrees, Godot's YXZ order). Hand bone space: +Y runs
## along the hand to the fingers (down with the arm hanging), +Z forward, +X outward (right hand).
## For two-handed items: in the chest's carry anchor space (+Y up, -Z forward).
@export var grip_rotation_degrees: Vector3 = Vector3.ZERO

const DATA_PATH: String = "res://assets/data/items/%s.tres"


## The item's data resource, or null when there is none.
static func load_by_id(item_id: StringName) -> ItemData:
	var path: String = DATA_PATH % item_id
	return load(path) as ItemData if ResourceLoader.exists(path) else null
