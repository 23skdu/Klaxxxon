extends Node2D
## Renders the axonometric trench as a neon city carved into the terrain.
## Pure projection math lives in IsoProjection; this script only draws it.

const Iso = preload("res://scripts/core/iso_projection.gd")

var level: LevelGrid = null
var show_grid: bool = false

const FLOOR_COLOR := Color(0.055, 0.13, 0.26, 1.0)
const FLOOR_ALT := Color(0.075, 0.17, 0.32, 1.0)
const FLOOR_EDGE := Color(0.18, 0.62, 0.85, 0.55)
const LANE_LIGHT := Color(0.35, 0.92, 1.0, 0.75)
const WALL_COLOR := Color(0.08, 0.30, 0.42, 1.0)
const WALL_SIDE := Color(0.05, 0.18, 0.30, 1.0)
const WALL_TOP := Color(0.30, 0.72, 0.86, 1.0)
const WALL_EDGE := Color(0.45, 0.93, 1.0, 0.8)
const WINDOW_COLOR := Color(1.0, 0.78, 0.32, 0.9)
const SKYLINE_COLOR := Color(0.03, 0.07, 0.18, 1.0)
const SKYLINE_WINDOW := Color(0.35, 0.65, 0.95, 0.55)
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
	_draw_skyline(dims)
	_draw_floor(dims)
	for column in _building_columns():
		_draw_building(column)
	if show_grid:
		_draw_grid_guides(dims)


func _draw_floor(dims: Vector3i) -> void:
	for z in range(dims.z):
		for x in range(dims.x):
			var center: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var color: Color = FLOOR_COLOR if (x + z) % 2 == 0 else FLOOR_ALT
			_draw_diamond(center, color)
			if x == 1 or x == dims.x - 2:
				draw_line(center, center + Vector2(0.0, Iso.TILE_HALF_HEIGHT * 0.5),
					LANE_LIGHT, 1.5)
	# Faint cross-slices give the trench a sense of forward speed.
	for z in range(dims.z + 1):
		var start: Vector2 = Iso.project(Vector3(0.0, 0.0, float(z)))
		var finish: Vector2 = Iso.project(Vector3(float(dims.x), 0.0, float(z)))
		draw_line(start, finish, FLOOR_EDGE, 1.0)


func _draw_skyline(dims: Vector3i) -> void:
	## Distant silhouettes sit beyond the goal plane and scroll with the camera.
	for band in range(3):
		var depth: float = float(dims.z + 2 + band * 3)
		for x in range(-6, dims.x + 6):
			var noise: float = absf(sin(float(x) * 12.9898 + depth * 78.233))
			var height: float = 1.8 + noise * 5.0
			var base: Vector2 = Iso.project(Vector3(float(x), 0.0, depth))
			var top: Vector2 = base + Vector2(0.0, -height * Iso.TILE_VERTICAL * 0.7)
			var hw: float = Iso.TILE_HALF_WIDTH * 0.8
			var outline := PackedVector2Array([
				base + Vector2(-hw, 0.0), base + Vector2(hw, 0.0),
				top + Vector2(hw, 0.0), top + Vector2(-hw, 0.0),
			])
			draw_colored_polygon(outline, SKYLINE_COLOR)
			draw_polyline(outline, Color(0.12, 0.30, 0.55, 0.7), 1.0, true)
			var rows: int = int(height * 1.4)
			for row in range(rows):
				var p: Vector2 = top.lerp(base, (float(row) + 0.7) / float(maxi(rows, 1)))
				if sin(float(x) * 3.0 + float(row) * 7.0 + depth) > -0.2:
					draw_line(p + Vector2(-hw * 0.55, 0.0),
						p + Vector2(-hw * 0.15, 0.0), SKYLINE_WINDOW, 2.0)


func _building_columns() -> Array[Vector3i]:
	## Collapse stacked wall cells into one tower per (x, z) column.
	var heights: Dictionary = {}
	for cell in level.wall_cells():
		var key: Vector2i = Vector2i(cell.x, cell.z)
		heights[key] = maxi(int(heights.get(key, -1)), cell.y)
	var columns: Array[Vector3i] = []
	for key in heights.keys():
		columns.append(Vector3i(key.x, int(heights[key]), key.y))
	columns.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.z != b.z:
			return a.z < b.z
		return a.x < b.x
	)
	return columns


func _draw_building(cell: Vector3i) -> void:
	var height: int = cell.y + 1
	var base: Vector2 = Iso.project(Vector3(float(cell.x), 0.0, float(cell.z)))
	var top: Vector2 = base + Vector2(0.0, -Iso.TILE_VERTICAL * float(height))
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
	draw_colored_polygon(right, WALL_SIDE)
	draw_polyline(left, WALL_EDGE, 1.0, true)
	draw_polyline(right, WALL_EDGE.darkened(0.25), 1.0, true)
	_draw_diamond(top, WALL_TOP)

	# Lit windows on both visible faces.
	for row in range(height):
		var t: float = (float(row) + 0.55) / float(height)
		var left_a: Vector2 = top.lerp(base + Vector2(-hw, 0.0), t)
		var left_b: Vector2 = (top + Vector2(0.0, hh)).lerp(base + Vector2(0.0, hh), t)
		var right_a: Vector2 = (top + Vector2(0.0, hh)).lerp(base + Vector2(0.0, hh), t)
		var right_b: Vector2 = (top + Vector2(hw, 0.0)).lerp(base + Vector2(hw, 0.0), t)
		for column in range(3):
			var u: float = 0.22 + float(column) * 0.28
			var lit: bool = sin(float(cell.x) * 4.1 + float(cell.z) * 9.7
				+ float(row) * 2.3 + float(column) * 5.9) > -0.1
			if not lit:
				continue
			var lp: Vector2 = left_a.lerp(left_b, u)
			var rp: Vector2 = right_a.lerp(right_b, u)
			draw_line(lp, lp + Vector2(4.0, 0.0), WINDOW_COLOR, 2.0)
			draw_line(rp, rp + Vector2(-4.0, 0.0), WINDOW_COLOR.darkened(0.15), 2.0)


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


func _draw_grid_guides(dims: Vector3i) -> void:
	for z in range(dims.z):
		for x in range(dims.x):
			var p: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var label: String = "%d,%d:%d" % [x, z, int(Iso.depth_key(Vector3(float(x), 0.0, float(z))))]
			draw_string(ThemeDB.fallback_font, p + Vector2(-24.0, 3.0), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 7, GRID_COLOR)
