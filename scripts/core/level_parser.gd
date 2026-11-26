class_name LevelParser
extends RefCounted
## Authored ASCII legend and parser for Phase 4 layered levels.
##
## `layers` is indexed as `layers[z][y][x]`: each z-slice is an array of row
## strings, and each character is one cell.  Validation is deliberately strict
## so authored levels are rectangular, fully labelled, and free of unknown
## glyphs.  Parsing still returns a complete result for invalid input so tools
## can report every problem in one pass.

const LEGEND := {
	".": "open",
	"#": "solid",
	"/": "low_wall",
	"^": "high_wall",
	"M": "mine",
	"X": "gate",
	"S": "silo",
	"V": "volcano",
	"P": "spawn",
	"G": "goal",
}

const OPEN_GLYPH: String = "."
const SPAWN_GLYPH: String = "P"
const GOAL_GLYPH: String = "G"
const SPAWN_KIND: String = "spawn"
const GOAL_KIND: String = "goal"
const MINE_KIND: String = "mine"
const GATE_KIND: String = "gate"
const SILO_KIND: String = "silo"
const VOLCANO_KIND: String = "volcano"


static func legend() -> Dictionary:
	## Return a deep copy so callers cannot mutate the authored legend.
	return LEGEND.duplicate(true)


static func validate_rows(layers: Array) -> Array[String]:
	## Return deterministic error strings for malformed layered ASCII input.
	var errors: Array[String] = []
	if layers.is_empty():
		errors.append("no layers: expected at least one z-slice")
		return errors

	var expected_width: int = -1
	var expected_height: int = -1
	var spawn_cells: Array[Vector3i] = []
	var goal_cells: Array[Vector3i] = []

	for z in range(layers.size()):
		var rows: Array = layers[z]
		if _is_empty_slice(rows):
			errors.append("empty slice at z=%d" % z)
		if expected_height == -1 and not rows.is_empty():
			expected_height = rows.size()
		elif not rows.is_empty() and rows.size() != expected_height:
			errors.append(
				"ragged slice at z=%d: height %d != %d" % [z, rows.size(), expected_height]
			)
		for y in range(rows.size()):
			var row_text: String = str(rows[y])
			if expected_width == -1:
				expected_width = row_text.length()
			elif row_text.length() != expected_width:
				errors.append(
					"ragged row at z=%d,y=%d: width %d != %d"
					% [z, y, row_text.length(), expected_width]
				)
			for x in range(row_text.length()):
				var glyph: String = row_text.substr(x, 1)
				if not LEGEND.has(glyph):
					errors.append("unknown glyph '%s' at x=%d,y=%d,z=%d" % [glyph, x, y, z])
				elif glyph == SPAWN_GLYPH:
					spawn_cells.append(Vector3i(x, y, z))
				elif glyph == GOAL_GLYPH:
					goal_cells.append(Vector3i(x, y, z))

	_append_marker_errors(errors, "spawn", SPAWN_GLYPH, spawn_cells)
	_append_marker_errors(errors, "goal", GOAL_GLYPH, goal_cells)
	return errors


static func parse(layers: Array) -> Dictionary:
	## Parse layered ASCII into cells, hazards, spawn and goal.
	##
	## The result always contains every key.  For repeated markers the first
	## occurrence in (z, y, x) scan order wins; missing markers stay at ZERO.
	var errors: Array[String] = validate_rows(layers)
	var width: int = 0
	var height: int = 0
	var depth: int = layers.size()
	for layer in layers:
		var layer_rows: Array = layer
		height = maxi(height, layer_rows.size())
		for row in layer_rows:
			width = maxi(width, str(row).length())

	var cells: Array[Dictionary] = []
	var hazards: Array[Dictionary] = []
	var spawn: Vector3i = Vector3i.ZERO
	var goal: Vector3i = Vector3i.ZERO
	var spawn_found: bool = false
	var goal_found: bool = false

	for z in range(depth):
		var rows: Array = layers[z]
		for y in range(rows.size()):
			var row_text: String = str(rows[y])
			for x in range(row_text.length()):
				var glyph: String = row_text.substr(x, 1)
				if glyph == OPEN_GLYPH:
					continue
				var cell: Vector3i = Vector3i(x, y, z)
				var kind: String = str(LEGEND.get(glyph, glyph))
				cells.append({"cell": cell, "kind": kind})
				if kind == MINE_KIND or kind == GATE_KIND \
						or kind == SILO_KIND or kind == VOLCANO_KIND:
					hazards.append({"kind": kind, "cell": cell})
				elif kind == SPAWN_KIND and not spawn_found:
					spawn = cell
					spawn_found = true
				elif kind == GOAL_KIND and not goal_found:
					goal = cell
					goal_found = true

	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"dimensions": Vector3i(width, height, depth),
		"cells": cells,
		"hazards": hazards,
		"spawn": spawn,
		"goal": goal,
	}


static func _is_empty_slice(rows: Array) -> bool:
	if rows.is_empty():
		return true
	for row in rows:
		if str(row).length() > 0:
			return false
	return true


static func _append_marker_errors(
	errors: Array[String], label: String, glyph: String, cells: Array[Vector3i]
) -> void:
	if cells.is_empty():
		errors.append("missing %s glyph '%s'" % [label, glyph])
		return
	if cells.size() == 1:
		return
	var first: Vector3i = cells[0]
	var last: Vector3i = cells[cells.size() - 1]
	errors.append(
		"multiple %s glyphs '%s': found %d (first at x=%d,y=%d,z=%d; last at x=%d,y=%d,z=%d)"
		% [label, glyph, cells.size(), first.x, first.y, first.z, last.x, last.y, last.z]
	)
