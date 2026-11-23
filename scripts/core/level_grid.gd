class_name LevelGrid
extends RefCounted
## Blocked-cell map for a level, built from layered ASCII slices.
##
## A level is `layers[z][y][x]`: each character of a row is one lateral cell.
## Any character equal to `wall_glyph` is solid; everything else is open.

const DEFAULT_WALL_GLYPH: String = "#"

var width: int = 0
var height: int = 0
var depth: int = 0
var _blocked: Dictionary = {}


static func from_ascii(layers: Array, wall_glyph: String = DEFAULT_WALL_GLYPH) -> LevelGrid:
	## Parse layered ASCII rows into a LevelGrid.  Ragged rows are padded with
	## open space so callers do not have to pre-align every string.
	var level: LevelGrid = LevelGrid.new()
	level.depth = layers.size()
	var widest: int = 0
	for layer in layers:
		widest = maxi(widest, layer.size())
		level.height = maxi(level.height, layer.size())
	for z in range(level.depth):
		var layer: Array = layers[z]
		for y in range(layer.size()):
			var row: String = layer[y]
			widest = maxi(widest, row.length())
			for x in range(row.length()):
				if row.substr(x, 1) == wall_glyph:
					level.set_blocked(Vector3i(x, y, z), true)
	level.width = widest
	return level


func is_blocked(cell: Vector3i) -> bool:
	return _blocked.get(cell, false)


func set_blocked(cell: Vector3i, blocked: bool) -> void:
	## Add or remove a wall at a single cell.
	if blocked:
		_blocked[cell] = true
	else:
		_blocked.erase(cell)


func dimensions() -> Vector3i:
	## Grid extents as (width, height, depth).
	return Vector3i(width, height, depth)


func wall_cells() -> Array[Vector3i]:
	## All solid cells in deterministic order.
	var cells: Array[Vector3i] = []
	for cell in _blocked.keys():
		cells.append(cell)
	cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.z != b.z:
			return a.z < b.z
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return cells
