## Tracks whether the player last used a gamepad or the keyboard and mouse, so the HUD
## can show the matching button labels (UiText.action_key_label).
extends Node

signal device_changed(using_gamepad: bool)

## A stick or trigger counts as "used" only past this deflection (drift and noise do not).
const AXIS_THRESHOLD: float = 0.5

var using_gamepad: bool = false


func _input(event: InputEvent) -> void:
	notice_event(event)


## Updates the current device from one input event (public so tests can feed events).
func notice_event(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		set_using_gamepad(true)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) >= AXIS_THRESHOLD:
			set_using_gamepad(true)
	elif event is InputEventKey or event is InputEventMouseButton:
		set_using_gamepad(false)
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() > 2.0:
			set_using_gamepad(false)


func set_using_gamepad(value: bool) -> void:
	if value == using_gamepad:
		return
	using_gamepad = value
	device_changed.emit(using_gamepad)
