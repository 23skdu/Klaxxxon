extends Node2D
## Renders the axonometric trench backdrop: multi-plane DoF parallax stars,
## far-to-near atmospheric skyline, and cached static trench floor.
##
## Static geometry (skyline, floor diamonds, cross-slices, grid guides) lives
## inside a Godot 4.7.2 `CanvasGroup` child layer that only redraws when the
## level, palette, or grid overlay changes—never during frame-to-frame parallax
## scrolling.  3D walls/buildings are depth-sorted in `BattlefieldView` so they
## accurately occlude and are occluded by the ship, enemies, and missiles.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

const STAR_COUNT: int = 108
const DUST_COUNT: int = 54
const PARALLAX_STEP: float = 0.18

const FLOOR_ALT := Color(0.075, 0.17, 0.32, 1.0)
const FLOOR_EDGE := Color(0.18, 0.62, 0.85, 0.55)
const SKYLINE_COLOR := Color(0.03, 0.07, 0.18, 1.0)
const SKYLINE_WINDOW := Color(0.35, 0.65, 0.95, 0.55)
const HORIZON_HAZE := Color(0.05, 0.10, 0.22, 1.0)
const GRID_COLOR := Color(0.30, 0.85, 0.95, 0.35)

var level: LevelGrid = null
var show_grid: bool = false
var parallax_enabled: bool = true
var parallax_depth: float = 0.0
var _palette: String = "default"
var _static_group: CanvasGroup = null
var _static_layer: Node2D = null


func _ready() -> void:
	_static_group = CanvasGroup.new()
	_static_group.name = "StaticTrenchGroup"
	add_child(_static_group)
	_static_layer = Node2D.new()
	_static_layer.name = "StaticTrenchLayer"
	_static_layer.draw.connect(_draw_static_layer)
	_static_group.add_child(_static_layer)
	if level != null:
		_static_layer.queue_redraw()


func _exit_tree() -> void:
	if _static_layer != null and is_instance_valid(_static_layer):
		if _static_layer.draw.is_connected(_draw_static_layer):
			_static_layer.draw.disconnect(_draw_static_layer)
	_static_layer = null
	_static_group = null
	level = null


func setup(grid: LevelGrid) -> void:
	## Attach a level and refresh the cached static trench layer.
	level = grid
	_redraw_static()
	queue_redraw()


func set_grid_visible(value: bool) -> void:
	if show_grid == value:
		return
	show_grid = value
	_redraw_static()


func set_palette(palette_name: String) -> void:
	## Route all trench colors through the shared palette lookup.
	_palette = palette_name
	modulate = Palette.tint(palette_name)
	_redraw_static()
	queue_redraw()


func set_parallax(enabled: bool, depth: float) -> void:
	## Camera-relative star/dust scroll; reduced motion disables the layer.
	## Only redraws the lightweight parallax pass; static floor/skyline stay cached.
	if is_equal_approx(depth, parallax_depth) and enabled == parallax_enabled:
		return
	parallax_enabled = enabled
	parallax_depth = depth
	queue_redraw()


func _redraw_static() -> void:
	if _static_layer != null and is_instance_valid(_static_layer):
		_static_layer.queue_redraw()
	else:
		queue_redraw()


func _color(role: String) -> Color:
	return Palette.color(_palette, role)


func _draw() -> void:
	if level == null:
		return
	var dims: Vector3i = level.dimensions()
	if parallax_enabled:
		_draw_parallax(dims)
	# Standalone fallback if drawn outside the scene tree before _ready().
	if _static_layer == null:
		_draw_static_on(self, dims)


func _draw_static_layer() -> void:
	if level == null or _static_layer == null:
		return
	_draw_static_on(_static_layer, level.dimensions())


func _draw_static_on(canvas: CanvasItem, dims: Vector3i) -> void:
	_draw_skyline(canvas, dims)
	_draw_floor(canvas, dims)
	if show_grid:
		_draw_grid_guides(canvas, dims)


