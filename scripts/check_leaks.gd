extends SceneTree
## Runtime memory-leak check for live scenes under active gameplay churn.
##
## The GUT orphan guard covers unit/fuzz allocations; this script exercises the
## actual scenes that only run in the game—including cycling menu soundtracks,
## firing pooled projectiles, dropping bombs/mines, and stepping enemy waves—
## then verifies that orphan nodes, ObjectDB instances, and resources return to
## baseline.  Godot's own shutdown leak warning is checked by the Makefile.
##
## Set KLAXXXON_LEAK_SELFTEST=1 to inject one deliberate orphan Node so the
## Makefile failure path can be verified without editing the checker.

const Movement = preload("res://scripts/core/grid_movement.gd")

const SCENES: Array[String] = [
	"res://scenes/main_menu.tscn",
	"res://scenes/settings.tscn",
	"res://scenes/spaceport.tscn",
	"res://scenes/main.tscn",
]
const WARMUP_FRAMES: int = 3
const CYCLES: int = 3
## AudioServer releases stopped playbacks on its real-time mix cadence; wait
## past one mix buffer plus settle frames so timing artifacts are not flakes.
const SETTLE_FRAMES: int = 12
const AUDIO_FLUSH_SECONDS: float = 0.08
## Strict zero-orphan gate and tightened ObjectDB / Resource growth budgets.
const MAX_ORPHAN_GROWTH: int = 0
const MAX_OBJECT_GROWTH: int = 12
const MAX_RESOURCE_GROWTH: int = 8

## Held only by the SceneTree script so the engine reports it at exit too.
var _selftest_leak: Node = null


func _initialize() -> void:
	call_deferred("_run")


func _counts() -> Array[int]:
	return [
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
	]


func _drive_scene(frames: int) -> void:
	for i in range(frames):
		await process_frame


func _exercise_scene(path: String, node: Node) -> void:
	if path.ends_with("main_menu.tscn") and node.has_method("cycle_soundtrack"):
		node.call("cycle_soundtrack", 1)
		await _drive_scene(2)
		node.call("cycle_soundtrack", -1)
	elif path.ends_with("main.tscn"):
		var live_session: Variant = node.get("session")
		if live_session is GameSession:
			var gs: GameSession = live_session
			gs.drop_bomb()
			gs.drop_mine()
			for step in range(12):
				gs.step_tick(Movement.Action.NONE, step % 3 == 0)
			await _drive_scene(3)


func _mount(path: String, frames: int, exercise: bool = false) -> Node:
	var node: Node = load(path).instantiate()
	root.add_child(node)
	await _drive_scene(frames)
	if exercise:
		await _exercise_scene(path, node)
	return node


func _unmount(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _settle() -> void:
	await create_timer(AUDIO_FLUSH_SECONDS).timeout
	await _drive_scene(SETTLE_FRAMES)


func _run() -> void:
	# Warm up resource imports and audio caches so first-use loads do not look like leaks.
	for path in SCENES:
		_unmount(await _mount(path, WARMUP_FRAMES, true))
	await _settle()

	var baseline: Array[int] = _counts()
	if OS.get_environment("KLAXXXON_LEAK_SELFTEST") == "1":
		_selftest_leak = Node.new()
		print("LEAK_SELFTEST=injected one orphan Node")
	for cycle in range(CYCLES):
		for path in SCENES:
			var node: Node = await _mount(path, WARMUP_FRAMES, true)
			_unmount(node)
		await _settle()
		var current: Array[int] = _counts()
		print("LEAK_CYCLE=%d orphans=%d objects=%d resources=%d" % [
			cycle + 1, current[0], current[1], current[2],
		])

	var final: Array[int] = _counts()
	var orphan_growth: int = final[0] - baseline[0]
	var object_growth: int = final[1] - baseline[1]
	var resource_growth: int = final[2] - baseline[2]
	print("LEAK_RESULT baseline_orphans=%d baseline_objects=%d baseline_resources=%d orphan_growth=%d object_growth=%d resource_growth=%d" % [
		baseline[0], baseline[1], baseline[2], orphan_growth, object_growth, resource_growth,
	])
	if orphan_growth > MAX_ORPHAN_GROWTH or object_growth > MAX_OBJECT_GROWTH \
			or resource_growth > MAX_RESOURCE_GROWTH:
		push_error("Memory leak detected: orphan_growth=%d object_growth=%d resource_growth=%d" % [
			orphan_growth, object_growth, resource_growth,
		])
		quit(1)
		return
	quit(0)
