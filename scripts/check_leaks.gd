extends SceneTree
## Runtime memory-leak check for live scenes.
##
## The GUT orphan guard covers unit/fuzz allocations; this script exercises the
## actual scenes that only run in the game.  It warms up every scene once, then
## instantiates / drives / frees each scene several times and verifies that
## orphan nodes and ObjectDB instances return to their baseline.  Godot's own
## shutdown leak warning is checked by the Makefile wrapper.
##
## Set KLAXXXON_LEAK_SELFTEST=1 to inject one deliberate orphan Node so the
## Makefile failure path can be verified without editing the checker.

const SCENES: Array[String] = [
	"res://scenes/main_menu.tscn",
	"res://scenes/settings.tscn",
	"res://scenes/spaceport.tscn",
	"res://scenes/main.tscn",
]
const WARMUP_FRAMES: int = 3
const CYCLES: int = 3
## AudioServer releases stopped playbacks on its own mix cadence; give it
## enough frames after teardown so a timing artifact is not reported as a leak.
const SETTLE_FRAMES: int = 12
## Small engine caches can settle between cycles; anything larger is a leak.
const MAX_ORPHAN_GROWTH: int = 0
const MAX_OBJECT_GROWTH: int = 128

## Held only by the SceneTree script so the engine reports it at exit too.
var _selftest_leak: Node = null


func _initialize() -> void:
	call_deferred("_run")


func _counts() -> Array[int]:
	return [
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
	]


func _drive_scene(frames: int) -> void:
	for i in range(frames):
		await process_frame


func _mount(path: String, frames: int) -> Node:
	var node: Node = load(path).instantiate()
	root.add_child(node)
	await _drive_scene(frames)
	return node


func _unmount(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _run() -> void:
	# Warm up resource imports so first-use caches are not mistaken for leaks.
	for path in SCENES:
		_unmount(await _mount(path, WARMUP_FRAMES))
	await _drive_scene(SETTLE_FRAMES)

	var baseline: Array[int] = _counts()
	if OS.get_environment("KLAXXXON_LEAK_SELFTEST") == "1":
		_selftest_leak = Node.new()
		print("LEAK_SELFTEST=injected one orphan Node")
	for cycle in range(CYCLES):
		for path in SCENES:
			var node: Node = await _mount(path, WARMUP_FRAMES)
			_unmount(node)
		await _drive_scene(SETTLE_FRAMES)
		var current: Array[int] = _counts()
		print("LEAK_CYCLE=%d orphans=%d objects=%d" % [
			cycle + 1, current[0], current[1],
		])

	var final: Array[int] = _counts()
	var orphan_growth: int = final[0] - baseline[0]
	var object_growth: int = final[1] - baseline[1]
	print("LEAK_RESULT baseline_orphans=%d baseline_objects=%d orphan_growth=%d object_growth=%d" % [
		baseline[0], baseline[1], orphan_growth, object_growth,
	])
	if orphan_growth > MAX_ORPHAN_GROWTH or object_growth > MAX_OBJECT_GROWTH:
		push_error("Memory leak detected: orphan_growth=%d object_growth=%d" % [
			orphan_growth, object_growth,
		])
		quit(1)
		return
	quit(0)
