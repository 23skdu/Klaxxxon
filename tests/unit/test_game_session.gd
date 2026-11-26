extends GutTest
## Unit tests for the headless core-loop orchestration.

const Session = preload("res://scripts/core/game_session.gd")
const Grid = preload("res://scripts/core/level_grid.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const Intent = preload("res://scripts/core/input_intent.gd")
const LevelDirectorLib = preload("res://scripts/core/level_director.gd")


func _level() -> LevelGrid:
	var rows: Array[String] = [".....", ".....", "....."]
	return Grid.from_ascii([rows, rows, rows, rows])


func _playing_session() -> GameSession:
	var session: GameSession = Session.new(_level(), Rng.new(1))
	session.begin_run()
	return session


func test_begin_run() -> void:
	var session: GameSession = Session.new(_level(), Rng.new(1))
	assert_true(session.begin_run())
	assert_eq(session.state.state, GameStateMachine.State.PLAYING)
	assert_false(session.begin_run())
	var fresh: GameSession = Session.new(_level(), Rng.new(1))
	fresh.state.transition(GameStateMachine.Event.START)
	assert_true(fresh.begin_run())


func test_tick() -> void:
	var idle: GameSession = Session.new(_level(), Rng.new(1))
	assert_eq(idle.tick(1.0, Movement.Action.RIGHT)["moved"], false)
	assert_eq(idle.elapsed, 0.0)

	var session: GameSession = _playing_session()
	assert_eq(session.tick(0.0, Movement.Action.RIGHT)["moved"], false)
	var moved: Dictionary = session.tick(1.0, Movement.Action.RIGHT)
	assert_true(moved["moved"])
	assert_eq(session.movement.position, Vector3i(1, 0, 0))

	var thrust: Dictionary = session.tick(1.0, Movement.Action.FORWARD)
	assert_true(thrust["moved"])
	assert_eq(session.resources.fuel, 99)
	assert_almost_eq(session.elapsed, 2.0, 0.0001)

	session.grid.set_blocked(Vector3i(2, 0, 1), true)
	var blocked: Dictionary = session.tick(1.0, Movement.Action.RIGHT)
	assert_true(blocked["blocked"])
	assert_eq(session.movement.position, Vector3i(1, 0, 1))

	session.resources.fuel = 0
	var dry: Dictionary = session.tick(1.0, Movement.Action.FORWARD)
	assert_true(dry["out_of_fuel"])
	assert_eq(session.movement.position, Vector3i(1, 0, 1))

	session.fire()
	assert_eq(session.active_projectiles().size(), 1)
	session.tick(4.0, Movement.Action.NONE)
	assert_eq(session.active_projectiles().size(), 0)
	session.resources.apply_damage(1)
	session.tick(1.0, Movement.Action.NONE)
	assert_eq(session.resources.invulnerable_ticks, 2)


func test_wall_hit_can_end_run() -> void:
	var session: GameSession = _playing_session()
	session.resources.shield = 1
	session.grid.set_blocked(Vector3i(1, 0, 0), true)
	var report: Dictionary = session.tick(1.0, Movement.Action.RIGHT)
	assert_true(report["blocked"])
	assert_eq(session.state.state, GameStateMachine.State.GAME_OVER)
	assert_false(session.state.is_playing())


func test_configure_movement_assist() -> void:
	var session: GameSession = _playing_session()
	session.configure_movement_assist(1.0)
	assert_eq(session.auto_forward_interval, Session.AUTO_FORWARD_TICKS)
	session.configure_movement_assist(2.0, 2)
	assert_eq(session.auto_forward_interval, Session.MIN_AUTO_FORWARD_TICKS)
	session.configure_movement_assist(0.5)
	assert_eq(session.auto_forward_interval, Session.MAX_AUTO_FORWARD_TICKS)
	session.configure_movement_assist(1.5, -5)
	assert_eq(session.auto_forward_interval, 36)


func test_step_tick() -> void:
	var session: GameSession = _playing_session()
	# Keep an incomplete wave active so the empty default wave cannot win the run.
	session.spawn_wave({"count": 100, "interval": 10.0}, 0)
	session.configure_movement_assist(2.0, 0)
	var report: Dictionary = session.step_tick(Movement.Action.RIGHT, true)
	assert_eq(report["movement_action"], Movement.Action.RIGHT)
	assert_true(report["moved"])
	assert_true(report["fired"])
	assert_eq(session.fire_cooldown, Session.FIRE_COOLDOWN_TICKS)
	assert_false(session.step_tick(Movement.Action.NONE, true)["fired"])
	assert_eq(session.fire_cooldown, Session.FIRE_COOLDOWN_TICKS - 1)
	session.rapid_fire_ticks = 5.0
	for i in range(Session.FIRE_COOLDOWN_TICKS):
		session.step_tick(Movement.Action.NONE, false)
	assert_eq(session.fire_cooldown, 0)
	assert_true(session.step_tick(Movement.Action.NONE, true)["fired"])
	assert_eq(session.fire_cooldown, Session.RAPID_FIRE_COOLDOWN_TICKS)


func test_active_enemy_projectiles() -> void:
	var session: GameSession = _playing_session()
	assert_eq(session.active_enemy_projectiles().size(), 0)
	session._spawn_enemy_shots([{
		"cell": Vector3i(2, 1, 3), "pattern": "spread",
	}])
	assert_eq(session.active_enemy_projectiles().size(), 3)
	var snapshot: Array = session.active_enemy_projectiles()
	snapshot.clear()
	assert_eq(session.active_enemy_projectiles().size(), 3)


func test_enemy_projectile_damages_ship() -> void:
	var session: GameSession = _playing_session()
	session.movement.position = Vector3i(1, 1, 0)
	session.spawn_wave({
		"count": 1, "interval": 0.1, "types": ["scout"],
		"lanes": [1], "altitudes": [1], "depth": 1,
		"speed": 0.0, "fire_interval": 0.02,
	}, 0)
	session.update_wave(0.25)
	assert_eq(session.active_enemy_projectiles().size(), 1)
	var shield_before: int = session.resources.shield
	var report: Dictionary = session.tick(0.25, Movement.Action.NONE)
	assert_true(report["enemy_shot_hit"])
	assert_eq(session.resources.shield, shield_before - 1)
	assert_true(session.level_damage_taken)
	assert_eq(session.active_enemy_projectiles().size(), 0)
	var events: Array[Dictionary] = session.drain_events()
	assert_true(events.any(func(event: Dictionary) -> bool:
		return event["type"] == "ship_hit" \
			and event["payload"]["cause"] == "enemy_shot"))


func test_wave_spawn_validation() -> void:
	var session: GameSession = _playing_session()
	session.grid.set_blocked(Vector3i(4, 2, 0), true)
	session.spawn_wave({
		"count": 1, "interval": 0.1, "types": ["scout"],
		"lanes": [4], "altitudes": [2],
	}, 0)
	session.update_wave(0.25)
	assert_eq(session.enemies.alive_count(), 0)
	var events: Array[Dictionary] = session.drain_events()
	assert_true(events.any(func(event: Dictionary) -> bool:
		return event["type"] == "spawn_rejected"))


func test_difficulty_scales_wave() -> void:
	var session: GameSession = _playing_session()
	session.spawn_wave({
		"count": 1, "interval": 1.0, "types": ["scout"],
		"lanes": [1], "altitudes": [1], "speed": 4.0,
	}, 3)
	session.update_wave(1.0)
	assert_eq(session.enemies.alive_count(), 1)
	var enemy: Enemy = session.enemies.enemies[0]
	assert_almost_eq(enemy.speed, 4.3, 0.0001)
	assert_almost_eq(enemy.fire_timer, 0.85, 0.0001)
	assert_eq(session.active_enemy_projectiles().size(), 0)
	assert_eq(session.update_wave(1.0).size(), 1)
	assert_eq(session.active_enemy_projectiles().size(), 1)


func test_fire() -> void:
	var session: GameSession = _playing_session()
	session.movement.position = Vector3i(2, 1, 3)
	var shot: Projectile = session.fire()
	assert_not_null(shot)
	assert_eq(shot.position, Vector3(2, 1, 4))
	assert_eq(shot.damage, 1)
	assert_eq(session.active_projectiles().size(), 1)
	for i in range(Session.MAX_PROJECTILES):
		session.fire()
	assert_eq(session.active_projectiles().size(), Session.MAX_PROJECTILES)
	assert_null(session.fire())
	# Expired shots recycle into the internal pool and are reused.
	session.tick(5.0, Movement.Action.NONE)
	assert_eq(session.active_projectiles().size(), 0)
	var reused: Projectile = session.fire()
	assert_not_null(reused)
	assert_true(reused.active)
	var idle: GameSession = Session.new(_level(), Rng.new(1))
	assert_null(idle.fire())


func test_visual_forward_fraction() -> void:
	var session: GameSession = _playing_session()
	session.configure_movement_assist(1.0, 0)
	session.movement.position = Vector3i(1, 0, 0)
	session.movement.auto_progress = 0
	assert_almost_eq(session.visual_forward_fraction(), 0.0, 0.0001)
	session.movement.auto_progress = session.auto_forward_interval >> 1
	assert_almost_eq(session.visual_forward_fraction(), 0.5, 0.05)
	# Blocked cell immediately ahead clamps visual progress to 0.0.
	session.grid.set_blocked(Vector3i(1, 0, 1), true)
	assert_almost_eq(session.visual_forward_fraction(), 0.0, 0.0001)
	session.grid.set_blocked(Vector3i(1, 0, 1), false)
	# Zero fuel prevents forward drift visually too.
	session.resources.fuel = 0
	assert_almost_eq(session.visual_forward_fraction(), 0.0, 0.0001)


func test_active_projectiles() -> void:
	var session: GameSession = _playing_session()
	session.fire()
	var snapshot: Array = session.active_projectiles()
	snapshot.clear()
	assert_eq(session.active_projectiles().size(), 1)


func test_end_run() -> void:
	var defeat: GameSession = _playing_session()
	assert_true(defeat.end_run(false))
	assert_eq(defeat.state.state, GameStateMachine.State.GAME_OVER)
	var victory: GameSession = _playing_session()
	assert_true(victory.end_run(true))
	assert_eq(victory.state.state, GameStateMachine.State.VICTORY)
	var menu: GameSession = Session.new(_level(), Rng.new(1))
	menu.state.transition(GameStateMachine.Event.START)
	assert_false(menu.end_run(false))


func test_step_intent() -> void:
	var session: GameSession = _playing_session()
	assert_false(session.step_intent(Intent.Intent.NONE)["moved"])
	var moved: Dictionary = session.step_intent(Intent.Intent.RIGHT)
	assert_true(moved["moved"])
	assert_eq(session.movement.position, Vector3i(1, 0, 0))
	var fired: Dictionary = session.step_intent(Intent.Intent.FIRE)
	assert_true(fired["fired"])
	assert_eq(session.active_projectiles().size(), 1)
	var idle: GameSession = Session.new(_level(), Rng.new(1))
	assert_false(idle.step_intent(Intent.Intent.FIRE)["fired"])


func test_spawn_wave() -> void:
	var session: GameSession = _playing_session()
	session.spawn_wave({"count": 2, "interval": 0.5}, 3)
	assert_eq(session.waves.wave_index, 3)
	var drained: Array[Dictionary] = session.drain_events()
	assert_eq(drained.size(), 1)
	assert_eq(drained[0]["type"], "wave_start")
	assert_eq(drained[0]["payload"]["wave"], 3)


func test_update_wave() -> void:
	var session: GameSession = _playing_session()
	session.spawn_wave({
		"count": 1, "interval": 0.5, "types": ["scout"],
		"lanes": [1], "altitudes": [2], "fire_interval": 2.0,
	}, 0)
	assert_eq(session.update_wave(0.1).size(), 0)
	assert_eq(session.enemies.alive_count(), 0)
	assert_eq(session.update_wave(0.5).size(), 0)
	assert_eq(session.enemies.alive_count(), 1)
	assert_eq(session.wave_spawns, 1)

	session.enemies.enemies[0].fire_timer = 0.05
	var fires: Array[Dictionary] = session.update_wave(0.1)
	assert_eq(fires.size(), 1)
	assert_eq(fires[0]["type"], "scout")
	var drained: Array[Dictionary] = session.drain_events()
	assert_true(drained.any(func(event: Dictionary) -> bool:
		return event["type"] == "enemy_fire" and event["payload"] == fires[0]))


func test_drain_events() -> void:
	var session: GameSession = _playing_session()
	assert_eq(session.drain_events().size(), 0)
	session.spawn_wave({}, 0)
	session.fire()
	var drained: Array[Dictionary] = session.drain_events()
	assert_eq(drained.size(), 2)
	assert_eq(drained[0]["type"], "wave_start")
	assert_eq(drained[1]["type"], "fire")
	assert_eq(session.drain_events().size(), 0)


func test_snapshot() -> void:
	var session: GameSession = _playing_session()
	var snap: Dictionary = session.snapshot()
	assert_eq(snap["cell"], Vector3i.ZERO)
	assert_eq(snap["state"], GameStateMachine.State.PLAYING)
	assert_eq(snap["fuel"], 100)
	session.tick(1.0, Movement.Action.RIGHT)
	assert_eq(session.snapshot()["cell"], Vector3i(1, 0, 0))


func test_hash_state() -> void:
	var first: GameSession = _playing_session()
	var second: GameSession = _playing_session()
	assert_eq(first.hash_state(), second.hash_state())
	first.tick(1.0, Movement.Action.RIGHT)
	assert_ne(first.hash_state(), second.hash_state())


func test_swept_projectile_collision() -> void:
	var session: GameSession = _playing_session()
	session.grid.set_blocked(Vector3i(0, 0, 2), true)
	session.fire()
	session.tick(0.5, Movement.Action.NONE)
	assert_eq(session.active_projectiles().size(), 0)
	var drained: Array[Dictionary] = session.drain_events()
	assert_true(drained.any(func(event: Dictionary) -> bool:
		return event["type"] == "impact"))


func test_wall_contact_damages_ship() -> void:
	var session: GameSession = _playing_session()
	session.grid.set_blocked(Vector3i(1, 0, 0), true)
	session.tick(1.0, Movement.Action.RIGHT)
	assert_eq(session.movement.position, Vector3i.ZERO)
	assert_true(session.resources.shield < session.resources.max_shield)
	# Forward collision pushes the ship back one z cell and resets auto_progress.
	session.movement.position = Vector3i(2, 1, 2)
	session.movement.auto_progress = 20
	session.grid.set_blocked(Vector3i(2, 1, 3), true)
	session.tick(1.0, Movement.Action.FORWARD)
	assert_eq(session.movement.position, Vector3i(2, 1, 1))
	assert_eq(session.movement.auto_progress, 0)


func test_silo_launches_upward_missile() -> void:
	var session: GameSession = _playing_session()
	session.hazards.load_hazards([
		{"kind": "silo", "cell": Vector3i(2, 0, 2), "period": 1.0, "phase": 0.0},
	])
	session.movement.position = Vector3i(0, 1, 0)
	session.tick(0.5, Movement.Action.NONE)
	assert_eq(session.active_enemy_projectiles().size(), 0)
	session.tick(0.6, Movement.Action.NONE)
	var shots: Array = session.active_enemy_projectiles()
	assert_eq(shots.size(), 1)
	assert_true(shots[0].velocity.y > 0.0)
	assert_almost_eq(shots[0].velocity.x, 0.0, 0.0001)
	assert_almost_eq(shots[0].velocity.z, 0.0, 0.0001)
	var events: Array[Dictionary] = session.drain_events()
	assert_true(events.any(func(event: Dictionary) -> bool:
		return event["type"] == "silo_launch"))


func test_fuel_recovery() -> void:
	var session: GameSession = _playing_session()
	session.resources.fuel = 50
	for i in range(Session.FUEL_RECOVERY_PERIOD):
		session.tick(1.0 / 60.0, Movement.Action.NONE)
	assert_eq(session.resources.fuel, 51)


func test_kill_enemy() -> void:
	var session: GameSession = _playing_session()
	session.spawn_wave({
		"count": 1, "interval": 0.5, "types": ["scout"],
		"lanes": [2], "altitudes": [1],
	}, 0)
	assert_false(session.kill_enemy(Vector3i(2, 1, 0)))
	session.update_wave(0.5)
	assert_eq(session.enemies.alive_count(), 1)
	assert_true(session.kill_enemy(Vector3i(2, 1, 0)))
	assert_eq(session.enemies.alive_count(), 0)
	assert_eq(session.score.score, 100)
	var drained: Array[Dictionary] = session.drain_events()
	assert_true(drained.any(func(event: Dictionary) -> bool:
		return event["type"] == "kill"))


func test_drop_bomb() -> void:
	var session: GameSession = GameSession.new()
	session.begin_run()
	var bomb = session.drop_bomb()
	assert_not_null(bomb)
	assert_eq(session.bombs.active_count(), 1)


func test_drop_mine() -> void:
	var session: GameSession = GameSession.new()
	session.begin_run()
	var mine = session.drop_mine()
	assert_not_null(mine)
	assert_eq(session.mines.active_count(), 1)


func test_at_goal() -> void:
	var session: GameSession = GameSession.new()
	assert_false(session.at_goal())
	var ld: LevelDirector = LevelDirectorLib.new()
	session.level_director = ld
	assert_false(session.at_goal())


func test_load_level() -> void:
	var session: GameSession = GameSession.new()
	assert_false(session.load_level("not_a_level"))
	assert_true(session.load_level("level_01"))
	assert_not_null(session.level_director)
	assert_eq(session.level_director.level_index, 0)
	assert_eq(session.movement.position, Vector3i(4, 1, 0))
	assert_eq(session.grid.dimensions(), Vector3i(16, 3, 6))
	assert_true(bool(session.level_parse["valid"]))
	assert_true(session.hazards.hazards.size() > 0)
	assert_true(session.pickups.active_count() > 0)
	assert_true(session.grid.is_blocked(Vector3i(0, 0, 0)))


func test_advance_level() -> void:
	var session: GameSession = GameSession.new()
	assert_false(session.advance_level())
	assert_true(session.load_level("level_01"))
	session.begin_run()
	session.enemies.spawn({"type": "scout"})
	session.fire()
	session.drop_bomb()
	session.drop_mine()
	session.start_space_zone(10.0, 5.0, 0.1)
	assert_false(session.at_goal())
	assert_true(session.advance_level())
	assert_eq(session.level_director.level_index, 1)
	assert_eq(session.enemies.alive_count(), 0)
	assert_eq(session.projectiles.size(), 0)
	assert_eq(session.bombs.active_count(), 0)
	assert_eq(session.mines.active_count(), 0)
	assert_false(session.space.active)
	assert_eq(session.movement.position, Vector3i(4, 2, 0))
	assert_eq(session.score.score, Session.NO_DAMAGE_BONUS)
	var no_damage_events: Array[Dictionary] = session.drain_events()
	assert_true(no_damage_events.any(func(event: Dictionary) -> bool:
		return event["type"] == "no_damage_bonus"))
	var damaged: GameSession = GameSession.new()
	damaged.load_level("level_01")
	damaged.begin_run()
	damaged.level_damage_taken = true
	damaged.advance_level()
	assert_eq(damaged.score.score, 0)


func test_combo_breaks_on_damage() -> void:
	var rows: Array[String] = ["#P....", "......", "......"]
	var session: GameSession = Session.new(
		Grid.from_ascii([rows, rows, rows]), Rng.new(7))
	session.begin_run()
	session.score.register_kill(100)
	assert_eq(session.score.combo, 1)
	session.movement.position = Vector3i(1, 0, 0)
	session.tick(1.0 / 60.0, Movement.Action.LEFT)
	assert_true(session.resources.is_invulnerable())
	assert_eq(session.score.combo, 0)
	assert_eq(session.score.multiplier, 1)
	var events: Array[Dictionary] = session.drain_events()
	var hit_found: bool = false
	for event in events:
		if event["type"] == "ship_hit":
			hit_found = true
			assert_true(event["payload"]["damaged"])
	assert_true(hit_found)


func test_combo_timeout_in_tick() -> void:
	var session: GameSession = _playing_session()
	session.score.register_kill(10)
	session.score.combo_timer = 0.05
	session.tick(0.1, Movement.Action.NONE)
	assert_eq(session.score.combo, 0)
	assert_eq(session.score.multiplier, 1)
	var snapshot: Dictionary = session.snapshot()
	assert_eq(snapshot["combo"], 0)
	assert_eq(snapshot["multiplier"], 1)


func test_apply_upgrades() -> void:
	var session: GameSession = _playing_session()
	session.apply_upgrades({
		"fuel_cell": 2,
		"shield_plating": 1,
		"laser_capacitor": 2,
		"thruster_array": 1,
	})
	assert_eq(session.resources.max_fuel, 140)
	assert_eq(session.resources.fuel, 140)
	assert_eq(session.resources.max_shield, 4)
	assert_eq(session.resources.shield, 4)
	assert_eq(session.shot_damage, 3)
	assert_eq(session.fuel_recovery_amount, 2)
	assert_eq(session.fire().damage, 3)
	session.apply_upgrades({
		"fuel_cell": 99,
		"shield_plating": -4,
		"laser_capacitor": 99,
		"thruster_array": -1,
	})
	assert_eq(session.resources.max_fuel, 160)
	assert_eq(session.resources.max_shield, 3)
	assert_eq(session.shot_damage, 3)
	assert_eq(session.fuel_recovery_amount, 1)


func test_apply_perk() -> void:
	var session: GameSession = _playing_session()
	var before_fuel: int = session.resources.fuel
	session.apply_perk("extra_fuel")
	assert_true(session.resources.fuel >= before_fuel)
	session.apply_perk("shield_boost")
	session.apply_perk("score_multiplier")
	session.apply_perk("speed_boost")
	assert_eq(session.speed_boost, 1)
	session.apply_perk("")


func test_start_space_zone() -> void:
	var session: GameSession = GameSession.new()
	session.begin_run()
	session.start_space_zone(50.0, 10.0, 1.0)
	assert_true(session.space.active)


func test_wave_clear_ends_run() -> void:
	var session: GameSession = _playing_session()
	session.spawn_wave({
		"count": 1, "interval": 0.5, "types": ["scout"],
		"lanes": [2], "altitudes": [1], "total_waves": 1, "clear_bonus": 50,
	}, 0)
	session.update_wave(0.5)
	session.kill_enemy(Vector3i(2, 1, 0))
	session.update_wave(0.1)
	assert_eq(session.state.state, GameStateMachine.State.VICTORY)
	assert_eq(session.score.score, 150)


func test_wave_clear_advances_to_next_wave() -> void:
	## Regression: clearing wave 0 of a multi-wave run must start wave 1 exactly
	## once; previously the clear bonus re-awarded every tick and waves never
	## progressed (found by seeded playtest telemetry).
	var session: GameSession = _playing_session()
	session.spawn_wave({
		"count": 1, "interval": 0.5, "types": ["scout"],
		"lanes": [2], "altitudes": [1], "total_waves": 2, "clear_bonus": 50,
	}, 0)
	session.update_wave(0.5)
	session.kill_enemy(Vector3i(2, 1, 0))
	session.update_wave(0.1)
	assert_eq(session.waves.wave_index, 1)
	assert_eq(session.state.state, GameStateMachine.State.PLAYING)
	var clears: int = 0
	for ev in session.drain_events():
		if str(ev.get("type", "")) == "wave_clear":
			clears += 1
	assert_eq(clears, 1)
	var score_after_clear: int = session.score.score
	for _i in range(30):
		session.update_wave(0.1)
	assert_eq(session.score.score, score_after_clear)
	assert_eq(session.waves.wave_index, 1)


func test_volcano_erupts_lava_spout() -> void:
	var session: GameSession = Session.new(null, Rng.new(12))
	session.begin_run()
	assert_true(session.load_level("level_03"))
	session.movement.position = Vector3i(4, 1, 0)
	session.hazards.load_hazards([
		{"kind": "volcano", "cell": Vector3i(8, 0, 2), "period": 0.5, "phase": 0.0},
	])
	session.tick(0.6, Movement.Action.NONE)
	var erupted: bool = false
	for ev in session.drain_events():
		if str(ev.get("type", "")) == "volcano_erupt":
			erupted = true
	assert_true(erupted)
	var shots: Array = session.active_enemy_projectiles()
	assert_eq(shots.size(), 1)
	assert_eq(shots[0].kind, "lava_spout")
	assert_true(shots[0].velocity.y > 0.0)
