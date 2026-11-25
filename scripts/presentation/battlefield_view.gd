extends Node2D
## Unified depth-sorted 3D canvas for walls, hazards, pickups, combat, and shadows.
##
## Every gameplay-visible entity and altitude-accurate wall segment is placed in
## one render list, ordered far-to-near with `IsoProjection.depth_key` and a
## stable insertion-order tie-break.  Items behind (and including) the player
## paint on this node (`z_index = 2`), `ShipView` paints at `z_index = 3`, and a
## managed `_foreground` child node (`z_index = 4`) paints everything strictly in
## front of the player with smart foreground DoF occlusion fade.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

const MAX_TRACERS: int = 48
const TRACER_LIFETIME: float = 0.35
const MAX_FIREBALLS: int = 32
const FIREBALL_LIFETIME: float = 0.55
const PHOENIX_FLAP_SPEED: float = 12.0
const DOF_FOG_COLOR := Color(0.05, 0.11, 0.24, 1.0)
const WALL_EDGE_COLOR := Color(0.45, 0.93, 1.0, 0.85)
const WINDOW_COLOR := Color(1.0, 0.78, 0.32, 0.9)
const FOREGROUND_FADE_RADIUS: float = 76.0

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

var _palette: String = "default"
var _reduced_motion: bool = false
var _flap_time: float = 0.0
var fireballs: Array[Dictionary] = []
var tracers: Array[Dictionary] = []

var _wall_segments: Array[Dictionary] = []
var _enemies: Array[Dictionary] = []
var _shots: Array[Dictionary] = []
var _enemy_shots: Array[Dictionary] = []
var _hazards: Array[Dictionary] = []
var _pickups: Array[Dictionary] = []
var _bombs: Array[Dictionary] = []
var _mines: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _player_cell: Vector3 = Vector3.ZERO
var _player_screen: Vector2 = Vector2.ZERO
var _player_sort_index: int = 0
var _render_items: Array[Dictionary] = []

# Reusable object pools to avoid steady-state dictionary allocations per frame.
var _item_pool: Array[Dictionary] = []
var _shot_pool: Array[Dictionary] = []
var _enemy_shot_pool: Array[Dictionary] = []
var _hazard_pool: Array[Dictionary] = []
var _enemy_pool: Array[Dictionary] = []
var _player_marker_data: Dictionary = {"facing": 1}

var _foreground: Node2D = null
var _canvas: CanvasItem = null
var _drawing_foreground: bool = false


func _ready() -> void:
	_foreground = Node2D.new()
	_foreground.name = "ForegroundOccluders"
	_foreground.z_as_relative = false
	_foreground.z_index = 4
	_foreground.draw.connect(_draw_foreground)
	add_child(_foreground)


func _exit_tree() -> void:
	if _foreground != null and is_instance_valid(_foreground):
		if _foreground.draw.is_connected(_draw_foreground):
			_foreground.draw.disconnect(_draw_foreground)
	_foreground = null
	_canvas = null
	_wall_segments.clear()
	_enemies.clear()
	_shots.clear()
	_enemy_shots.clear()
	_hazards.clear()
	_pickups.clear()
	_bombs.clear()
	_mines.clear()
	_popups.clear()
	_render_items.clear()
	_item_pool.clear()
	_shot_pool.clear()
	_enemy_shot_pool.clear()
	_hazard_pool.clear()
	_enemy_pool.clear()
	tracers.clear()
	fireballs.clear()


func set_level(grid: LevelGrid) -> void:
	## Precompute contiguous vertical wall segments once per level so altitude
	## gaps (such as passable tunnels under high `^` walls) remain clearly open.
	_wall_segments.clear()
	if grid == null:
		return
	var by_column: Dictionary = {}
	for cell in grid.wall_cells():
		var col: Vector2i = Vector2i(cell.x, cell.z)
		if not by_column.has(col):
			var ys: Array[int] = [cell.y]
			by_column[col] = ys
		else:
			(by_column[col] as Array[int]).append(cell.y)
	for col_key in by_column.keys():
		var col: Vector2i = col_key
		var ys: Array[int] = by_column[col]
		ys.sort()
		var run_start: int = ys[0]
		var run_end: int = ys[0]
		for i in range(1, ys.size()):
			if ys[i] == run_end + 1:
				run_end = ys[i]
			else:
				_append_wall_segment(col.x, col.y, run_start, run_end)
				run_start = ys[i]
				run_end = ys[i]
		_append_wall_segment(col.x, col.y, run_start, run_end)
	_queue_both_redraws()


