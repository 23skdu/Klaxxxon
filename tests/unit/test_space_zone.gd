extends GutTest
## Unit tests for SpaceZone.

const ZoneLib = preload("res://scripts/core/space_zone.gd")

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
	z.start(10.0, 5.0, 1.0)
	assert_true(z.active)
	assert_false(z.completed)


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


func test_remove_bird() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(100.0, 10.0, 1.0)
	z.update(1.1)
	var removed: bool = z.remove_bird(1)
	assert_true(removed)
	assert_eq(z.bird_count(), 0)
	assert_false(z.remove_bird(999))


func test_reset() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(10.0, 10.0, 1.0)
	z.update(10.0)
	z.reset()
	assert_false(z.active)
	assert_false(z.completed)
	assert_eq(z.bird_count(), 0)


func test_snapshot() -> void:
	var z: SpaceZone = ZoneLib.new()
	z.start(50.0, 10.0, 2.0)
	var s: Dictionary = z.snapshot()
	assert_true(s.has("active"))
	assert_true(s.has("progress"))
	assert_true(s.has("birds"))
