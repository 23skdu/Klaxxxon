extends GutTest
## Seeded fuzz coverage for Bomb.

const BombLib = preload("res://scripts/core/bomb.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240

func test_bomb_fuzz_advance() -> void:
	var rng: SeededRng = Rng.new(20261127)
	for case in range(CASE_COUNT):
		var fuse: float = rng.next_float(0.1, 5.0)
		var bomb: Bomb = BombLib.new(Vector3.ZERO, Vector3.ZERO, fuse)
		var steps: int = rng.next_int(1, 5)
		for i in range(steps):
			bomb.advance(0.1)
		assert_true(bomb.remaining_fuse() >= 0.0, "case %d fuse" % case)
		if bomb.remaining_fuse() <= 0.0:
			assert_true(bomb.exploded, "case %d exploded" % case)


func test_bomb_fuzz_detonate() -> void:
	var rng: SeededRng = Rng.new(777002)
	for case in range(CASE_COUNT):
		var bomb: Bomb = BombLib.new(Vector3.ZERO, Vector3.ZERO, rng.next_float(1.0, 5.0))
		if rng.next_int(0, 1) == 1:
			bomb.detonate()
			assert_true(bomb.exploded, "case %d" % case)
			assert_false(bomb.active, "case %d" % case)
		bomb.advance(rng.next_float(0.0, 2.0))
		assert_true(bomb.remaining_fuse() >= 0.0, "case %d" % case)
