extends Node2D
## Unified per-voxel depth-sorted 3D canvas for walls, hazards, pickups, combat,
## rockets, volcano lava spouts, and shadows.
##
## Every gameplay-visible entity and individual `(x, y, z)` wall voxel is sorted
## far-to-near using exact 3D camera-ray depth (`IsoProjection.depth_key`).
## Items behind (and including) the player paint on this node (`z_index = 2`),
## `ShipView` paints at `z_index = 3`, and `_foreground` (`z_index = 4`) paints
## strictly nearer occluders with deep X-ray glass cutaway so the fighter is
## never obscured.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

const MAX_TRACERS: int = 48
const TRACER_LIFETIME: float = 0.35
const MAX_FIREBALLS: int = 32
const FIREBALL_LIFETIME: float = 0.55
const PHOENIX_FLAP_SPEED: float = 12.0
const DOF_FOG_COLOR := Color(0.04, 0.08, 0.20, 1.0)
const VOLCANIC_FOG_COLOR := Color(0.22, 0.06, 0.03, 1.0)
const WALL_EDGE_COLOR := Color(0.42, 0.88, 0.98, 0.80)
const VOLCANIC_EDGE_COLOR := Color(1.0, 0.42, 0.14, 0.82)
const WINDOW_COLOR := Color(1.0, 0.78, 0.32, 0.88)
const FOREGROUND_FADE_RADIUS: float = 84.0
const PLAYER_OCCLUDE_RADIUS: float = 48.0

const STYLE_FACE: Array[Color] = [
	Color(0.09, 0.26, 0.40, 1.0),
	Color(0.08, 0.22, 0.35, 1.0),
	Color(0.11, 0.30, 0.43, 1.0),
	Color(0.07, 0.24, 0.38, 1.0),
	Color(0.10, 0.27, 0.38, 1.0),
]
const STYLE_SIDE: Array[Color] = [
	Color(0.04, 0.14, 0.24, 1.0),
	Color(0.04, 0.11, 0.21, 1.0),
	Color(0.05, 0.17, 0.26, 1.0),
	Color(0.04, 0.13, 0.23, 1.0),
	Color(0.05, 0.15, 0.22, 1.0),
]
const STYLE_TOP: Array[Color] = [
	Color(0.22, 0.52, 0.68, 1.0),
	Color(0.18, 0.44, 0.58, 1.0),
	Color(0.26, 0.58, 0.72, 1.0),
	Color(0.20, 0.48, 0.64, 1.0),
	Color(0.24, 0.54, 0.66, 1.0),
]

const VOLCANIC_FACE: Array[Color] = [
	Color(0.24, 0.11, 0.09, 1.0),
	Color(0.20, 0.09, 0.08, 1.0),
	Color(0.28, 0.13, 0.10, 1.0),
]
const VOLCANIC_SIDE: Array[Color] = [
	Color(0.13, 0.05, 0.05, 1.0),
	Color(0.11, 0.04, 0.04, 1.0),
	Color(0.15, 0.06, 0.05, 1.0),
]
const VOLCANIC_TOP: Array[Color] = [
	Color(0.38, 0.18, 0.13, 1.0),
	Color(0.32, 0.15, 0.11, 1.0),
	Color(0.42, 0.20, 0.14, 1.0),
]

var _palette: String = "default"
var _theme: String = "trench"
var _reduced_motion: bool = false
var _flap_time: float = 0.0
var fireballs: Array[Dictionary] = []
var tracers: Array[Dictionary] = []

var _wall_voxels: Array[Dictionary] = []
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
var _foreground_overlapped_player: bool = false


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
	_wall_voxels.clear()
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
	## Precompute individual `(x, y, z)` wall voxels once per level so every
	## altitude layer sorts accurately around the airborne fighter.
	_wall_voxels.clear()
	if grid == null:
		return
	var occupied: Dictionary = {}
	var walls: Array[Vector3i] = grid.wall_cells()
	for cell in walls:
		occupied[cell] = true
	for cell in walls:
		var above: bool = occupied.has(Vector3i(cell.x, cell.y + 1, cell.z))
		var below: bool = occupied.has(Vector3i(cell.x, cell.y - 1, cell.z))
		var style: int = absi(cell.x * 13 + cell.z * 7 + cell.x * cell.z) % STYLE_FACE.size()
		var world := Vector3(float(cell.x), float(cell.y), float(cell.z))
		_wall_voxels.append({
			"cell": cell,
			"world": world,
			"depth": Iso.depth_key(world),
			"style": style,
			"has_above": above,
			"has_below": below,
		})
	_queue_both_redraws()


