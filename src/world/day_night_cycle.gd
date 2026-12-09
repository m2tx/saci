## Drives the sun/moon light and the sky from TimeManager (GDD §2 pillar 2).
class_name DayNightCycle
extends Node

const SUNRISE_HOUR: float = 6.0
const SUNSET_HOUR: float = 18.0
const SUN_AZIMUTH_DEGREES: float = -35.0
const SUN_ENERGY: float = 1.2
const MOON_ENERGY: float = 0.12
const SUN_COLOR: Color = Color(1.0, 0.95, 0.85)
const LOW_SUN_COLOR: Color = Color(1.0, 0.6, 0.35)
const MOON_COLOR: Color = Color(0.55, 0.65, 1.0)
const DAY_SKY_TOP: Color = Color(0.35, 0.55, 0.9)
const DAY_SKY_HORIZON: Color = Color(0.7, 0.8, 0.9)
const NIGHT_SKY_TOP: Color = Color(0.01, 0.02, 0.06)
const NIGHT_SKY_HORIZON: Color = Color(0.05, 0.07, 0.12)
const DAY_AMBIENT: float = 0.8
const NIGHT_AMBIENT: float = 0.15
const DAY_AMBIENT_COLOR: Color = Color(0.8, 0.76, 0.68)
const NIGHT_AMBIENT_COLOR: Color = Color(0.25, 0.3, 0.45)

@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment

## 0 at night, 1 at noon; exposed for tests and other systems.
var daylight: float = 0.0


func _process(_delta: float) -> void:
	apply_hour(TimeManager.get_hour_float())


func apply_hour(hour: float) -> void:
	var day_t: float = inverse_lerp(SUNRISE_HOUR, SUNSET_HOUR, hour)
	var is_day: bool = day_t > 0.0 and day_t < 1.0
	daylight = sin(day_t * PI) if is_day else 0.0
	var twilight: float = smoothstep(0.0, 0.25, daylight)
	if sun != null:
		if is_day:
			sun.rotation_degrees = Vector3(-day_t * 180.0, SUN_AZIMUTH_DEGREES, 0.0)
			sun.light_color = LOW_SUN_COLOR.lerp(SUN_COLOR, twilight)
			sun.light_energy = lerpf(MOON_ENERGY, SUN_ENERGY, twilight)
		else:
			sun.rotation_degrees = Vector3(-60.0, SUN_AZIMUTH_DEGREES + 180.0, 0.0)
			sun.light_color = MOON_COLOR
			sun.light_energy = MOON_ENERGY
	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.ambient_light_energy = lerpf(NIGHT_AMBIENT, DAY_AMBIENT, twilight)
		env.ambient_light_color = NIGHT_AMBIENT_COLOR.lerp(DAY_AMBIENT_COLOR, twilight)
		env.fog_light_color = NIGHT_SKY_HORIZON.lerp(DAY_SKY_HORIZON, twilight)
		var sky_material: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial if env.sky != null else null
		if sky_material != null:
			sky_material.sky_top_color = NIGHT_SKY_TOP.lerp(DAY_SKY_TOP, twilight)
			sky_material.sky_horizon_color = NIGHT_SKY_HORIZON.lerp(DAY_SKY_HORIZON, twilight)
			sky_material.ground_horizon_color = sky_material.sky_horizon_color
