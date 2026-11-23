extends Node2D
## Single depth-sorted canvas for tiles, hazards, pickups, combat and the ship.
##
## Every gameplay-visible entity is placed in one render list, ordered with
## `IsoProjection.depth_key` and a stable insertion-order tie-break.  The view
## never mutates the session; it copies plain-data snapshots each frame.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

const MAX_TRACERS: int = 48
const TRACER_LIFETIME: float = 0.35
const MAX_FIREBALLS: int = 32
const FIREBALL_LIFETIME: float = 0.55
const PHOENIX_FLAP_SPEED: float = 12.0

var _palette: String = "default"
var _reduced_motion: bool = false
var _flap_time: float = 0.0
var fireballs: Array[Dictionary] = []
var _enemies: Array[Dictionary] = []
var _shots: Array[Dictionary] = []
var _enemy_shots: Array[Dictionary] = []
var _hazards: Array[Dictionary] = []
var _pickups: Array[Dictionary] = []
var _bombs: Array[Dictionary] = []
var _mines: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _player_cell: Vector3 = Vector3.ZERO
var _grid: LevelGrid = null
var _render_items: Array[Dictionary] = []
var tracers: Array[Dictionary] = []


func set_palette(name: String) -> void:
	## Apply the shared colorblind palette to every drawn role.
	_palette = name
	queue_redraw()


func set_reduced_motion(enabled: bool) -> void:
	## Freeze phoenix wing flapping when the accessibility setting is on.
	_reduced_motion = enabled
	if enabled:
		_flap_time = 0.0
	queue_redraw()


func render(session: GameSession, player: Vector3 = Vector3.ZERO) -> void:
	## Copy current state and rebuild the deterministic depth-sorted list.
	if session == null:
		return
	_grid = session.grid
	_player_cell = player
	_enemies = session.enemies.snapshot()
	_shots = []
	for shot in session.active_projectiles():
		if shot.active:
			_shots.append({"position": shot.position, "velocity": shot.velocity, "ttl": shot.ttl})
	_enemy_shots = []
	for shot in session.active_enemy_projectiles():
		if shot.active:
			_enemy_shots.append({"position": shot.position, "velocity": shot.velocity, "ttl": shot.ttl})
	_hazards = []
	for hazard in session.hazards.snapshot():
		var record: Dictionary = hazard.duplicate(true)
		record["active"] = session.hazards.active_at(record.get("cell", Vector3i.ZERO))
		_hazards.append(record)
	_pickups = session.pickups.snapshot()
	_bombs = session.bombs.snapshot()
	_mines = session.mines.snapshot()
	_popups = session.score_popups.snapshot()
	_build_render_list()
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


func add_fireball(from_cell: Vector3i, target: Vector3, shots: int = 1) -> void:
	## Visualise a phoenix's mouth-shot as one or more arcing fireballs.
	var count: int = clampi(shots, 1, 3)
	for i in range(count):
		var offset: float = float(i - (count - 1) * 0.5) * 0.6
		fireballs.append({
			"from": Vector3(from_cell),
			"to": target + Vector3(offset, offset * 0.3, 0.0),
			"age": 0.0,
			"phase": float(i) * 0.7,
		})
	if fireballs.size() > MAX_FIREBALLS:
		fireballs.pop_front()
	queue_redraw()


func update_effects(delta: float) -> void:
	## Age transient effects and flap phoenix wings without touching game state.
	if delta <= 0.0:
		return
	if not _reduced_motion:
		_flap_time += delta * PHOENIX_FLAP_SPEED
	var keep_tracers: Array[Dictionary] = []
	for tracer in tracers:
		tracer["age"] = float(tracer["age"]) + delta
		if float(tracer["age"]) < TRACER_LIFETIME:
			keep_tracers.append(tracer)
	tracers = keep_tracers
	var keep_fireballs: Array[Dictionary] = []
	for fireball in fireballs:
		fireball["age"] = float(fireball["age"]) + delta
		if float(fireball["age"]) < FIREBALL_LIFETIME:
			keep_fireballs.append(fireball)
	fireballs = keep_fireballs
	queue_redraw()


