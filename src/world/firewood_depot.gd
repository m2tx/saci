## The village's visible firewood stock (GDD §4.2, §6.3): the only place the player can
## read it. Puts one pile at each pile marker (under the woodpile shelter at the
## lumberjack's house) and shows the full / medium / low model that matches
## WorldState.firewood_stock (nothing when the stock is empty). Hidden piles are
## disabled, so their collision goes away too.
class_name FirewoodDepot
extends Node3D

## Visual state of the piles: WorldState.FirewoodLevel plus EMPTY.
enum PileState { LOW, MEDIUM, FULL, EMPTY }

const STATE_NODE_NAMES: Dictionary = {
	PileState.FULL: &"Full", PileState.MEDIUM: &"Medium", PileState.LOW: &"Low",
}

@export var pile_markers: Array[StringName] = [
	&"LumberjackWoodpile0", &"LumberjackWoodpile1", &"LumberjackWoodpile2",
]
@export var full_model: PackedScene = preload("res://assets/models/props/firewood_full.glb")
@export var medium_model: PackedScene = preload("res://assets/models/props/firewood_medium.glb")
@export var low_model: PackedScene = preload("res://assets/models/props/firewood_low.glb")

var pile_state: PileState = PileState.EMPTY
var piles: Array[Node3D] = []


func _ready() -> void:
	for marker_name: StringName in pile_markers:
		var marker: Node3D = MarkerLookup.find(self, marker_name)
		if marker == null:
			push_warning("FirewoodDepot: marker %s not found" % marker_name)
			continue
		var pile: Node3D = Node3D.new()
		pile.name = "Pile%d" % piles.size()
		add_child(pile)
		pile.global_transform = marker.global_transform
		for state: PileState in STATE_NODE_NAMES:
			var model: Node3D = _model_for(state).instantiate()
			model.name = STATE_NODE_NAMES[state]
			pile.add_child(model)
		piles.append(pile)
	EventBus.firewood_changed.connect(_on_firewood_changed)
	apply_stock(WorldState.firewood_stock)


static func state_for_stock(stock: int) -> PileState:
	if stock <= 0:
		return PileState.EMPTY
	if stock >= WorldState.FIREWOOD_FULL_THRESHOLD:
		return PileState.FULL
	if stock >= WorldState.FIREWOOD_CUT_THRESHOLD:
		return PileState.MEDIUM
	return PileState.LOW


func apply_stock(stock: int) -> void:
	pile_state = state_for_stock(stock)
	for pile: Node3D in piles:
		for state: PileState in STATE_NODE_NAMES:
			var model: Node3D = pile.get_node(NodePath(STATE_NODE_NAMES[state])) as Node3D
			var shown: bool = state == pile_state
			model.visible = shown
			model.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED


func _model_for(state: PileState) -> PackedScene:
	match state:
		PileState.FULL:
			return full_model
		PileState.MEDIUM:
			return medium_model
		_:
			return low_model


func _on_firewood_changed(stock: int, _previous: int) -> void:
	apply_stock(stock)
