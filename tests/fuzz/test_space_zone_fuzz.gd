extends GutTest
## Seeded fuzz coverage for SpaceZone.

const ZoneLib = preload("res://scripts/core/space_zone.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 120

func test_space_zone_fuzz() -> void:
	var rng: SeededRng = Rng.new(20261201)
	for case in range(CASE_COUNT):
		var z: SpaceZone = ZoneLib.new()
		z.start(rng.next_float(10.0, 100.0), rng.next_float(5.0, 20.0), rng.next_float(0.5, 3.0))
		assert_true(z.active, "case %d start" % case)
		var steps: int = rng.next_int(1, 5)
		for i in range(steps):
			z.update(rng.next_float(0.1, 1.0))
		assert_true(z.progress >= 0.0, "case %d progress" % case)
		assert_true(z.bird_count() >= 0, "case %d birds" % case)
		z.reset()
		assert_false(z.active, "case %d reset" % case)
