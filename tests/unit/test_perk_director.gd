extends GutTest
## Unit tests for PerkDirector.

const DirLib = preload("res://scripts/core/perk_director.gd")

func test_award() -> void:
	var d: PerkDirector = DirLib.new()
	d.award("extra_fuel")
	assert_true(d.has_perk("extra_fuel"))
	assert_eq(d.count_of("extra_fuel"), 1)
	assert_eq(d.total(), 1)


func test_award_empty() -> void:
	var d: PerkDirector = DirLib.new()
	d.award("")
	assert_eq(d.total(), 0)


func test_has_perk() -> void:
	var d: PerkDirector = DirLib.new()
	assert_false(d.has_perk("x"))
	d.award("x")
	assert_true(d.has_perk("x"))


func test_count_of() -> void:
	var d: PerkDirector = DirLib.new()
	assert_eq(d.count_of("missing"), 0)
	d.award("a")
	d.award("a")
	assert_eq(d.count_of("a"), 2)


func test_total() -> void:
	var d: PerkDirector = DirLib.new()
	assert_eq(d.total(), 0)
	d.award("a")
	d.award("b")
	assert_eq(d.total(), 2)


func test_clear() -> void:
	var d: PerkDirector = DirLib.new()
	d.award("a")
	d.clear()
	assert_eq(d.total(), 0)
	assert_false(d.has_perk("a"))


func test_snapshot() -> void:
	var d: PerkDirector = DirLib.new()
	d.award("a")
	var s: Dictionary = d.snapshot()
	assert_true(s.has("perks"))
	assert_true(s.has("counts"))
	assert_true(s.has("total"))
