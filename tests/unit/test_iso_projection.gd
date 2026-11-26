extends GutTest
## Unit tests for the pure axonometric projection helpers.

const Iso = preload("res://scripts/core/iso_projection.gd")


func test_project() -> void:
	assert_eq(Iso.project(Vector3.ZERO), Vector2.ZERO)
	assert_eq(Iso.project(Vector3(1, 0, 0)), Vector2(32.0, 16.0))
	assert_eq(Iso.project(Vector3(0, 0, 1)), Vector2(32.0, -16.0))
	assert_eq(Iso.project(Vector3(0, 2, 0)), Vector2(0.0, -48.0))
	assert_eq(Iso.project(Vector3(1, 1, 1), 10.0, 5.0, 2.0), Vector2(20.0, -2.0))


func test_unproject_ground() -> void:
	var world: Vector3 = Vector3(3, 0, 7)
	var screen: Vector2 = Iso.project(world)
	var restored: Vector3 = Iso.unproject_ground(screen)
	assert_almost_eq(restored.x, 3.0, 0.0001)
	assert_almost_eq(restored.z, 7.0, 0.0001)
	assert_eq(restored.y, 0.0)
	assert_eq(Iso.unproject_ground(Vector2(10, 10), 0.0, 16.0), Vector3.ZERO)
	assert_eq(Iso.unproject_ground(Vector2(10, 10), 32.0, 0.0), Vector3.ZERO)


func test_depth_key() -> void:
	## Exact camera-ray key: altitude weighs 2 * TILE_HALF_HEIGHT / TILE_VERTICAL
	## (= 4/3), so distinct cells never tie and high far-left walls correctly
	## sort in front of (and get cut away around) an airborne fighter.
	assert_eq(Iso.depth_key(Vector3.ZERO), 0.0)
	assert_almost_eq(Iso.depth_key(Vector3(1, 2, 3)), 2.0 / 3.0, 0.0001)
	assert_almost_eq(Iso.depth_key(Vector3(4, 1, 0)), 16.0 / 3.0, 0.0001)
	assert_almost_eq(Iso.depth_key(Vector3(5, 0, 0)), 5.0, 0.0001)
	assert_almost_eq(Iso.depth_key(Vector3(3, 2, 0)), 17.0 / 3.0, 0.0001)
	assert_true(Iso.depth_key(Vector3(4, 2, 0)) > Iso.depth_key(Vector3(4, 1, 0)))
	assert_true(Iso.depth_key(Vector3(4, 1, 0)) > Iso.depth_key(Vector3(5, 0, 0)))
	assert_true(Iso.depth_key(Vector3(3, 2, 0)) > Iso.depth_key(Vector3(4, 1, 0)))
	assert_true(Iso.depth_key(Vector3(0, 0, 1)) < Iso.depth_key(Vector3.ZERO))
	assert_ne(Iso.depth_key(Vector3(4, 1, 0)), Iso.depth_key(Vector3(5, 0, 0)))
	assert_ne(Iso.depth_key(Vector3(4, 1, 0)), Iso.depth_key(Vector3(3, 2, 0)))


func test_sort_by_depth() -> void:
	assert_true(Iso.sort_by_depth(Vector3.ZERO, Vector3(1, 0, 0)))
	assert_false(Iso.sort_by_depth(Vector3(1, 0, 0), Vector3.ZERO))
	assert_true(Iso.sort_by_depth(Vector3(0, 0, 1), Vector3.ZERO))
	assert_true(Iso.sort_by_depth(Vector3(0, 0, 0), Vector3(0, 1, 0)))
	var points: Array[Vector3] = [
		Vector3(1, 1, 0),
		Vector3(0, 0, 2),
		Vector3.ZERO,
	]
	points.sort_custom(Iso.sort_by_depth)
	assert_eq(points[0], Vector3(0, 0, 2))
	assert_eq(points[1], Vector3.ZERO)
	assert_eq(points[2], Vector3(1, 1, 0))
