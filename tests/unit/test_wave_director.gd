extends GutTest
## Unit tests for deterministic wave spawn scheduling.

const Director = preload("res://scripts/core/wave_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")


func _config() -> Dictionary:
	return {
		"count": 3,
		"interval": 1.0,
		"types": ["scout"],
		"lanes": [4],
		"altitudes": [2],
		"depth": 6,
		"speed": 5.0,
	}


func test_start_wave() -> void:
	var waves: WaveDirector = Director.new(Rng.new(1))
	waves.start_wave({"count": 2, "interval": 0.0}, 4)
	assert_eq(waves.wave_index, 4)
	assert_eq(waves.spawned, 0)
	assert_eq(waves.elapsed, 0.0)
	assert_false(waves.is_wave_complete())
	assert_eq(waves.update(Director.MIN_INTERVAL).size(), 1)


func test_descriptor_forwards_explicit_tuning() -> void:
	var waves: WaveDirector = Director.new(Rng.new(3))
	waves.start_wave({"count": 1, "interval": 0.1}, 2)
	var descriptor: Dictionary = waves.update(0.1)[0]
	assert_false(descriptor.has("hp"))
	assert_false(descriptor.has("fire_interval"))
	var tuned: WaveDirector = Director.new(Rng.new(3))
	tuned.start_wave({
		"count": 1, "interval": 0.1, "hp": 4, "fire_interval": 1.25,
	}, 2)
	var tuned_descriptor: Dictionary = tuned.update(0.1)[0]
	assert_eq(tuned_descriptor["hp"], 4)
	assert_almost_eq(tuned_descriptor["fire_interval"], 1.25, 0.0001)


func test_update() -> void:
	var waves: WaveDirector = Director.new(Rng.new(3))
	waves.start_wave(_config(), 0)
	assert_eq(waves.update(0.0).size(), 0)
	assert_eq(waves.update(-1.0).size(), 0)
	assert_eq(waves.update(0.5).size(), 0)
	var first: Array = waves.update(0.5)
	assert_eq(first.size(), 1)
	assert_eq(first[0]["type"], "scout")
	assert_eq(first[0]["lane"], 4)
	assert_eq(first[0]["altitude"], 2)
	assert_eq(first[0]["depth"], 6)
	assert_almost_eq(first[0]["speed"], 5.0, 0.0001)
	assert_eq(first[0]["wave"], 0)
	var rest: Array = waves.update(2.0)
	assert_eq(rest.size(), 2)
	assert_eq(waves.update(5.0).size(), 0)
	assert_eq(waves.spawned, 3)
	assert_almost_eq(waves.elapsed, 3.0, 0.0001)


func test_set_spawn_mask() -> void:
	var config: Dictionary = _config()
	config["count"] = 4
	config["lanes"] = [0, 1]
	config["altitudes"] = [0, 1]
	var waves: WaveDirector = Director.new(Rng.new(11))
	waves.set_spawn_mask([
		Vector3i(0, 0, 6), [1, 0, 6], null, [1, 2], Vector3i(2, 2, 6),
	])
	waves.start_wave(config, 0)
	var descriptors: Array = waves.update(4.0)
	assert_eq(descriptors.size(), 4)
	for descriptor in descriptors:
		assert_eq(int(descriptor["altitude"]), 1)
		assert_true(int(descriptor["lane"]) == 0 or int(descriptor["lane"]) == 1)

	var blocked: WaveDirector = Director.new(Rng.new(11))
	blocked.set_spawn_mask([
		Vector3i(0, 0, 6), Vector3i(1, 0, 6),
		Vector3i(0, 1, 6), Vector3i(1, 1, 6),
	])
	blocked.start_wave(config, 0)
	assert_eq(blocked.update(4.0).size(), 4)


func test_is_wave_complete() -> void:
	var waves: WaveDirector = Director.new()
	assert_true(waves.is_wave_complete())
	waves.start_wave(_config())
	assert_false(waves.is_wave_complete())
	waves.update(3.0)
	assert_true(waves.is_wave_complete())


func test_reset() -> void:
	var waves: WaveDirector = Director.new(Rng.new(5))
	waves.start_wave(_config(), 7)
	waves.update(3.0)
	assert_eq(waves.wave_index, 7)
	waves.reset()
	assert_eq(waves.wave_index, 0)
	assert_eq(waves.spawned, 0)
	assert_eq(waves.elapsed, 0.0)
	assert_true(waves.is_wave_complete())
	waves.start_wave(_config(), 8)
	assert_eq(waves.wave_index, 8)
