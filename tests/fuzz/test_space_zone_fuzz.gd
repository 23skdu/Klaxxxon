extends GutTest
## Seeded fuzz coverage for SpaceZone.

const ZoneLib = preload("res://scripts/core/space_zone.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 120


func test_space_zone_fuzz() -> void:
	var rng: SeededRng = Rng.new(20261201)
	for case in range(CASE_COUNT):
		var z: SpaceZone = ZoneLib.new()
		z.start(
			rng.next_float(10.0, 100.0), rng.next_float(5.0, 20.0),
			rng.next_float(0.5, 3.0), Rng.new(rng.next_int(1, 100000)))
		assert_true(z.active, "case %d start" % case)
		var steps: int = rng.next_int(1, 5)
		for i in range(steps):
			for event in z.update(rng.next_float(0.1, 1.0)):
				if str(event.get("type", "")) != "space_bird_spawn":
					continue
				var bird: Dictionary = event["bird"]
				assert_eq(str(bird.get("type", "")), "space_bird")
				assert_true(int(bird.get("spawn_id", 0)) > 0)
				assert_true(int(bird.get("depth", -1)) > 0)
				assert_true(int(bird.get("hp", 0)) > 0)
				assert_eq(str(bird.get("pattern", "")), "dive")
				assert_eq(str(bird.get("movement", "")), "swoop")
		assert_true(z.progress >= 0.0, "case %d progress" % case)
		assert_true(z.bird_count() >= 0, "case %d birds" % case)
		z.reset()
		assert_false(z.active, "case %d reset" % case)


func test_space_zone_fuzz_seed_repeatability() -> void:
	for case in range(20):
		var seed_value: int = 7000 + case
		var first: SpaceZone = ZoneLib.new()
		var second: SpaceZone = ZoneLib.new()
		first.start(100.0, 10.0, 0.2, Rng.new(seed_value))
		second.start(100.0, 10.0, 0.2, Rng.new(seed_value))
		assert_eq(first.update(1.5), second.update(1.5), "case %d replay" % case)
