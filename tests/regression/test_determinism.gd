extends GutTest
## Cross-run regression: identical seeds must produce identical replay results.

const Wave = preload("res://scripts/core/wave_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const Hash = preload("res://scripts/core/replay_hash.gd")
const Director = preload("res://scripts/core/enemy_director.gd")
const Session = preload("res://scripts/core/game_session.gd")
const Grid = preload("res://scripts/core/level_grid.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")

const SESSION_STEPS: int = 240
const SESSION_ACTIONS: Array[int] = [
	Movement.Action.NONE, Movement.Action.RIGHT, Movement.Action.NONE,
	Movement.Action.LEFT, Movement.Action.ASCEND, Movement.Action.NONE,
	Movement.Action.DESCEND, Movement.Action.BACKWARD, Movement.Action.NONE,
	Movement.Action.RIGHT,
]
const STEPS: int = 120
const WAVE_CONFIG: Dictionary = {
	"count": 60,
	"interval": 0.5,
	"types": ["scout", "gunner", "escort"],
	"lanes": [0, 1, 2, 3, 4],
	"altitudes": [0, 1, 2, 3],
	"speed": 4.0,
}


func _replay(seed_value: int) -> Dictionary:
	var rng: SeededRng = Rng.new(seed_value)
	var waves: WaveDirector = Wave.new(rng)
	var director: EnemyDirector = Director.new()
	waves.start_wave(WAVE_CONFIG, 0)
	var spawns: Array[String] = []
	var state_hash: int = Hash.hash_state({"seed": seed_value})

	for step in range(STEPS):
		var descriptors: Array = waves.update(0.25)
		for raw in descriptors:
			var descriptor: Dictionary = raw
			director.spawn(descriptor)
			spawns.append("%d:%s:%d:%d:%d" % [
				step,
				str(descriptor["type"]),
				int(descriptor["lane"]),
				int(descriptor["altitude"]),
				int(descriptor["wave"]),
			])

		var events: Array[Dictionary] = director.update(0.25)
		var event_trace: Array[String] = []
		for event in events:
			event_trace.append(str(event["cell"]))
			event_trace.append(str(event["type"]))

		state_hash = Hash.hash_state({
			"alive": director.alive_count(),
			"elapsed": waves.elapsed,
			"event_trace": event_trace,
			"hash": state_hash,
			"seed": seed_value,
			"snapshot": director.snapshot(),
			"spawned": waves.spawned,
			"spawns": spawns,
			"step": step,
			"wave_index": waves.wave_index,
		})

	return {
		"alive": director.alive_count(),
		"hash": state_hash,
		"snapshot": director.snapshot(),
		"spawns": spawns,
	}


func _replay_session(seed_value: int) -> Dictionary:
	var session: GameSession = Session.new(null, Rng.new(seed_value))
	session.begin_run()
	session.load_level("level_01")
	session.spawn_wave({
		"count": 8, "interval": 0.5, "types": ["scout", "gunner", "escort"],
		"lanes": [3, 4, 5, 6, 7, 8], "altitudes": [0, 1, 2],
		"depth": 5, "speed": 3.0, "total_waves": 1,
	}, 0)
	var state_hash: int = Hash.hash_state({"seed": seed_value})
	for step in range(SESSION_STEPS):
		var action: int = SESSION_ACTIONS[step % SESSION_ACTIONS.size()]
		session.step_tick(action, step % 7 == 0)
		state_hash = Hash.hash_state({
			"hash": state_hash,
			"snapshot": session.snapshot(),
			"step": step,
		})
	return {
		"hash": state_hash,
		"snapshot": session.snapshot(),
	}


func _hash_trace(seed_value: int) -> Array[int]:
	## Replay a fixed seed + input script, sampling GameSession.hash_state() at
	## each checkpoint.  This is the whole-run determinism fingerprint.
	var session: GameSession = Session.new(null, Rng.new(seed_value))
	session.begin_run()
	session.load_level("level_01")
	session.configure_movement_assist(1.0, 0)
	session.spawn_wave({
		"count": 12, "interval": 0.4, "types": ["scout", "gunner", "escort"],
		"lanes": [3, 4, 5, 6, 7, 8, 9], "altitudes": [0, 1, 2],
		"depth": 5, "speed": 3.0, "total_waves": 2,
	}, 0)
	var hashes: Array[int] = []
	for step in range(SESSION_STEPS + 40):
		var action: int = SESSION_ACTIONS[step % SESSION_ACTIONS.size()]
		session.step_tick(action, step % 5 == 0)
		if step % 20 == 0:
			hashes.append(session.hash_state())
	hashes.append(session.hash_state())
	return hashes


func test_session_hash_state_trace_is_deterministic() -> void:
	var first: Array[int] = _hash_trace(2468)
	var second: Array[int] = _hash_trace(2468)
	assert_eq(first.size(), second.size())
	assert_true(first.size() > 2)
	for i in range(first.size()):
		assert_eq(first[i], second[i], "hash checkpoint %d differs" % i)
	var changed: Array[int] = _hash_trace(8642)
	assert_ne(first[first.size() - 1], changed[changed.size() - 1])


func test_same_seed_session_replay_is_identical() -> void:
	var first: Dictionary = _replay_session(1337)
	var second: Dictionary = _replay_session(1337)
	assert_eq(int(first["hash"]), int(second["hash"]))
	assert_eq(first["snapshot"], second["snapshot"])
	assert_true(int(first["hash"]) != 0)


func test_different_seed_session_replay_differs() -> void:
	var first: Dictionary = _replay_session(1337)
	var second: Dictionary = _replay_session(7331)
	assert_ne(int(first["hash"]), int(second["hash"]))


func test_same_seed_replay_is_identical() -> void:
	var first: Dictionary = _replay(1337)
	var second: Dictionary = _replay(1337)
	assert_eq(int(first["hash"]), int(second["hash"]))
	assert_eq(first["spawns"], second["spawns"])
	assert_eq(first["snapshot"], second["snapshot"])
	assert_eq(int(first["alive"]), int(second["alive"]))
	assert_true(first["spawns"].size() > 0)


func test_different_seed_replay_differs() -> void:
	var first: Dictionary = _replay(1337)
	var second: Dictionary = _replay(7331)
	assert_ne(int(first["hash"]), int(second["hash"]))
	assert_ne(first["spawns"], second["spawns"])
