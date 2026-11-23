extends GutTest
## Deterministic fuzz coverage for Interpolation.
## Every invariant runs 240 cases from a fixed seed; no nodes are created.

const Interp = preload("res://scripts/core/interpolation.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240
const TOLERANCE: float = 0.0001


func _random_cell(rng: SeededRng) -> Vector3i:
	return Vector3i(
		rng.next_int(-40, 40),
		rng.next_int(-40, 40),
		rng.next_int(-40, 40),
	)


func test_clamp_alpha_stays_in_unit_range() -> void:
	var rng: SeededRng = Rng.new(501)
	for i in range(CASE_COUNT):
		var alpha: float = rng.next_float(-4.0, 4.0)
		var clamped: float = Interp.clamp_alpha(alpha)
		assert_true(clamped >= 0.0 and clamped <= 1.0)
		if alpha < 0.0:
			assert_eq(clamped, 0.0)
		elif alpha > 1.0:
			assert_eq(clamped, 1.0)
	assert_eq(Interp.clamp_alpha(NAN), 0.0)


func test_cell_lerp_endpoints_are_exact() -> void:
	var rng: SeededRng = Rng.new(602)
	for i in range(CASE_COUNT):
		var previous: Vector3i = _random_cell(rng)
		var current: Vector3i = _random_cell(rng)
		assert_eq(Interp.cell_lerp(previous, current, 0.0), Vector3(previous))
		assert_eq(Interp.cell_lerp(previous, current, 1.0), Vector3(current))
		assert_eq(Interp.cell_lerp(previous, current, -3.0), Vector3(previous))
		assert_eq(Interp.cell_lerp(previous, current, 4.0), Vector3(current))


func test_cell_lerp_never_overshoots() -> void:
	var rng: SeededRng = Rng.new(703)
	for i in range(CASE_COUNT):
		var previous: Vector3i = _random_cell(rng)
		var current: Vector3i = _random_cell(rng)
		var alpha: float = rng.next_float(-0.5, 1.5)
		var value: Vector3 = Interp.cell_lerp(previous, current, alpha)
		var low: Vector3 = Vector3(
			float(mini(previous.x, current.x)),
			float(mini(previous.y, current.y)),
			float(mini(previous.z, current.z)),
		)
		var high: Vector3 = Vector3(
			float(maxi(previous.x, current.x)),
			float(maxi(previous.y, current.y)),
			float(maxi(previous.z, current.z)),
		)
		assert_true(value.x >= low.x - TOLERANCE and value.x <= high.x + TOLERANCE)
		assert_true(value.y >= low.y - TOLERANCE and value.y <= high.y + TOLERANCE)
		assert_true(value.z >= low.z - TOLERANCE and value.z <= high.z + TOLERANCE)


func test_camera_focus_z_stays_within_bounds() -> void:
	var rng: SeededRng = Rng.new(804)
	for i in range(CASE_COUNT):
		var player: Vector3 = Vector3(
			rng.next_float(-50.0, 50.0),
			rng.next_float(-50.0, 50.0),
			rng.next_float(-50.0, 50.0),
		)
		var lookahead: float = rng.next_float(-20.0, 20.0)
		var first_bound: float = rng.next_float(-10.0, 10.0)
		var second_bound: float = rng.next_float(-10.0, 10.0)
		var low: float = minf(first_bound, second_bound)
		var high: float = maxf(first_bound, second_bound)
		var swapped: bool = rng.next_int(0, 1) == 1
		var min_depth: float = second_bound if swapped else first_bound
		var max_depth: float = first_bound if swapped else second_bound
		var focus: Vector3 = Interp.camera_focus(player, lookahead, min_depth, max_depth)
		var expected_z: float = clampf(player.z + lookahead, low, high)
		assert_almost_eq(focus.x, player.x, TOLERANCE)
		assert_almost_eq(focus.y, player.y, TOLERANCE)
		assert_almost_eq(focus.z, expected_z, TOLERANCE)
		assert_true(focus.z >= low - TOLERANCE and focus.z <= high + TOLERANCE)
