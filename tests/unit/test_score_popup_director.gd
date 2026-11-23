extends GutTest
## Unit tests for ScorePopupDirector.

const DirLib = preload("res://scripts/core/score_popup_director.gd")

func test_spawn() -> void:
	var d: ScorePopupDirector = DirLib.new()
	assert_true(d.spawn(100, Vector3i(1, 2, 3)))
	assert_eq(d.active_count(), 1)
	assert_false(d.spawn(0, Vector3i.ZERO))
	assert_false(d.spawn(-5, Vector3i.ZERO))
	assert_false(d.spawn(10, Vector3i.ZERO, 0.0))
	assert_eq(d.active_count(), 1)


func test_update() -> void:
	var d: ScorePopupDirector = DirLib.new()
	d.spawn(50, Vector3i.ZERO, 1.0)
	var expired: Array[Dictionary] = d.update(0.5)
	assert_eq(expired.size(), 0)
	assert_eq(d.active_count(), 1)
	expired = d.update(0.6)
	assert_eq(expired.size(), 1)
	assert_eq(d.active_count(), 0)


func test_update_non_positive() -> void:
	var d: ScorePopupDirector = DirLib.new()
	d.spawn(50, Vector3i.ZERO, 1.0)
	var expired: Array[Dictionary] = d.update(0.0)
	assert_eq(expired.size(), 0)
	assert_eq(d.active_count(), 1)
	expired = d.update(-1.0)
	assert_eq(expired.size(), 0)


func test_active_count() -> void:
	var d: ScorePopupDirector = DirLib.new()
	assert_eq(d.active_count(), 0)
	d.spawn(10, Vector3i.ZERO)
	assert_eq(d.active_count(), 1)


func test_clear() -> void:
	var d: ScorePopupDirector = DirLib.new()
	d.spawn(10, Vector3i.ZERO)
	d.clear()
	assert_eq(d.active_count(), 0)


func test_snapshot() -> void:
	var d: ScorePopupDirector = DirLib.new()
	d.spawn(10, Vector3i(1, 2, 3))
	var s: Array[Dictionary] = d.snapshot()
	assert_eq(s.size(), 1)
	assert_eq(int(s[0]["amount"]), 10)
	s[0]["amount"] = 999
	assert_eq(int(d.snapshot()[0]["amount"]), 10)