func _append_wall_segment(x: int, z: int, y_start: int, y_end: int) -> void:
	var style: int = absi(x * 13 + z * 7 + x * z) % STYLE_FACE.size()
	_wall_segments.append({
		"x": x,
		"z": z,
		"y_start": y_start,
		"y_end": y_end,
		"style": style,
		"world": Vector3(float(x), float(y_start), float(z)),
		"depth": Iso.depth_key(Vector3(float(x), float(y_start), float(z))),
	})


func set_palette(palette_name: String) -> void:
	## Apply the shared colorblind palette to every drawn role.
	_palette = palette_name
	_queue_both_redraws()


func set_reduced_motion(enabled: bool) -> void:
	## Freeze phoenix wing flapping when the accessibility setting is on.
	_reduced_motion = enabled
	if enabled:
		_flap_time = 0.0
	_queue_both_redraws()


func render(session: GameSession, player: Vector3 = Vector3.ZERO) -> void:
	## Copy live state into pooled buffers and rebuild the depth-sorted list.
	if session == null:
		return
	_player_cell = player
	_player_screen = Iso.project(player)

	_enemies.clear()
	var enemy_idx: int = 0
	for enemy in session.enemies.enemies:
		if not enemy.alive:
			continue
		var entry: Dictionary = _pooled_dict(_enemy_pool, enemy_idx)
		entry["kind"] = enemy.kind
		entry["cell"] = enemy.cell
		entry["visual"] = enemy.visual_position()
		entry["hp"] = enemy.hp
		entry["footprint"] = enemy.footprint
		_enemies.append(entry)
		enemy_idx += 1

	_shots.clear()
	var shot_idx: int = 0
	for shot in session.projectiles:
		if shot.active:
			var entry: Dictionary = _pooled_dict(_shot_pool, shot_idx)
			entry["position"] = shot.position
			entry["velocity"] = shot.velocity
			entry["ttl"] = shot.ttl
			_shots.append(entry)
			shot_idx += 1

	_enemy_shots.clear()
	var enemy_shot_idx: int = 0
	for shot in session.enemy_projectiles:
		if shot.active:
			var entry: Dictionary = _pooled_dict(_enemy_shot_pool, enemy_shot_idx)
			entry["position"] = shot.position
			entry["velocity"] = shot.velocity
			entry["ttl"] = shot.ttl
			_enemy_shots.append(entry)
			enemy_shot_idx += 1

	_hazards.clear()
	var hazard_idx: int = 0
	for hazard in session.hazards.hazards:
		var cell: Vector3i = hazard.get("cell", Vector3i.ZERO)
		var entry: Dictionary = _pooled_dict(_hazard_pool, hazard_idx)
		entry["kind"] = hazard.get("kind", "mine")
		entry["cell"] = cell
		entry["active"] = session.hazards.active_at(cell)
		_hazards.append(entry)
		hazard_idx += 1

	_pickups = session.pickups.pickups
	_bombs = session.bombs.snapshot()
	_mines = session.mines.snapshot()
	_popups = session.score_popups.snapshot()
	_build_render_list()
	_queue_both_redraws()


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
	## Age transient effects in place and flap phoenix wings without mutating core state.
	if delta <= 0.0:
		return
	var changed: bool = false
	if not _reduced_motion:
		_flap_time += delta * PHOENIX_FLAP_SPEED
		if not _enemies.is_empty():
			changed = true
	for i in range(tracers.size() - 1, -1, -1):
		var age: float = float(tracers[i]["age"]) + delta
		if age >= TRACER_LIFETIME:
			tracers.remove_at(i)
		else:
			tracers[i]["age"] = age
		changed = true
	for i in range(fireballs.size() - 1, -1, -1):
		var age: float = float(fireballs[i]["age"]) + delta
		if age >= FIREBALL_LIFETIME:
			fireballs.remove_at(i)
		else:
			fireballs[i]["age"] = age
		changed = true
	if changed:
		_queue_both_redraws()


