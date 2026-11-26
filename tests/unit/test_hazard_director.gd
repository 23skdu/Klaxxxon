extends GutTest
## Unit tests for the deterministic hazard timeline.

const Lib = preload("res://scripts/core/hazard_director.gd")


func _descriptors() -> Array:
	return [
		{"kind": "gate", "cell": Vector3i(0, 0, 0), "period": 1.0, "phase": 0.0},
		{"kind": "mine", "cell": Vector3i(1, 0, 0)},
		{"kind": "gate", "cell": Vector3i(0, 1, 0), "period": 2.0, "phase": 1.5},
	]


func test_load_hazards() -> void:
	var director: HazardDirector = Lib.new()
	var source: Array = [
		{"kind": "mine", "cell": Vector3i(1, 0, 0)},
		{"kind": "gate", "cell": Vector3i(0, 0, 0), "period": 1.0, "phase": 0.25},
		{"kind": "wall", "cell": Vector3i(2, 0, 0)},
		{"kind": "gate", "cell": Vector3i(3, 0, 0), "period": -4.0},
		{"kind": "gate", "cell": Vector3i(4, 0, 0), "period": 0.0},
		{"kind": "gate", "cell": Vector3i(5, 0, 0), "period": 3.0, "phase": 1.0},
		{"kind": "gate", "cell": Vector3i(6, 0, 0)},
		{"kind": "silo", "cell": Vector3i(7, 0, 0), "period": 1.5, "phase": 0.5},
		{"kind": "volcano", "cell": Vector3i(8, 0, 0), "period": 2.0, "phase": 0.25},
		"not a dictionary",
	]
	director.load_hazards(source)
	assert_eq(director.hazards.size(), 8)
	assert_eq(director.elapsed, 0.0)
	assert_eq(director.hazards[0]["kind"], "mine")
	assert_eq(director.hazards[0]["cell"], Vector3i(1, 0, 0))
	assert_eq(director.hazards[1]["kind"], "gate")
	assert_almost_eq(float(director.hazards[1]["period"]), 1.0, 0.0001)
	assert_almost_eq(float(director.hazards[1]["phase"]), 0.25, 0.0001)
	assert_almost_eq(float(director.hazards[2]["period"]), Lib.MIN_PERIOD, 0.000001)
	assert_almost_eq(float(director.hazards[3]["period"]), Lib.MIN_PERIOD, 0.000001)
	assert_almost_eq(float(director.hazards[4]["period"]), 3.0, 0.0001)
	assert_almost_eq(float(director.hazards[4]["phase"]), 1.0, 0.0001)
	assert_almost_eq(float(director.hazards[5]["period"]), Lib.DEFAULT_PERIOD, 0.0001)
	assert_almost_eq(float(director.hazards[5]["phase"]), 0.0, 0.0001)
	assert_eq(director.hazards[6]["kind"], "silo")
	assert_almost_eq(float(director.hazards[6]["period"]), 1.5, 0.0001)
	assert_eq(director.hazards[7]["kind"], "volcano")
	for hazard in director.hazards:
		assert_true(
			hazard["kind"] == "mine" or hazard["kind"] == "gate"
			or hazard["kind"] == "silo" or hazard["kind"] == "volcano"
		)

	source[0]["cell"] = Vector3i(9, 9, 9)
	source[1]["period"] = 99.0
	source[1]["phase"] = 99.0
	assert_eq(director.hazards[0]["cell"], Vector3i(1, 0, 0))
	assert_almost_eq(float(director.hazards[1]["period"]), 1.0, 0.0001)
	assert_almost_eq(float(director.hazards[1]["phase"]), 0.25, 0.0001)

	director.update(1.5)
	assert_almost_eq(director.elapsed, 1.5, 0.0001)
	director.load_hazards([])
	assert_eq(director.hazards.size(), 0)
	assert_eq(director.elapsed, 0.0)
	director.load_hazards(_descriptors())
	assert_eq(director.hazards.size(), 3)
	assert_eq(director.elapsed, 0.0)