func set_theme(theme_name: String) -> void:
	## Switch wall and atmospheric DoF theme ("trench" or "volcanic").
	var normalized: String = "volcanic" if theme_name == "volcanic" else "trench"
	if _theme == normalized:
		return
	_theme = normalized
	_queue_both_redraws()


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
			entry["kind"] = shot.kind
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
			entry["kind"] = shot.kind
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
	## Age transient effects in place and drive phoenix/rocket/lava animation.
	if delta <= 0.0:
		return
	var changed: bool = false
	if not _reduced_motion:
		_flap_time += delta * PHOENIX_FLAP_SPEED
		if not _enemies.is_empty() or not _enemy_shots.is_empty() or not _hazards.is_empty():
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
	## Collect wall voxels and dynamic entities into one pooled, depth-sorted list.
	_render_items.clear()
	for voxel in _wall_voxels:
		_add_item("wall", voxel["world"], voxel, float(voxel["depth"]))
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
		_add_item("popup", popworld, popup, Iso.depth_key(popworld) + 20.0)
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
	_foreground_overlapped_player = false
	for i in range(_player_sort_index + 1, _render_items.size()):
		_draw_item(_render_items[i])
	if _foreground_overlapped_player:
		# Subtle tactical locator ring ensures the pilot never loses ship position
		# when flying directly under an overpass or behind a near-rim tower.
		var ring: Color = _color("player")
		ring.a = 0.78
		_canvas.draw_arc(_player_screen, 22.0, 0.0, TAU, 24, ring, 1.5)


func _draw_item(item: Dictionary) -> void:
	var kind: String = str(item["kind"])
	var data: Dictionary = item["data"]
	match kind:
		"wall":
			_draw_wall_voxel(data)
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
	## Focal-plane Depth-of-Field shading: far geometry blends progressively into
	## horizon haze while the player's active focal plane stays crisp and vibrant.
	var fog_base: Color = VOLCANIC_FOG_COLOR if _theme == "volcanic" else DOF_FOG_COLOR
	var dz: float = world_z - _player_cell.z
	if dz > 1.0:
		var fog_t: float = clampf((dz - 1.0) * 0.11, 0.0, 0.52)
		var fog := Color(fog_base.r, fog_base.g, fog_base.b, base.a)
		return base.lerp(fog, fog_t)
	if dz < -0.5:
		var near_t: float = clampf((-0.5 - dz) * 0.09, 0.0, 0.28)
		return base.darkened(near_t)
	return base