func _queue_both_redraws() -> void:
	queue_redraw()
	if _foreground != null and is_instance_valid(_foreground):
		_foreground.queue_redraw()


func _pooled_dict(pool: Array[Dictionary], index: int) -> Dictionary:
	while pool.size() <= index:
		pool.append({})
	return pool[index]


func _build_render_list() -> void:
	## Collect walls and dynamic entities into one pooled, depth-sorted list.
	_render_items.clear()
	for seg in _wall_segments:
		_add_item("wall", seg["world"], seg, float(seg["depth"]))
	for hazard in _hazards:
		var hworld: Vector3 = Vector3(hazard.get("cell", Vector3i.ZERO))
		_add_item("hazard", hworld, hazard, Iso.depth_key(hworld))
	for pickup in _pickups:
		var pworld: Vector3 = Vector3(pickup.get("cell", Vector3i.ZERO))
		_add_item("pickup", pworld, pickup, Iso.depth_key(pworld))
	for enemy in _enemies:
		var eworld: Vector3 = enemy.get("visual", Vector3(enemy.get("cell", Vector3i.ZERO)))
		_add_item("enemy", eworld, enemy, Iso.depth_key(eworld))
	for shot in _shots:
		var sworld: Vector3 = shot.get("position", Vector3.ZERO)
		_add_item("shot", sworld, shot, Iso.depth_key(sworld))
	for shot in _enemy_shots:
		var esworld: Vector3 = shot.get("position", Vector3.ZERO)
		_add_item("enemy_shot", esworld, shot, Iso.depth_key(esworld))
	for bomb in _bombs:
		var bworld: Vector3 = bomb.get("position", Vector3.ZERO)
		_add_item("bomb", bworld, bomb, Iso.depth_key(bworld))
	for mine in _mines:
		var mworld: Vector3 = mine.get("position", Vector3.ZERO)
		_add_item("mine", mworld, mine, Iso.depth_key(mworld))
	for popup in _popups:
		var popworld: Vector3 = Vector3(popup.get("cell", Vector3i.ZERO))
		_add_item("popup", popworld, popup, Iso.depth_key(popworld) + 50.0)
	_add_item("player", _player_cell, _player_marker_data, Iso.depth_key(_player_cell))

	_render_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var depth_a: float = float(a["depth"])
		var depth_b: float = float(b["depth"])
		if is_equal_approx(depth_a, depth_b):
			return int(a["sequence"]) < int(b["sequence"])
		return depth_a < depth_b
	)

	_player_sort_index = _render_items.size() - 1
	for i in range(_render_items.size()):
		if str(_render_items[i]["kind"]) == "player":
			_player_sort_index = i
			break


func _add_item(kind: String, world: Vector3, data: Dictionary, depth: float) -> void:
	var seq: int = _render_items.size()
	var item: Dictionary = _pooled_dict(_item_pool, seq)
	item["kind"] = kind
	item["world"] = world
	item["data"] = data
	item["depth"] = depth
	item["sequence"] = seq
	_render_items.append(item)


func _draw() -> void:
	_canvas = self
	_drawing_foreground = false
	for tracer in tracers:
		_draw_tracer(tracer)
	for fireball in fireballs:
		_draw_fireball(fireball)
	var limit: int = _player_sort_index + 1 if _foreground != null else _render_items.size()
	limit = mini(limit, _render_items.size())
	for i in range(limit):
		_draw_item(_render_items[i])


func _draw_foreground() -> void:
	if _foreground == null or not is_instance_valid(_foreground):
		return
	_canvas = _foreground
	_drawing_foreground = true
	for i in range(_player_sort_index + 1, _render_items.size()):
		_draw_item(_render_items[i])