func test_update() -> void:
	var director: HazardDirector = Lib.new()
	assert_eq(director.update(0.0), [])
	assert_eq(director.update(-1.0), [])
	assert_eq(director.elapsed, 0.0)

	director.update(0.25)
	assert_almost_eq(director.elapsed, 0.25, 0.0001)

	director.load_hazards(_descriptors())
	assert_eq(director.elapsed, 0.0)
	assert_eq(director.update(0.0), [])
	assert_eq(director.update(-0.5), [])
	assert_eq(director.elapsed, 0.0)

	var first: Array[Dictionary] = director.update(0.25)
	assert_eq(first.size(), 1)
	assert_eq(first[0], {
		"kind": "mine",
		"cell": Vector3i(1, 0, 0),
		"active": true,
	})
	assert_almost_eq(director.elapsed, 0.25, 0.0001)

	var second: Array[Dictionary] = director.update(0.25)
	assert_eq(second.size(), 2)
	assert_eq(second[0], {
		"kind": "gate",
		"cell": Vector3i(0, 0, 0),
		"active": false,
	})
	assert_eq(second[1], {
		"kind": "gate",
		"cell": Vector3i(0, 1, 0),
		"active": true,
	})

	var third: Array[Dictionary] = director.update(0.5)
	assert_eq(third.size(), 1)
	assert_eq(third[0], {
		"kind": "gate",
		"cell": Vector3i(0, 0, 0),
		"active": true,
	})
	assert_almost_eq(director.elapsed, 1.0, 0.0001)
	assert_eq(director.update(0.25), [])

	# A clamped period still cycles instead of producing a division by zero.
	var short_period: HazardDirector = Lib.new()
	short_period.load_hazards([
		{"kind": "gate", "cell": Vector3i(0, 0, 0), "period": 0.0},
	])
	assert_eq(short_period.update(Lib.MIN_PERIOD * 0.75).size(), 1)
	assert_eq(short_period.update(Lib.MIN_PERIOD * 0.25).size(), 1)

	# Silos emit an event each time their period boundary is crossed.
	var silo_director: HazardDirector = Lib.new()
	silo_director.load_hazards([
		{"kind": "silo", "cell": Vector3i(2, 0, 1), "period": 1.0, "phase": 0.0},
	])
	assert_eq(silo_director.update(0.5), [])
	var silo_events: Array[Dictionary] = silo_director.update(0.6)
	assert_eq(silo_events.size(), 1)
	assert_eq(silo_events[0], {
		"kind": "silo",
		"cell": Vector3i(2, 0, 1),
		"active": true,
	})
	assert_true(silo_director.active_at(Vector3i(2, 0, 1)))

	# Volcanoes erupt deterministically on each period boundary too.
	var volcano_director: HazardDirector = Lib.new()
	volcano_director.load_hazards([
		{"kind": "volcano", "cell": Vector3i(4, 0, 2), "period": 1.0, "phase": 0.0},
	])
	assert_eq(volcano_director.update(0.5), [])
	var vol_events: Array[Dictionary] = volcano_director.update(0.6)
	assert_eq(vol_events.size(), 1)
	assert_eq(vol_events[0], {
		"kind": "volcano",
		"cell": Vector3i(4, 0, 2),
		"active": true,
	})
	assert_true(volcano_director.active_at(Vector3i(4, 0, 2)))