func _draw_wall_voxel(voxel: Dictionary) -> void:
	var cell: Vector3i = voxel["cell"]
	var style: int = int(voxel["style"])
	var has_above: bool = bool(voxel["has_above"])
	var has_below: bool = bool(voxel["has_below"])
	var base: Vector2 = Iso.project(Vector3(float(cell.x), float(cell.y), float(cell.z)))

	# Deep X-ray glass cutaway for foreground walls near the fighter so even
	# multiple overlapping foreground voxels never hide the ship silhouette.
	# Distance is measured to the voxel's full screen-space cube rect, not just
	# its center, so tall/wide towers whose edges overlap the fighter still fade.
	var fill_alpha: float = 1.0
	var edge_alpha: float = 1.0
	if _drawing_foreground:
		var hw: float = Iso.TILE_HALF_WIDTH
		var hh: float = Iso.TILE_HALF_HEIGHT
		var cube_rect := Rect2(
			base.x - hw, base.y - Iso.TILE_VERTICAL - hh,
			hw * 2.0, Iso.TILE_VERTICAL + hh * 2.0)
		var closest := Vector2(
			clampf(_player_screen.x, cube_rect.position.x, cube_rect.end.x),
			clampf(_player_screen.y, cube_rect.position.y, cube_rect.end.y))
		var dist: float = closest.distance_to(_player_screen)
		if dist < PLAYER_OCCLUDE_RADIUS:
			_foreground_overlapped_player = true
		if dist < FOREGROUND_FADE_RADIUS:
			var t: float = clampf(dist / FOREGROUND_FADE_RADIUS, 0.0, 1.0)
			fill_alpha = lerpf(0.08, 0.88, t * t)
			edge_alpha = lerpf(0.36, 0.92, t)

	var tint: Color = Palette.tint(_palette)
	var volcanic: bool = _theme == "volcanic"
	var face_raw: Color = VOLCANIC_FACE[style % VOLCANIC_FACE.size()] if volcanic else STYLE_FACE[style]
	var side_raw: Color = VOLCANIC_SIDE[style % VOLCANIC_SIDE.size()] if volcanic else STYLE_SIDE[style]
	var roof_raw: Color = VOLCANIC_TOP[style % VOLCANIC_TOP.size()] if volcanic else STYLE_TOP[style]
	var edge_raw: Color = VOLCANIC_EDGE_COLOR if volcanic else WALL_EDGE_COLOR

	var face: Color = _dof_color(face_raw * tint, float(cell.z))
	var side: Color = _dof_color(side_raw * tint, float(cell.z))
	var roof: Color = _dof_color(roof_raw * tint, float(cell.z))
	var edge: Color = _dof_color(edge_raw * tint, float(cell.z))
	face.a *= fill_alpha
	side.a *= fill_alpha
	roof.a *= fill_alpha
	edge.a *= edge_alpha

	# Elevated overpass block (`y > 0` with open flight space beneath).
	if cell.y > 0 and not has_below:
		var ground: Vector2 = Iso.project(Vector3(float(cell.x), 0.0, float(cell.z)))
		var hw: float = Iso.TILE_HALF_WIDTH * 0.92
		var pylon: Color = side
		pylon.a *= 0.35
		_canvas.draw_line(ground + Vector2(-hw * 0.82, 0.0),
			base + Vector2(-hw * 0.82, 0.0), pylon, 1.5)
		_canvas.draw_line(ground + Vector2(hw * 0.82, 0.0),
			base + Vector2(hw * 0.82, 0.0), pylon, 1.5)
		_draw_cube(base, 0.92, face, side, roof, edge, cell, not has_above, fill_alpha)
		var clearance: Color = _color("hazard_gate")
		clearance.a = 0.50 * edge_alpha
		_canvas.draw_line(base + Vector2(-hw * 0.62, 3.0),
			base + Vector2(hw * 0.62, 3.0), clearance, 1.8)
		return

	var width_scale: float = 0.88 if (style == 0 and not has_above) else 0.96
	var top: Vector2 = _draw_cube(
		base, width_scale, face, side, roof, edge, cell, not has_above, fill_alpha)
	if not has_above and fill_alpha > 0.35:
		_draw_roof_detail(top, style, roof, edge, fill_alpha, volcanic)


