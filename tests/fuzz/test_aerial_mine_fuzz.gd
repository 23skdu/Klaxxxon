extends GutTest
## Seeded fuzz coverage for AerialMine.

const MineLib = preload("res://scripts/core/aerial_mine.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240

func test_aerial_mine_fuzz_arm_and_expire() -> void:
	var rng: SeededRng = Rng.new(20261128)
	for case in range(CASE_COUNT):
		var ttl: float = rng.next_float(0.5, 5.0)
		var arm: float = rng.next_float(0.0, 2.0)
		var mine: AerialMine = MineLib.new(Vector3.ZERO, ttl, arm)
		var total: float = 0.0
		while total < ttl + arm + 0.5:
			var step: float = rng.next_float(0.1, 0.5)
			mine.advance(step)
			total += step
			if mine.remaining_ttl() <= 0.0:
				break
		assert_true(mine.remaining_ttl() >= 0.0, "case %d ttl" % case)


func test_aerial_mine_fuzz_trigger() -> void:
	var rng: SeededRng = Rng.new(999003)
	for case in range(CASE_COUNT):
		var arm: float = rng.next_float(0.0, 1.0)
		var mine: AerialMine = MineLib.new(Vector3.ZERO, 5.0, arm)
		mine.advance(arm + 0.1)
		if mine.is_armed():
			assert_true(mine.trigger(), "case %d trigger" % case)
			assert_false(mine.is_armed(), "case %d after" % case)
		assert_true(mine.remaining_ttl() >= 0.0, "case %d" % case)
