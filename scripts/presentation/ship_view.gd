extends Node2D
## Draws the player ship at an interpolated grid position.

const Iso = preload("res://scripts/core/iso_projection.gd")

var visual_cell: Vector3 = Vector3.ZERO
var facing: int = 1
var ship_color: Color = Color(0.95, 0.95, 1.0, 1.0)


func set_visual_cell(cell: Vector3) -> void:
	visual_cell = cell
	queue_redraw()


func set_facing(value: int) -> void:
	facing = 1 if value >= 0 else -1
	queue_redraw()


func screen_position() -> Vector2:
	return Iso.project(visual_cell)


func _draw() -> void:
	var center: Vector2 = screen_position()
	var flip: float = float(facing)
	var hull := PackedVector2Array([
		center + Vector2(18.0 * flip, 0.0),
		center + Vector2(-10.0 * flip, -9.0),
		center + Vector2(-4.0 * flip, 0.0),
		center + Vector2(-10.0 * flip, 9.0),
	])
	draw_colored_polygon(hull, Color(0.10, 0.75, 1.0, 0.22))
	draw_polyline(hull, Color(0.05, 0.35, 0.55, 0.9), 4.0, true)
	draw_colored_polygon(hull, ship_color)
	draw_polyline(hull, Color(0.85, 0.98, 1.0, 1.0), 1.5, true)
	draw_circle(center + Vector2(-4.0 * flip, 0.0), 3.0,
		Color(0.20, 0.85, 1.0, 1.0))
	draw_line(
		center + Vector2(-6.0 * flip, 0.0),
		center + Vector2(-18.0 * flip, 0.0),
		Color(1.0, 0.55, 0.15, 1.0), 3.0)
	draw_line(
		center + Vector2(-8.0 * flip, -3.0),
		center + Vector2(-16.0 * flip, -3.0),
		Color(0.35, 0.90, 1.0, 1.0), 1.5)
