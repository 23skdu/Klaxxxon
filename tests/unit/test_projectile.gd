extends GutTest
## Unit tests for projectile motion and lifetime.

const Shot = preload("res://scripts/core/projectile.gd")


func test_advance() -> void:
	var shot: Projectile = Shot.new(Vector3(1, 2, 3), Vector3(0, 0, 1), 10.0, 2, 1.0)
	shot.advance(0.25)
	assert_eq(shot.position, Vector3(1, 2, 5.5))
	assert_almost_eq(shot.ttl, 0.75, 0.0001)
	assert_true(shot.active)
	shot.advance(1.0)
	assert_false(shot.active)
	var frozen: Vector3 = shot.position
	shot.advance(1.0)
	assert_eq(shot.position, frozen)


func test_remaining_range() -> void:
	var shot: Projectile = Shot.new(Vector3.ZERO, Vector3(0, 0, 1), 24.0, 1, 3.0)
	assert_almost_eq(shot.remaining_range(), 72.0, 0.0001)
	shot.advance(1.0)
	assert_almost_eq(shot.remaining_range(), 48.0, 0.0001)
	shot.advance(10.0)
	assert_eq(shot.remaining_range(), 0.0)


func test_deactivate() -> void:
	var shot: Projectile = Shot.new()
	assert_true(shot.active)
	shot.deactivate()
	assert_false(shot.active)
	var before: Vector3 = shot.position
	shot.advance(1.0)
	assert_eq(shot.position, before)
	assert_eq(shot.damage, 1)


func test_reset() -> void:
	var shot: Projectile = Shot.new(Vector3.ZERO, Vector3(0, 0, 1), 10.0, 1, 0.5)
	assert_eq(shot.kind, "laser")
	shot.deactivate()
	assert_false(shot.active)
	shot.reset(Vector3(2, 1, 3), Vector3(0, 1, 0), 8.0, 3, 2.5, "lava_spout")
	assert_true(shot.active)
	assert_eq(shot.position, Vector3(2, 1, 3))
	assert_eq(shot.velocity, Vector3(0, 8.0, 0))
	assert_eq(shot.damage, 3)
	assert_almost_eq(shot.ttl, 2.5, 0.0001)
	assert_eq(shot.kind, "lava_spout")
	shot.reset(Vector3.ZERO, Vector3(0, 1, 0), 3.0, 1, 2.0, "silo_missile")
	assert_eq(shot.kind, "silo_missile")
