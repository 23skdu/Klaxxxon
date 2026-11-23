extends Control
## Small radar widget rendering enemy lane/altitude blips.

const BLIP_COLOR: Color = Color(0.2, 1.0, 0.4, 0.9)
const RANGE: int = 8

var _blips: Array = []


func render(blips: Array) -> void:
	_blips = blips.duplicate()
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var scale: float = (min(size.x, size.y) * 0.5) / float(RANGE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.12, 0.6), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.4, 0.3, 0.8), false)
	for i in range(-RANGE, RANGE + 1):
		var x: float = center.x + float(i) * scale
		var y: float = center.y + float(i) * scale
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.15, 0.25, 0.2, 0.4), 1.0)
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.15, 0.25, 0.2, 0.4), 1.0)
	draw_circle(center, 3.0, Color(0.9, 0.9, 1.0, 1.0))
	for blip in _blips:
		var lane: int = int(blip.get("lane", 0))
		var altitude: int = int(blip.get("altitude", 0))
		var pos: Vector2 = center + Vector2(lane * scale, -altitude * scale)
		draw_circle(pos, 2.5, BLIP_COLOR)