func _draw_item(item: Dictionary) -> void:
	var kind: String = str(item["kind"])
	var data: Dictionary = item["data"]
	match kind:
		"wall":
			_draw_wall_segment(data)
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
			# ShipView draws the interpolated fighter at z_index = 3; this node
			# owns the contact shadow, altitude tether, and depth-sort split.
			_draw_player_shadow()


func _color(role: String) -> Color:
	return Palette.color(_palette, role)


func _dof_color(base: Color, world_z: float) -> Color:
	## Subtle focal-plane Depth-of-Field shading: far objects blend smoothly into
	## horizon haze while entities near the player's depth plane stay crisp.
	var dz: float = world_z - _player_cell.z
	if dz > 1.5:
		var fog_t: float = clampf((dz - 1.5) * 0.085, 0.0, 0.42)
		var fog := Color(DOF_FOG_COLOR.r, DOF_FOG_COLOR.g, DOF_FOG_COLOR.b, base.a)
		return base.lerp(fog, fog_t)
	if dz < -1.0:
		var near_t: float = clampf((-1.0 - dz) * 0.06, 0.0, 0.20)
		return base.darkened(near_t)
	return base


func _draw_wall_segment(seg: Dictionary) -> void:
	var x: int = int(seg["x"])
	var z: int = int(seg["z"])
	var y_start: int = int(seg["y_start"])
	var y_end: int = int(seg["y_end"])
	var style: int = int(seg["style"])
	var cell := Vector3i(x, y_end, z)
	var base: Vector2 = Iso.project(Vector3(float(x), float(y_start), float(z)))
	var span: float = float(y_end - y_start + 1)

	# Smart foreground occlusion fade: keep foreground towers readable without
	# hiding the player fighter when it passes directly behind them.
	var alpha: float = 1.0
	if _drawing_foreground:
		var mid_screen: Vector2 = base + Vector2(0.0, -Iso.TILE_VERTICAL * span * 0.5)
		var dist: float = mid_screen.distance_to(_player_screen)
		if dist < FOREGROUND_FADE_RADIUS:
			alpha = lerpf(0.50, 1.0, clampf(dist / FOREGROUND_FADE_RADIUS, 0.0, 1.0))

	var tint: Color = Palette.tint(_palette)
	var face: Color = _dof_color(STYLE_FACE[style] * tint, float(z))
	var side: Color = _dof_color(STYLE_SIDE[style] * tint, float(z))
	var roof: Color = _dof_color(STYLE_TOP[style] * tint, float(z))
	var edge: Color = _dof_color(WALL_EDGE_COLOR * tint, float(z))
	face.a *= alpha
	side.a *= alpha
	roof.a *= alpha
	edge.a *= alpha

	if y_start > 0:
		# Elevated overpass / high wall (`^`) with open flight corridor beneath.
		var ground: Vector2 = Iso.project(Vector3(float(x), 0.0, float(z)))
		var hw: float = Iso.TILE_HALF_WIDTH * 0.92
		var pylon_color: Color = side
		pylon_color.a *= 0.55
		_canvas.draw_line(ground + Vector2(-hw * 0.85, 0.0),
			base + Vector2(-hw * 0.85, 0.0), pylon_color, 2.0)
		_canvas.draw_line(ground + Vector2(hw * 0.85, 0.0),
			base + Vector2(hw * 0.85, 0.0), pylon_color, 2.0)
		_draw_prism(base, span, 0.94, face, side, roof, edge, cell, int(span), alpha)
		var clearance: Color = _color("hazard_gate")
		clearance.a = 0.55 * alpha
		_canvas.draw_line(base + Vector2(-hw * 0.65, 4.0),
			base + Vector2(hw * 0.65, 4.0), clearance, 2.0)
		return

	# Ground-rooted buildings with collision-faithful top height (`y_end + 1`).
	match style:
		0:
			var top: Vector2 = _draw_prism(
				base, span, 0.72, face, side, roof, edge, cell, int(span), alpha)
			_canvas.draw_line(top, top + Vector2(0.0, -8.0), edge, 1.5)
			var beacon: Color = Color(1.0, 0.35, 0.30, 0.90 * alpha)
			_canvas.draw_circle(top + Vector2(0.0, -9.0), 2.0, beacon)
		1:
			var top: Vector2 = _draw_prism(
				base, span, 0.96, face, side, roof, edge, cell, int(span), alpha)
			_canvas.draw_rect(Rect2(top + Vector2(-9.0, -5.0), Vector2(8.0, 4.0)),
				roof.darkened(0.25), true)
		2:
			var lower_h: float = maxf(span * 0.65, 0.5)
			var mid: Vector2 = _draw_prism(
				base, lower_h, 0.94, face, side, roof, edge, cell, 1, alpha)
			_draw_prism(mid, span - lower_h, 0.60,
				face.lightened(0.08), side, roof, edge, cell, 1, alpha)
		3:
			_draw_prism(base + Vector2(-10.0, 0.0), span, 0.46,
				face, side, roof, edge, cell, int(span), alpha)
			_draw_prism(base + Vector2(10.0, 0.0), maxf(span - 0.35, 0.5), 0.46,
				face.darkened(0.08), side, roof, edge, cell, maxi(int(span) - 1, 1), alpha)
		_:
			var top: Vector2 = _draw_prism(
				base, maxf(span - 0.25, 0.55), 0.88, face, side, roof, edge, cell, int(span), alpha)
			var radius: float = Iso.TILE_HALF_WIDTH * 0.52
			var dome := PackedVector2Array([top + Vector2(-radius, 0.0)])
			for i in range(9):
				var angle: float = PI + PI * float(i) / 8.0
				dome.append(top + Vector2(cos(angle) * radius, sin(angle) * radius * 0.55))
			dome.append(top + Vector2(radius, 0.0))
			_canvas.draw_colored_polygon(dome, roof.darkened(0.15))
			_canvas.draw_polyline(dome, edge, 1.0, true)


