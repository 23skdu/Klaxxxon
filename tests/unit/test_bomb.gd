extends GutTest
## Unit tests for Bomb.

const BombLib = preload("res://scripts/core/bomb.gd")

func test_advance() -> void:
	var b: Bomb = BombLib.new(Vector3.ZERO, Vector3(0, 0, 0), 1.0)
	b.advance(0.5)
	assert_false(b.exploded)
	assert_almost_eq(b.remaining_fuse(), 0.5, 0.0001)
	b.advance(0.6)
	assert_true(b.exploded)
	assert_false(b.active)


func test_advance_non_positive() -> void:
	var b: Bomb = BombLib.new(Vector3.ZERO, Vector3.ZERO, 1.0)
	b.advance(0.0)
	assert_false(b.exploded)
	b.advance(-1.0)
	assert_false(b.exploded)


func test_advance_inactive() -> void:
	var b: Bomb = BombLib.new(Vector3.ZERO, Vector3.ZERO, 1.0)
	b.deactivate()
	b.advance(2.0)
	assert_false(b.exploded)


func test_remaining_fuse() -> void:
	var b: Bomb = BombLib.new(Vector3.ZERO, Vector3.ZERO, 0.5)
	assert_almost_eq(b.remaining_fuse(), 0.5, 0.0001)
	b.advance(1.0)
	assert_almost_eq(b.remaining_fuse(), 0.0, 0.0001)


func test_detonate() -> void:
	var b: Bomb = BombLib.new(Vector3.ZERO, Vector3.ZERO, 5.0)
	assert_true(b.active)
	b.detonate()
	assert_true(b.exploded)
	assert_false(b.active)
	b.detonate()
	assert_true(b.exploded)


func test_deactivate() -> void:
	var b: Bomb = BombLib.new(Vector3.ZERO, Vector3.ZERO, 5.0)
	b.deactivate()
	assert_false(b.active)
	assert_false(b.exploded)


func test_gravity() -> void:
	var b: Bomb = BombLib.new(Vector3(0, 5, 0), Vector3.ZERO, 5.0, 1.0, 2, 4.0)
	b.advance(1.0)
	assert_true(b.position.y < 5.0)
	assert_almost_eq(b.velocity.y, -4.0, 0.0001)
