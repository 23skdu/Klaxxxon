extends GutTest
## Unit tests for the authored ASCII legend, row validation, and level parsing.

const LevelParserLib = preload("res://scripts/core/level_parser.gd")


func _valid_layers() -> Array:
	return [
		["P.#", "M.X"],
		["G^/", "..."],
	]


func _has_error_containing(errors: Array[String], needle: String) -> bool:
	for error in errors:
		if error.contains(needle):
			return true
	return false


func _cell_kinds(cells: Array[Dictionary]) -> Array[String]:
	var kinds: Array[String] = []
	for entry in cells:
		kinds.append(str(entry["kind"]))
	return kinds


func test_legend() -> void:
	var legend: Dictionary = LevelParserLib.legend()
	assert_eq(legend.size(), 10)
	assert_eq(legend["."], "open")
	assert_eq(legend["#"], "solid")
	assert_eq(legend["/"], "low_wall")
	assert_eq(legend["^"], "high_wall")
	assert_eq(legend["M"], "mine")
	assert_eq(legend["X"], "gate")
	assert_eq(legend["S"], "silo")
	assert_eq(legend["V"], "volcano")
	assert_eq(legend["P"], "spawn")
	assert_eq(legend["G"], "goal")

	legend["#"] = "changed"
	legend["?"] = "extra"
	var fresh: Dictionary = LevelParserLib.legend()
	assert_eq(fresh["#"], "solid")
	assert_false(fresh.has("?"))
	assert_eq(LevelParserLib.LEGEND["#"], "solid")


func test_validate_rows() -> void:
	var errors: Array[String] = LevelParserLib.validate_rows(_valid_layers())
	assert_eq(errors.size(), 0, "valid layers must pass validation")

	errors = LevelParserLib.validate_rows([])
	assert_eq(errors.size(), 1)
	assert_true(errors[0].contains("no layers"), errors[0])

	errors = LevelParserLib.validate_rows([["P.G"], []])
	assert_true(_has_error_containing(errors, "empty slice"), str(errors))
	assert_true(_has_error_containing(errors, "z=1"), str(errors))

	errors = LevelParserLib.validate_rows([["", ""]])
	assert_true(_has_error_containing(errors, "empty slice"), str(errors))

	errors = LevelParserLib.validate_rows([["P.G", "M."]])
	assert_true(_has_error_containing(errors, "ragged"), str(errors))
	assert_true(_has_error_containing(errors, "z=0"), str(errors))
	assert_true(_has_error_containing(errors, "y=1"), str(errors))

	errors = LevelParserLib.validate_rows([["PG."], ["PG.", "..."]])
	assert_true(_has_error_containing(errors, "height"), str(errors))
	assert_true(_has_error_containing(errors, "z=1"), str(errors))

	errors = LevelParserLib.validate_rows([["PG."], ["PG"]])
	assert_true(_has_error_containing(errors, "width"), str(errors))
	assert_true(_has_error_containing(errors, "z=1"), str(errors))

	errors = LevelParserLib.validate_rows([["P?G"]])
	assert_true(_has_error_containing(errors, "unknown glyph"), str(errors))
	assert_true(_has_error_containing(errors, "?"), str(errors))
	assert_true(_has_error_containing(errors, "x=1"), str(errors))
	assert_true(_has_error_containing(errors, "y=0"), str(errors))
	assert_true(_has_error_containing(errors, "z=0"), str(errors))

	errors = LevelParserLib.validate_rows([["..G"]])
	assert_true(_has_error_containing(errors, "missing spawn"), str(errors))
	assert_true(_has_error_containing(errors, "P"), str(errors))

	errors = LevelParserLib.validate_rows([["PPG"]])
	assert_true(_has_error_containing(errors, "multiple spawn"), str(errors))
	assert_true(_has_error_containing(errors, "x=1"), str(errors))

	errors = LevelParserLib.validate_rows([["P.."]])
	assert_true(_has_error_containing(errors, "missing goal"), str(errors))
	assert_true(_has_error_containing(errors, "G"), str(errors))

	errors = LevelParserLib.validate_rows([["PGG"]])
	assert_true(_has_error_containing(errors, "multiple goal"), str(errors))
	assert_true(_has_error_containing(errors, "x=2"), str(errors))

	var broken: Array = [["?G?", "M?"], []]
	var first: Array[String] = LevelParserLib.validate_rows(broken)
	var second: Array[String] = LevelParserLib.validate_rows(broken)
	assert_eq(first, second, "validation must be deterministic")
	assert_true(_has_error_containing(first, "empty slice"), str(first))
	assert_true(_has_error_containing(first, "ragged"), str(first))
	assert_true(_has_error_containing(first, "missing spawn"), str(first))


