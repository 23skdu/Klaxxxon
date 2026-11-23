extends GutTest
## Cross-run regression: identical seeds must produce identical replay results.

const Wave = preload("res://scripts/core/wave_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const Hash = preload("res://scripts/core/replay_hash.gd")
const Director = preload("res://scripts/core/enemy_director.gd")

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
