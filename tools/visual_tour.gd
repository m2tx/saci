## Windowed walkthrough of the GDD §7 test route on the real game scene: places the Saci,
## sets the clock, saves screenshots and prints a PASS/FAIL line per check.
## Usage: make tour  (godot --path . --resolution 1280x720 --script res://tools/visual_tour.gd -- --out=DIR)
## The driver lives in visual_tour_driver.gd, loaded by path: a --script main script is
## compiled before the autoloads are registered, so it must not name them.
extends SceneTree

const DRIVER: String = "res://tools/visual_tour_driver.gd"


func _initialize() -> void:
	var out_dir: String = "user://tour"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	var driver: Node = (load(DRIVER) as GDScript).new()
	driver.set(&"out_dir", out_dir)
	root.add_child.call_deferred(driver)