func _draw_prism(
		base: Vector2,
		height: float,
		width_scale: float,
		face: Color,
		side: Color,
		roof: Color,
		edge: Color,
		cell: Vector3i,
		rows: int,
		alpha: float) -> Vector2:
	var hw: float = Iso.TILE_HALF_WIDTH * width_scale
	var hh: float = Iso.TILE_HALF_HEIGHT * width_scale
	var top: Vector2 = base + Vector2(0.0, -Iso.TILE_VERTICAL * height)
	var left := PackedVector2Array([
		base + Vector2(-hw, 0.0), base + Vector2(0.0, hh),
		top + Vector2(0.0, hh), top + Vector2(-hw, 0.0),
	])
	var right := PackedVector2Array([
		base + Vector2(0.0, hh), base + Vector2(hw, 0.0),
		top + Vector2(hw, 0.0), top + Vector2(0.0, hh),
	])
	var top_diamond := PackedVector2Array([
		top + Vector2(0.0, -hh), top + Vector2(hw, 0.0),
		top + Vector2(0.0, hh), top + Vector2(-hw, 0.0),
	])
	_canvas.draw_colored_polygon(left, face)
	_canvas.draw_colored_polygon(right, side)
	_canvas.draw_polyline(left, edge, 1.0, true)
	_canvas.draw_polyline(right, edge.darkened(0.3), 1.0, true)
	_canvas.draw_colored_polygon(top_diamond, roof)
	var win: Color = _dof_color(WINDOW_COLOR, float(cell.z))
	win.a *= alpha
	for row in range(maxi(rows, 0)):
		var t: float = (float(row) + 0.55) / float(maxi(rows, 1))
		var left_a: Vector2 = top.lerp(base + Vector2(-hw, 0.0), t)
		var left_b: Vector2 = (top + Vector2(0.0, hh)).lerp(base + Vector2(0.0, hh), t)
		var right_a: Vector2 = (top + Vector2(0.0, hh)).lerp(base + Vector2(0.0, hh), t)
		var right_b: Vector2 = (top + Vector2(hw, 0.0)).lerp(base + Vector2(hw, 0.0), t)
		for col in range(3):
			var u: float = 0.22 + float(col) * 0.28
			var lit: bool = sin(float(cell.x) * 4.1 + float(cell.z) * 9.7
				+ float(row) * 2.3 + float(col) * 5.9) > -0.1
			if not lit:
				continue
			var lp: Vector2 = left_a.lerp(left_b, u)
			var rp: Vector2 = right_a.lerp(right_b, u)
			_canvas.draw_line(lp, lp + Vector2(4.0, 0.0), win, 2.0)
			_canvas.draw_line(rp, rp + Vector2(-4.0, 0.0), win.darkened(0.15), 2.0)
	return top


