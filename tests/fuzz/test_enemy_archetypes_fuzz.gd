extends GutTest
## Seeded fuzz coverage for EnemyArchetypes.

const ArchLib = preload("res://scripts/core/enemy_archetypes.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240

func test_enemy_archetypes_fuzz_kind_access() -> void:
	var rng: SeededRng = Rng.new(20261124)
	var arch: EnemyArchetypes = ArchLib.new()
	var kinds: Array[String] = arch.kinds()
	for case in range(CASE_COUNT):
		var idx: int = rng.next_int(0, kinds.size() - 1)
		var kind: String = kinds[idx]
		assert_true(arch.has_archetype(kind), "case %d has" % case)
		var a: Dictionary = arch.get_archetype(kind)
		assert_eq(a["type"] if a.has("type") else kind, kind, "case %d type" % case)
		assert_false(str(a.get("pattern", "")).is_empty(), "case %d pattern" % case)
		assert_true(int(a.get("shots", 0)) >= 1, "case %d shots" % case)
		# unknown kinds fall back
		var unknown: String = "nope_%d" % case
		assert_false(arch.has_archetype(unknown), "case %d unknown has" % case)
		assert_eq(arch.get_archetype(unknown), arch.get_archetype(arch.default_kind()), "case %d fallback" % case)


func test_enemy_archetypes_fuzz_apply_and_validate() -> void:
	var rng: SeededRng = Rng.new(314159)
	var arch: EnemyArchetypes = ArchLib.new()
	var kinds: Array[String] = arch.kinds()
	for case in range(CASE_COUNT):
		var kind: String = kinds[rng.next_int(0, kinds.size() - 1)]
		var overrides: Dictionary = {
			"hp": rng.next_int(-5, 20),
			"fire_interval": rng.next_float(0.0, 5.0),
			"speed": rng.next_float(0.0, 5.0),
			"score": rng.next_int(-10, 2000),
			"shots": rng.next_int(-3, 6),
		}
		var applied: Dictionary = arch.apply_archetype(kind, overrides)
		assert_true(int(applied["hp"]) >= 1, "case %d hp clamp" % case)
		assert_true(float(applied["fire_interval"]) >= 0.1, "case %d fi clamp" % case)
		assert_true(float(applied["speed"]) >= 0.1, "case %d speed clamp" % case)
		assert_true(int(applied["shots"]) >= 1, "case %d shots clamp" % case)
		assert_false(str(applied["pattern"]).is_empty(), "case %d pattern" % case)
		var desc: Dictionary = arch.validate_descriptor({"type": kind, "lane": rng.next_int(-5, 5), "altitude": rng.next_int(-5, 5)})
		assert_eq(desc["type"], kind, "case %d validate type" % case)
		assert_eq(desc.size() > 0, true, "case %d nonempty" % case)
	# invalid inputs
	assert_eq(arch.validate_descriptor(null), {}, "null descriptor")
	assert_eq(arch.validate_descriptor(42), {}, "int descriptor")
