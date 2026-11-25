extends SceneTree
## Fixed-tick determinism and rendered frame-time stability profiler.
## Run with `make profile`.
##
## Stage 1 drives a dense seeded wave through GameSession, absorbs a 250 ms
## frame stall, and reports deterministic timing and ReplayHash.
## Stage 2 mounts the real `scenes/main.tscn` with dense enemies and missile
## silos, drives live `_process` + view rendering frames, and gates P95 frame
## duration under the 16.67 ms (60 FPS) frame budget.

const Session = preload("res://scripts/core/game_session.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")

const TOTAL_TICKS: int = 900
const STALL_AT_TICK: int = TOTAL_TICKS >> 1
const STALL_TICKS: int = 15  # 250 ms at 60 Hz
const MAX_TOTAL_SECONDS: float = 20.0
const RENDER_WARMUP_FRAMES: int = 8
const RENDER_SAMPLE_FRAMES: int = 90
const MAX_P95_FRAME_MS: float = 16.67
const AUDIO_FLUSH_SECONDS: float = 0.08

const ACTIONS: Array[int] = [
	Movement.Action.NONE, Movement.Action.RIGHT, Movement.Action.NONE,
	Movement.Action.ASCEND, Movement.Action.NONE, Movement.Action.LEFT,
	Movement.Action.DESCEND, Movement.Action.FORWARD,
]

const WAVE_CONFIG: Dictionary = {
	"count": 180,
	"interval": 0.25,
	"types": ["scout", "gunner", "escort", "boss"],
	"lanes": [3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
	"altitudes": [0, 1, 2],
	"depth": 5,
	"speed": 3.0,
	"total_waves": 3,
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _profile_fixed_tick():
		quit(1)
		return
	var rendered_ok: bool = await _profile_rendered_frames()
	quit(0 if rendered_ok else 1)


func _profile_fixed_tick() -> bool:
	var session: GameSession = Session.new(null, Rng.new(424242))
	session.begin_run()
	session.load_level("level_01")
	session.configure_movement_assist(1.0, 0)
	session.spawn_wave(WAVE_CONFIG, 0)

	var started: int = Time.get_ticks_usec()
	var worst_batch_usec: int = 0
	var tick: int = 0
	while tick < TOTAL_TICKS:
		var batch: int = STALL_TICKS if tick == STALL_AT_TICK else 1
		var batch_start: int = Time.get_ticks_usec()
		for i in range(batch):
			session.step_tick(ACTIONS[(tick + i) % ACTIONS.size()], (tick + i) % 4 == 0)
		var batch_time: int = Time.get_ticks_usec() - batch_start
		worst_batch_usec = maxi(worst_batch_usec, batch_time)
		if tick == STALL_AT_TICK and batch != STALL_TICKS:
			push_error("Stall batch was split; fixed-tick loop is unstable")
			return false
		tick += batch
	var total_usec: int = Time.get_ticks_usec() - started
	var seconds: float = float(total_usec) / 1000000.0

	print("fixed-tick profile: ticks=%d elapsed=%.3fs us/tick=%.1f worst_batch_us=%d hash=%d" % [
		tick, seconds, float(total_usec) / float(TOTAL_TICKS),
		worst_batch_usec, session.hash_state(),
	])
	if seconds > MAX_TOTAL_SECONDS:
		push_error("Fixed-tick profile exceeded %.1fs" % MAX_TOTAL_SECONDS)
		return false
	return true


func _profile_rendered_frames() -> bool:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var live_session: GameSession = scene.get("session")
	if live_session != null:
		live_session.spawn_wave(WAVE_CONFIG, 0)

	for _w in range(RENDER_WARMUP_FRAMES):
		await process_frame

	var samples_usec: Array[int] = []
	for i in range(RENDER_SAMPLE_FRAMES):
		var frame_start: int = Time.get_ticks_usec()
		if live_session != null:
			live_session.step_tick(ACTIONS[i % ACTIONS.size()], i % 4 == 0)
		scene.call("_process", 1.0 / 60.0)
		samples_usec.append(Time.get_ticks_usec() - frame_start)
		await process_frame

	if scene.get_parent() != null:
		scene.get_parent().remove_child(scene)
	scene.free()
	await create_timer(AUDIO_FLUSH_SECONDS).timeout
	for _s in range(6):
		await process_frame

	samples_usec.sort()
	var p95_index: int = mini(int(float(samples_usec.size()) * 0.95), samples_usec.size() - 1)
	var p95_ms: float = float(samples_usec[p95_index]) / 1000.0
	var max_ms: float = float(samples_usec[samples_usec.size() - 1]) / 1000.0
	var median_ms: float = float(samples_usec[samples_usec.size() >> 1]) / 1000.0
	print("rendered-frame profile: frames=%d median_ms=%.3f p95_ms=%.3f max_ms=%.3f budget_ms=%.2f" % [
		samples_usec.size(), median_ms, p95_ms, max_ms, MAX_P95_FRAME_MS,
	])
	if p95_ms > MAX_P95_FRAME_MS:
		push_error("Rendered frame P95 %.3fms exceeded %.2fms budget" % [p95_ms, MAX_P95_FRAME_MS])
		return false
	return true
