extends SceneTree
## Headless fixed-tick stability profiler.
## Run with `make profile`.  It drives a dense seeded wave through GameSession,
## absorbs a 250 ms frame stall, and reports deterministic timing statistics.
## Pure gameplay state is unaffected: the same input script always yields the
## same final hash regardless of how the ticks were grouped into frames.

const Session = preload("res://scripts/core/game_session.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")

const TOTAL_TICKS: int = 900
const STALL_TICKS: int = 15  # 250 ms at 60 Hz
const MAX_TOTAL_SECONDS: float = 20.0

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


func _init() -> void:
	var session: GameSession = Session.new(null, Rng.new(424242))
	session.begin_run()
	session.load_level("level_01")
	session.configure_movement_assist(1.0, 0)
	session.spawn_wave(WAVE_CONFIG, 0)

	var started: int = Time.get_ticks_usec()
	var worst_batch_usec: int = 0
	var tick: int = 0
	while tick < TOTAL_TICKS:
		var batch: int = STALL_TICKS if tick == TOTAL_TICKS / 2 else 1
		var batch_start: int = Time.get_ticks_usec()
		for i in range(batch):
			session.step_tick(ACTIONS[(tick + i) % ACTIONS.size()], (tick + i) % 4 == 0)
		var batch_time: int = Time.get_ticks_usec() - batch_start
		worst_batch_usec = maxi(worst_batch_usec, batch_time)
		if tick == TOTAL_TICKS / 2 and batch != STALL_TICKS:
			push_error("Stall batch was split; fixed-tick loop is unstable")
			quit(1)
			return
		tick += batch
	var total_usec: int = Time.get_ticks_usec() - started
	var seconds: float = float(total_usec) / 1000000.0

	print("fixed-tick profile: ticks=%d elapsed=%.3fs us/tick=%.1f worst_batch_us=%d hash=%d" % [
		tick, seconds, float(total_usec) / float(TOTAL_TICKS),
		worst_batch_usec, session.hash_state(),
	])
	if seconds > MAX_TOTAL_SECONDS:
		push_error("Fixed-tick profile exceeded %.1fs" % MAX_TOTAL_SECONDS)
		quit(1)
		return
	quit(0)
