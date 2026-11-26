extends Node2D
## Renders the axonometric trench backdrop: deep-space gradient, multi-plane
## DoF parallax stars/embers, far-horizon isometric skyline, and cached static
## trench floor.
##
## Static geometry (backdrop, skyline, floor diamonds, cross-slices, grid guides)
## lives inside a Godot 4.7.2 `CanvasGroup` child layer that only redraws when
## the level, theme, palette, or grid overlay changes—never during frame-to-frame
## parallax scrolling.  3D walls and buildings are depth-sorted per-voxel in
## `BattlefieldView` so they accurately occlude and are occluded by the fighter.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

const STAR_COUNT: int = 120
const DUST_COUNT: int = 56
const PARALLAX_STEP: float = 0.18

const SPACE_VOID := Color(0.02, 0.03, 0.08, 1.0)
const VOLCANIC_VOID := Color(0.07, 0.02, 0.02, 1.0)
const FLOOR_ALT := Color(0.065, 0.145, 0.28, 1.0)
const FLOOR_EDGE := Color(0.16, 0.56, 0.80, 0.50)
const VOLCANIC_FLOOR_A := Color(0.11, 0.055, 0.05, 1.0)
const VOLCANIC_FLOOR_B := Color(0.15, 0.075, 0.06, 1.0)
const VOLCANIC_LAVA_EDGE := Color(1.0, 0.36, 0.08, 0.65)
const SKYLINE_COLOR := Color(0.04, 0.08, 0.19, 1.0)
const SKYLINE_VOLCANIC := Color(0.16, 0.05, 0.04, 1.0)
const SKYLINE_WINDOW := Color(0.32, 0.62, 0.92, 0.42)
const HORIZON_HAZE := Color(0.05, 0.10, 0.22, 1.0)
const VOLCANIC_HAZE := Color(0.24, 0.07, 0.04, 1.0)
const GRID_COLOR := Color(0.30, 0.85, 0.95, 0.35)

var level: LevelGrid = null
var show_grid: bool = false
var parallax_enabled: bool = true
var parallax_depth: float = 0.0
var _palette: String = "default"
var _theme: String = "trench"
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


func set_theme(theme_name: String) -> void:
	## Switch backdrop and floor styling ("trench" or "volcanic").
	var normalized: String = "volcanic" if theme_name == "volcanic" else "trench"
	if _theme == normalized:
		return
	_theme = normalized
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


func _haze() -> Color:
	return VOLCANIC_HAZE if _theme == "volcanic" else HORIZON_HAZE


func _draw() -> void:
	if level == null:
		return
	var dims: Vector3i = level.dimensions()
	_draw_backdrop(self, dims)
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
	_draw_horizon_glow(canvas, dims)
	_draw_skyline(canvas, dims)
	_draw_floor(canvas, dims)
	if show_grid:
		_draw_grid_guides(canvas, dims)


func _draw_backdrop(canvas: CanvasItem, dims: Vector3i) -> void:
	## Deep-space or volcanic-ash canvas fill so camera margins never expose grey.
	var void_color: Color = VOLCANIC_VOID if _theme == "volcanic" else SPACE_VOID
	var span_x: float = float(dims.x + dims.z + 36) * Iso.TILE_HALF_WIDTH + 960.0
	canvas.draw_rect(Rect2(-640.0, -760.0, span_x, 1680.0), void_color, true)


func _draw_horizon_glow(canvas: CanvasItem, dims: Vector3i) -> void:
	## Soft atmospheric Depth-of-Field glow strictly behind the far `+z` horizon.
	var far_left: Vector2 = Iso.project(Vector3(-2.0, 0.0, float(dims.z + 1)))
	var far_right: Vector2 = Iso.project(Vector3(float(dims.x + 2), 0.0, float(dims.z + 1)))
	var haze: Color = _haze()
	for band in range(3, 0, -1):
		var lift: float = float(band) * 44.0
		var glow := Color(haze.r, haze.g, haze.b, 0.24 / float(band))
		var strip := PackedVector2Array([
			far_left + Vector2(-40.0, 18.0),
			far_right + Vector2(40.0, 18.0),
			far_right + Vector2(60.0, -lift),
			far_left + Vector2(-60.0, -lift),
		])
		canvas.draw_colored_polygon(strip, glow)


func _draw_parallax(dims: Vector3i) -> void:
	## Multi-plane depth-of-field starfield (or volcanic embers) spanning the
	## full camera envelope with far-plane dimming and near-plane crispness.
	var offset: float = parallax_depth * PARALLAX_STEP
	var min_x: float = -360.0
	var span_x: float = float(dims.x + dims.z + 24) * Iso.TILE_HALF_WIDTH + 720.0
	var min_y: float = -540.0
	var span_y: float = 1040.0
	var base_color: Color = _color("lava_glow") if _theme == "volcanic" else _color("wall_edge")
	var haze: Color = _haze()
	for i in range(STAR_COUNT + DUST_COUNT):
		var star: bool = i < STAR_COUNT
		var index: float = float(i if star else i - STAR_COUNT)
		var plane: int = i % 3
		var rate: float = (0.18 + float(plane) * 0.16) if star else (0.52 + float(plane) * 0.20)
		var x: float = min_x + fposmod(index * 97.13 - offset * rate * 18.0, span_x)
		var y: float = min_y + fposmod(index * 53.71 + offset * rate * 9.0, span_y)
		var dof_alpha: float = (0.24 + float(plane) * 0.18) if star else (0.12 + float(plane) * 0.07)
		var color: Color = base_color.lerp(haze, (2.0 - float(plane)) * 0.30)
		color.a = dof_alpha
		if star:
			var radius: float = 0.75 + float(plane) * 0.55
			draw_circle(Vector2(x, y), radius, color)
		else:
			var streak: float = 4.0 + float(plane) * 3.5
			draw_line(Vector2(x, y), Vector2(x - streak, y + streak * 0.48), color, 1.0)


