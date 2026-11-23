extends GutTest
## Deterministic fuzz coverage for Collision (test_collision_fuzz).

const Hit = preload("res://scripts/core/collision.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")


class BlockedCells extends RefCounted:
	var cells: Dictionary = {}

	func contains(cell: Vector3i) -> bool:
		return cells.has(cell)


func test_boxes_overlap_symmetry_fuzz() -> void:
	var rng: SeededRng = Rng.new(1001)
	for i in range(250):
		var a: AABB = AABB(
			Vector3(
				rng.next_float(-6.0, 6.0), rng.next_float(-6.0, 6.0), rng.next_float(-6.0, 6.0)
			),
			Vector3(rng.next_float(0.0, 3.0), rng.next_float(0.0, 3.0), rng.next_float(0.0, 3.0))
		)
		var b: AABB = AABB(
			Vector3(
				rng.next_float(-6.0, 6.0), rng.next_float(-6.0, 6.0), rng.next_float(-6.0, 6.0)
			),
			Vector3(rng.next_float(0.0, 3.0), rng.next_float(0.0, 3.0), rng.next_float(0.0, 3.0))
		)
		assert_eq(Hit.boxes_overlap(a, b), Hit.boxes_overlap(b, a), "case %d" % i)


func test_point_in_box_bounds_fuzz() -> void:
	var rng: SeededRng = Rng.new(1002)
	for i in range(250):
		var origin: Vector3 = Vector3(
			rng.next_float(-5.0, 5.0), rng.next_float(-5.0, 5.0), rng.next_float(-5.0, 5.0)
		)
		var size: Vector3 = Vector3(
			rng.next_float(0.1, 4.0), rng.next_float(0.1, 4.0), rng.next_float(0.1, 4.0)
		)
		var box: AABB = AABB(origin, size)
		var upper: Vector3 = origin + size
		for j in range(4):
			var point: Vector3 = Vector3(
				float(rng.pick([origin.x, upper.x, rng.next_float(-8.0, 8.0)])),
				float(rng.pick([origin.y, upper.y, rng.next_float(-8.0, 8.0)])),
				float(rng.pick([origin.z, upper.z, rng.next_float(-8.0, 8.0)]))
			)
			var expected: bool = (
				point.x >= origin.x and point.x <= upper.x
				and point.y >= origin.y and point.y <= upper.y
				and point.z >= origin.z and point.z <= upper.z
			)
			assert_eq(Hit.point_in_box(point, box), expected, "case %d point %d" % [i, j])


func test_swept_hit_invariants_fuzz() -> void:
	var rng: SeededRng = Rng.new(1003)
	for i in range(250):
		var from: Vector3 = Vector3(
			rng.next_float(-5.0, 5.0), rng.next_float(-5.0, 5.0), rng.next_float(-5.0, 5.0)
		)
		var to: Vector3 = from + Vector3(
			rng.next_float(-9.0, 9.0), rng.next_float(-9.0, 9.0), rng.next_float(-9.0, 9.0)
		)
		var boxes: Array[AABB] = []
		for j in range(rng.next_int(0, 6)):
			boxes.append(
				AABB(
					Vector3(
						rng.next_float(-8.0, 8.0),
						rng.next_float(-8.0, 8.0),
						rng.next_float(-8.0, 8.0)
					),
					Vector3(
						rng.next_float(0.1, 2.0),
						rng.next_float(0.1, 2.0),
						rng.next_float(0.1, 2.0)
					)
				)
			)
		var steps: int = rng.next_int(1, 12)
		var result: Dictionary = Hit.swept_hit(from, to, boxes, steps)
		assert_true(
			result.has("hit") and result.has("index") and result.has("point") and result.has("t"),
			"case %d keys" % i
		)
		var t: float = float(result["t"])
		assert_true(t >= 0.0 and t <= 1.0, "case %d t=%s" % [i, t])
		if result["hit"]:
			var index: int = int(result["index"])
			assert_true(index >= 0 and index < boxes.size(), "case %d index=%d" % [i, index])
			if index >= 0 and index < boxes.size():
				var point: Vector3 = result["point"]
				assert_true(Hit.point_in_box(point, boxes[index]), "case %d point" % i)
		else:
			assert_eq(int(result["index"]), -1, "case %d" % i)
			assert_eq(result["point"], to, "case %d" % i)
			assert_eq(t, 1.0, "case %d" % i)


func test_first_blocked_step_invariants_fuzz() -> void:
	var rng: SeededRng = Rng.new(1004)
	var blocked: BlockedCells = BlockedCells.new()
	for i in range(250):
		blocked.cells.clear()
		var from: Vector3i = Vector3i(
			rng.next_int(-6, 6), rng.next_int(-6, 6), rng.next_int(-6, 6)
		)
		var to: Vector3i = Vector3i(
			rng.next_int(-6, 6), rng.next_int(-6, 6), rng.next_int(-6, 6)
		)
		for j in range(rng.next_int(0, 14)):
			blocked.cells[Vector3i(
				rng.next_int(-6, 6), rng.next_int(-6, 6), rng.next_int(-6, 6)
			)] = true
		var result: Vector3i = Hit.first_blocked_step(from, to, Callable(blocked, "contains"))
		var path: Array[Vector3i] = _path_cells(from, to)
		assert_true(path.has(result) or result == from, "case %d result=%s" % [i, result])
		if blocked.cells.has(from):
			assert_eq(result, from, "case %d blocked start" % i)
		else:
			assert_false(blocked.cells.has(result), "case %d returned a wall" % i)


func _path_cells(from: Vector3i, to: Vector3i) -> Array[Vector3i]:
	var cells: Array[Vector3i] = [from]
	var cursor: Vector3i = from
	var dx: int = signi(to.x - from.x)
	for i in range(abs(to.x - from.x)):
		cursor.x += dx
		cells.append(cursor)
	var dy: int = signi(to.y - from.y)
	for i in range(abs(to.y - from.y)):
		cursor.y += dy
		cells.append(cursor)
	var dz: int = signi(to.z - from.z)
	for i in range(abs(to.z - from.z)):
		cursor.z += dz
		cells.append(cursor)
	return cells
