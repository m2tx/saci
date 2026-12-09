## Lamp light that is on at dusk and night (GDD §2 pillar 2).
class_name NightLight
extends OmniLight3D

const TimeManagerScript: GDScript = preload("res://src/autoload/time_manager.gd")


func _ready() -> void:
	TimeManager.day_phase_changed.connect(update_for_phase)
	update_for_phase(TimeManager.phase)


func update_for_phase(phase: int) -> void:
	visible = phase == TimeManagerScript.DayPhase.DUSK or phase == TimeManagerScript.DayPhase.NIGHT
