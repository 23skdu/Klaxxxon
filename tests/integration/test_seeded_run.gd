extends GutTest
## Whole-run integration coverage: the live scene's core wiring exercises every
## subsystem through GameSession with the authored level and a seeded wave.

const Session = preload("res://scripts/core/game_session.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const AccessibilityLib = preload("res://scripts/core/accessibility_settings.gd")
const SpacePortLib = preload("res://scripts/core/space_port.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")
const InputBindings = preload("res://scripts/presentation/input_bindings.gd")

const WAVE_CONFIG: Dictionary = {
	"count": 10,
	"interval": 0.5,
	"types": ["scout", "gunner", "escort"],
	"lanes": [3, 4, 5, 6, 7, 8, 9, 10, 11],
	"altitudes": [0, 1, 2],
	"depth": 5,
	"speed": 3.0,
	"total_waves": 2,
	"clear_bonus": 250,
}


func _session(seed_value: int = 20261122) -> GameSession:
	var session: GameSession = Session.new(null, Rng.new(seed_value))
	session.begin_run()
	var port: SpacePort = SpacePortLib.new()
	session.apply_upgrades(port.upgrade_values())
	assert_true(session.load_level("level_01"))
	session.configure_movement_assist(1.0, 0)
	session.spawn_wave(WAVE_CONFIG, 0)
	return session


func test_battlefield_player_marker_uses_the_interpolated_cell() -> void:
	## Regression: the render list used to anchor the player at Vector3.ZERO,
	## which drew a stationary duplicate ship while ShipView drew the real one.
	var session: GameSession = _session()
	var battlefield: Node2D = load("res://scripts/presentation/battlefield_view.gd").new()
	var visual: Vector3 = Vector3(3.5, 1.0, 6.25)
	battlefield.render(session, visual)
	var player_items: Array[Dictionary] = []
	for item in battlefield.get("_render_items"):
		if str(item.get("kind", "")) == "player":
			player_items.append(item)
	assert_eq(player_items.size(), 1)
	assert_true(player_items[0]["world"].is_equal_approx(visual))
	assert_ne(player_items[0]["world"], Vector3.ZERO)
	battlefield.free()


func test_seeded_run_advances_every_subsystem() -> void:
	var session: GameSession = _session()
	var actions: Array[int] = [
		Movement.Action.NONE, Movement.Action.RIGHT, Movement.Action.NONE,
		Movement.Action.FORWARD, Movement.Action.NONE, Movement.Action.ASCEND,
		Movement.Action.NONE, Movement.Action.LEFT,
	]
	var spawns: int = 0
	for step in range(320):
		session.step_tick(actions[step % actions.size()], step % 6 == 0)
		if step == 120:
			session.drop_bomb()
		if step == 160:
			session.drop_mine()
		# Count spawn events across the run: `snapshot.spawned` resets when a
		# cleared wave advances to the next one.
		for event in session.drain_events():
			if str(event.get("type", "")) == "spawn":
				spawns += 1
	session.drain_events()
	var snapshot: Dictionary = session.snapshot()
	assert_true(int(snapshot["tick"]) > 0)
	assert_true(int(snapshot["wave"]) >= 0)
	assert_true(spawns > 0)
	assert_true(snapshot.has("hazards"))
	assert_true(snapshot.has("pickups"))
	assert_true(snapshot.has("space"))
	assert_true(snapshot.has("perks"))
	assert_true(session.hash_state() != 0)


func test_seeded_run_honors_level_parser_geometry() -> void:
	var session: GameSession = _session()
	for descriptor in session.waves.update(4.0):
		var cell: Vector3i = Vector3i(
			int(descriptor.get("lane", 0)), int(descriptor.get("altitude", 0)),
			int(descriptor.get("depth", 0)))
		if session._spawn_is_valid(descriptor):
			assert_false(session.grid.is_blocked(cell),
				"spawn %s must not be inside a wall" % cell)


func test_space_birds_award_points_and_perks() -> void:
	var session: GameSession = _session()
	session.enemies.clear()
	session.start_space_zone(100.0, 10.0, 0.2)
	var score_before: int = session.score.score
	for step in range(30):
		session.step_tick(Movement.Action.NONE, false)
	assert_true(session.space.active)
	assert_true(session.enemies.alive_count() > 0)
	var bird: Enemy = null
	for enemy in session.enemies.enemies:
		if enemy.kind == "space_bird":
			bird = enemy
			break
	assert_not_null(bird)
	if bird == null:
		return
	assert_true(bird.spawn_id > 0)
	assert_eq(bird.movement, "swoop")
	assert_eq(bird.pattern, "dive")
	assert_true(session.space.bird_count() > 0)
	var defeated: int = 0
	while session.space.bird_count() > 0:
		var target: Enemy = null
		for enemy in session.enemies.enemies:
			if enemy.alive and enemy.kind == "space_bird":
				target = enemy
				break
		if target == null:
			break
		assert_true(session.kill_enemy(target.cell))
		defeated += 1
	assert_true(defeated > 0)
	assert_eq(session.space.bird_count(), 0)
	assert_eq(int(session.space.snapshot()["birds_defeated"]), defeated)
	assert_eq(session.perks.count_of("extra_fuel"), defeated)
	assert_true(session.score.score > score_before)
	var types: Array[String] = []
	for event in session.drain_events():
		types.append(str(event.get("type", "")))
	assert_true(types.has("kill"))
	assert_true(types.has("perk"))


func test_upgrades_and_assist_reach_the_live_tick() -> void:
	var values: Dictionary = {"fuel_cell": 2, "shield_plating": 1, "laser_capacitor": 1}
	var session: GameSession = Session.new(null, Rng.new(7))
	session.begin_run()
	session.apply_upgrades(values)
	assert_true(session.load_level("level_01"))
	session.configure_movement_assist(2.0, 1)
	assert_true(session.auto_forward_interval >= 15)
	assert_true(session.auto_forward_interval <= 22)
	session.step_tick(Movement.Action.NONE, false)
	assert_true(session.snapshot().has("fire_cooldown"))


func test_presentation_helpers_support_result_flow() -> void:
	# Palette and input presets are presentation-only, but must be complete and
	# deterministic so the live scene can apply saved settings without mutation.
	for preset_name in InputBindings.preset_names():
		assert_true(InputBindings.is_preset(preset_name))
		assert_eq(InputBindings.PRESETS[preset_name].size(), InputBindings.ACTIONS.size())
	assert_false(InputBindings.is_preset("unknown"))
	for role in ["player", "enemy_scout", "hazard_gate", "pickup_fuel"]:
		assert_ne(Palette.color("tritanopia", role), Palette.color("default", role))
	assert_eq(Palette.shape("boss"), "hexagon")
	assert_eq(Palette.shape("space_bird"), "phoenix")
	assert_ne(Palette.color("default", "fireball_core"), Palette.color("default", "fireball_glow"))
	assert_true(Palette.color("default", "shadow").a > 0.0)


func test_battlefield_depth_orders_far_z_before_near_z() -> void:
	## Regression: `+z` projects up-right (farther away), so wall voxels and
	## entities with larger z must sort before nearer cells.  With the exact
	## camera-ray altitude weight (4/3), a farther ground block sorts behind
	## the airborne fighter while a camera-nearer high wall sorts in front of
	## it and is handled by the foreground X-ray cutaway instead of a wrong sort.
	var session: GameSession = _session()
	var battlefield: Node2D = load("res://scripts/presentation/battlefield_view.gd").new()
	battlefield.set_level(session.grid)
	var visual: Vector3 = Vector3(4.0, 1.0, 0.0)
	battlefield.render(session, visual)
	var items: Array[Dictionary] = battlefield.get("_render_items")
	assert_true(items.size() > 1)
	for i in range(1, items.size()):
		assert_true(float(items[i - 1]["depth"]) <= float(items[i]["depth"]))
	var player_index: int = int(battlefield.get("_player_sort_index"))
	for i in range(items.size()):
		if str(items[i]["kind"]) == "wall":
			var wcell: Vector3i = items[i]["data"]["cell"]
			if wcell == Vector3i(8, 0, 3):
				assert_true(i < player_index,
					"wall %s must paint behind airborne fighter" % wcell)
			elif wcell == Vector3i(6, 2, 2):
				assert_true(i > player_index,
					"high wall %s is camera-nearer and must cut away" % wcell)
	battlefield.free()


func test_volcanic_level_erupts_lava_spouts_without_silos() -> void:
	var session: GameSession = _session(4040)
	assert_true(session.load_level("level_03"))
	assert_eq(session.level_director.current_theme(), "volcanic")
	var volcano_count: int = 0
	var silo_count: int = 0
	for h in session.hazards.hazards:
		if str(h["kind"]) == "volcano":
			volcano_count += 1
		elif str(h["kind"]) == "silo":
			silo_count += 1
	assert_true(volcano_count > 0)
	assert_eq(silo_count, 0)
	session.resources.max_shield = 99
	session.resources.shield = 99
	var erupted: bool = false
	for _step in range(180):
		session.tick(GameSession.DEFAULT_DELTA, Movement.Action.NONE)
		for shot in session.active_enemy_projectiles():
			if shot.kind == "lava_spout" and shot.velocity.y > 0.0:
				erupted = true
	assert_true(erupted, "level_03 volcanoes must erupt upward lava spouts")