func _draw_cube(
		base: Vector2,
		width_scale: float,
		face: Color,
		side: Color,
		roof: Color,
		edge: Color,
		cell: Vector3i,
		draw_top: bool,
		fill_alpha: float) -> Vector2:
	var hw: float = Iso.TILE_HALF_WIDTH * width_scale
	var hh: float = Iso.TILE_HALF_HEIGHT * width_scale
	var top: Vector2 = base + Vector2(0.0, -Iso.TILE_VERTICAL)
	var left := PackedVector2Array([
		base + Vector2(-hw, 0.0), base + Vector2(0.0, hh),
		top + Vector2(0.0, hh), top + Vector2(-hw, 0.0),
	])
	var right := PackedVector2Array([
		base + Vector2(0.0, hh), base + Vector2(hw, 0.0),
		top + Vector2(hw, 0.0), top + Vector2(0.0, hh),
	])
	_canvas.draw_colored_polygon(left, face)
	_canvas.draw_colored_polygon(right, side)
	_canvas.draw_polyline(left, edge, 1.0, true)
	_canvas.draw_polyline(right, edge.darkened(0.28), 1.0, true)
	if draw_top:
		var top_diamond := PackedVector2Array([
			top + Vector2(0.0, -hh), top + Vector2(hw, 0.0),
			top + Vector2(0.0, hh), top + Vector2(-hw, 0.0),
		])
		_canvas.draw_colored_polygon(top_diamond, roof)
		_canvas.draw_polyline(top_diamond, edge, 1.0, true)
	if fill_alpha > 0.30:
		var accent_base: Color = _color("lava_glow") if _theme == "volcanic" else WINDOW_COLOR
		var win: Color = _dof_color(accent_base, float(cell.z))
		win.a *= fill_alpha * 0.85
		var left_a: Vector2 = top.lerp(base + Vector2(-hw, 0.0), 0.52)
		var left_b: Vector2 = (top + Vector2(0.0, hh)).lerp(base + Vector2(0.0, hh), 0.52)
		var right_a: Vector2 = (top + Vector2(0.0, hh)).lerp(base + Vector2(0.0, hh), 0.52)
		var right_b: Vector2 = (top + Vector2(hw, 0.0)).lerp(base + Vector2(hw, 0.0), 0.52)
		for col in range(3):
			var u: float = 0.22 + float(col) * 0.28
			var lit: bool = sin(float(cell.x) * 4.1 + float(cell.z) * 9.7
				+ float(cell.y) * 2.3 + float(col) * 5.9) > 0.0
			if not lit:
				continue
			var lp: Vector2 = left_a.lerp(left_b, u)
			var rp: Vector2 = right_a.lerp(right_b, u)
			if _theme == "volcanic":
				_canvas.draw_line(lp, lp + Vector2(3.0, 5.0), win, 1.8)
				_canvas.draw_line(rp, rp + Vector2(-3.0, 4.0), win.darkened(0.2), 1.6)
			else:
				_canvas.draw_line(lp, lp + Vector2(4.0, 0.0), win, 1.8)
				_canvas.draw_line(rp, rp + Vector2(-4.0, 0.0), win.darkened(0.18), 1.8)
	return top


func _draw_roof_detail(
		top: Vector2,
		style: int,
		roof: Color,
		edge: Color,
		alpha: float,
		volcanic: bool) -> void:
	if volcanic:
		if style % 2 == 0:
			var crack: Color = _color("lava_core")
			crack.a = 0.55 * alpha
			_canvas.draw_line(top + Vector2(-8.0, 0.0), top + Vector2(5.0, -3.0), crack, 1.5)
		return
	match style:
		0:
			_canvas.draw_line(top, top + Vector2(0.0, -7.0), edge, 1.4)
			var beacon := Color(1.0, 0.35, 0.30, 0.85 * alpha)
			_canvas.draw_circle(top + Vector2(0.0, -8.0), 1.8, beacon)
		1:
			_canvas.draw_rect(Rect2(top + Vector2(-7.0, -4.0), Vector2(7.0, 3.5)),
				roof.darkened(0.25), true)
		4:
			var radius: float = Iso.TILE_HALF_WIDTH * 0.42
			var dome := PackedVector2Array([top + Vector2(-radius, 0.0)])
			for i in range(9):
				var angle: float = PI + PI * float(i) / 8.0
				dome.append(top + Vector2(cos(angle) * radius, sin(angle) * radius * 0.52))
			dome.append(top + Vector2(radius, 0.0))
			_canvas.draw_colored_polygon(dome, roof.darkened(0.14))
			_canvas.draw_polyline(dome, edge, 1.0, true)