func _draw_hazard(data: Dictionary) -> void:
	var cell: Vector3i = data.get("cell", Vector3i.ZERO)
	var world: Vector3 = Vector3(cell)
	var center: Vector2 = Iso.project(world)
	var kind: String = str(data.get("kind", "mine"))
	var active: bool = bool(data.get("active", true))
	var color: Color = _dof_color(_color("hazard_" + kind), world.z)
	if not active:
		color.a *= 0.30
	if world.y > 0.05 and kind != "silo":
		_draw_shadow(world, 0.65, cell.y)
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
				_canvas.draw_line(from, from + Vector2(cos(angle), sin(angle)) * 5.0, color, 1.5)


func _draw_pickup(data: Dictionary) -> void:
	var kind: String = str(data.get("kind", "score"))
	var cell: Vector3i = data.get("cell", Vector3i.ZERO)
	var world: Vector3 = Vector3(cell)
	var center: Vector2 = Iso.project(world)
	var ttl: float = maxf(float(data.get("ttl", 1.0)), 0.0)
	var alpha: float = clampf(minf(ttl, 2.0) * 0.5, 0.25, 1.0)
	var color: Color = _dof_color(_color("pickup_" + kind), world.z)
	color.a = alpha
	if world.y > 0.05:
		_draw_shadow(world, 0.65, cell.y)
	_draw_shape(center, Palette.shape(kind), color, 0.85)
	_canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-6.0, -18.0),
		Palette.altitude_mark(cell.y).substr(0, 1),
		HORIZONTAL_ALIGNMENT_CENTER, -1, 8, color)


func _draw_enemy(enemy: Dictionary) -> void:
	var cell: Vector3i = enemy.get("cell", Vector3i.ZERO)
	var world: Vector3 = enemy.get("visual", Vector3(cell))
	var center: Vector2 = Iso.project(world)
	var kind: String = str(enemy.get("kind", "scout"))
	var color: Color = _dof_color(_color("enemy_" + kind), world.z)
	var footprint: int = maxi(int(enemy.get("footprint", 1)), 1)
	_draw_shadow(world, 0.9 + 0.25 * float(footprint - 1), cell.y)
	_draw_shape(center, Palette.shape(kind), color, 1.0 + 0.25 * float(footprint - 1))
	if footprint > 1:
		_canvas.draw_arc(center, 18.0, 0.0, TAU, 16, color, 1.5)
	var hp: int = int(enemy.get("hp", 1))
	if hp > 1:
		for pip in range(mini(hp, 8)):
			var offset: float = float(pip - (mini(hp, 8) - 1) * 0.5) * 5.0
			_canvas.draw_rect(Rect2(center + Vector2(offset - 1.5, -22.0), Vector2(3.0, 3.0)),
				_color("warning"))
	_canvas.draw_string(ThemeDB.fallback_font, center + Vector2(12.0, 10.0),
		Palette.altitude_mark(cell.y).substr(0, 1),
		HORIZONTAL_ALIGNMENT_CENTER, -1, 8, color)


func _draw_shot(shot: Dictionary) -> void:
	var shot_pos: Vector3 = shot["position"]
	var center: Vector2 = Iso.project(shot_pos)
	var tail: Vector2 = Iso.project(shot_pos - Vector3(0, 0, 0.8))
	_canvas.draw_line(tail, center, _color("shot"), 3.0)
	_canvas.draw_circle(center, 2.5, _color("shot"))


