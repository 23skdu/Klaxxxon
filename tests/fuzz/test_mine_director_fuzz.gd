extends GutTest
## Seeded fuzz coverage for MineDirector.

const DirLib = preload("res://scripts/core/mine_director.gd")
const MineLib = preload("res://scripts/core/aerial_mine.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 120

func test_mine_director_fuzz() -> void:
	var rng: SeededRng = Rng.new(20261130)
	for case in range(CASE_COUNT):
		var d: MineDirector = DirLib.new()
		var n: int = rng.next_int(1, 4)
		for i in range(n):
			d.drop(MineLib.new(Vector3.ZERO, 5.0, rng.next_float(0.0, 1.0)))
		assert_eq(d.active_count(), n, "case %d" % case)
		var cells: Array[Vector3i] = []
		if rng.next_int(0, 1) == 1:
			cells.append(Vector3i.ZERO)
		d.update(rng.next_float(0.0, 2.0), cells)
		assert_true(d.active_count() >= 0, "case %d" % case)
		d.clear()
		assert_eq(d.active_count(), 0, "case %d" % case)