func _draw_hazard(data: Dictionary) -> void:
	var cell: Vector3i = data.get("cell", Vector3i.ZERO)
	var world: Vector3 = Vector3(cell)
	var center: Vector2 = Iso.project(world)
	var kind: String = str(data.get("kind", "mine"))
	var active: bool = bool(data.get("active", true))
	var color: Color = _dof_color(_color("hazard_" + kind), world.z)
	if not active:
		color.a *= 0.30
	if world.y > 0.05 and kind != "silo" and kind != "volcano":
		_draw_shadow(world, 0.65, cell.y)
	if kind == "gate":
		_draw_shape(center, "bar", color, 1.25)
	elif kind == "silo":
		_draw_silo_hatch(center, color)
	elif kind == "volcano":
		_draw_volcano_cone(center, color)
	else:
		_draw_shape(center, "ring", color, 1.0)
		if active:
			for i in range(8):
				var angle: float = TAU * float(i) / 8.0
				var from: Vector2 = center + Vector2(cos(angle), sin(angle)) * 7.0
				_canvas.draw_line(from, from + Vector2(cos(angle), sin(angle)) * 5.0, color, 1.5)


func _draw_silo_hatch(center: Vector2, color: Color) -> void:
	## Armored cylindrical missile launch pad recessed into the trench floor.
	var pad := PackedVector2Array([
		center + Vector2(0.0, -10.0), center + Vector2(18.0, 0.0),
		center + Vector2(0.0, 10.0), center + Vector2(-18.0, 0.0),
	])
	_canvas.draw_colored_polygon(pad, Color(0.14, 0.18, 0.24, 0.96))
	_canvas.draw_polyline(pad, color, 2.0, true)
	_canvas.draw_circle(center, 7.0, Color(0.03, 0.05, 0.09, 0.98))
	_canvas.draw_arc(center, 7.5, 0.0, TAU, 16, color, 1.8)
	# Ready missile warhead peeking out of the launch tube.
	var tip := PackedVector2Array([
		center + Vector2(0.0, -9.0), center + Vector2(3.5, -2.0), center + Vector2(-3.5, -2.0),
	])
	_canvas.draw_colored_polygon(tip, Color(0.95, 0.24, 0.18, 0.95))


func _draw_volcano_cone(center: Vector2, color: Color) -> void:
	## Conical basalt volcano with glowing magma veins and bubbling caldera.
	var pulse: float = 0.5 + 0.5 * (0.0 if _reduced_motion else sin(_flap_time * 0.7))
	var cone := PackedVector2Array([
		center + Vector2(-24.0, 8.0),
		center + Vector2(-11.0, -14.0),
		center + Vector2(11.0, -14.0),
		center + Vector2(24.0, 8.0),
		center + Vector2(0.0, 14.0),
	])
	_canvas.draw_colored_polygon(cone, Color(0.18, 0.08, 0.07, 0.98))
	var shade := PackedVector2Array([
		center + Vector2(0.0, 14.0),
		center + Vector2(24.0, 8.0),
		center + Vector2(11.0, -14.0),
		center + Vector2(2.0, -12.0),
	])
	_canvas.draw_colored_polygon(shade, Color(0.10, 0.04, 0.04, 0.95))
	_canvas.draw_polyline(cone, Color(0.45, 0.18, 0.12, 0.85), 1.4, true)
	# Glowing lava veins down the slope.
	var vein: Color = _color("lava_glow")
	vein.a = 0.65 + 0.25 * pulse
	_canvas.draw_line(center + Vector2(-5.0, -11.0), center + Vector2(-12.0, 6.0), vein, 2.0)
	_canvas.draw_line(center + Vector2(4.0, -11.0), center + Vector2(10.0, 5.0), vein, 1.8)
	# Bubbling crater rim & molten caldera core.
	var caldera := PackedVector2Array([
		center + Vector2(-10.0, -13.0), center + Vector2(0.0, -17.0),
		center + Vector2(10.0, -13.0), center + Vector2(0.0, -9.0),
	])
	_canvas.draw_colored_polygon(caldera, color)
	_canvas.draw_circle(center + Vector2(0.0, -13.0), 4.2 + pulse * 1.4, _color("lava_core"))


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
	var shot_kind: String = str(shot.get("kind", "enemy_shot"))
	var center: Vector2 = Iso.project(shot_pos)
	if shot_kind == "lava_spout":
		_draw_lava_spout(shot_pos, center)
		return
	if shot_kind == "silo_missile" or velocity.y > 0.5:
		_draw_vertical_missile(shot_pos, center)
		return
	var tail: Vector2 = Iso.project(shot_pos + Vector3(0, 0, 0.6))
	_canvas.draw_line(tail, center, _color("enemy_shot"), 2.5)
	_draw_shape(center, "square", _color("enemy_shot"), 0.45)