func _draw_enemy_shot(shot: Dictionary) -> void:
	var shot_pos: Vector3 = shot["position"]
	var velocity: Vector3 = shot.get("velocity", Vector3.ZERO)
	var center: Vector2 = Iso.project(shot_pos)
	if velocity.y > 0.5:
		var missile_tail: Vector2 = Iso.project(shot_pos - Vector3(0.0, 0.5, 0.0))
		var plume: Color = _color("fireball_glow")
		var body: Color = _color("hazard_silo")
		if shot_pos.y > 0.1:
			_draw_shadow(shot_pos, 0.55, int(round(shot_pos.y)))
		_canvas.draw_line(missile_tail, center, plume, 3.0)
		_draw_shape(center, "arrow", body, 0.65)
		_canvas.draw_circle(missile_tail, 3.0, _color("fireball_core"))
		return
	var tail: Vector2 = Iso.project(shot_pos + Vector3(0, 0, 0.6))
	_canvas.draw_line(tail, center, _color("enemy_shot"), 2.5)
	_draw_shape(center, "square", _color("enemy_shot"), 0.45)


func _draw_bomb(bomb: Dictionary) -> void:
	var world: Vector3 = bomb["position"]
	var center: Vector2 = Iso.project(world)
	if world.y > 0.05:
		_draw_shadow(world, 0.6, int(round(world.y)))
	_draw_shape(center, "ring", _color("bomb"), 0.8)
	_canvas.draw_arc(center, 8.0, 0.0, TAU, 16, _color("bomb"), 1.0)


func _draw_mine(mine: Dictionary) -> void:
	var world: Vector3 = mine["position"]
	var center: Vector2 = Iso.project(world)
	var color: Color = _color("mine")
	if not bool(mine.get("armed", true)):
		color = Color(color.r, color.g, color.b, 0.4)
	_draw_shape(center, "ring", color, 0.7)
	_canvas.draw_circle(center, 2.0, color)


