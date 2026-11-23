extends Node2D
## Renders live combat entities and short-lived effects from GameSession snapshots.
##
## The view never mutates gameplay state: it copies plain-data snapshots each
## frame and draws them with the shared isometric projection.

const Iso = preload("res://scripts/core/iso_projection.gd")

const MAX_TRACERS: int = 48
const TRACER_LIFETIME: float = 0.35

const ENEMY_COLORS: Dictionary = {
	"scout": Color(0.95, 0.55, 0.25, 1.0),
	"gunner": Color(1.0, 0.30, 0.35, 1.0),
	"escort": Color(0.85, 0.45, 1.0, 1.0),
	"boss": Color(1.0, 0.85, 0.20, 1.0),
	"space_bird": Color(0.35, 1.0, 0.85, 1.0),
}
const DEFAULT_ENEMY_COLOR := Color(0.80, 0.90, 1.0, 1.0)
const SHOT_COLOR := Color(1.0, 0.95, 0.55, 1.0)
const TRACER_COLOR := Color(1.0, 0.35, 0.30, 1.0)
const BOMB_COLOR := Color(0.40, 0.85, 1.0, 1.0)
const MINE_COLOR := Color(0.55, 1.0, 0.65, 1.0)
const POPUP_COLOR := Color(1.0, 0.95, 0.45, 1.0)

var _enemies: Array[Dictionary] = []
var _shots: Array[Dictionary] = []
var _bombs: Array[Dictionary] = []
var _mines: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var tracers: Array[Dictionary] = []


func render(session: GameSession) -> void:
	## Copy the current combat state for drawing.
	if session == null:
		return
	_enemies = session.enemies.snapshot()
	_shots = []
	for shot in session.active_projectiles():
		if shot.active:
			_shots.append({"position": shot.position, "ttl": shot.ttl})
	_bombs = session.bombs.snapshot()
	_mines = session.mines.snapshot()
	_popups = session.score_popups.snapshot()
	queue_redraw()


func add_tracer(from_cell: Vector3i, target: Vector3, pattern: String, shots: int) -> void:
	## Record an enemy-fire tracer with a deterministic pattern shape.
	tracers.append({
		"from": from_cell,
		"to": target,
		"pattern": pattern if not pattern.is_empty() else "single",
		"shots": maxi(shots, 1),
		"age": 0.0,
	})
	if tracers.size() > MAX_TRACERS:
		tracers.remove_at(0)
	queue_redraw()


func update_effects(delta: float) -> void:
	## Age tracers so they fade without touching gameplay state.
	if tracers.is_empty() or delta <= 0.0:
		return
	var keep: Array[Dictionary] = []
	for tracer in tracers:
		tracer["age"] = float(tracer["age"]) + delta
		if float(tracer["age"]) < TRACER_LIFETIME:
			keep.append(tracer)
	tracers = keep
	queue_redraw()


func _draw() -> void:
	for tracer in tracers:
		_draw_tracer(tracer)
	for enemy in _enemies:
		_draw_enemy(enemy)
	for shot in _shots:
		_draw_shot(shot)
	for bomb in _bombs:
		_draw_bomb(bomb)
	for mine in _mines:
		_draw_mine(mine)
	for popup in _popups:
		_draw_popup(popup)


func _draw_enemy(enemy: Dictionary) -> void:
	var cell: Vector3i = enemy["cell"]
	var center: Vector2 = Iso.project(Vector3(cell))
	var color: Color = ENEMY_COLORS.get(str(enemy["kind"]), DEFAULT_ENEMY_COLOR)
	var points := PackedVector2Array([
		center + Vector2(0.0, -14.0),
		center + Vector2(13.0, 0.0),
		center + Vector2(0.0, 10.0),
		center + Vector2(-13.0, 0.0),
	])
	draw_colored_polygon(points, color)
	draw_line(center + Vector2(-9.0, 0.0), center + Vector2(9.0, 0.0),
		Color(0.05, 0.05, 0.10, 0.9), 2.0)
	var hp: int = int(enemy["hp"])
	if hp > 1:
		for pip in range(mini(hp, 8)):
			var offset: float = float(pip - (mini(hp, 8) - 1) * 0.5) * 5.0
			draw_rect(Rect2(center + Vector2(offset - 1.5, -22.0), Vector2(3.0, 3.0)),
				Color(1.0, 0.25, 0.30, 1.0))


func _draw_shot(shot: Dictionary) -> void:
	var position: Vector3 = shot["position"]
	var center: Vector2 = Iso.project(position)
	var tail: Vector2 = Iso.project(position - Vector3(0, 0, 0.8))
	draw_line(tail, center, SHOT_COLOR, 3.0)
	draw_circle(center, 2.5, SHOT_COLOR)


func _draw_bomb(bomb: Dictionary) -> void:
	var center: Vector2 = Iso.project(bomb["position"])
	draw_circle(center, 5.0, BOMB_COLOR)
	draw_arc(center, 8.0, 0.0, TAU, 16, BOMB_COLOR, 1.0)


func _draw_mine(mine: Dictionary) -> void:
	var center: Vector2 = Iso.project(mine["position"])
	var color: Color = MINE_COLOR if mine["armed"] else MINE_COLOR.darkened(0.4)
	draw_arc(center, 7.0, 0.0, TAU, 16, color, 2.0)
	draw_circle(center, 2.0, color)


func _draw_popup(popup: Dictionary) -> void:
	var center: Vector2 = Iso.project(popup["cell"])
	var age: float = float(popup["age"])
	var ttl: float = maxf(float(popup["ttl"]), 0.001)
	var alpha: float = clampf(1.0 - age / ttl, 0.0, 1.0)
	var rise: float = age * 28.0
	draw_string(ThemeDB.fallback_font, center + Vector2(-18.0, -28.0 - rise),
		"+%d" % int(popup["amount"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 12,
		Color(POPUP_COLOR.r, POPUP_COLOR.g, POPUP_COLOR.b, alpha))


func _draw_tracer(tracer: Dictionary) -> void:
	var from_cell: Vector3i = tracer["from"]
	var target: Vector3 = tracer["to"]
	var start: Vector2 = Iso.project(Vector3(from_cell))
	var finish: Vector2 = Iso.project(target)
	var alpha: float = clampf(
		1.0 - float(tracer["age"]) / TRACER_LIFETIME, 0.0, 1.0)
	var color: Color = Color(TRACER_COLOR.r, TRACER_COLOR.g, TRACER_COLOR.b, alpha)
	var pattern: String = str(tracer["pattern"])
	var shot_count: int = mini(int(tracer["shots"]), 5)
	var spacing: float = 6.0 if pattern == "spread" or pattern == "sweep" else 3.0
	for i in range(shot_count):
		var offset: float = (float(i) - float(shot_count - 1) * 0.5) * spacing
		var from: Vector2 = start + Vector2(0.0, offset)
		var to: Vector2 = finish + Vector2(offset, offset * 0.35)
		draw_line(from, to, color, 2.0)
		draw_circle(to, 2.0, color)
