extends Node2D
## Renders the axonometric trench as a neon city carved into the terrain.
## Pure projection math lives in IsoProjection; this script only draws it.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

const STAR_COUNT: int = 96
const DUST_COUNT: int = 48
const PARALLAX_STEP: float = 0.18

var level: LevelGrid = null
var show_grid: bool = false
var parallax_enabled: bool = true
var parallax_depth: float = 0.0
var _palette: String = "default"
var _cached_columns: Array[Vector3i] = []

const FLOOR_COLOR := Color(0.055, 0.13, 0.26, 1.0)
const FLOOR_ALT := Color(0.075, 0.17, 0.32, 1.0)
const FLOOR_EDGE := Color(0.18, 0.62, 0.85, 0.55)
const LANE_LIGHT := Color(0.35, 0.92, 1.0, 0.75)
const WALL_EDGE := Color(0.45, 0.93, 1.0, 0.8)
const WINDOW_COLOR := Color(1.0, 0.78, 0.32, 0.9)
const SKYLINE_COLOR := Color(0.03, 0.07, 0.18, 1.0)
const SKYLINE_WINDOW := Color(0.35, 0.65, 0.95, 0.55)
const GRID_COLOR := Color(0.30, 0.85, 0.95, 0.35)

## Deterministic skyline families: each blocked cell column becomes one of these.
const BUILDING_STYLES: Array[String] = ["spire", "block", "terrace", "arcology", "dome"]
const STYLE_FACE: Array[Color] = [
	Color(0.10, 0.34, 0.48, 1.0),
	Color(0.09, 0.26, 0.40, 1.0),
	Color(0.12, 0.38, 0.50, 1.0),
	Color(0.08, 0.30, 0.46, 1.0),
	Color(0.11, 0.33, 0.44, 1.0),
]
const STYLE_SIDE: Array[Color] = [
	Color(0.05, 0.18, 0.30, 1.0),
	Color(0.04, 0.14, 0.26, 1.0),
	Color(0.06, 0.22, 0.32, 1.0),
	Color(0.04, 0.17, 0.29, 1.0),
	Color(0.05, 0.19, 0.28, 1.0),
]
const STYLE_TOP: Array[Color] = [
	Color(0.34, 0.78, 0.92, 1.0),
	Color(0.26, 0.62, 0.78, 1.0),
	Color(0.40, 0.84, 0.94, 1.0),
	Color(0.30, 0.74, 0.88, 1.0),
	Color(0.36, 0.80, 0.90, 1.0),
]


func setup(grid: LevelGrid) -> void:
	## Attach a level and refresh the drawing.
	level = grid
	_cached_columns = _building_columns() if level != null else []
	queue_redraw()


func set_grid_visible(value: bool) -> void:
	show_grid = value
	queue_redraw()


func set_palette(name: String) -> void:
	## Route all trench colors through the shared palette lookup.
	_palette = name
	modulate = Palette.tint(name)
	queue_redraw()


func set_parallax(enabled: bool, depth: float) -> void:
	## Camera-relative star/dust scroll; reduced motion disables the layer.
	if depth == parallax_depth and enabled == parallax_enabled:
		return
	parallax_enabled = enabled
	parallax_depth = depth
	queue_redraw()


func _color(role: String) -> Color:
	return Palette.color(_palette, role)


func _draw() -> void:
	if level == null:
		return
	var dims: Vector3i = level.dimensions()
	if parallax_enabled:
		_draw_parallax(dims)
	_draw_skyline(dims)
	_draw_floor(dims)
	for column in _cached_columns:
		_draw_building(column)
	if show_grid:
		_draw_grid_guides(dims)


func _draw_parallax(dims: Vector3i) -> void:
	## Deterministic star/dust field anchored to camera depth, drawn behind all
	## geometry.  The two layers scroll at different rates for depth parallax.
	var offset: float = parallax_depth * PARALLAX_STEP
	for i in range(STAR_COUNT + DUST_COUNT):
		var star: bool = i < STAR_COUNT
		var index: float = float(i if star else i - STAR_COUNT)
		var total: float = float(STAR_COUNT if star else DUST_COUNT)
		var rate: float = 0.35 if star else 0.75
		var span: float = float(dims.x + 24) * Iso.TILE_HALF_WIDTH
		var span_y: float = 480.0
		var x: float = fmod(index * 97.13 + offset * rate * 14.0, span) - span * 0.5
		var y: float = fmod(index * 41.77 + offset * rate * 6.0, span_y)
		var alpha: float = 0.35 if star else 0.14
		var color: Color = _color("wall_edge")
		color.a = alpha
		if star:
			draw_circle(Vector2(x, y), 0.8 + fmod(index, 3.0) * 0.35, color)
		else:
			draw_line(Vector2(x, y), Vector2(x - 6.0, y + 2.0), color, 1.0)


func _draw_floor(dims: Vector3i) -> void:
	for z in range(dims.z):
		for x in range(dims.x):
			var center: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var color: Color = _color("floor") if (x + z) % 2 == 0 \
				else FLOOR_ALT
			_draw_diamond(center, color)
			if x == 1 or x == dims.x - 2:
				draw_line(center, center + Vector2(0.0, Iso.TILE_HALF_HEIGHT * 0.5),
					_color("player"), 1.5)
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


func _building_style(cell: Vector3i) -> int:
	## Stable pseudo-random family selection so a column never flickers between types.
	return absi(cell.x * 13 + cell.z * 7 + cell.x * cell.z) % BUILDING_STYLES.size()