func _draw_vertical_missile(shot_pos: Vector3, center: Vector2) -> void:
	## Detailed vertical rocket: red warhead nosecone, metallic white fuselage,
	## dark steel tail fins, hazard band, and animated exhaust flame + smoke trail.
	if shot_pos.y > 0.1:
		_draw_shadow(shot_pos, 0.55, int(round(shot_pos.y)))
	var flicker: float = 0.0 if _reduced_motion else sin(_flap_time * 2.4 + shot_pos.x * 3.0) * 3.5
	var nozzle: Vector2 = center + Vector2(0.0, 11.0)
	var ground: Vector2 = Iso.project(Vector3(shot_pos.x, 0.0, shot_pos.z))
	# Faint smoke puffs trailing from launch silo to nozzle.
	for i in range(1, 4):
		var t: float = float(i) * 0.24
		var puff_pos: Vector2 = nozzle.lerp(ground, t)
		var puff_alpha: float = maxf(0.10, 0.36 - t * 0.32)
		_canvas.draw_circle(puff_pos, 3.0 + float(i) * 1.4,
			Color(0.75, 0.80, 0.88, puff_alpha))
	# Outer orange and inner yellow-white rocket thruster flame.
	var outer_flame := PackedVector2Array([
		nozzle + Vector2(-4.5, 0.0),
		nozzle + Vector2(0.0, 16.0 + flicker),
		nozzle + Vector2(4.5, 0.0),
	])
	var inner_flame := PackedVector2Array([
		nozzle + Vector2(-2.5, 0.0),
		nozzle + Vector2(0.0, 10.0 + flicker * 0.6),
		nozzle + Vector2(2.5, 0.0),
	])
	_canvas.draw_colored_polygon(outer_flame, _color("fireball_glow"))
	_canvas.draw_colored_polygon(inner_flame, _color("fireball_core"))
	# Swept dark-steel stabilizer fins.
	var left_fin := PackedVector2Array([
		center + Vector2(-4.0, 3.0), center + Vector2(-10.0, 12.0), center + Vector2(-3.5, 11.0),
	])
	var right_fin := PackedVector2Array([
		center + Vector2(4.0, 3.0), center + Vector2(10.0, 12.0), center + Vector2(3.5, 11.0),
	])
	var fin_color := Color(0.24, 0.30, 0.38, 1.0)
	_canvas.draw_colored_polygon(left_fin, fin_color)
	_canvas.draw_colored_polygon(right_fin, fin_color)
	_canvas.draw_polyline(left_fin, Color(0.08, 0.12, 0.18, 1.0), 1.0, true)
	_canvas.draw_polyline(right_fin, Color(0.08, 0.12, 0.18, 1.0), 1.0, true)
	# Metallic white cylindrical rocket body with shaded right half & red band.
	var body := PackedVector2Array([
		center + Vector2(-4.2, -9.0), center + Vector2(4.2, -9.0),
		center + Vector2(4.2, 11.0), center + Vector2(-4.2, 11.0),
	])
	var body_shade := PackedVector2Array([
		center + Vector2(0.5, -9.0), center + Vector2(4.2, -9.0),
		center + Vector2(4.2, 11.0), center + Vector2(0.5, 11.0),
	])
	_canvas.draw_colored_polygon(body, Color(0.92, 0.95, 0.98, 1.0))
	_canvas.draw_colored_polygon(body_shade, Color(0.68, 0.74, 0.82, 1.0))
	_canvas.draw_rect(Rect2(center + Vector2(-4.2, -2.5), Vector2(8.4, 3.2)),
		Color(0.92, 0.22, 0.16, 1.0), true)
	_canvas.draw_polyline(body, Color(0.10, 0.14, 0.22, 1.0), 1.0, true)
	# Sharp crimson nosecone tip.
	var nose := PackedVector2Array([
		center + Vector2(0.0, -21.0),
		center + Vector2(4.4, -9.0),
		center + Vector2(-4.4, -9.0),
	])
	_canvas.draw_colored_polygon(nose, Color(0.95, 0.20, 0.15, 1.0))
	_canvas.draw_polyline(nose, Color(0.15, 0.05, 0.05, 1.0), 1.0, true)
	# Center fin & nozzle bell.
	_canvas.draw_line(center + Vector2(0.0, 5.0), center + Vector2(0.0, 12.0), fin_color, 2.0)


