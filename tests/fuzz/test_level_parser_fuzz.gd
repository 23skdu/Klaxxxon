extends GutTest
## Seeded fuzz invariants for Phase 4 layered ASCII level parsing.
##
## Every case is built from fixed seeds, so a failure is reproducible.  Only
## RefCounted/Dictionary values are allocated, leaving zero orphans for the
## suite's post-run orphan guard.

const LevelParserLib = preload("res://scripts/core/level_parser.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240
const KNOWN_GLYPHS: Array[String] = [".", "#", "/", "^", "M", "X", "S", "V", "P", "G"]
const UNKNOWN_GLYPHS: Array[String] = ["?", "~", "!", "@", "%"]


func test_level_parser_fuzz() -> void:
	var shape_rng: SeededRng = Rng.new(73001)
	var glyph_rng: SeededRng = Rng.new(73002)
	var orphans_before: int = gut.get_orphan_counter().get_count()

	for case in range(CASE_COUNT):
		var layers: Array
		if case % 3 == 0:
			layers = _valid_layers(shape_rng, glyph_rng)
		else:
			layers = _random_layers(shape_rng, glyph_rng)

		var expected_dimensions: Vector3i = _extents(layers)
		var expected_cells: int = _non_open_count(layers)
		var validation_errors: Array[String] = LevelParserLib.validate_rows(layers)
		var result: Dictionary = LevelParserLib.parse(layers)

		assert_eq(result["dimensions"], expected_dimensions, "case %d dimensions" % case)
		var cells: Array[Dictionary] = result["cells"]
		assert_eq(cells.size(), expected_cells, "case %d cells" % case)
		assert_eq(result["valid"], validation_errors.is_empty(), "case %d valid" % case)
		assert_eq(result["errors"], validation_errors, "case %d errors" % case)

		var hazards: Array[Dictionary] = result["hazards"]
		for hazard in hazards:
			var entry: Dictionary = hazard
			assert_true(entry.has("kind") and entry.has("cell"), "case %d hazard keys" % case)
			var kind: String = str(entry["kind"])
			assert_true(
				kind == "mine" or kind == "gate" or kind == "silo" or kind == "volcano",
				"case %d hazard kind %s" % [case, kind]
			)

		var replay: Dictionary = LevelParserLib.parse(layers)
		assert_eq(replay, result, "case %d deterministic" % case)

	var orphans_after: int = gut.get_orphan_counter().get_count()
	assert_eq(
		orphans_after,
		orphans_before,
		"fuzz allocated %d orphan(s)" % (orphans_after - orphans_before)
	)


func _extents(layers: Array) -> Vector3i:
	var width: int = 0
	var height: int = 0
	for layer in layers:
		var rows: Array = layer
		height = maxi(height, rows.size())
		for row in rows:
			width = maxi(width, str(row).length())
	return Vector3i(width, height, layers.size())


func _non_open_count(layers: Array) -> int:
	var count: int = 0
	for layer in layers:
		var rows: Array = layer
		for row in rows:
			var row_text: String = str(row)
			for x in range(row_text.length()):
				if row_text.substr(x, 1) != ".":
					count += 1
	return count


func _pick_glyph(rng: SeededRng) -> String:
	var pool: Array[String] = KNOWN_GLYPHS.duplicate()
	if rng.next_int(0, 3) == 0:
		pool.append_array(UNKNOWN_GLYPHS)
	return str(rng.pick(pool))


func _random_layers(shape_rng: SeededRng, glyph_rng: SeededRng) -> Array:
	var layers: Array = []
	var depth: int = shape_rng.next_int(0, 4)
	for z in range(depth):
		var rows: Array = []
		if shape_rng.next_int(0, 9) == 0:
			layers.append(rows)
			continue
		var row_count: int = shape_rng.next_int(1, 4)
		for y in range(row_count):
			var width: int = shape_rng.next_int(1, 6)
			if shape_rng.next_int(0, 4) == 0:
				width = shape_rng.next_int(0, 6)
			var row_text: String = ""
			for x in range(width):
				row_text += _pick_glyph(glyph_rng)
			rows.append(row_text)
		layers.append(rows)
	return layers


func _valid_layers(shape_rng: SeededRng, glyph_rng: SeededRng) -> Array:
	var layers: Array = []
	var depth: int = shape_rng.next_int(1, 3)
	var height: int = shape_rng.next_int(2, 4)
	var width: int = shape_rng.next_int(2, 6)
	var filler: Array[String] = [".", ".", "#", "/", "^", "M", "X", "S", "V"]
	var positions: Array[Vector3i] = []

	for z in range(depth):
		var rows: Array = []
		for y in range(height):
			var row_text: String = ""
			for x in range(width):
				row_text += str(glyph_rng.pick(filler))
				positions.append(Vector3i(x, y, z))
			rows.append(row_text)
		layers.append(rows)

	var spawn_index: int = glyph_rng.next_int(0, positions.size() - 2)
	var goal_index: int = glyph_rng.next_int(spawn_index + 1, positions.size() - 1)
	_set_glyph(layers, positions[spawn_index], "P")
	_set_glyph(layers, positions[goal_index], "G")
	return layers


func _set_glyph(layers: Array, cell: Vector3i, glyph: String) -> void:
	var row_text: String = layers[cell.z][cell.y]
	layers[cell.z][cell.y] = row_text.substr(0, cell.x) + glyph + row_text.substr(cell.x + 1)
