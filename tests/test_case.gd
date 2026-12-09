## Base class for headless tests. Test files extend this script by path and
## define methods named `test_*`. Each failed check is recorded, not thrown.
extends RefCounted

var failures: PackedStringArray = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [message, str(expected), str(actual)])


## Waits until the engine has processed `count` frames (for async servers such as navigation).
func wait_frames(count: int = 1) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for i: int in count:
		await tree.process_frame
