extends GutTest
## Seeded fuzz coverage for BombDirector.

const DirLib = preload("res://scripts/core/bomb_director.gd")
const BombLib = preload("res://scripts/core/bomb.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 120

func test_bomb_director_fuzz() -> void:
	var rng: SeededRng = Rng.new(20261129)
	for case in range(CASE_COUNT):
		var d: BombDirector = DirLib.new()
		var n: int = rng.next_int(1, 5)
		for i in range(n):
			d.drop(BombLib.new(Vector3.ZERO, Vector3.ZERO, rng.next_float(0.1, 2.0)))
		assert_eq(d.active_count(), n, "case %d drop" % case)
		d.update(rng.next_float(0.0, 3.0))
		assert_true(d.active_count() >= 0, "case %d" % case)
		d.clear()
		assert_eq(d.active_count(), 0, "case %d clear" % case)
