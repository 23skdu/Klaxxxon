extends GutTest
## Unit tests for discrete grid movement.

const Movement = preload("res://scripts/core/grid_movement.gd")


func test_step() -> void:
	var ship: GridMovement = Movement.new(Vector3i(2, 2, 2))
	assert_eq(ship.step(Movement.Action.NONE), Vector3i(2, 2, 2))
	assert_eq(ship.facing, 1)
	assert_eq(ship.step(Movement.Action.LEFT), Vector3i(1, 2, 2))
	assert_eq(ship.facing, -1)
	assert_eq(ship.step(Movement.Action.RIGHT), Vector3i(2, 2, 2))
	assert_eq(ship.facing, 1)
	assert_eq(ship.step(Movement.Action.ASCEND), Vector3i(2, 3, 2))
	assert_eq(ship.step(Movement.Action.DESCEND), Vector3i(2, 2, 2))
	assert_eq(ship.step(Movement.Action.FORWARD), Vector3i(2, 2, 3))
	assert_eq(ship.step(Movement.Action.BACKWARD), Vector3i(2, 2, 2))
	assert_eq(ship.step(99), Vector3i(2, 2, 2))


func test_advance_with_auto() -> void:
	var ship: GridMovement = Movement.new(Vector3i(2, 2, 2))
	assert_eq(ship.advance_with_auto(Movement.Action.RIGHT, 0), Movement.Action.RIGHT)
	assert_eq(ship.advance_with_auto(Movement.Action.RIGHT, -3), Movement.Action.RIGHT)
	assert_eq(ship.advance_with_auto(Movement.Action.RIGHT, 3), Movement.Action.RIGHT)
	assert_eq(ship.advance_with_auto(Movement.Action.LEFT, 3), Movement.Action.LEFT)
	assert_eq(ship.auto_progress, 2)
	assert_eq(ship.advance_with_auto(Movement.Action.LEFT, 3), Movement.Action.FORWARD)
	assert_eq(ship.auto_progress, 0)
	assert_eq(ship.pending_steer, Movement.Action.LEFT)
	assert_eq(ship.advance_with_auto(Movement.Action.NONE, 3), Movement.Action.LEFT)
	assert_eq(ship.pending_steer, Movement.Action.NONE)
	ship.reset(Vector3i(2, 2, 2))
	assert_eq(ship.advance_with_auto(Movement.Action.BACKWARD, 2), Movement.Action.BACKWARD)
	assert_eq(ship.advance_with_auto(Movement.Action.ASCEND, 2), Movement.Action.FORWARD)
	assert_eq(ship.pending_steer, Movement.Action.ASCEND)
	ship.reset(Vector3i(1, 1, 1))
	assert_eq(ship.auto_progress, 0)
	assert_eq(ship.pending_steer, Movement.Action.NONE)


func test_is_within() -> void:
	var ship: GridMovement = Movement.new()
	var bounds: AABB = AABB(Vector3(0, 0, 0), Vector3(3, 3, 3))
	assert_true(ship.is_within(Vector3i(0, 0, 0), bounds))
	assert_true(ship.is_within(Vector3i(2, 2, 2), bounds))
	assert_false(ship.is_within(Vector3i(3, 0, 0), bounds))
	assert_false(ship.is_within(Vector3i(-1, 0, 0), bounds))
	assert_false(ship.is_within(Vector3i(0, 3, 0), bounds))
	assert_false(ship.is_within(Vector3i(0, 0, -1), bounds))
	var shifted: AABB = AABB(Vector3(5, 5, 5), Vector3(2, 2, 2))
	assert_true(ship.is_within(Vector3i(5, 5, 5), shifted))
	assert_eq(ship.step(Movement.Action.RIGHT, bounds), Vector3i(1, 0, 0))
	assert_eq(ship.step(Movement.Action.LEFT, bounds), Vector3i(0, 0, 0))
	assert_eq(ship.step(Movement.Action.LEFT, bounds), Vector3i(0, 0, 0))


func test_distance_to() -> void:
	var ship: GridMovement = Movement.new(Vector3i(1, 2, 3))
	assert_eq(ship.distance_to(Vector3i(1, 2, 3)), 0)
	assert_eq(ship.distance_to(Vector3i(3, 2, 3)), 2)
	assert_eq(ship.distance_to(Vector3i(0, 5, 0)), 7)


func test_reset() -> void:
	var ship: GridMovement = Movement.new(Vector3i(4, 4, 4))
	ship.step(Movement.Action.LEFT)
	assert_eq(ship.position, Vector3i(3, 4, 4))
	assert_eq(ship.facing, -1)
	ship.reset()
	assert_eq(ship.position, Vector3i.ZERO)
	assert_eq(ship.facing, 1)
	ship.reset(Vector3i(2, 1, 0))
	assert_eq(ship.position, Vector3i(2, 1, 0))