func render_item_count() -> int:
	## Size of the last depth-sorted list; useful for smoke checks and debugging.
	return _render_items.size()


func _build_render_list() -> void:
	## Collect entities into one sortable list; TrenchView owns static floor/walls.
	_render_items = []
	for hazard in _hazards:
		_add_item("hazard", Vector3(hazard.get("cell", Vector3i.ZERO)), hazard)
	for pickup in _pickups:
		_add_item("pickup", Vector3(pickup.get("cell", Vector3i.ZERO)), pickup)
	for enemy in _enemies:
		_add_item("enemy", Vector3(enemy.get("cell", Vector3i.ZERO)), enemy)
	for shot in _shots:
		_add_item("shot", shot.get("position", Vector3.ZERO), shot)
	for shot in _enemy_shots:
		_add_item("enemy_shot", shot.get("position", Vector3.ZERO), shot)
	for bomb in _bombs:
		_add_item("bomb", bomb.get("position", Vector3.ZERO), bomb)
	for mine in _mines:
		_add_item("mine", mine.get("position", Vector3.ZERO), mine)
	for popup in _popups:
		_add_item("popup", Vector3(popup.get("cell", Vector3i.ZERO)), popup)
	_add_item("player", _player_cell, {"facing": 1})
	_render_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var depth_a: float = Iso.depth_key(a["world"])
		var depth_b: float = Iso.depth_key(b["world"])
		if is_equal_approx(depth_a, depth_b):
			return int(a["sequence"]) < int(b["sequence"])
		return depth_a < depth_b
	)


func _add_item(kind: String, world: Vector3, data: Dictionary) -> void:
	_render_items.append({
		"kind": kind,
		"world": world,
		"data": data,
		"sequence": _render_items.size(),
	})


func _draw() -> void:
	for tracer in tracers:
		_draw_tracer(tracer)
	for fireball in fireballs:
		_draw_fireball(fireball)
	for item in _render_items:
		var kind: String = str(item["kind"])
		var data: Dictionary = item["data"]
		match kind:
			"tile":
				_draw_tile(data)
			"wall":
				_draw_wall(data)
			"hazard":
				_draw_hazard(data)
			"pickup":
				_draw_pickup(data)
			"enemy":
				_draw_enemy(data)
			"shot":
				_draw_shot(data)
			"enemy_shot":
				_draw_enemy_shot(data)
			"bomb":
				_draw_bomb(data)
			"mine":
				_draw_mine(data)
			"popup":
				_draw_popup(data)
			"player":
				# ShipView draws the interpolated fighter; this node owns only
				# the contact shadow and the depth-sort anchor.
				_draw_player_shadow()


func _color(role: String) -> Color:
	return Palette.color(_palette, role)


func _draw_tile(data: Dictionary) -> void:
	var x: int = int(data["x"])
	var z: int = int(data["z"])
	var center: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
	var base: Color = _color("floor")
	var shade: Color = Color(base.r * 1.25, base.g * 1.25, base.b * 1.2, base.a)
	_draw_diamond(center, base if (x + z) % 2 == 0 else shade)
	if x == 1 or x == int(data["width"]) - 2:
		draw_line(center, center + Vector2(0.0, Iso.TILE_HALF_HEIGHT * 0.5),
			_color("wall_edge"), 1.5)


