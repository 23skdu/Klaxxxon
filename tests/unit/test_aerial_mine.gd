extends GutTest
## Unit tests for AerialMine.

const MineLib = preload("res://scripts/core/aerial_mine.gd")

func test_advance() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 5.0, 1.0)
	m.advance(0.5)
	assert_false(m.is_armed())


func test_trigger() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 5.0, 0.0)
	assert_true(m.trigger())


func test_advance_arms() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 5.0, 1.0)
	assert_false(m.is_armed())
	m.advance(0.5)
	assert_false(m.is_armed())
	m.advance(0.6)
	assert_true(m.is_armed())


func test_advance_expires() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 1.0, 0.0)
	assert_true(m.is_armed())
	m.advance(1.1)
	assert_false(m.active)


func test_advance_non_positive() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 5.0, 1.0)
	m.advance(0.0)
	assert_false(m.is_armed())
	m.advance(-1.0)
	assert_false(m.is_armed())


func test_trigger_armed() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 5.0, 0.0)
	assert_true(m.trigger())
	assert_true(m.detonated)
	assert_false(m.active)
	assert_false(m.trigger())


func test_trigger_unarmed() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 5.0, 2.0)
	assert_false(m.trigger())
	assert_false(m.detonated)


func test_remaining_ttl() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 2.0, 0.0)
	assert_almost_eq(m.remaining_ttl(), 2.0, 0.0001)
	m.advance(0.5)
	assert_almost_eq(m.remaining_ttl(), 1.5, 0.0001)


func test_is_armed() -> void:
	var m: AerialMine = MineLib.new(Vector3.ZERO, 5.0, 0.0)
	assert_true(m.is_armed())
	m.trigger()
	assert_false(m.is_armed())
