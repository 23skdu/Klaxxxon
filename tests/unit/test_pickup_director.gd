extends GutTest
## Unit tests for pickup spawning, expiry and collection.

const Lib = preload("res://scripts/core/pickup_director.gd")


func test_spawn() -> void:
	var director: PickupDirector = Lib.new()
	assert_true(director.spawn("coin", Vector3i(1, 0, 2), [], 5.0))
	assert_eq(director.pickups.size(), 1)
	assert_eq(director.pickups[0], {
		"kind": "coin",
		"cell": Vector3i(1, 0, 2),
		"ttl": 5.0,
		"active": true,
	})
	assert_true(director.spawn("gem", Vector3i(2, 0, 2), []))
	assert_almost_eq(float(director.pickups[1]["ttl"]), 10.0, 0.0001)

	var blocked: Array[Vector3i] = [Vector3i(3, 0, 3)]
	assert_false(director.spawn("coin", Vector3i(3, 0, 3), blocked))
	assert_false(director.spawn("", Vector3i(4, 0, 0), [], 1.0))
	assert_false(director.spawn("coin", Vector3i(4, 0, 0), [], 0.0))
	assert_false(director.spawn("coin", Vector3i(4, 0, 0), [], -1.0))
	assert_eq(director.pickups.size(), 2)

	# Duplicates are allowed unless the cell is explicitly blocked.
	assert_true(director.spawn("coin", Vector3i(1, 0, 2), []))
	assert_eq(director.pickups.size(), 3)


func test_update() -> void:
	var director: PickupDirector = Lib.new()
	assert_eq(director.update(0.0), [])
	assert_eq(director.update(-1.0), [])

	assert_true(director.spawn("coin", Vector3i(1, 0, 0), [], 0.5))
	assert_true(director.spawn("gem", Vector3i(2, 0, 0), [], 1.0))
	assert_true(director.spawn("key", Vector3i(3, 0, 0), [], 2.0))
	assert_eq(director.update(0.0), [])
	assert_eq(director.update(-0.25), [])
	assert_almost_eq(float(director.pickups[0]["ttl"]), 0.5, 0.0001)
	assert_eq(director.update(0.25), [])
	assert_almost_eq(float(director.pickups[0]["ttl"]), 0.25, 0.0001)

	var first: Array[Dictionary] = director.update(0.25)
	assert_eq(first.size(), 1)
	assert_eq(first[0], {
		"kind": "coin",
		"cell": Vector3i(1, 0, 0),
		"ttl": 0.0,
		"active": true,
	})
	assert_eq(director.pickups.size(), 2)
	first[0]["kind"] = "mutated"
	assert_eq(director.pickups[0]["kind"], "gem")

	var second: Array[Dictionary] = director.update(0.75)
	assert_eq(second.size(), 1)
	assert_eq(second[0]["kind"], "gem")
	assert_eq(second[0]["cell"], Vector3i(2, 0, 0))
	assert_almost_eq(float(second[0]["ttl"]), -0.25, 0.0001)
	assert_eq(director.pickups.size(), 1)
	assert_almost_eq(float(director.pickups[0]["ttl"]), 0.75, 0.0001)

	assert_eq(director.update(0.0), [])
	assert_eq(director.update(-1.0), [])
	var third: Array[Dictionary] = director.update(1.25)
	assert_eq(third.size(), 1)
	assert_eq(third[0]["kind"], "key")
	assert_eq(director.pickups, [])
	assert_eq(director.update(10.0), [])

	# Several pickups can expire on the same tick in spawn order.
	director.spawn("a", Vector3i(0, 0, 1), [], 1.0)
	director.spawn("b", Vector3i(0, 0, 0), [], 1.0)
	var both: Array[Dictionary] = director.update(1.0)
	assert_eq(both.size(), 2)
	assert_eq(both[0]["kind"], "a")
	assert_eq(both[1]["kind"], "b")