func _draw_wall(data: Dictionary) -> void:
	var cell: Vector3i = data["cell"]
	var base: Vector2 = Iso.project(Vector3(float(cell.x), 0.0, float(cell.z)))
	var height: float = float(cell.y + 1)
	var top: Vector2 = base + Vector2(0.0, -Iso.TILE_VERTICAL * height)
	var hw: float = Iso.TILE_HALF_WIDTH
	var hh: float = Iso.TILE_HALF_HEIGHT
	var face: Color = _color("wall")
	var side: Color = Color(face.r * 0.55, face.g * 0.55, face.b * 0.65, face.a)
	var left := PackedVector2Array([
		base + Vector2(-hw, 0.0), base + Vector2(0.0, hh),
		top + Vector2(0.0, hh), top + Vector2(-hw, 0.0),
	])
	var right := PackedVector2Array([
		base + Vector2(0.0, hh), base + Vector2(hw, 0.0),
		top + Vector2(hw, 0.0), top + Vector2(0.0, hh),
	])
	draw_colored_polygon(left, face)
	draw_colored_polygon(right, side)
	draw_polyline(left, _color("wall_edge"), 1.0, true)
	_draw_diamond(top, _color("wall_edge"))
	for row in range(mini(int(height), 4)):
		var t: float = (float(row) + 0.6) / float(maxi(int(height), 1))
		var p: Vector2 = top.lerp(base, t)
		draw_line(p + Vector2(-hw * 0.45, 0.0), p + Vector2(-hw * 0.12, 0.0),
			_color("window"), 2.0)
		draw_line(p + Vector2(hw * 0.12, 0.0), p + Vector2(hw * 0.45, 0.0),
			_color("window"), 2.0)


func _draw_hazard(data: Dictionary) -> void:
	var center: Vector2 = Iso.project(Vector3(data.get("cell", Vector3i.ZERO)))
	var kind: String = str(data.get("kind", "mine"))
	var active: bool = bool(data.get("active", true))
	var color: Color = _color("hazard_" + kind)
	if not active:
		color = Color(color.r, color.g, color.b, 0.30)
	if kind == "gate":
		_draw_shape(center, "bar", color, 1.25)
	elif kind == "silo":
		_draw_shape(center, "silo", color, 1.0)
	else:
		_draw_shape(center, "ring", color, 1.0)
		if active:
			for i in range(8):
				var angle: float = TAU * float(i) / 8.0
				var from: Vector2 = center + Vector2(cos(angle), sin(angle)) * 7.0
				draw_line(from, from + Vector2(cos(angle), sin(angle)) * 5.0, color, 1.5)


func _draw_pickup(data: Dictionary) -> void:
	var kind: String = str(data.get("kind", "score"))
	var center: Vector2 = Iso.project(Vector3(data.get("cell", Vector3i.ZERO)))
	var ttl: float = maxf(float(data.get("ttl", 1.0)), 0.0)
	var alpha: float = clampf(minf(ttl, 2.0) * 0.5, 0.25, 1.0)
	var color: Color = _color("pickup_" + kind)
	color.a = alpha
	_draw_shape(center, Palette.shape(kind), color, 0.85)
	draw_string(ThemeDB.fallback_font, center + Vector2(-6.0, -18.0),
		Palette.altitude_mark(int(Vector3i(data.get("cell", Vector3i.ZERO)).y)).substr(0, 1),
		HORIZONTAL_ALIGNMENT_CENTER, -1, 8, color)


func _draw_enemy(enemy: Dictionary) -> void:
	var world: Vector3 = Vector3(enemy.get("cell", Vector3i.ZERO))
	var center: Vector2 = Iso.project(world)
	var kind: String = str(enemy.get("kind", "scout"))
	var color: Color = _color("enemy_" + kind)
	var footprint: int = maxi(int(enemy.get("footprint", 1)), 1)
	_draw_shadow(world, 0.9 + 0.25 * float(footprint - 1), Vector3i(world).y)
	_draw_shape(center, Palette.shape(kind), color, 1.0 + 0.25 * float(footprint - 1))
	if footprint > 1:
		draw_arc(center, 18.0, 0.0, TAU, 16, color, 1.5)
	var hp: int = int(enemy.get("hp", 1))
	if hp > 1:
		for pip in range(mini(hp, 8)):
			var offset: float = float(pip - (mini(hp, 8) - 1) * 0.5) * 5.0
			draw_rect(Rect2(center + Vector2(offset - 1.5, -22.0), Vector2(3.0, 3.0)),
				_color("warning"))
	draw_string(ThemeDB.fallback_font, center + Vector2(12.0, 10.0),
		Palette.altitude_mark(int(Vector3i(enemy.get("cell", Vector3i.ZERO)).y)).substr(0, 1),
		HORIZONTAL_ALIGNMENT_CENTER, -1, 8, color)