func _draw_floor(canvas: CanvasItem, dims: Vector3i) -> void:
	var haze: Color = _haze()
	var volcanic: bool = _theme == "volcanic"
	for z in range(dims.z - 1, -1, -1):
		var depth_t: float = clampf(float(z) / float(maxi(dims.z, 1)) * 0.32, 0.0, 0.32)
		for x in range(dims.x):
			var center: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
			var base: Color
			if volcanic:
				base = VOLCANIC_FLOOR_A if (x + z) % 2 == 0 else VOLCANIC_FLOOR_B
			else:
				base = _color("floor") if (x + z) % 2 == 0 else FLOOR_ALT
			var color: Color = base.lerp(haze, depth_t)
			_draw_diamond(canvas, center, color)
			if x == 3 or x == dims.x - 4:
				var guide: Color = (VOLCANIC_LAVA_EDGE if volcanic else _color("player")) \
					.lerp(haze, depth_t * 0.8)
				guide.a *= 0.65
				canvas.draw_line(center + Vector2(-12.0, 6.0),
					center + Vector2(12.0, -6.0), guide, 1.5)
	# Crisp cross-slices give the trench readable forward depth intervals.
	for z in range(dims.z, -1, -1):
		var start: Vector2 = Iso.project(Vector3(0.0, 0.0, float(z)))
		var finish: Vector2 = Iso.project(Vector3(float(dims.x), 0.0, float(z)))
		var slice_t: float = clampf(float(z) / float(maxi(dims.z, 1)) * 0.40, 0.0, 0.40)
		var edge_base: Color = VOLCANIC_LAVA_EDGE if volcanic else FLOOR_EDGE
		var slice_color: Color = edge_base.lerp(haze, slice_t)
		canvas.draw_line(start, finish, slice_color, 1.0)


func _draw_skyline(canvas: CanvasItem, dims: Vector3i) -> void:
	## Compact isometric horizon silhouettes strictly beyond the far `+z` rim,
	## rendered far-to-near (band 2 -> band 0) with strong DoF haze attenuation.
	var volcanic: bool = _theme == "volcanic"
	var haze: Color = _haze()
	var base_fill: Color = SKYLINE_VOLCANIC if volcanic else SKYLINE_COLOR
	for band in range(2, -1, -1):
		var depth: float = float(dims.z + 2 + band * 2)
		var haze_t: float = 0.25 + float(band) * 0.28
		var fill: Color = base_fill.lerp(haze, haze_t)
		fill.a = maxf(0.28, 0.72 - float(band) * 0.20)
		var side: Color = fill.darkened(0.22)
		var rim_base: Color = Color(0.95, 0.35, 0.12, 0.32) if volcanic \
			else Color(0.22, 0.56, 0.85, 0.30)
		var rim: Color = rim_base.lerp(haze, haze_t)
		rim.a = maxf(0.08, rim_base.a * (1.0 - float(band) * 0.32))
		for x in range(-1, dims.x + 1, 2):
			var noise: float = absf(sin(float(x) * 12.9898 + depth * 78.233))
			var height: float = (1.4 + noise * 3.2) * (1.0 - float(band) * 0.14)
			var base: Vector2 = Iso.project(Vector3(float(x), 0.0, depth))
			var top: Vector2 = base + Vector2(0.0, -height * Iso.TILE_VERTICAL * 0.85)
			var hw: float = Iso.TILE_HALF_WIDTH * 0.85
			var hh: float = Iso.TILE_HALF_HEIGHT * 0.85
			if volcanic:
				# Distant volcanic mountain ridges along the far horizon.
				var peak := PackedVector2Array([
					base + Vector2(-hw * 1.4, hh),
					top + Vector2(0.0, -6.0),
					base + Vector2(hw * 1.4, hh),
				])
				canvas.draw_colored_polygon(peak, fill)
				canvas.draw_polyline(peak, rim, 1.0, true)
			else:
				# Isometric skyline spires receding into deep-space haze.
				var left_face := PackedVector2Array([
					base + Vector2(-hw, 0.0), base + Vector2(0.0, hh),
					top + Vector2(0.0, hh), top + Vector2(-hw, 0.0),
				])
				var right_face := PackedVector2Array([
					base + Vector2(0.0, hh), base + Vector2(hw, 0.0),
					top + Vector2(hw, 0.0), top + Vector2(0.0, hh),
				])
				canvas.draw_colored_polygon(left_face, fill)
				canvas.draw_colored_polygon(right_face, side)
				canvas.draw_polyline(left_face, rim, 1.0, true)
				if band == 0 and sin(float(x) * 5.0 + depth) > -0.1:
					var win: Color = SKYLINE_WINDOW.lerp(haze, 0.45)
					var mid_p: Vector2 = top.lerp(base, 0.45)
					canvas.draw_line(mid_p + Vector2(-hw * 0.55, 2.0),
						mid_p + Vector2(-hw * 0.20, 4.0), win, 1.5)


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