func test_collect() -> void:
	var director: PickupDirector = Lib.new()
	assert_eq(director.collect(Vector3i(1, 0, 0)), {
		"collected": false,
		"kind": "",
		"cell": Vector3i.ZERO,
	})

	assert_true(director.spawn("first", Vector3i(1, 0, 0), [], 5.0))
	assert_true(director.spawn("second", Vector3i(1, 0, 0), [], 5.0))
	assert_true(director.spawn("other", Vector3i(2, 0, 0), [], 5.0))
	assert_eq(director.collect(Vector3i(9, 9, 9))["collected"], false)
	assert_eq(director.pickups.size(), 3)

	assert_eq(director.collect(Vector3i(1, 0, 0)), {
		"collected": true,
		"kind": "first",
		"cell": Vector3i(1, 0, 0),
	})
	assert_eq(director.pickups.size(), 2)
	assert_eq(director.collect(Vector3i(1, 0, 0))["kind"], "second")
	assert_eq(director.pickups.size(), 1)
	assert_eq(director.collect(Vector3i(1, 0, 0)), {
		"collected": false,
		"kind": "",
		"cell": Vector3i.ZERO,
	})
	assert_eq(director.collect(Vector3i(2, 0, 0))["kind"], "other")
	assert_eq(director.pickups, [])


func test_active_count() -> void:
	var director: PickupDirector = Lib.new()
	assert_eq(director.active_count(), 0)
	assert_true(director.spawn("coin", Vector3i(0, 0, 0), [], 1.0))
	assert_true(director.spawn("gem", Vector3i(1, 0, 0), [], 1.0))
	assert_eq(director.active_count(), 2)
	assert_eq(director.active_count(), director.snapshot().size())
	director.collect(Vector3i(0, 0, 0))
	assert_eq(director.active_count(), 1)
	director.update(1.0)
	assert_eq(director.active_count(), 0)
	assert_eq(director.active_count(), director.snapshot().size())


func test_clear() -> void:
	var director: PickupDirector = Lib.new()
	director.spawn("coin", Vector3i(0, 0, 0), [], 5.0)
	director.spawn("gem", Vector3i(1, 0, 0), [], 5.0)
	director.update(0.5)
	director.clear()
	assert_eq(director.pickups, [])
	assert_eq(director.active_count(), 0)
	assert_eq(director.snapshot(), [])
	assert_false(director.collect(Vector3i(0, 0, 0))["collected"])
	assert_eq(director.update(100.0), [])


func test_snapshot() -> void:
	var director: PickupDirector = Lib.new()
	director.spawn("mine", Vector3i(2, 1, 3), [], 5.0)
	director.spawn("coin", Vector3i(1, 1, 3), [], 5.0)
	director.spawn("gem", Vector3i(4, 0, 0), [], 5.0)
	director.spawn("key", Vector3i(1, 1, 1), [], 5.0)
	director.spawn("gem", Vector3i(1, 1, 3), [], 1.0)

	var first: Array[Dictionary] = director.snapshot()
	assert_eq(first.size(), 5)
	assert_eq(first[0]["cell"], Vector3i(4, 0, 0))
	assert_eq(first[1]["cell"], Vector3i(1, 1, 1))
	assert_eq(first[2]["cell"], Vector3i(1, 1, 3))
	assert_eq(first[2]["kind"], "coin")
	assert_eq(first[3]["cell"], Vector3i(1, 1, 3))
	assert_eq(first[3]["kind"], "gem")
	assert_eq(first[4]["cell"], Vector3i(2, 1, 3))
	assert_almost_eq(float(first[2]["ttl"]), 5.0, 0.0001)
	assert_almost_eq(float(first[3]["ttl"]), 1.0, 0.0001)

	first[0]["cell"] = Vector3i(9, 9, 9)
	first[0]["kind"] = "mutated"
	var second: Array[Dictionary] = director.snapshot()
	assert_eq(second, director.snapshot())
	assert_eq(second[0]["cell"], Vector3i(4, 0, 0))
	assert_eq(second[0]["kind"], "gem")

	for i in range(1, second.size()):
		var previous: Vector3i = second[i - 1]["cell"]
		var current: Vector3i = second[i]["cell"]
		assert_true(previous.z < current.z
			or (previous.z == current.z and previous.y < current.y)
			or (previous.z == current.z and previous.y == current.y and previous.x <= current.x))
