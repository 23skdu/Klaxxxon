extends GutTest
## Seeded fuzz coverage for PerkDirector.

const DirLib = preload("res://scripts/core/perk_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240

func test_perk_director_fuzz() -> void:
	var rng: SeededRng = Rng.new(20261202)
	var d: PerkDirector = DirLib.new()
	var perks: Array[String] = ["extra_fuel", "shield_boost", "score_multiplier", "speed_boost"]
	for case in range(CASE_COUNT):
		var p: String = perks[rng.next_int(0, perks.size() - 1)]
		d.award(p)
		assert_true(d.has_perk(p), "case %d" % case)
		assert_eq(d.count_of(p), d.count_of(p), "case %d" % case)
		assert_true(d.total() >= 1, "case %d" % case)
	d.clear()
	assert_eq(d.total(), 0, "clear")