func _draw_parallax(dims: Vector3i) -> void:
	## Multi-plane depth-of-field star and dust field spanning the full camera
	## envelope (including upper-right horizon sky).
	var offset: float = parallax_depth * PARALLAX_STEP
	var min_x: float = -240.0
	var span_x: float = float(dims.x + 28) * Iso.TILE_HALF_WIDTH + 320.0
	var min_y: float = -480.0
	var span_y: float = 820.0
	var base_color: Color = _color("wall_edge")
	for i in range(STAR_COUNT + DUST_COUNT):
		var star: bool = i < STAR_COUNT
		var index: float = float(i if star else i - STAR_COUNT)
		var plane: int = i % 3
		var rate: float = (0.20 + float(plane) * 0.16) if star else (0.55 + float(plane) * 0.20)
		var x: float = min_x + fposmod(index * 97.13 - offset * rate * 18.0, span_x)
		var y: float = min_y + fposmod(index * 53.71 + offset * rate * 9.0, span_y)
		var dof_alpha: float = (0.16 + float(plane) * 0.11) if star else (0.09 + float(plane) * 0.05)
		var color: Color = base_color.lerp(HORIZON_HAZE, (2.0 - float(plane)) * 0.25)
		color.a = dof_alpha
		if star:
			var radius: float = 0.7 + float(plane) * 0.45
			draw_circle(Vector2(x, y), radius, color)
		else:
			var streak: float = 4.0 + float(plane) * 3.0
			draw_line(Vector2(x, y), Vector2(x - streak, y + streak * 0.45), color, 1.0)


func _draw_floor(canvas: CanvasItem, dims: Vector3i) -> void:
	for z in range(dims.z - 1, -1, -1):
		var depth_t: float = clampf(float(z) / float(maxi(dims.z, 1)) * 0.28, 0.0, 0.28)
		for x in range(dims.x):
			var center: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var base: Color = _color("floor") if (x + z) % 2 == 0 else FLOOR_ALT
			var color: Color = base.lerp(HORIZON_HAZE, depth_t)
			_draw_diamond(canvas, center, color)
			if x == 1 or x == dims.x - 2:
				var guide: Color = _color("player").lerp(HORIZON_HAZE, depth_t * 0.8)
				canvas.draw_line(center, center + Vector2(0.0, Iso.TILE_HALF_HEIGHT * 0.5),
					guide, 1.5)
	# Faint cross-slices give the trench a clear sense of forward depth intervals.
	for z in range(dims.z, -1, -1):
		var start: Vector2 = Iso.project(Vector3(0.0, 0.0, float(z)))
		var finish: Vector2 = Iso.project(Vector3(float(dims.x), 0.0, float(z)))
		var slice_t: float = clampf(float(z) / float(maxi(dims.z, 1)) * 0.35, 0.0, 0.35)
		var slice_color: Color = FLOOR_EDGE.lerp(HORIZON_HAZE, slice_t)
		canvas.draw_line(start, finish, slice_color, 1.0)


func _draw_skyline(canvas: CanvasItem, dims: Vector3i) -> void:
	## Distant silhouettes rendered strictly far-to-near (band 2 -> band 0) with
	## atmospheric Depth-of-Field haze so horizon layers separate cleanly.
	for band in range(2, -1, -1):
		var depth: float = float(dims.z + 2 + band * 3)
		var haze: float = float(band) * 0.30
		var fill: Color = SKYLINE_COLOR.lerp(HORIZON_HAZE, haze)
		fill.a = 0.92 - haze * 0.28
		var rim: Color = Color(0.12, 0.30, 0.55, 0.65 - haze * 0.40).lerp(HORIZON_HAZE, haze * 0.6)
		var win_color: Color = SKYLINE_WINDOW.lerp(HORIZON_HAZE, haze * 0.75)
		win_color.a = maxf(0.12, SKYLINE_WINDOW.a * (1.0 - haze * 0.75))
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
			canvas.draw_colored_polygon(outline, fill)
			canvas.draw_polyline(outline, rim, 1.0, true)
			var rows: int = int(height * 1.4)
			for row in range(rows):
				var p: Vector2 = top.lerp(base, (float(row) + 0.7) / float(maxi(rows, 1)))
				if sin(float(x) * 3.0 + float(row) * 7.0 + depth) > -0.2:
					canvas.draw_line(p + Vector2(-hw * 0.55, 0.0),
						p + Vector2(-hw * 0.15, 0.0), win_color, 2.0)


func _draw_diamond(canvas: CanvasItem, center: Vector2, color: Color) -> void:
	var hw: float = Iso.TILE_HALF_WIDTH
	var hh: float = Iso.TILE_HALF_HEIGHT
	var points := PackedVector2Array([
		center + Vector2(0.0, -hh),
		center + Vector2(hw, 0.0),
		center + Vector2(0.0, hh),
		center + Vector2(-hw, 0.0),
	])
	canvas.draw_colored_polygon(points, color)


func _draw_grid_guides(canvas: CanvasItem, dims: Vector3i) -> void:
	for z in range(dims.z):
		for x in range(dims.x):
			var p: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var label: String = "%d,%d:%d" % [
				x, z, int(Iso.depth_key(Vector3(float(x), 0.0, float(z)))),
			]
			canvas.draw_string(ThemeDB.fallback_font, p + Vector2(-24.0, 3.0),
				label, HORIZONTAL_ALIGNMENT_CENTER, -1, 7, GRID_COLOR)
