extends GutTest
## Unit tests for ASCII level parsing and wall lookup.

const Grid = preload("res://scripts/core/level_grid.gd")


func _layers() -> Array:
	return [
		["..#", ".##"],
		["#.."],
	]


func test_from_ascii() -> void:
	var level: LevelGrid = Grid.from_ascii(_layers())
	assert_eq(level.dimensions(), Vector3i(3, 2, 2))
	assert_true(level.is_blocked(Vector3i(2, 0, 0)))
	assert_true(level.is_blocked(Vector3i(1, 1, 0)))
	assert_true(level.is_blocked(Vector3i(0, 0, 1)))
	assert_false(level.is_blocked(Vector3i(0, 0, 0)))
	var ragged: LevelGrid = Grid.from_ascii([["#", "###"]])
	assert_eq(ragged.dimensions(), Vector3i(3, 2, 1))
	assert_false(ragged.is_blocked(Vector3i(2, 0, 0)))


func test_is_blocked() -> void:
	var level: LevelGrid = Grid.new()
	assert_false(level.is_blocked(Vector3i(1, 1, 1)))
	level.set_blocked(Vector3i(1, 1, 1), true)
	assert_true(level.is_blocked(Vector3i(1, 1, 1)))


func test_set_blocked() -> void:
	var level: LevelGrid = Grid.from_ascii(_layers())
	level.set_blocked(Vector3i(2, 0, 0), false)
	assert_false(level.is_blocked(Vector3i(2, 0, 0)))
	level.set_blocked(Vector3i(0, 0, 0), true)
	assert_true(level.is_blocked(Vector3i(0, 0, 0)))
	level.set_blocked(Vector3i(0, 0, 0), false)
	assert_false(level.is_blocked(Vector3i(0, 0, 0)))


func test_dimensions() -> void:
	assert_eq(Grid.new().dimensions(), Vector3i.ZERO)
	assert_eq(Grid.from_ascii(_layers()).dimensions(), Vector3i(3, 2, 2))


func test_wall_cells() -> void:
	var level: LevelGrid = Grid.from_ascii(_layers())
	var cells: Array[Vector3i] = level.wall_cells()
	assert_eq(cells.size(), 4)
	assert_eq(cells[0], Vector3i(2, 0, 0))
	assert_eq(cells[1], Vector3i(1, 1, 0))
	assert_eq(cells[2], Vector3i(2, 1, 0))
	assert_eq(cells[3], Vector3i(0, 0, 1))
	assert_eq(Grid.new().wall_cells().size(), 0)
