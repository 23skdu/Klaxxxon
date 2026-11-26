extends Node2D
## Draws the player fighter at an interpolated grid position.
##
## The silhouette mirrors the fighter baked into `assets/ui/klaxxxon_logo.png`:
## needle nose, swept wings, twin engines and a bright canopy.  The model is
## drawn in local space and rotated to face the projected `+z` travel vector.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

const HULL_COLOR := Color(0.96, 0.98, 1.0, 1.0)
const HULL_SHADOW := Color(0.22, 0.30, 0.46, 1.0)
const WING_COLOR := Color(0.76, 0.84, 0.96, 1.0)
const WING_EDGE := Color(0.06, 0.10, 0.20, 1.0)
const WING_TRIM := Color(1.0, 0.64, 0.18, 1.0)
const CANOPY_COLOR := Color(0.18, 0.96, 1.0, 1.0)
const ENGINE_COLOR := Color(1.0, 0.74, 0.26, 1.0)
const ENGINE_GLOW := Color(1.0, 0.48, 0.12, 0.45)

var visual_cell: Vector3 = Vector3.ZERO
var facing: int = 1
var ship_color: Color = HULL_COLOR
var canopy_tint: Color = Color.WHITE


func set_visual_cell(cell: Vector3) -> void:
	visual_cell = cell
	queue_redraw()


func set_facing(value: int) -> void:
	facing = 1 if value >= 0 else -1
	queue_redraw()


func set_palette(palette_name: String) -> void:
	## Tint the fighter with the selected colorblind palette.
	ship_color = Palette.color(palette_name, "player")
	canopy_tint = Palette.tint(palette_name)
	queue_redraw()


func screen_position() -> Vector2:
	return Iso.project(visual_cell)


func _draw() -> void:
	var center: Vector2 = screen_position()
	draw_set_transform(center, _ship_rotation(), Vector2.ONE)
	_draw_engine_glow()
	_draw_wings()
	_draw_hull()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ship_rotation() -> float:
	## Local nose points up; align it with the projected forward direction.
	var forward: Vector2 = Iso.project(Vector3(0.0, 0.0, 1.0)) - Iso.project(Vector3.ZERO)
	return atan2(forward.y, forward.x) + PI * 0.5 + float(facing) * 0.10


func _draw_engine_glow() -> void:
	draw_circle(Vector2(-8.0, 27.0), 9.0, ENGINE_GLOW)
	draw_circle(Vector2(8.0, 27.0), 9.0, ENGINE_GLOW)
	draw_circle(Vector2(-8.0, 27.0), 5.0, ENGINE_COLOR)
	draw_circle(Vector2(8.0, 27.0), 5.0, ENGINE_COLOR)


func _draw_wings() -> void:
	var left := PackedVector2Array([
		Vector2(-7.0, -8.0),
		Vector2(-34.0, 14.0),
		Vector2(-28.0, 25.0),
		Vector2(-10.0, 15.0),
	])
	var right := PackedVector2Array([
		Vector2(7.0, -8.0),
		Vector2(34.0, 14.0),
		Vector2(28.0, 25.0),
		Vector2(10.0, 15.0),
	])
	for wing in [left, right]:
		draw_colored_polygon(wing, WING_COLOR)
		draw_polyline(wing, WING_EDGE, 2.2, true)
		draw_line(wing[0], wing[1], WING_TRIM, 2.5)
		draw_line(wing[1], wing[2], WING_TRIM, 2.5)

	var canard_left := PackedVector2Array([
		Vector2(-7.0, -20.0),
		Vector2(-21.0, -8.0),
		Vector2(-12.0, -2.0),
		Vector2(-5.0, -13.0),
	])
	var canard_right := PackedVector2Array([
		Vector2(7.0, -20.0),
		Vector2(21.0, -8.0),
		Vector2(12.0, -2.0),
		Vector2(5.0, -13.0),
	])
	for canard in [canard_left, canard_right]:
		draw_colored_polygon(canard, WING_COLOR.darkened(0.12))
		draw_polyline(canard, WING_EDGE, 1.5, true)


func _draw_hull() -> void:
	var hull := PackedVector2Array([
		Vector2(0.0, -37.0),
		Vector2(9.0, -12.0),
		Vector2(12.0, 20.0),
		Vector2(6.0, 29.0),
		Vector2(-6.0, 29.0),
		Vector2(-12.0, 20.0),
		Vector2(-9.0, -12.0),
	])
	draw_colored_polygon(hull, HULL_SHADOW)
	draw_polyline(hull, WING_EDGE, 4.0, true)
	var inner := PackedVector2Array([
		Vector2(0.0, -34.0),
		Vector2(6.0, -11.0),
		Vector2(7.0, 18.0),
		Vector2(0.0, 25.0),
		Vector2(-7.0, 18.0),
		Vector2(-6.0, -11.0),
	])
	draw_colored_polygon(inner, ship_color)
	draw_polyline(inner, Color(0.90, 0.98, 1.0, 1.0), 1.5, true)
	draw_line(Vector2(0.0, -30.0), Vector2(0.0, 20.0),
		Color(1.0, 1.0, 1.0, 0.55), 2.0)
	draw_circle(Vector2(0.0, -13.0), 8.0, CANOPY_COLOR * canopy_tint)
	draw_circle(Vector2(-2.0, -16.0), 3.0, Color(0.92, 1.0, 1.0, 0.95))
