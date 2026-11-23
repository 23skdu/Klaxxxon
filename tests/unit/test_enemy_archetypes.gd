extends GutTest
## Unit tests for EnemyArchetypes.

const ArchLib = preload("res://scripts/core/enemy_archetypes.gd")

func test_kinds() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	var kinds: Array[String] = arch.kinds()
	assert_eq(kinds.size(), 5)
	assert_true(kinds.has("boss"))
	assert_true(kinds.has("escort"))
	assert_true(kinds.has("gunner"))
	assert_true(kinds.has("scout"))


func test_has_archetype() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_true(arch.has_archetype("scout"))
	assert_true(arch.has_archetype("boss"))
	assert_false(arch.has_archetype("unknown"))
	assert_false(arch.has_archetype(""))


func test_default_kind() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_eq(arch.default_kind(), "scout")


func test_get_archetype() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	var scout: Dictionary = arch.get_archetype("scout")
	assert_eq(scout["hp"], 1)
	assert_almost_eq(scout["fire_interval"], 2.0, 0.0001)
	assert_eq(scout["pattern"], "single")
	assert_eq(scout["shots"], 1)
	assert_eq(arch.get_archetype("gunner")["pattern"], "burst")
	assert_eq(arch.get_archetype("gunner")["shots"], 2)
	assert_eq(arch.get_archetype("escort")["pattern"], "spread")
	assert_eq(arch.get_archetype("boss")["pattern"], "sweep")
	assert_eq(arch.get_archetype("space_bird")["pattern"], "dive")
	# unknown falls back to scout
	var unknown: Dictionary = arch.get_archetype("nope")
	assert_eq(unknown, arch.get_archetype("scout"))
	# mutation isolation
	scout["hp"] = 99
	assert_eq(arch.get_archetype("scout")["hp"], 1)


func test_hp_for() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_eq(arch.hp_for("boss"), 10)
	assert_eq(arch.hp_for("unknown"), 1)


func test_fire_interval_for() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_almost_eq(arch.fire_interval_for("gunner"), 1.2, 0.0001)
	assert_almost_eq(arch.fire_interval_for("unknown"), 2.0, 0.0001)


func test_speed_for() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_almost_eq(arch.speed_for("escort"), 2.5, 0.0001)
	assert_almost_eq(arch.speed_for("unknown"), 4.0, 0.0001)


func test_score_for() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_eq(arch.score_for("boss"), 1000)
	assert_eq(arch.score_for("unknown"), 100)


func test_movement_for() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_eq(arch.movement_for("escort"), "zigzag")
	assert_eq(arch.movement_for("boss"), "sweep")
	assert_eq(arch.movement_for("unknown"), "straight")


func test_apply_archetype() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	var base: Dictionary = arch.apply_archetype("scout", {"hp": 5, "fire_interval": 0.05, "speed": 0.0, "movement": "", "score": 50, "pattern": "", "shots": 0})
	assert_eq(base["hp"], 5)
	assert_almost_eq(base["fire_interval"], 0.1, 0.0001)
	assert_almost_eq(base["speed"], 0.1, 0.0001)
	assert_eq(base["movement"], "straight")
	assert_eq(base["pattern"], "single")
	assert_eq(base["shots"], 1)
	assert_eq(base["score"], 50)
	assert_eq(base["type"], "scout")
	# defaults for unknown kind
	var unknown: Dictionary = arch.apply_archetype("nope")
	assert_eq(unknown["type"], "scout")


func test_validate_descriptor() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	var desc: Dictionary = arch.validate_descriptor({"type": "gunner", "lane": 3, "altitude": 2, "hp": 4})
	assert_eq(desc["type"], "gunner")
	assert_eq(desc["lane"], 3)
	assert_eq(desc["altitude"], 2)
	assert_eq(desc["hp"], 4)
	assert_almost_eq(desc["fire_interval"], 1.2, 0.0001)
	# non-dictionary returns empty
	assert_eq(arch.validate_descriptor(null), {})
	assert_eq(arch.validate_descriptor("x"), {})
	# unknown type falls back
	var fallback: Dictionary = arch.validate_descriptor({"type": "nope"})
	assert_eq(fallback["type"], "scout")
	# missing lane/altitude default to 0
	var minimal: Dictionary = arch.validate_descriptor({})
	assert_eq(minimal["lane"], 0)
	assert_eq(minimal["altitude"], 0)


func test_archetype_names() -> void:
	var arch: EnemyArchetypes = ArchLib.new()
	assert_eq(arch.archetype_names(), arch.kinds())