func _draw_building(cell: Vector3i) -> void:
	var style: int = _building_style(cell)
	var base: Vector2 = Iso.project(Vector3(float(cell.x), 0.0, float(cell.z)))
	var height: float = float(cell.y + 1)
	var face: Color = STYLE_FACE[style]
	var side: Color = STYLE_SIDE[style]
	var roof: Color = STYLE_TOP[style]
	match style:
		0:
			_draw_spire(base, height, cell, face, side, roof)
		1:
			_draw_block(base, height, cell, face, side, roof)
		2:
			_draw_terrace(base, height, cell, face, side, roof)
		3:
			_draw_arcology(base, height, cell, face, side, roof)
		_:
			_draw_dome(base, height, cell, face, side, roof)


func _draw_prism(
		base: Vector2,
		height: float,
		width_scale: float,
		face: Color,
		side: Color,
		roof: Color,
		cell: Vector3i,
		rows: int) -> Vector2:
	## Draw one extruded isometric box and return its top-center point.
	var hw: float = Iso.TILE_HALF_WIDTH * width_scale
	var hh: float = Iso.TILE_HALF_HEIGHT * width_scale
	var top: Vector2 = base + Vector2(0.0, -Iso.TILE_VERTICAL * height)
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
	draw_colored_polygon(left, face)
	draw_colored_polygon(right, side)
	draw_polyline(left, WALL_EDGE, 1.0, true)
	draw_polyline(right, WALL_EDGE.darkened(0.3), 1.0, true)
	_draw_diamond(top, roof)
	_draw_windows(top, base, hw, hh, rows, cell)
	return top


func _draw_windows(
		top: Vector2,
		base: Vector2,
		hw: float,
		hh: float,
		rows: int,
		cell: Vector3i) -> void:
	for row in range(maxi(rows, 0)):
		var t: float = (float(row) + 0.55) / float(maxi(rows, 1))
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


func _draw_spire(
		base: Vector2, height: float, cell: Vector3i,
		face: Color, side: Color, roof: Color) -> void:
	var top: Vector2 = _draw_prism(
		base, height + 1.2, 0.55, face, side, roof, cell, int(height) + 1)
	draw_line(top, top + Vector2(0.0, -20.0), WALL_EDGE, 2.0)
	draw_circle(top + Vector2(0.0, -21.0), 2.5, Color(1.0, 0.35, 0.30, 0.95))


func _draw_block(
		base: Vector2, height: float, cell: Vector3i,
		face: Color, side: Color, roof: Color) -> void:
	var top: Vector2 = _draw_prism(base, height, 1.0, face, side, roof, cell, int(height))
	draw_line(top + Vector2(-Iso.TILE_HALF_WIDTH * 0.6, 4.0),
		top + Vector2(Iso.TILE_HALF_WIDTH * 0.6, 4.0), WALL_EDGE, 1.0)
	draw_rect(Rect2(top + Vector2(-10.0, -7.0), Vector2(10.0, 5.0)),
		roof.darkened(0.25), true)
	draw_rect(Rect2(top + Vector2(3.0, -4.0), Vector2(8.0, 4.0)),
		roof.darkened(0.35), true)


func _draw_terrace(
		base: Vector2, height: float, cell: Vector3i,
		face: Color, side: Color, roof: Color) -> void:
	var mid: Vector2 = _draw_prism(
		base, height, 0.95, face, side, roof, cell, int(height))
	_draw_prism(mid, 1.0, 0.55, face.lightened(0.08), side, roof, cell, 1)
	draw_line(mid + Vector2(-14.0, 2.0), mid + Vector2(14.0, 2.0), WALL_EDGE, 1.0)


func _draw_arcology(
		base: Vector2, height: float, cell: Vector3i,
		face: Color, side: Color, roof: Color) -> void:
	var left_top: Vector2 = _draw_prism(
		base + Vector2(-12.0, 0.0), height, 0.48, face, side, roof, cell, int(height))
	var right_top: Vector2 = _draw_prism(
		base + Vector2(12.0, 0.0), height - 0.6, 0.48,
		face.darkened(0.08), side, roof, cell, maxi(int(height) - 1, 1))
	var bridge_y: float = minf(left_top.y, right_top.y) + 14.0
	draw_line(base + Vector2(-18.0, bridge_y - base.y),
		base + Vector2(18.0, bridge_y - base.y), WALL_EDGE, 3.0)
	draw_line(left_top, left_top + Vector2(0.0, -10.0), WALL_EDGE, 1.0)


func _draw_dome(
		base: Vector2, height: float, cell: Vector3i,
		face: Color, side: Color, roof: Color) -> void:
	var top: Vector2 = _draw_prism(base, height, 0.9, face, side, roof, cell, int(height))
	var radius: float = Iso.TILE_HALF_WIDTH * 0.62
	var dome := PackedVector2Array([top + Vector2(-radius, 0.0)])
	for i in range(9):
		var angle: float = PI + PI * float(i) / 8.0
		dome.append(top + Vector2(cos(angle) * radius, sin(angle) * radius * 0.7))
	dome.append(top + Vector2(radius, 0.0))
	draw_colored_polygon(dome, roof.darkened(0.15))
	draw_polyline(dome, WALL_EDGE, 1.0, true)
	draw_line(top + Vector2(0.0, -radius * 0.7),
		top + Vector2(0.0, -radius * 0.7 - 12.0), WALL_EDGE, 1.0)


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
