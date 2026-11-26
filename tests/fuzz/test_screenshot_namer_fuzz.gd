extends GutTest
## Seeded property-based fuzz tests for ScreenshotNamer invariants.

const Namer = preload("res://scripts/core/screenshot_namer.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASES: int = 240
const PREFIXES: Array[String] = [
	"", "klaxxxon", "Magma Rift!!", "../../../etc", "A_B-9", "UPPERCASE_NAME_THAT_IS_VERY_LONG_12345",
]
const DIRS: Array[String] = [
	"", "user://screenshots", "user://screenshots/", "/tmp/shots//", "  user://caps  ",
]


func test_screenshot_namer_fuzz() -> void:
	var rng: SeededRng = Rng.new(880101)
	for case in range(CASES):
		var ts: Dictionary = {
			"year": rng.next_int(-100, 12000),
			"month": rng.next_int(-5, 30),
			"day": rng.next_int(-5, 40),
			"hour": rng.next_int(-5, 40),
			"minute": rng.next_int(-5, 90),
			"second": rng.next_int(-5, 90),
		}
		var seq: int = rng.next_int(-20, 2000)
		var prefix: String = str(rng.pick(PREFIXES))
		var name_a: String = Namer.format_filename(ts, seq, prefix)
		var name_b: String = Namer.format_filename(ts, seq, prefix)
		assert_eq(name_a, name_b, "case %d deterministic" % case)
		assert_true(Namer.is_valid_filename(name_a), "case %d valid: %s" % [case, name_a])
		assert_true(name_a.ends_with(".png"), "case %d png suffix" % case)
		assert_false(name_a.contains(".."), "case %d no traversal" % case)
		assert_false(name_a.contains("/"), "case %d no slash" % case)

		var directory: String = str(rng.pick(DIRS))
		var full: String = Namer.screenshot_path(directory, name_a)
		assert_true(full.ends_with("/" + name_a), "case %d path join: %s" % [case, full])
		assert_false(full.contains(".."), "case %d safe path" % case)

		var fallback: String = Namer.screenshot_path(directory, "../bad?.txt")
		assert_true(Namer.is_valid_filename(fallback.get_file()), "case %d fallback valid" % case)
	assert_no_new_orphans()
