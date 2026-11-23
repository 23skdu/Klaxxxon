extends GutTest
## Unit tests for BombDirector.

const DirLib = preload("res://scripts/core/bomb_director.gd")
const BombLib = preload("res://scripts/core/bomb.gd")

func test_drop() -> void:
	var d: BombDirector = DirLib.new()
	assert_eq(d.active_count(), 0)
	d.drop(BombLib.new(Vector3.ZERO, Vector3.ZERO, 5.0))
	assert_eq(d.active_count(), 1)


func test_update() -> void:
	var d: BombDirector = DirLib.new()
	d.drop(BombLib.new(Vector3.ZERO, Vector3.ZERO, 0.5))
	var events: Array[Dictionary] = d.update(1.0)
	assert_eq(events.size(), 1)
	assert_eq(events[0]["type"], "bomb_explosion")
	assert_eq(d.active_count(), 0)


func test_active_count() -> void:
	var d: BombDirector = DirLib.new()
	assert_eq(d.active_count(), 0)
	d.drop(BombLib.new(Vector3.ZERO, Vector3.ZERO, 5.0))
	assert_eq(d.active_count(), 1)


func test_clear() -> void:
	var d: BombDirector = DirLib.new()
	d.drop(BombLib.new(Vector3.ZERO, Vector3.ZERO, 5.0))
	d.clear()
	assert_eq(d.active_count(), 0)


func test_snapshot() -> void:
	var d: BombDirector = DirLib.new()
	d.drop(BombLib.new(Vector3(1,2,3), Vector3.ZERO, 2.0))
	var s: Array[Dictionary] = d.snapshot()
	assert_eq(s.size(), 1)
	assert_eq(s[0]["active"], true)
