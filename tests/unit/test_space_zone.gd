extends GutTest
## Unit tests for SpaceZone.

const ZoneLib = preload("res://scripts/core/space_zone.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

func test_update() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(100.0, 10.0, 1.0)
	var events: Array[Dictionary] = z.update(0.5)
	assert_true(z.progress > 0.0)


func test_bird_count() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(100.0, 10.0, 1.0)
	assert_eq(z.bird_count(), 0)
	z.update(1.1)
	assert_eq(z.bird_count(), 1)


func test_start() -> void:
	var z: SpaceZone = ZoneLib.new()
	var rng: SeededRng = Rng.new(1234)
	z.start(10.0, 5.0, 1.0, rng)
	assert_true(z.active)
	assert_false(z.completed)
	assert_eq(z.rng, rng)
	assert_eq(z.birds_defeated, 0)


func test_update_complete() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(10.0, 100.0, 1.0)
	var events: Array[Dictionary] = z.update(1.0)
	assert_true(z.completed)
	assert_false(z.active)
	var has_complete: bool = false
	for e in events:
		if e["type"] == "space_zone_complete":
			has_complete = true
	assert_true(has_complete)


func test_update_spawn() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(100.0, 10.0, 1.0)
	var events: Array[Dictionary] = z.update(1.1)
	var has_spawn: bool = false
	for e in events:
		if e["type"] == "space_bird_spawn":
			has_spawn = true
	assert_true(has_spawn)
	assert_eq(z.bird_count(), 1)
	var bird: Dictionary = z.birds[0]
	assert_eq(bird["type"], "space_bird")
	assert_eq(bird["spawn_id"], 1)
	assert_true(bird.has("lane") and bird.has("altitude") and bird.has("depth"))
	assert_eq(bird["pattern"], "dive")
	assert_eq(bird["movement"], "swoop")
	assert_eq(bird["perk"], "extra_fuel")
	assert_eq(bird["score"], 250)
	assert_almost_eq(float(bird["speed"]), 5.0, 0.0001)


func test_remove_bird() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(100.0, 10.0, 1.0)
	z.update(1.1)
	var removed: bool = z.remove_bird(1)
	assert_true(removed)
	assert_eq(z.bird_count(), 0)
	assert_eq(z.birds_defeated, 1)
	assert_false(z.remove_bird(999))
	assert_eq(z.birds_defeated, 1)


func test_reset() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(10.0, 10.0, 1.0)
	z.update(10.0)
	z.reset()
	assert_false(z.active)
	assert_false(z.completed)
	assert_eq(z.bird_count(), 0)
	assert_eq(z.birds_defeated, 0)


func test_snapshot() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(50.0, 10.0, 2.0)
	var s: Dictionary = z.snapshot()
	assert_true(s.has("active"))
	assert_true(s.has("progress"))
	assert_true(s.has("birds"))
	assert_eq(s["birds_defeated"], 0)
	assert_eq(s["bird_counter"], 0)


func test_seeded_spawns_repeat() -> void:
	var first: SpaceZone = ZoneLib.new()
	first.start(100.0, 10.0, 0.25, Rng.new(99))
	first.update(2.0)
	var second: SpaceZone = ZoneLib.new()
	second.start(100.0, 10.0, 0.25, Rng.new(99))
	second.update(2.0)
	assert_eq(first.birds, second.birds)
