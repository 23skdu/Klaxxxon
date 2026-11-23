extends Node2D
## Renders the axonometric trench floor and walls from a LevelGrid.
## Pure projection math lives in IsoIso; this script only draws it.

const Iso = preload("res://scripts/core/iso_projection.gd")

var level: LevelGrid = null
var show_grid: bool = false

const FLOOR_COLOR := Color(0.07, 0.16, 0.30, 1.0)
const FLOOR_ALT := Color(0.09, 0.20, 0.36, 1.0)
const WALL_COLOR := Color(0.10, 0.42, 0.52, 1.0)
const WALL_TOP := Color(0.35, 0.78, 0.88, 1.0)
const GRID_COLOR := Color(0.30, 0.85, 0.95, 0.35)


func setup(grid: LevelGrid) -> void:
	## Attach a level and refresh the drawing.
	level = grid
	queue_redraw()


func set_grid_visible(value: bool) -> void:
	show_grid = value
	queue_redraw()


func _draw() -> void:
	if level == null:
		return
	var dims: Vector3i = level.dimensions()
	for z in range(dims.z):
		for x in range(dims.x):
			var center: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var color: Color = FLOOR_COLOR if (x + z) % 2 == 0 else FLOOR_ALT
			_draw_diamond(center, color)
	for cell in level.wall_cells():
		_draw_wall(cell)
	if show_grid:
		_draw_grid_guides(dims)


func _draw_diamond(center: Vector2, color: Color) -> void:
	var hw: float = Iso.TILE_HALF_WIDTH
	var hh: float = Iso.TILE_HALF_HEIGHT
	var points := PackedVector2Array([
		center + Vector2(0.0, -hh),
		center + Vector2(hw, 0.0),
		center + Vector2(0.0, hh),
		center + Vector2(-hw, 0.0),
	])
	draw_colored_polygon(points, color)


func _draw_wall(cell: Vector3i) -> void:
	var base: Vector2 = Iso.project(Vector3(cell))
	var top: Vector2 = base + Vector2(0.0, -Iso.TILE_VERTICAL)
	var hw: float = Iso.TILE_HALF_WIDTH
	var hh: float = Iso.TILE_HALF_HEIGHT
	var left := PackedVector2Array([
		base + Vector2(-hw, 0.0),
		base + Vector2(0.0, hh),
		top + Vector2(0.0, hh),
		top + Vector2(-hw, 0.0),
	])
	var right := PackedVector2Array([
		base + Vector2(0.0, hh),
		base + Vector2(hw, 0.0),
		top + Vector2(hw, 0.0),
		top + Vector2(0.0, hh),
	])
	draw_colored_polygon(left, WALL_COLOR)
	draw_colored_polygon(right, WALL_COLOR.darkened(0.25))
	_draw_diamond(top, WALL_TOP)


func _draw_grid_guides(dims: Vector3i) -> void:
	for z in range(dims.z):
		for x in range(dims.x):
			var p: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var label: String = "%d,%d:%d" % [x, z, int(Iso.depth_key(Vector3(float(x), 0.0, float(z))))]
			draw_string(ThemeDB.fallback_font, p + Vector2(-24.0, 3.0), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 7, GRID_COLOR)
