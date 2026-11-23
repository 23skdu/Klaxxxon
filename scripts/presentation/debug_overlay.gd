extends Node2D
## Debug visualization for grid cells, depth keys and tick counters.

const Iso = preload("res://scripts/core/iso_projection.gd")

var tick_count: int = 0
var player_cell: Vector3i = Vector3i.ZERO
var accumulator: float = 0.0
var show_debug: bool = false


func update_info(tick: int, cell: Vector3i, tick_accumulator: float) -> void:
	tick_count = tick
	player_cell = cell
	accumulator = tick_accumulator
	if show_debug:
		queue_redraw()


func toggle() -> void:
	show_debug = not show_debug
	queue_redraw()


func _draw() -> void:
	if not show_debug:
		return
	var anchor := Vector2(8.0, 16.0)
	var depth: float = Iso.depth_key(Vector3(player_cell))
	var lines: Array[String] = [
		"tick: %d" % tick_count,
		"cell: %s" % [player_cell],
		"depth: %.0f" % depth,
		"alpha: %.3f" % accumulator,
	]
	for line in lines:
		draw_string(ThemeDB.fallback_font, anchor, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 1.0, 0.8, 1.0))
		anchor.y += 14.0