func test_active_at() -> void:
	var director: HazardDirector = Lib.new()
	assert_false(director.active_at(Vector3i(1, 0, 0)))
	director.load_hazards(_descriptors())
	assert_true(director.active_at(Vector3i(1, 0, 0)))
	assert_true(director.active_at(Vector3i(0, 0, 0)))
	assert_false(director.active_at(Vector3i(0, 1, 0)))
	assert_false(director.active_at(Vector3i(7, 7, 7)))

	director.update(0.25)
	assert_true(director.active_at(Vector3i(1, 0, 0)))
	director.update(0.25)
	assert_false(director.active_at(Vector3i(0, 0, 0)))
	assert_true(director.active_at(Vector3i(0, 1, 0)))
	director.update(0.5)
	assert_true(director.active_at(Vector3i(0, 0, 0)))

	# Multiple hazards on one cell are active when any of them is active.
	var overlapping: HazardDirector = Lib.new()
	overlapping.load_hazards([
		{"kind": "gate", "cell": Vector3i(2, 0, 0), "period": 1.0, "phase": 0.75},
		{"kind": "mine", "cell": Vector3i(2, 0, 0)},
	])
	assert_true(overlapping.active_at(Vector3i(2, 0, 0)))
	overlapping.clear()
	overlapping.load_hazards([
		{"kind": "gate", "cell": Vector3i(2, 0, 0), "period": 1.0, "phase": 0.6},
		{"kind": "gate", "cell": Vector3i(2, 0, 0), "period": 1.0, "phase": 0.4},
	])
	assert_true(overlapping.active_at(Vector3i(2, 0, 0)))
	overlapping.update(0.2)
	assert_false(overlapping.active_at(Vector3i(2, 0, 0)))


func test_clear() -> void:
	var director: HazardDirector = Lib.new()
	director.load_hazards(_descriptors())
	director.update(0.75)
	assert_almost_eq(director.elapsed, 0.75, 0.0001)
	director.clear()
	assert_eq(director.hazards, [])
	assert_eq(director.elapsed, 0.0)
	assert_eq(director.snapshot(), [])
	assert_false(director.active_at(Vector3i(1, 0, 0)))
	assert_false(director.active_at(Vector3i(0, 0, 0)))
	assert_eq(director.update(1.0), [])
	assert_almost_eq(director.elapsed, 1.0, 0.0001)

	director.load_hazards(_descriptors())
	assert_almost_eq(director.elapsed, 0.0, 0.0001)
	assert_eq(director.update(0.1).size(), 1)
	assert_true(director.active_at(Vector3i(1, 0, 0)))


func test_snapshot() -> void:
	var director: HazardDirector = Lib.new()
	director.load_hazards([
		{"kind": "mine", "cell": Vector3i(2, 1, 3)},
		{"kind": "gate", "cell": Vector3i(1, 1, 3), "period": 2.0},
		{"kind": "mine", "cell": Vector3i(4, 0, 0)},
		{"kind": "gate", "cell": Vector3i(1, 1, 1), "period": 1.0},
	])
	var first: Array[Dictionary] = director.snapshot()
	assert_eq(first.size(), 4)
	assert_eq(first[0]["cell"], Vector3i(4, 0, 0))
	assert_eq(first[1]["cell"], Vector3i(1, 1, 1))
	assert_eq(first[2]["cell"], Vector3i(1, 1, 3))
	assert_eq(first[3]["cell"], Vector3i(2, 1, 3))
	assert_eq(first[0]["kind"], "mine")
	assert_eq(first[1]["kind"], "gate")

	first[0]["cell"] = Vector3i(9, 9, 9)
	first[0]["period"] = 99.0
	var second: Array[Dictionary] = director.snapshot()
	assert_eq(second, director.snapshot())
	assert_eq(second[0]["cell"], Vector3i(4, 0, 0))
	assert_almost_eq(float(second[0]["period"]), Lib.DEFAULT_PERIOD, 0.0001)

	for i in range(1, second.size()):
		var previous: Vector3i = second[i - 1]["cell"]
		var current: Vector3i = second[i]["cell"]
		assert_true(previous.z < current.z
			or (previous.z == current.z and previous.y < current.y)
			or (previous.z == current.z and previous.y == current.y and previous.x <= current.x))