func _draw_popup(popup: Dictionary) -> void:
	var center: Vector2 = Iso.project(popup["cell"])
	var age: float = float(popup["age"])
	var ttl: float = maxf(float(popup["ttl"]), 0.001)
	var alpha: float = clampf(1.0 - age / ttl, 0.0, 1.0)
	var color: Color = _color("popup")
	color.a = alpha
	_canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-18.0, -28.0 - age * 28.0),
		"+%d" % int(popup["amount"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 12, color)


func _draw_player_shadow() -> void:
	## Ground the player with shadow + altitude reticle without duplicating ShipView.
	_draw_shadow(_player_cell, 1.05, int(round(_player_cell.y)))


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
		_canvas.draw_line(start + Vector2(0.0, offset), finish + Vector2(offset, offset * 0.35),
			color, 2.0)
		_canvas.draw_circle(finish + Vector2(offset, offset * 0.35), 2.0, color)


func _draw_phoenix(center: Vector2, color: Color, shape_scale: float) -> void:
	## Layered wings, tail plumes, crest and beak make the bird read as a phoenix.
	var s: float = maxf(shape_scale, 0.1)
	var flap: float = 0.0 if _reduced_motion else sin(_flap_time)
	var tip_y: float = -1.0 - 8.0 * flap
	var wing: Color = _color("phoenix_wing")
	var core: Color = _color("fireball_core")
	var glow: Color = _color("fireball_glow")
	_canvas.draw_arc(center, 17.0 * s, 0.0, TAU, 20, Color(color.r, color.g, color.b, 0.28), 1.0)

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
	_canvas.draw_circle(center + Vector2(0, -13) * s, 3.2 * s, color)
	_polygon(center, [
		Vector2(0, -20) * s, Vector2(3, -15) * s, Vector2(-3, -15) * s,
	], core)
	for crest in range(-1, 2):
		var root: Vector2 = center + Vector2(float(crest) * 2.0 * s, -15.0 * s)
		_canvas.draw_line(root, root + Vector2(float(crest) * 3.0 * s, -7.0 * s),
			glow, 1.5)


func _draw_fireball(fireball: Dictionary) -> void:
	## Draw a glowing ember arcing from a phoenix's beak to its target.
	var t: float = clampf(float(fireball["age"]) / FIREBALL_LIFETIME, 0.0, 1.0)
	var from: Vector2 = Iso.project(Vector3(fireball["from"]))
	var to: Vector2 = Iso.project(Vector3(fireball["to"]))
	var fireball_pos: Vector2 = from.lerp(to, t)
	fireball_pos.y -= sin(t * PI) * 10.0
	fireball_pos.x += sin(t * 12.0 + float(fireball.get("phase", 0.0))) * 2.0
	var tail: Vector2 = fireball_pos.lerp(from, 0.28)
	tail.y += 4.0
	var glow: Color = _color("fireball_glow")
	var core: Color = _color("fireball_core")
	glow.a *= 1.0 - t
	core.a *= 1.0 - t
	_canvas.draw_line(tail, fireball_pos, glow, 5.0)
	_canvas.draw_circle(fireball_pos, 6.0 - 2.0 * t, glow)
	_canvas.draw_circle(fireball_pos, 3.4 - 1.2 * t, core)


func _draw_shadow(world: Vector3, size: float = 1.0, altitude: int = 0) -> void:
	## Ground the ship and airborne entities with an altitude-aware contact
	## shadow plus a subtle vertical altitude drop-line for crisp depth reading.
	var ground: Vector2 = Iso.project(Vector3(world.x, 0.0, world.z))
	var color: Color = _color("shadow")
	var lift: int = clampi(altitude, 0, 3)
	color.a *= maxf(0.42 - 0.07 * float(lift), 0.16)
	var shadow_scale: float = maxf(size, 0.1) * (1.0 + 0.12 * float(lift))
	var radius: Vector2 = Vector2(
		Iso.TILE_HALF_WIDTH * 0.48 * shadow_scale, Iso.TILE_HALF_HEIGHT * 0.40 * shadow_scale)
	var points: Array[Vector2] = []
	for i in range(10):
		var angle: float = TAU * float(i) / 10.0
		points.append(Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	_polygon(ground, points, color)
	if world.y > 0.08:
		var airborne: Vector2 = Iso.project(world)
		var tether: Color = _color("wall_edge")
		tether.a = clampf(0.28 - 0.04 * float(lift), 0.12, 0.28)
		_canvas.draw_line(ground, airborne, tether, 1.0)
		_canvas.draw_circle(ground, 2.2, tether)


func _polygon(center: Vector2, points: Array[Vector2], color: Color) -> void:
	var packed := PackedVector2Array()
	for point in points:
		packed.append(center + point)
	_canvas.draw_colored_polygon(packed, color)


func _draw_shape(center: Vector2, shape: String, color: Color, shape_scale: float) -> void:
	## Draw a non-color silhouette so every entity identity is shape-coded too.
	var s: float = maxf(shape_scale, 0.1)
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
			_canvas.draw_line(center + Vector2(-10 * s, 0), center + Vector2(10 * s, 0), color, 3.0)
			_canvas.draw_line(center + Vector2(0, -10 * s), center + Vector2(0, 10 * s), color, 3.0)
		"bar":
			_canvas.draw_rect(Rect2(center - Vector2(14 * s, 4 * s), Vector2(28 * s, 8 * s)), color)
		"silo":
			_canvas.draw_arc(center, 10.0 * s, 0.0, TAU, 16, color, 2.5)
			_canvas.draw_circle(center, 5.5 * s, Color(0.04, 0.07, 0.12, 0.92))
			_polygon(center, [
				Vector2(0, -13) * s, Vector2(4, -3) * s, Vector2(-4, -3) * s,
			], _color("fireball_core"))
		"ring":
			_canvas.draw_arc(center, 7.0 * s, 0.0, TAU, 16, color, 2.5)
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
			_canvas.draw_circle(center + Vector2(0, -5 * s), 3.0 * s,
				_color("enemy_space_bird"))
		"phoenix":
			_draw_phoenix(center, color, s)
		_:
			_polygon(center, [
				Vector2(0, -13) * s, Vector2(13, 0) * s,
				Vector2(0, 10) * s, Vector2(-13, 0) * s,
			], color)
