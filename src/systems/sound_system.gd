## Sound propagation (GDD §4.1, §8.4 C). Autoload `SoundSystem`.
## Listens to EventBus.noise_emitted and notifies every node in the `sound_listeners`
## group with a NoiseEvent: perceived = intensity × (1 − distance / radius) − masking.
## Masking comes from active ContinuousNoiseEmitters covering the origin or the listener,
## and from rain (WeatherManager, GDD §6.11), whichever is stronger.
## Listeners implement `hear_noise(noise: NoiseEvent)` and are called for every noise
## (even with perceived = 0), so listeners with their own reach (GuardHearingZone) can
## decide for themselves.
extends Node

const LISTENER_GROUP: StringName = &"sound_listeners"
const EMITTER_GROUP: StringName = &"continuous_noise_emitters"

## Emitted after every noise was delivered (HUD noise ring, debug overlay).
signal noise_processed(origin: Vector3, radius: float, intensity: float, source_type: StringName)


func _ready() -> void:
	EventBus.noise_emitted.connect(propagate)
	EventBus.building_noise_emitted.connect(propagate)


## `building_id`: the building the noise came from (doors), empty outdoors.
func propagate(origin: Vector3, radius: float, intensity: float, source_type: StringName,
		building_id: StringName = &"") -> void:
	var emitters: Array[Node] = get_tree().get_nodes_in_group(EMITTER_GROUP)
	for listener: Node in get_tree().get_nodes_in_group(LISTENER_GROUP):
		var listener_3d: Node3D = listener as Node3D
		if listener_3d == null or not listener.has_method(&"hear_noise"):
			continue
		var noise: NoiseEvent = build_event(origin, radius, intensity, source_type,
			listener_3d.global_position, emitters, building_id)
		listener.call(&"hear_noise", noise)
	noise_processed.emit(origin, radius, intensity, source_type)


## Builds the NoiseEvent one listener at `listener_position` receives.
static func build_event(origin: Vector3, radius: float, intensity: float, source_type: StringName,
		listener_position: Vector3, emitters: Array[Node], building_id: StringName = &"") -> NoiseEvent:
	var noise: NoiseEvent = NoiseEvent.new(origin, radius, intensity, source_type)
	noise.building_id = building_id
	noise.distance = origin.distance_to(listener_position)
	noise.masking = masking_at(origin, listener_position, emitters)
	noise.perceived = clampf(attenuate(intensity, noise.distance, radius) - noise.masking, 0.0, 1.0)
	return noise


## Loudness left after `distance` with a linear falloff reaching 0 at `radius`.
static func attenuate(intensity: float, distance: float, radius: float) -> float:
	if radius <= 0.0 or distance >= radius:
		return 0.0
	return intensity * (1.0 - distance / radius)


## Strongest masking among the rain and active emitters whose radius covers the origin or
## the listener.
static func masking_at(origin: Vector3, listener_position: Vector3, emitters: Array[Node]) -> float:
	var best: float = WeatherManager.get_noise_masking()
	for node: Node in emitters:
		var emitter: ContinuousNoiseEmitter = node as ContinuousNoiseEmitter
		if emitter != null and emitter.active:
			best = maxf(best, maxf(emitter.masking_at(origin), emitter.masking_at(listener_position)))
	return best
