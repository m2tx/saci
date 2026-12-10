## Drives the sun, the moon and the sky shader from TimeManager (GDD §2 pillar 2).
## The sun crosses the sky east → west by day (leaning north: southern hemisphere); the
## moon crosses it by night and goes through its phases over MOON_CYCLE_DAYS game days.
class_name DayNightCycle
extends Node

const SUNRISE_HOUR: float = 6.0
const SUNSET_HOUR: float = 18.0
const SUN_PEAK_DEGREES: float = 70.0
const MOON_PEAK_DEGREES: float = 60.0
const SUN_ENERGY: float = 1.2
const MOON_ENERGY_MIN: float = 0.04
const MOON_ENERGY_MAX: float = 0.15
## Game days for a full lunar cycle (short, so players see the phases change).
const MOON_CYCLE_DAYS: float = 8.0
## Phase on day 1 at noon (0 new, 0.5 full): waxing gibbous, full on the second night.
const MOON_PHASE_OFFSET: float = 0.375
const SUN_COLOR: Color = Color(1.0, 0.95, 0.85)
const LOW_SUN_COLOR: Color = Color(1.0, 0.6, 0.35)
const MOON_COLOR: Color = Color(0.55, 0.65, 1.0)
const DAY_SKY_HORIZON: Color = Color(0.72, 0.82, 0.92)
const NIGHT_SKY_HORIZON: Color = Color(0.04, 0.06, 0.11)
const DAY_AMBIENT: float = 0.8
const NIGHT_AMBIENT: float = 0.12
## Extra night ambient under a full moon.
const MOONLIT_AMBIENT: float = 0.08
const DAY_AMBIENT_COLOR: Color = Color(0.8, 0.76, 0.68)
const NIGHT_AMBIENT_COLOR: Color = Color(0.25, 0.3, 0.45)
## Rain (Stage 19, WeatherManager): overcast light, thicker fog, full cloud cover.
const RAIN_SUN_FACTOR: float = 0.3
const RAIN_AMBIENT_FACTOR: float = 0.75
const RAIN_AMBIENT_COLOR: Color = Color(0.55, 0.58, 0.62)
const RAIN_FOG_DENSITY: float = 0.025
const RAIN_CLOUD_COVERAGE: float = 1.0
## Real seconds for the sky to cloud over (or clear) when the rain starts (or stops).
const RAIN_FADE_SECONDS: float = 6.0

@export var sun: DirectionalLight3D
@export var moon: DirectionalLight3D
@export var world_environment: WorldEnvironment

## 0 at night, 1 at noon; exposed for tests and other systems.
var daylight: float = 0.0
## 0 = new moon, 0.5 = full moon.
var moon_phase: float = 0.0
## Lit fraction of the moon disc (0 new, 1 full).
var moon_illumination: float = 0.0
## 0 clear, 1 raining; eases towards WeatherManager's weather.
var rain_amount: float = 0.0
var _clear_fog_density: float = -1.0
var _clear_cloud_coverage: float = -1.0


func _process(delta: float) -> void:
	var target: float = 1.0 if WeatherManager.is_raining() else 0.0
	rain_amount = move_toward(rain_amount, target, delta / RAIN_FADE_SECONDS)
	apply_hour(TimeManager.get_hour_float())


## Unit vector pointing to the sun; below the horizon (y < 0) at night.
static func sun_direction_for_hour(hour: float) -> Vector3:
	var angle: float = (hour - SUNRISE_HOUR) / (SUNSET_HOUR - SUNRISE_HOUR) * PI
	return _arc_direction(angle, SUN_PEAK_DEGREES)


## Unit vector pointing to the moon: rises in the east at sunset, sets in the west at dawn.
static func moon_direction_for_hour(hour: float) -> Vector3:
	var angle: float = fposmod(hour - SUNSET_HOUR, 24.0) / (24.0 - SUNSET_HOUR + SUNRISE_HOUR) * PI
	return _arc_direction(angle, MOON_PEAK_DEGREES)


## Moon phase (0 new, 0.5 full), continuous in time so it never jumps during a night.
static func moon_phase_at(day: int, hour: float) -> float:
	var days: float = float(day - 1) + (hour - 12.0) / 24.0
	return fposmod(days / MOON_CYCLE_DAYS + MOON_PHASE_OFFSET, 1.0)


static func illumination_for_phase(phase: float) -> float:
	return 0.5 - 0.5 * cos(phase * TAU)


