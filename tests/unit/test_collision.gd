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
