extends GutTest
## Seeded fuzz coverage for ScorePopupDirector.

const DirLib = preload("res://scripts/core/score_popup_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240

func test_score_popup_director_fuzz() -> void:
	var rng: SeededRng = Rng.new(20261203)
	for case in range(CASE_COUNT):
		var d: ScorePopupDirector = DirLib.new()
		var amount: int = rng.next_int(-5, 100)
		var ttl: float = rng.next_float(0.1, 3.0)
		var accepted: bool = d.spawn(amount, Vector3i.ZERO, ttl)
		if amount <= 0:
			assert_false(accepted, "case %d spawn" % case)
		else:
			assert_true(accepted, "case %d spawn" % case)
		var expired: Array[Dictionary] = d.update(ttl + 0.1)
		if amount > 0:
			assert_eq(expired.size(), 1, "case %d expired" % case)
		assert_eq(d.active_count(), 0, "case %d count" % case)
		d.clear()
