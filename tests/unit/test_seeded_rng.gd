extends GutTest
## Unit tests for deterministic random helpers.

const Rng = preload("res://scripts/core/seeded_rng.gd")


func test_reset() -> void:
	var a: SeededRng = Rng.new(42)
	var b: SeededRng = Rng.new(42)
	var first: Array[int] = []
	for i in range(5):
		first.append(a.next_int(0, 100))
	for value in first:
		assert_eq(b.next_int(0, 100), value)
	a.reset()
	assert_eq(a.next_int(0, 100), first[0])


func test_next_int() -> void:
	var rng: SeededRng = Rng.new(7)
	for i in range(100):
		var value: int = rng.next_int(3, 9)
		assert_true(value >= 3 and value <= 9)


func test_next_float() -> void:
	var rng: SeededRng = Rng.new(9)
	for i in range(50):
		var value: float = rng.next_float(-1.5, 2.5)
		assert_true(value >= -1.5 and value <= 2.5)


func test_pick() -> void:
	var rng: SeededRng = Rng.new(11)
	var items: Array[String] = ["scout", "gunner", "escort"]
	assert_has(items, rng.pick(items))
	assert_null(rng.pick([]))


func test_set_seed() -> void:
	var rng: SeededRng = Rng.new(1)
	var original: int = rng.next_int(0, 1000)
	rng.set_seed(2)
	assert_ne(rng.next_int(0, 1000), original)
	rng.set_seed(1)
	assert_eq(rng.next_int(0, 1000), original)
	assert_eq(rng.seed_value, 1)
