extends GutTest
## Unit tests for world-space AABB collision helpers.

const Hit = preload("res://scripts/core/collision.gd")


func test_boxes_overlap() -> void:
	var a: AABB = AABB(Vector3(0, 0, 0), Vector3(2, 2, 2))
	var overlapping: AABB = AABB(Vector3(1, 1, 1), Vector3(2, 2, 2))
	var touching: AABB = AABB(Vector3(2, 0, 0), Vector3(2, 2, 2))
	var distant: AABB = AABB(Vector3(10, 10, 10), Vector3(1, 1, 1))
	assert_true(Hit.boxes_overlap(a, overlapping))
	assert_true(Hit.boxes_overlap(overlapping, a))
	assert_false(Hit.boxes_overlap(a, touching))
	assert_false(Hit.boxes_overlap(a, distant))


func test_point_in_box() -> void:
	var box: AABB = AABB(Vector3(0, 0, 0), Vector3(4, 4, 4))
	assert_true(Hit.point_in_box(Vector3(1, 2, 3), box))
	assert_false(Hit.point_in_box(Vector3(5, 2, 3), box))
	assert_false(Hit.point_in_box(Vector3(1, -1, 3), box))


func test_first_overlap() -> void:
	var ship: AABB = AABB(Vector3(1, 1, 1), Vector3(1, 1, 1))
	var boxes: Array[AABB] = []
	assert_eq(Hit.first_overlap(ship, boxes), -1)
	boxes.append(AABB(Vector3(10, 10, 10), Vector3(1, 1, 1)))
	boxes.append(AABB(Vector3(1, 1, 1), Vector3(1, 1, 1)))
	boxes.append(AABB(Vector3(1, 1, 1), Vector3(1, 1, 1)))
	assert_eq(Hit.first_overlap(ship, boxes), 1)


func test_collect_touched() -> void:
	var ship: AABB = AABB(Vector3(0, 0, 0), Vector3(2, 2, 2))
	var items: Array = [
		AABB(Vector3(1, 1, 1), Vector3(1, 1, 1)),
		"not a volume",
		AABB(Vector3(20, 20, 20), Vector3(1, 1, 1)),
		AABB(Vector3(0, 0, 0), Vector3(1, 1, 1)),
	]
	var touched: Array = Hit.collect_touched(ship, items)
	assert_eq(touched.size(), 2)
	assert_eq(touched[0], items[0])
	assert_eq(touched[1], items[3])
	assert_eq(Hit.collect_touched(ship, []).size(), 0)


func test_swept_hit() -> void:
	var miss: Dictionary = Hit.swept_hit(Vector3.ZERO, Vector3(10, 0, 0), [])
	assert_false(miss["hit"])
	assert_eq(miss["index"], -1)
	assert_eq(miss["point"], Vector3(10, 0, 0))
	assert_eq(miss["t"], 1.0)

	# A thin box between the endpoints is caught by sub-sampling.
	var boxes: Array[AABB] = [AABB(Vector3(4.9, 0, 0), Vector3(0.2, 1, 1))]
	var hit: Dictionary = Hit.swept_hit(Vector3.ZERO, Vector3(10, 0, 0), boxes, 10)
	assert_true(hit["hit"])
	assert_eq(hit["index"], 0)
	var point: Vector3 = hit["point"]
	assert_almost_eq(point.x, 5.0, 0.0001)
	assert_almost_eq(float(hit["t"]), 0.5, 0.0001)

	# The earliest point along the segment wins, regardless of array order.
	boxes.append(AABB(Vector3(2.0, 0, 0), Vector3(0.2, 1, 1)))
	var nearest: Dictionary = Hit.swept_hit(Vector3.ZERO, Vector3(10, 0, 0), boxes, 10)
	assert_true(nearest["hit"])
	assert_eq(nearest["index"], 1)
	assert_almost_eq(float(nearest["t"]), 0.2, 0.0001)

	# Non-positive step counts are clamped to one interval.
	var origin_box: Array[AABB] = [AABB(Vector3(-0.5, -0.5, -0.5), Vector3(1, 1, 1))]
	var clamped: Dictionary = Hit.swept_hit(Vector3.ZERO, Vector3(10, 0, 0), origin_box, 0)
	assert_true(clamped["hit"])
	assert_eq(clamped["t"], 0.0)
	var negative: Dictionary = Hit.swept_hit(Vector3.ZERO, Vector3(10, 0, 0), origin_box, -4)
	assert_true(negative["hit"])
	assert_eq(negative["t"], 0.0)

	# Endpoints, stationary segments and off-axis boxes.
	var endpoint: Dictionary = Hit.swept_hit(
		Vector3.ZERO, Vector3(5, 0, 0), [AABB(Vector3(5, -1, -1), Vector3(1, 2, 2))], 1
	)
	assert_true(endpoint["hit"])
	assert_eq(endpoint["point"], Vector3(5, 0, 0))
	assert_eq(endpoint["t"], 1.0)
	var still: Dictionary = Hit.swept_hit(
		Vector3(1, 1, 1), Vector3(1, 1, 1), [AABB(Vector3.ZERO, Vector3(2, 2, 2))]
	)
	assert_true(still["hit"])
	assert_eq(still["t"], 0.0)
	var aside: Dictionary = Hit.swept_hit(
		Vector3.ZERO, Vector3(10, 0, 0), [AABB(Vector3(5, 5, 5), Vector3(1, 1, 1))], 10
	)
	assert_false(aside["hit"])


func test_first_blocked_step() -> void:
	var never: Callable = func(_cell: Vector3i) -> bool: return false
	assert_eq(Hit.first_blocked_step(Vector3i.ZERO, Vector3i(5, 2, 3), never), Vector3i(5, 2, 3))

	var wall_x: Callable = func(cell: Vector3i) -> bool: return cell == Vector3i(3, 0, 0)
	assert_eq(Hit.first_blocked_step(Vector3i.ZERO, Vector3i(5, 0, 0), wall_x), Vector3i(2, 0, 0))
	var first_step: Callable = func(cell: Vector3i) -> bool: return cell == Vector3i(1, 0, 0)
	assert_eq(Hit.first_blocked_step(Vector3i.ZERO, Vector3i(5, 0, 0), first_step), Vector3i.ZERO)
	var start_blocked: Callable = func(cell: Vector3i) -> bool: return cell == Vector3i.ZERO
	assert_eq(
		Hit.first_blocked_step(Vector3i.ZERO, Vector3i(5, 0, 0), start_blocked), Vector3i.ZERO
	)
	var backwards: Callable = func(cell: Vector3i) -> bool: return cell == Vector3i(3, 0, 0)
	assert_eq(
		Hit.first_blocked_step(Vector3i(5, 0, 0), Vector3i(2, 0, 0), backwards), Vector3i(4, 0, 0)
	)

	# Axes are visited x, then y, then z.
	var axis_order: Callable = func(cell: Vector3i) -> bool:
		return cell == Vector3i(0, 1, 0) or cell == Vector3i(5, 1, 0)
	assert_eq(
		Hit.first_blocked_step(Vector3i.ZERO, Vector3i(5, 2, 0), axis_order), Vector3i(5, 0, 0)
	)
	var wall_z: Callable = func(cell: Vector3i) -> bool: return cell == Vector3i(5, 2, 2)
	assert_eq(
		Hit.first_blocked_step(Vector3i.ZERO, Vector3i(5, 2, 3), wall_z), Vector3i(5, 2, 1)
	)
	assert_eq(Hit.first_blocked_step(Vector3i(2, 2, 2), Vector3i(2, 2, 2), never), Vector3i(2, 2, 2))
