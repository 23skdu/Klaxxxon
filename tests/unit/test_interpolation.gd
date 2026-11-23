extends GutTest
## Unit tests for presentation-only interpolation helpers.

const Interp = preload("res://scripts/core/interpolation.gd")


func test_clamp_alpha() -> void:
	assert_almost_eq(Interp.clamp_alpha(0.0), 0.0, 0.0001)
	assert_almost_eq(Interp.clamp_alpha(1.0), 1.0, 0.0001)
	assert_almost_eq(Interp.clamp_alpha(0.25), 0.25, 0.0001)
	assert_almost_eq(Interp.clamp_alpha(-3.5), 0.0, 0.0001)
	assert_almost_eq(Interp.clamp_alpha(7.25), 1.0, 0.0001)
	assert_eq(Interp.clamp_alpha(NAN), 0.0)
	assert_almost_eq(Interp.clamp_alpha(INF), 1.0, 0.0001)
	assert_almost_eq(Interp.clamp_alpha(-INF), 0.0, 0.0001)


func test_exponential_alpha() -> void:
	assert_almost_eq(Interp.exponential_alpha(1.0 / 60.0, 12.0), 0.181269, 0.0001)
	assert_almost_eq(Interp.exponential_alpha(0.25, 12.0), 0.950213, 0.0001)
	assert_eq(Interp.exponential_alpha(0.0, 12.0), 1.0)
	assert_eq(Interp.exponential_alpha(0.016, 0.0), 1.0)
	assert_eq(Interp.exponential_alpha(NAN, 12.0), 0.0)
	assert_eq(Interp.exponential_alpha(0.016, NAN), 0.0)
	assert_eq(Interp.exponential_alpha(-1.0, 12.0), 1.0)


func test_cell_lerp() -> void:
	var from_cell: Vector3i = Vector3i(1, -2, 3)
	var to_cell: Vector3i = Vector3i(5, 2, -1)
	assert_eq(Interp.cell_lerp(from_cell, to_cell, 0.0), Vector3(1.0, -2.0, 3.0))
	assert_eq(Interp.cell_lerp(from_cell, to_cell, 1.0), Vector3(5.0, 2.0, -1.0))
	var middle: Vector3 = Interp.cell_lerp(from_cell, to_cell, 0.5)
	assert_almost_eq(middle.x, 3.0, 0.0001)
	assert_almost_eq(middle.y, 0.0, 0.0001)
	assert_almost_eq(middle.z, 1.0, 0.0001)
	assert_eq(Interp.cell_lerp(from_cell, to_cell, -2.0), Vector3(1.0, -2.0, 3.0))
	assert_eq(Interp.cell_lerp(from_cell, to_cell, 9.0), Vector3(5.0, 2.0, -1.0))
	assert_eq(Interp.cell_lerp(from_cell, to_cell, NAN), Vector3(1.0, -2.0, 3.0))
	assert_eq(Interp.cell_lerp(Vector3i.ZERO, Vector3i.ZERO, 0.5), Vector3.ZERO)


func test_camera_focus() -> void:
	assert_eq(
		Interp.camera_focus(Vector3(2.0, 3.0, 4.0), 5.0, 0.0, 10.0),
		Vector3(2.0, 3.0, 9.0),
	)
	assert_eq(
		Interp.camera_focus(Vector3(2.0, 3.0, 4.0), 50.0, 0.0, 10.0),
		Vector3(2.0, 3.0, 10.0),
	)
	assert_eq(
		Interp.camera_focus(Vector3(2.0, 3.0, 4.0), -50.0, 0.0, 10.0),
		Vector3(2.0, 3.0, 0.0),
	)
	# Reversed bounds are normalised before clamping.
	assert_eq(
		Interp.camera_focus(Vector3(1.0, -1.0, 8.0), 5.0, 10.0, 0.0),
		Vector3(1.0, -1.0, 10.0),
	)
	assert_eq(
		Interp.camera_focus(Vector3(1.0, -1.0, -4.0), 0.0, 10.0, 0.0),
		Vector3(1.0, -1.0, 0.0),
	)
	assert_eq(
		Interp.camera_focus(Vector3(1.0, 2.0, 3.0), NAN, 2.0, 6.0),
		Vector3(1.0, 2.0, 2.0),
	)
