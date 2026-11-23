extends GutTest
## Unit tests for MineDirector.

const DirLib = preload("res://scripts/core/mine_director.gd")
const MineLib = preload("res://scripts/core/aerial_mine.gd")

func test_drop() -> void:
	var d: MineDirector = DirLib.new()
	d.drop(MineLib.new(Vector3.ZERO, 5.0, 0.0))
	assert_eq(d.active_count(), 1)


func test_update() -> void:
	var d: MineDirector = DirLib.new()
	d.drop(MineLib.new(Vector3.ZERO, 5.0, 0.0))
	var events: Array[Dictionary] = d.update(0.1, [])
	assert_eq(events.size(), 0)


func test_update_trigger() -> void:
	var d: MineDirector = DirLib.new()
	d.drop(MineLib.new(Vector3.ZERO, 5.0, 0.0))
	var cells: Array[Vector3i] = [Vector3i.ZERO]
	var events: Array[Dictionary] = d.update(0.1, cells)
	assert_eq(events.size(), 1)
	assert_eq(events[0]["type"], "mine_detonation")
	assert_eq(d.active_count(), 0)


func test_update_no_trigger() -> void:
	var d: MineDirector = DirLib.new()
	d.drop(MineLib.new(Vector3.ZERO, 5.0, 2.0))
	var events: Array[Dictionary] = d.update(0.1, [Vector3i.ZERO])
	assert_eq(events.size(), 0)
	assert_eq(d.active_count(), 1)


func test_active_count() -> void:
	var d: MineDirector = DirLib.new()
	assert_eq(d.active_count(), 0)


func test_clear() -> void:
	var d: MineDirector = DirLib.new()
	d.drop(MineLib.new(Vector3.ZERO, 5.0, 0.0))
	d.clear()
	assert_eq(d.active_count(), 0)


func test_snapshot() -> void:
	var d: MineDirector = DirLib.new()
	d.drop(MineLib.new(Vector3(1,2,3), 5.0, 0.0))
	var s: Array[Dictionary] = d.snapshot()
	assert_eq(s.size(), 1)
	assert_true(s[0]["armed"])