func _draw_shot(shot: Dictionary) -> void:
	var position: Vector3 = shot["position"]
	var center: Vector2 = Iso.project(position)
	var tail: Vector2 = Iso.project(position - Vector3(0, 0, 0.8))
	draw_line(tail, center, _color("shot"), 3.0)
	draw_circle(center, 2.5, _color("shot"))


func _draw_enemy_shot(shot: Dictionary) -> void:
	var position: Vector3 = shot["position"]
	var velocity: Vector3 = shot.get("velocity", Vector3.ZERO)
	var center: Vector2 = Iso.project(position)
	if velocity.y > 0.5:
		var tail: Vector2 = Iso.project(position - Vector3(0.0, 0.5, 0.0))
		var plume: Color = _color("fireball_glow")
		var body: Color = _color("hazard_silo")
		draw_line(tail, center, plume, 3.0)
		_draw_shape(center, "arrow", body, 0.65)
		draw_circle(tail, 3.0, _color("fireball_core"))
		return
	var tail: Vector2 = Iso.project(position + Vector3(0, 0, 0.6))
	draw_line(tail, center, _color("enemy_shot"), 2.5)
	_draw_shape(center, "square", _color("enemy_shot"), 0.45)


func _draw_bomb(bomb: Dictionary) -> void:
	var center: Vector2 = Iso.project(bomb["position"])
	_draw_shape(center, "ring", _color("bomb"), 0.8)
	draw_arc(center, 8.0, 0.0, TAU, 16, _color("bomb"), 1.0)


func _draw_mine(mine: Dictionary) -> void:
	var center: Vector2 = Iso.project(mine["position"])
	var color: Color = _color("mine")
	if not bool(mine.get("armed", true)):
		color = Color(color.r, color.g, color.b, 0.4)
	_draw_shape(center, "ring", color, 0.7)
	draw_circle(center, 2.0, color)