## East (+X) at angle 0, overhead-north at PI/2, west (-X) at PI; below the horizon after.
static func _arc_direction(angle: float, peak_degrees: float) -> Vector3:
	var peak: float = deg_to_rad(peak_degrees)
	return Vector3(cos(angle), sin(angle) * sin(peak), -sin(angle) * cos(peak))


func apply_hour(hour: float, day: int = -1) -> void:
	if day < 0:
		day = TimeManager.get_day()
	var day_t: float = inverse_lerp(SUNRISE_HOUR, SUNSET_HOUR, hour)
	var is_day: bool = day_t > 0.0 and day_t < 1.0
	daylight = sin(day_t * PI) if is_day else 0.0
	var twilight: float = smoothstep(0.0, 0.25, daylight)
	moon_phase = moon_phase_at(day, hour)
	moon_illumination = illumination_for_phase(moon_phase)

	var sun_dir: Vector3 = sun_direction_for_hour(hour)
	var moon_dir: Vector3 = moon_direction_for_hour(hour)
	var sun_up: float = smoothstep(-0.02, 0.15, sun_dir.y)
	var moon_up: float = smoothstep(-0.02, 0.15, moon_dir.y) * (1.0 - sun_up)
	if sun != null:
		_aim(sun, sun_dir)
		sun.light_color = LOW_SUN_COLOR.lerp(SUN_COLOR, twilight)
		sun.light_energy = SUN_ENERGY * sun_up * lerpf(1.0, RAIN_SUN_FACTOR, rain_amount)
		sun.visible = sun_up > 0.0
	if moon != null:
		_aim(moon, moon_dir)
		moon.light_color = MOON_COLOR
		moon.light_energy = lerpf(MOON_ENERGY_MIN, MOON_ENERGY_MAX, moon_illumination) * moon_up \
			* lerpf(1.0, RAIN_SUN_FACTOR, rain_amount)
		moon.visible = moon_up > 0.0
		# Only one directional shadow at a time.
		moon.shadow_enabled = sun_up <= 0.0

	if world_environment == null or world_environment.environment == null:
		return
	var env: Environment = world_environment.environment
	var night_ambient: float = NIGHT_AMBIENT + MOONLIT_AMBIENT * moon_illumination
	env.ambient_light_energy = lerpf(night_ambient, DAY_AMBIENT, twilight) \
		* lerpf(1.0, RAIN_AMBIENT_FACTOR, rain_amount)
	var ambient_color: Color = NIGHT_AMBIENT_COLOR.lerp(DAY_AMBIENT_COLOR, twilight)
	env.ambient_light_color = ambient_color.lerp(RAIN_AMBIENT_COLOR * ambient_color.get_luminance() * 1.6, rain_amount)
	env.fog_light_color = NIGHT_SKY_HORIZON.lerp(DAY_SKY_HORIZON, twilight).lerp(
		NIGHT_SKY_HORIZON.lerp(RAIN_AMBIENT_COLOR, twilight), rain_amount)
	if _clear_fog_density < 0.0:
		_clear_fog_density = env.fog_density
	env.fog_density = lerpf(_clear_fog_density, RAIN_FOG_DENSITY, rain_amount)
	var sky_material: ShaderMaterial = env.sky.sky_material as ShaderMaterial if env.sky != null else null
	if sky_material != null:
		sky_material.set_shader_parameter(&"sun_direction", sun_dir)
		sky_material.set_shader_parameter(&"moon_direction", moon_dir)
		sky_material.set_shader_parameter(&"daylight", daylight)
		sky_material.set_shader_parameter(&"twilight", twilight)
		sky_material.set_shader_parameter(&"moon_phase", moon_phase)
		sky_material.set_shader_parameter(&"star_rotation", hour / 24.0 * TAU)
		if _clear_cloud_coverage < 0.0:
			var coverage: Variant = sky_material.get_shader_parameter(&"cloud_coverage")
			_clear_cloud_coverage = coverage if coverage != null else 0.45
		sky_material.set_shader_parameter(&"rain", rain_amount)
		sky_material.set_shader_parameter(&"cloud_coverage",
			lerpf(_clear_cloud_coverage, RAIN_CLOUD_COVERAGE, rain_amount))


## Points a directional light so that it shines from `direction` (towards the body).
func _aim(light: DirectionalLight3D, direction: Vector3) -> void:
	var up: Vector3 = Vector3.UP if absf(direction.y) < 0.99 else Vector3.BACK
	light.basis = Basis.looking_at(-direction, up)