func _draw_lava_spout(shot_pos: Vector3, center: Vector2) -> void:
	## Erupting molten lava geyser surging upward from a ground volcano crater.
	var crater: Vector2 = Iso.project(Vector3(shot_pos.x, 0.0, shot_pos.z)) + Vector2(0.0, -12.0)
	var crest := Vector2(center.x, minf(center.y, crater.y - 8.0))
	var wobble: float = 0.0 if _reduced_motion else sin(_flap_time * 2.0 + shot_pos.x * 2.1) * 2.8
	var glow: Color = _color("lava_glow")
	var core: Color = _color("lava_core")
	var rim: Color = _color("hazard_volcano")
	if shot_pos.y > 0.15:
		_draw_shadow(shot_pos, 0.72, int(round(shot_pos.y)))
	# Surging outer molten magma column connecting crater up to the spout crest.
	var column := PackedVector2Array([
		crater + Vector2(-7.0, 2.0),
		crater + Vector2(7.0, 2.0),
		crest + Vector2(5.0 + wobble * 0.4, 4.0),
		crest + Vector2(-5.0 + wobble * 0.4, 4.0),
	])
	var inner_col := PackedVector2Array([
		crater + Vector2(-3.2, 1.0),
		crater + Vector2(3.2, 1.0),
		crest + Vector2(2.6 + wobble * 0.3, 2.0),
		crest + Vector2(-2.6 + wobble * 0.3, 2.0),
	])
	_canvas.draw_colored_polygon(column, glow)
	_canvas.draw_colored_polygon(inner_col, core)
	# Bubbling incandescent magma head & splashing lava droplets.
	_canvas.draw_circle(crest + Vector2(wobble * 0.3, -2.0), 9.5, rim)
	_canvas.draw_circle(crest + Vector2(wobble * 0.2, -3.5), 6.2, glow)
	_canvas.draw_circle(crest + Vector2(0.0, -4.5), 3.6, core)
	for i in range(4):
		var side_sign: float = -1.0 if i % 2 == 0 else 1.0
		var spread: float = 7.5 + float(i) * 2.8
		var drop_y: float = -7.0 + float(i) * 4.5 + wobble * side_sign * 0.6
		var drop_pos: Vector2 = crest + Vector2(side_sign * spread, drop_y)
		_canvas.draw_circle(drop_pos, 2.6 - float(i) * 0.3, core if i < 2 else glow)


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
	_draw_player_altitude()


func _draw_player_altitude() -> void:
	## Bright altitude drop-line with one pip per climbed step plus a LOW/MID/HIGH
	## badge at the ground reticle, so fighter height reads instantly even over
	## busy wall geometry (the faint generic tether alone was unreadable).
	var lift: int = clampi(int(round(_player_cell.y)), 0, 3)
	var ground: Vector2 = Iso.project(Vector3(_player_cell.x, 0.0, _player_cell.z))
	var tether: Color = _color("player")
	tether.a = 0.55
	if lift > 0:
		_canvas.draw_line(ground, _player_screen, tether, 1.5)
		for step in range(1, lift + 1):
			var pip: Vector2 = ground.lerp(_player_screen, float(step) / float(lift + 1))
			_canvas.draw_line(pip + Vector2(-4.0, 0.0), pip + Vector2(4.0, 0.0), tether, 1.5)
	var badge: Color = _color("player")
	badge.a = 0.9
	_canvas.draw_string(ThemeDB.fallback_font, ground + Vector2(9.0, 4.0),
		Palette.altitude_mark(lift), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, badge)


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
		tether.a = clampf(0.38 - 0.05 * float(lift), 0.18, 0.38)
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
			_draw_silo_hatch(center, color)
		"volcano":
			_draw_volcano_cone(center, color)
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
