extends GutTest
## Unit tests for the authored Phase 4 levels and level handoff.

const LevelDirectorLib = preload("res://scripts/core/level_director.gd")

const GLYPHS: String = ".#/^MXSVPG"


func _cell(values: Array) -> Vector3i:
	return Vector3i(int(values[0]), int(values[1]), int(values[2]))


func test_level_ids() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	var ids: Array[String] = director.level_ids()
	assert_eq(ids.size(), 3)
	assert_eq(ids[0], "level_01")
	assert_eq(ids[1], "level_02")
	assert_eq(ids[2], "level_03")
	var copy: Array[String] = ids.duplicate()
	copy[0] = "not_a_level"
	assert_eq(director.level_ids()[0], "level_01")
	var fresh: LevelDirector = LevelDirectorLib.new()
	assert_eq(fresh.level_ids(), ids)


func test_load_level() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	assert_true(director.load_level("level_02"))
	assert_eq(director.level_index, 1)
	assert_eq(str(director.current["name"]), "Trench Run")
	assert_eq(director.snapshot()["id"], "level_02")
	assert_false(director.load_level("level_99"))
	assert_eq(director.level_index, 1)
	assert_eq(director.snapshot()["id"], "level_02")
	assert_false(director.load_level(""))
	assert_eq(director.snapshot()["id"], "level_02")
	assert_true(director.load_level("level_01"))
	assert_eq(director.level_index, 0)
	assert_eq(str(director.current["name"]), "Ion Thrust")


func test_load_level_deep_copy() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	assert_true(director.load_level("level_01"))
	var authored: Dictionary = LevelDirectorLib.LEVELS["level_01"]
	var spawn: Array = director.current["spawn"]
	var layers: Array = director.current["layers"]
	var first_layer: Array = layers[0]
	spawn[0] = 99
	first_layer[1] = "##########"
	director.current["name"] = "mutated"
	assert_eq(authored["spawn"][0], 4)
	assert_eq(authored["layers"][0][1], "##..P....X....##")
	assert_eq(authored["name"], "Ion Thrust")
	assert_true(director.load_level("level_01"))
	assert_eq(director.current["spawn"][0], 4)
	assert_eq(director.current["layers"][0][1], "##..P....X....##")
	assert_eq(str(director.current["name"]), "Ion Thrust")
	assert_eq(director.snapshot()["spawn"], Vector3i(4, 1, 0))


func test_is_goal() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	assert_true(director.is_goal(Vector3i(11, 1, 5)))
	assert_false(director.is_goal(Vector3i(4, 1, 0)))
	assert_false(director.is_goal(Vector3i(8, 1, 4)))
	assert_false(director.is_goal(Vector3i(-1, -1, -1)))
	assert_true(director.load_level("level_02"))
	assert_true(director.is_goal(Vector3i(11, 0, 6)))
	assert_false(director.is_goal(Vector3i(11, 1, 5)))
	director.current = {}
	assert_false(director.is_goal(Vector3i(11, 0, 6)))
	director.load_level("level_02")
	director.current.erase("goal")
	assert_false(director.is_goal(Vector3i(11, 0, 6)))


func test_advance() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	assert_eq(director.level_index, 0)
	assert_true(director.advance())
	assert_eq(director.level_index, 1)
	assert_eq(director.snapshot()["id"], "level_02")
	assert_true(director.advance())
	assert_eq(director.level_index, 2)
	assert_eq(director.snapshot()["id"], "level_03")
	var at_last: Dictionary = director.snapshot()
	assert_false(director.advance())
	assert_eq(director.snapshot(), at_last)
	assert_false(director.advance())
	director.current = {}
	assert_true(director.advance())
	assert_eq(director.snapshot()["id"], "level_01")


func test_current_theme() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	assert_eq(director.current_theme(), "trench")
	assert_true(director.load_level("level_02"))
	assert_eq(director.current_theme(), "trench")
	assert_true(director.load_level("level_03"))
	assert_eq(director.current_theme(), "volcanic")
	director.current = {}
	assert_eq(director.current_theme(), "trench")


func test_reset() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	assert_true(director.advance())
	assert_eq(director.level_index, 1)
	director.reset()
	assert_eq(director.level_index, 0)
	assert_eq(director.snapshot()["id"], "level_01")
	assert_false(director.current.is_empty())
	director.reset()
	assert_eq(director.snapshot()["id"], "level_01")
	assert_eq(director.snapshot()["spawn"], Vector3i(4, 1, 0))


func test_snapshot() -> void:
	var director: LevelDirector = LevelDirectorLib.new()
	var first: Dictionary = director.snapshot()
	assert_eq(first.size(), 4)
	assert_eq(first["index"], 0)
	assert_eq(first["id"], "level_01")
	assert_eq(first["spawn"], Vector3i(4, 1, 0))
	assert_eq(first["goal"], Vector3i(11, 1, 5))
	assert_eq(director.snapshot(), first)
	assert_true(director.advance())
	var second: Dictionary = director.snapshot()
	assert_eq(second["index"], 1)
	assert_eq(second["id"], "level_02")
	assert_eq(second["spawn"], Vector3i(4, 2, 0))
	assert_eq(second["goal"], Vector3i(11, 0, 6))
	director.current = {}
	var empty: Dictionary = director.snapshot()
	assert_eq(empty["id"], "")
	assert_eq(empty["spawn"], Vector3i(-1, -1, -1))
	assert_eq(empty["goal"], Vector3i(-1, -1, -1))


func test_authored_levels_are_well_formed() -> void:
	assert_eq(LevelDirectorLib.LEVELS.size(), 3)
	for level_id in LevelDirectorLib.LEVELS.keys():
		var level: Dictionary = LevelDirectorLib.LEVELS[level_id]
		assert_false(str(level["name"]).is_empty())
		var layers: Array = level["layers"]
		assert_true(layers.size() >= 5 and layers.size() <= 8)
		var spawns: Array = []
		var goals: Array = []
		for z in range(layers.size()):
			var layer: Array = layers[z]
			assert_true(layer.size() >= 2 and layer.size() <= 3)
			var width: int = -1
			for y in range(layer.size()):
				var row: String = layer[y]
				assert_true(row.length() >= 14 and row.length() <= 20)
				if width < 0:
					width = row.length()
				assert_eq(row.length(), width)
				for x in range(row.length()):
					var glyph: String = row.substr(x, 1)
					assert_true(GLYPHS.contains(glyph), "bad glyph in %s" % level_id)
					if glyph == "P":
						spawns.append(Vector3i(x, y, z))
					elif glyph == "G":
						goals.append(Vector3i(x, y, z))
		var spawn: Vector3i = _cell(level["spawn"])
		var goal: Vector3i = _cell(level["goal"])
		assert_eq(spawns, [spawn])
		assert_eq(goals, [goal])
	var first_layers: Array = LevelDirectorLib.LEVELS["level_01"]["layers"]
	var second_layers: Array = LevelDirectorLib.LEVELS["level_02"]["layers"]
	assert_ne(first_layers, second_layers)