func test_parse() -> void:
	var result: Dictionary = LevelParserLib.parse(_valid_layers())
	for key in ["valid", "errors", "dimensions", "cells", "hazards", "spawn", "goal"]:
		assert_true(result.has(key), "missing key %s" % key)
	assert_true(result["valid"])
	var result_errors: Array[String] = result["errors"]
	assert_eq(result_errors.size(), 0)
	assert_eq(result["dimensions"], Vector3i(3, 2, 2))
	assert_eq(result["spawn"], Vector3i(0, 0, 0))
	assert_eq(result["goal"], Vector3i(0, 0, 1))

	var cells: Array[Dictionary] = result["cells"]
	assert_eq(cells.size(), 7)
	assert_eq(
		_cell_kinds(cells),
		["spawn", "solid", "mine", "gate", "goal", "high_wall", "low_wall"]
	)
	assert_eq(cells[0]["cell"], Vector3i(0, 0, 0))
	assert_eq(cells[3]["cell"], Vector3i(2, 1, 0))
	assert_eq(cells[5]["kind"], "high_wall")

	var hazards: Array[Dictionary] = result["hazards"]
	assert_eq(hazards.size(), 2)
	assert_eq(hazards[0]["kind"], "mine")
	assert_eq(hazards[0]["cell"], Vector3i(0, 1, 0))
	assert_eq(hazards[1]["kind"], "gate")
	assert_eq(hazards[1]["cell"], Vector3i(2, 1, 0))

	var invalid: Dictionary = LevelParserLib.parse([["?G?", "M?"], []])
	assert_false(invalid["valid"])
	var invalid_errors: Array[String] = invalid["errors"]
	assert_false(invalid_errors.is_empty())
	assert_eq(invalid["dimensions"], Vector3i(3, 2, 2))
	assert_eq(invalid["spawn"], Vector3i.ZERO)
	assert_eq(invalid["goal"], Vector3i(1, 0, 0))
	var invalid_cells: Array[Dictionary] = invalid["cells"]
	assert_eq(invalid_cells.size(), 5)
	assert_eq(_cell_kinds(invalid_cells), ["?", "goal", "?", "mine", "?"])
	var invalid_hazards: Array[Dictionary] = invalid["hazards"]
	assert_eq(invalid_hazards.size(), 1)
	assert_eq(invalid_hazards[0]["kind"], "mine")

	var repeated: Dictionary = LevelParserLib.parse([["PPGG"]])
	assert_false(repeated["valid"])
	assert_eq(repeated["spawn"], Vector3i(0, 0, 0))
	assert_eq(repeated["goal"], Vector3i(2, 0, 0))

	var missing: Dictionary = LevelParserLib.parse([["..."]])
	assert_false(missing["valid"])
	assert_eq(missing["spawn"], Vector3i.ZERO)
	assert_eq(missing["goal"], Vector3i.ZERO)
	var missing_cells: Array[Dictionary] = missing["cells"]
	var missing_hazards: Array[Dictionary] = missing["hazards"]
	assert_eq(missing_cells.size(), 0)
	assert_eq(missing_hazards.size(), 0)

	var empty: Dictionary = LevelParserLib.parse([])
	assert_false(empty["valid"])
	var empty_errors: Array[String] = empty["errors"]
	var empty_cells: Array[Dictionary] = empty["cells"]
	var empty_hazards: Array[Dictionary] = empty["hazards"]
	assert_eq(empty_errors.size(), 1)
	assert_eq(empty["dimensions"], Vector3i.ZERO)
	assert_eq(empty_cells.size(), 0)
	assert_eq(empty_hazards.size(), 0)
	assert_eq(empty["spawn"], Vector3i.ZERO)
	assert_eq(empty["goal"], Vector3i.ZERO)

	var volcanic: Dictionary = LevelParserLib.parse([["P.V", "..G"]])
	assert_true(volcanic["valid"])
	var vol_hazards: Array[Dictionary] = volcanic["hazards"]
	assert_eq(vol_hazards.size(), 1)
	assert_eq(vol_hazards[0]["kind"], "volcano")
	assert_eq(vol_hazards[0]["cell"], Vector3i(2, 0, 0))

	assert_eq(
		LevelParserLib.parse(_valid_layers()),
		LevelParserLib.parse(_valid_layers()),
		"parse must be deterministic"
	)
