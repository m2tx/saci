## One noise as delivered to a single listener by the SoundSystem (GDD §8.4 C).
class_name NoiseEvent
extends RefCounted

var origin: Vector3
## Radius the source was heard in (already reduced when sneaking).
var radius: float
## Loudness at the source, 0..1.
var intensity: float
var source_type: StringName
## Building the noise came from (its doors); empty for noises outdoors. Inside, only the
## people of that building hear it.
var building_id: StringName = &""
## Distance from the origin to this listener.
var distance: float
## Attenuation subtracted by active continuous emitters (anvil, tavern).
var masking: float
## What this listener perceives: intensity × linear falloff − masking, clamped to 0..1.
var perceived: float


func _init(p_origin: Vector3 = Vector3.ZERO, p_radius: float = 0.0, p_intensity: float = 0.0,
		p_source_type: StringName = &"") -> void:
	origin = p_origin
	radius = p_radius
	intensity = p_intensity
	source_type = p_source_type
