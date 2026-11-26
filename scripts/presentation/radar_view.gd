extends Control
## Compact tactical radar showing lane, altitude and forward depth.
##
## The player sits at the center.  Forward enemy depth rises toward the top of
## the widget, while lane offset runs left/right; altitude is encoded by colour
## AND by a stack of 1-3 pips so height stays readable without color.

const RANGE: int = 8
const GRID_COLOR: Color = Color(0.16, 0.42, 0.38, 0.55)
const RING_COLOR: Color = Color(0.22, 0.62, 0.52, 0.45)
const PLAYER_COLOR: Color = Color(0.95, 0.98, 1.0, 1.0)
const ALTITUDE_COLORS: Array[Color] = [
	Color(1.0, 0.42, 0.25, 1.0),
	Color(0.40, 1.0, 0.55, 1.0),
	Color(0.35, 0.70, 1.0, 1.0),
]

var _blips: Array[Dictionary] = []
var _player_cell: Vector3i = Vector3i.ZERO


func render(blips: Array, player_cell: Vector3i = Vector3i.ZERO) -> void:
	var next_blips: Array[Dictionary] = []
	for blip in blips:
		if blip is Dictionary:
			next_blips.append(blip)
	if next_blips == _blips and player_cell == _player_cell:
		return
	_blips = next_blips
	_player_cell = player_cell
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radar_scale: float = (minf(size.x, size.y) * 0.5) / float(RANGE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.07, 0.10, 0.88), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.28, 0.78, 0.62, 0.85), false, 1.0)

	for i in range(-RANGE, RANGE + 1, 2):
		var x: float = center.x + float(i) * radar_scale
		var y: float = center.y - float(i) * radar_scale
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), GRID_COLOR, 1.0)
		draw_line(Vector2(0.0, y), Vector2(size.x, y), GRID_COLOR, 1.0)
	for radius in [2.0, 4.0, 6.0]:
		draw_arc(center, radius * radar_scale, 0.0, TAU, 32, RING_COLOR, 1.0)

	_draw_player(center)
	for blip in _blips:
		_draw_blip(blip, center, radar_scale)


func _draw_player(center: Vector2) -> void:
	var points := PackedVector2Array([
		center + Vector2(0.0, -7.0),
		center + Vector2(6.0, 5.0),
		center + Vector2(0.0, 2.0),
		center + Vector2(-6.0, 5.0),
	])
	draw_colored_polygon(points, PLAYER_COLOR)
	_draw_altitude_pips(center + Vector2(8.0, 3.0), clampi(_player_cell.y, 0, 2), PLAYER_COLOR)


func _draw_altitude_pips(origin: Vector2, altitude: int, color: Color) -> void:
	## Non-color altitude code: one pip per altitude band (LOW=1 .. HIGH=3).
	for i in range(altitude + 1):
		draw_rect(Rect2(origin + Vector2(0.0, -float(i) * 3.0), Vector2(2.0, 2.0)), color)


func _draw_blip(blip: Dictionary, center: Vector2, radar_scale: float) -> void:
	var cell: Variant = blip.get("cell", Vector3i.ZERO)
	if not (cell is Vector3i):
		return
	var target: Vector3i = cell
	var lane_offset: int = target.x - _player_cell.x
	var depth_offset: int = target.z - _player_cell.z
	if absi(lane_offset) > RANGE or absi(depth_offset) > RANGE:
		return
	var pos: Vector2 = center + Vector2(
		float(lane_offset) * radar_scale, -float(depth_offset) * radar_scale)
	var altitude: int = clampi(target.y, 0, ALTITUDE_COLORS.size() - 1)
	var color: Color = ALTITUDE_COLORS[altitude]
	var distance: float = Vector2(float(lane_offset), float(depth_offset)).length()
	var radius: float = clampf(4.2 - distance * 0.22, 1.8, 4.2)
	draw_circle(pos, radius + 1.5, Color(color.r, color.g, color.b, 0.22))
	draw_circle(pos, radius, color)
	draw_line(
		pos + Vector2(-radius - 2.0, 0.0), pos + Vector2(radius + 2.0, 0.0),
		Color(color.r, color.g, color.b, 0.55), 1.0)
	_draw_altitude_pips(pos + Vector2(radius + 3.0, 2.0), altitude, color)