func _draw_popup(popup: Dictionary) -> void:
	var center: Vector2 = Iso.project(popup["cell"])
	var age: float = float(popup["age"])
	var ttl: float = maxf(float(popup["ttl"]), 0.001)
	var alpha: float = clampf(1.0 - age / ttl, 0.0, 1.0)
	var color: Color = _color("popup")
	color.a = alpha
	draw_string(ThemeDB.fallback_font, center + Vector2(-18.0, -28.0 - age * 28.0),
		"+%d" % int(popup["amount"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 12, color)


func _draw_player_shadow() -> void:
	## Ground the player without drawing a second fighter over ShipView.
	_draw_shadow(_player_cell, 1.05, Vector3i(_player_cell).y)


func _draw_tracer(tracer: Dictionary) -> void:
	var start: Vector2 = Iso.project(Vector3(tracer["from"]))
	var finish: Vector2 = Iso.project(tracer["to"])
	var alpha: float = clampf(1.0 - float(tracer["age"]) / TRACER_LIFETIME, 0.0, 1.0)
	var color: Color = _color("tracer")
	color.a = alpha
	var pattern: String = str(tracer["pattern"])
	var shot_count: int = mini(int(tracer["shots"]), 5)
	var spacing: float = 6.0 if pattern == "spread" or pattern == "sweep" else 3.0
	for i in range(shot_count):
		var offset: float = (float(i) - float(shot_count - 1) * 0.5) * spacing
		draw_line(start + Vector2(0.0, offset), finish + Vector2(offset, offset * 0.35),
			color, 2.0)
		draw_circle(finish + Vector2(offset, offset * 0.35), 2.0, color)


func _draw_phoenix(center: Vector2, color: Color, scale: float) -> void:
	## Layered wings, tail plumes, crest and beak make the bird read as a phoenix.
	var s: float = maxf(scale, 0.1)
	var flap: float = 0.0 if _reduced_motion else sin(_flap_time)
	var tip_y: float = -1.0 - 8.0 * flap
	var wing: Color = _color("phoenix_wing")
	var core: Color = _color("fireball_core")
	var glow: Color = _color("fireball_glow")
	draw_arc(center, 17.0 * s, 0.0, TAU, 20, Color(color.r, color.g, color.b, 0.28), 1.0)

	# Three tail plumes fan out below the body.
	_polygon(center, [
		Vector2(-3, 7) * s, Vector2(-11, 21) * s, Vector2(-1, 13) * s,
	], color)
	_polygon(center, [
		Vector2(-2, 8) * s, Vector2(0, 23) * s, Vector2(2, 8) * s,
	], wing)
	_polygon(center, [
		Vector2(3, 7) * s, Vector2(11, 21) * s, Vector2(1, 13) * s,
	], color)

	# Wings sweep upward/downward with the flap phase.
	_polygon(center, [
		Vector2(-2, -4) * s,
		Vector2(-10, -5 - 4.0 * flap) * s,
		Vector2(-20, tip_y) * s,
		Vector2(-12, 4 - 3.0 * flap) * s,
		Vector2(-3, 5) * s,
	], wing)
	_polygon(center, [
		Vector2(2, -4) * s,
		Vector2(10, -5 - 4.0 * flap) * s,
		Vector2(20, tip_y) * s,
		Vector2(12, 4 - 3.0 * flap) * s,
		Vector2(3, 5) * s,
	], wing)

	_polygon(center, [
		Vector2(0, -14) * s, Vector2(6, -2) * s, Vector2(4, 9) * s,
		Vector2(0, 14) * s, Vector2(-4, 9) * s, Vector2(-6, -2) * s,
	], color)
	draw_circle(center + Vector2(0, -13) * s, 3.2 * s, color)
	_polygon(center, [
		Vector2(0, -20) * s, Vector2(3, -15) * s, Vector2(-3, -15) * s,
	], core)
	for crest in range(-1, 2):
		var root: Vector2 = center + Vector2(float(crest) * 2.0 * s, -15.0 * s)
		draw_line(root, root + Vector2(float(crest) * 3.0 * s, -7.0 * s),
			glow, 1.5)


func _draw_fireball(fireball: Dictionary) -> void:
	## Draw a glowing ember arcing from a phoenix's beak to its target.
	var t: float = clampf(float(fireball["age"]) / FIREBALL_LIFETIME, 0.0, 1.0)
	var from: Vector2 = Iso.project(Vector3(fireball["from"]))
	var to: Vector2 = Iso.project(Vector3(fireball["to"]))
	var position: Vector2 = from.lerp(to, t)
	position.y -= sin(t * PI) * 10.0
	position.x += sin(t * 12.0 + float(fireball.get("phase", 0.0))) * 2.0
	var tail: Vector2 = position.lerp(from, 0.28)
	tail.y += 4.0
	var glow: Color = _color("fireball_glow")
	var core: Color = _color("fireball_core")
	glow.a *= 1.0 - t
	core.a *= 1.0 - t
	draw_line(tail, position, glow, 5.0)
	draw_circle(position, 6.0 - 2.0 * t, glow)
	draw_circle(position, 3.4 - 1.2 * t, core)


func _draw_shadow(world: Vector3, size: float = 1.0, altitude: int = 0) -> void:
	## Ground the ship and enemies with a soft altitude-aware contact shadow.
	var ground: Vector2 = Iso.project(Vector3(world.x, 0.0, world.z))
	var color: Color = _color("shadow")
	var lift: int = clampi(altitude, 0, 3)
	color.a *= maxf(0.35 - 0.07 * float(lift), 0.12)
	var scale: float = maxf(size, 0.1) * (1.0 + 0.12 * float(lift))
	var radius: Vector2 = Vector2(
		Iso.TILE_HALF_WIDTH * 0.48 * scale, Iso.TILE_HALF_HEIGHT * 0.40 * scale)
	var points: Array[Vector2] = []
	for i in range(10):
		var angle: float = TAU * float(i) / 10.0
		points.append(Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	_polygon(ground, points, color)


func _draw_diamond(center: Vector2, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(0.0, -Iso.TILE_HALF_HEIGHT),
		center + Vector2(Iso.TILE_HALF_WIDTH, 0.0),
		center + Vector2(0.0, Iso.TILE_HALF_HEIGHT),
		center + Vector2(-Iso.TILE_HALF_WIDTH, 0.0),
	])
	draw_colored_polygon(points, color)


func _polygon(center: Vector2, points: Array[Vector2], color: Color) -> void:
	var packed := PackedVector2Array()
	for point in points:
		packed.append(center + point)
	draw_colored_polygon(packed, color)


func _draw_shape(center: Vector2, shape: String, color: Color, scale: float) -> void:
	## Draw a non-color silhouette so every entity identity is shape-coded too.
	var s: float = maxf(scale, 0.1)
	match shape:
		"square":
			_polygon(center, [
				Vector2(-9, -9) * s, Vector2(9, -9) * s,
				Vector2(9, 9) * s, Vector2(-9, 9) * s,
			], color)
		"triangle":
			_polygon(center, [
				Vector2(0, -14) * s, Vector2(12, 9) * s, Vector2(-12, 9) * s,
			], color)
		"hexagon":
			var points: Array[Vector2] = []
			for i in range(6):
				var angle: float = TAU * float(i) / 6.0 - PI * 0.5
				points.append(Vector2(cos(angle), sin(angle)) * 14.0 * s)
			_polygon(center, points, color)
		"cross":
			draw_line(center + Vector2(-10 * s, 0), center + Vector2(10 * s, 0), color, 3.0)
			draw_line(center + Vector2(0, -10 * s), center + Vector2(0, 10 * s), color, 3.0)
		"bar":
			draw_rect(Rect2(center - Vector2(14 * s, 4 * s), Vector2(28 * s, 8 * s)), color)
		"silo":
			draw_arc(center, 10.0 * s, 0.0, TAU, 16, color, 2.5)
			draw_circle(center, 5.5 * s, Color(0.04, 0.07, 0.12, 0.92))
			_polygon(center, [
				Vector2(0, -13) * s, Vector2(4, -3) * s, Vector2(-4, -3) * s,
			], _color("fireball_core"))
		"ring":
			draw_arc(center, 7.0 * s, 0.0, TAU, 16, color, 2.5)
		"droplet":
			_polygon(center, [
				Vector2(0, -13) * s, Vector2(9, 6) * s, Vector2(0, 11) * s,
				Vector2(-9, 6) * s,
			], color)
		"shield":
			_polygon(center, [
				Vector2(0, -13) * s, Vector2(11, -5) * s, Vector2(8, 10) * s,
				Vector2(0, 14) * s, Vector2(-8, 10) * s, Vector2(-11, -5) * s,
			], color)
		"arrow":
			_polygon(center, [
				Vector2(0, -14) * s, Vector2(10, 4) * s, Vector2(3, 4) * s,
				Vector2(3, 13) * s, Vector2(-3, 13) * s, Vector2(-3, 4) * s,
				Vector2(-10, 4) * s,
			], color)
		"star":
			var stars: Array[Vector2] = []
			for i in range(10):
				var angle: float = PI * float(i) / 5.0 - PI * 0.5
				var radius: float = 14.0 if i % 2 == 0 else 6.0
				stars.append(Vector2(cos(angle), sin(angle)) * radius * s)
			_polygon(center, stars, color)
		"ship":
			_polygon(center, [
				Vector2(0, -20) * s, Vector2(7, -2) * s, Vector2(18, 12) * s,
				Vector2(5, 9) * s, Vector2(0, 16) * s, Vector2(-5, 9) * s,
				Vector2(-18, 12) * s, Vector2(-7, -2) * s,
			], color)
			draw_circle(center + Vector2(0, -5 * s), 3.0 * s,
				_color("enemy_space_bird"))
		"phoenix":
			_draw_phoenix(center, color, s)
		_:
			_polygon(center, [
				Vector2(0, -13) * s, Vector2(13, 0) * s,
				Vector2(0, 10) * s, Vector2(-13, 0) * s,
			], color)
