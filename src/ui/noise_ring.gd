## HUD noise indicator (GDD §4.1): a ring around a dot (the Saci) that flashes with
## the radius of each noise the Saci makes and fades out. Footsteps make small faint
## rings, knocks and doors big bright ones; sneaking shrinks them.
class_name NoiseRing
extends Control

## Noise radius (m) drawn at the edge of the control.
@export var max_noise_radius: float = 16.0
@export var fade_seconds: float = 1.0
@export var ring_color: Color = Color(1.0, 0.85, 0.35)

## Radius (m) and loudness of the latest noise; `strength` fades from 1 to 0.
var noise_radius: float = 0.0
var noise_intensity: float = 0.0
var strength: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(96, 96)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_noise(radius: float, intensity: float) -> void:
	# A quiet step does not hide a louder ring that is still visible.
	if strength > 0.0 and radius * intensity < noise_radius * noise_intensity * strength:
		return
	noise_radius = radius
	noise_intensity = clampf(intensity, 0.0, 1.0)
	strength = 1.0
	queue_redraw()


## Ring radius in pixels for a noise radius in metres.
func ring_pixels(radius: float) -> float:
	var max_pixels: float = minf(size.x, size.y) * 0.5 - 2.0
	return clampf(radius / max_noise_radius, 0.0, 1.0) * max_pixels


func _process(delta: float) -> void:
	if strength <= 0.0:
		return
	strength = maxf(strength - delta / maxf(fade_seconds, 0.01), 0.0)
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	draw_arc(center, ring_pixels(max_noise_radius), 0.0, TAU, 48, Color(1, 1, 1, 0.15), 1.0)
	draw_circle(center, 4.0, Color(0.9, 0.2, 0.15))
	if strength <= 0.0:
		return
	var color: Color = ring_color
	color.a = strength * lerpf(0.35, 1.0, noise_intensity)
	draw_arc(center, ring_pixels(noise_radius), 0.0, TAU, 48, color, lerpf(1.5, 4.0, noise_intensity))
