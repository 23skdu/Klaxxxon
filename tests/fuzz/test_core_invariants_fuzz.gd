extends GutTest
## Deterministic property-based fuzz coverage for the Phase 0 core modules.
## Every case is driven by a fixed seed so failures are exactly reproducible.

const Iso = preload("res://scripts/core/iso_projection.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const Resources = preload("res://scripts/core/ship_resources.gd")
const Shot = preload("res://scripts/core/projectile.gd")
const RngClass = preload("res://scripts/core/seeded_rng.gd")
const Waves = preload("res://scripts/core/wave_director.gd")
const Keeper = preload("res://scripts/core/score_keeper.gd")
const Machine = preload("res://scripts/core/game_state_machine.gd")
const Grid = preload("res://scripts/core/level_grid.gd")
const SessionClass = preload("res://scripts/core/game_session.gd")
const Soundtracks = preload("res://scripts/core/soundtrack_director.gd")

const CASES: int = 200


func _rng(seed_value: int) -> SeededRng:
	return RngClass.new(seed_value)


func test_projection_round_trip() -> void:
	var rng: SeededRng = _rng(1001)
	for i in range(CASES):
		var cell := Vector3(float(rng.next_int(-20, 20)), 0.0, float(rng.next_int(-20, 20)))
		var screen: Vector2 = Iso.project(cell)
		var back: Vector3 = Iso.unproject_ground(screen)
		assert_almost_eq(back.x, cell.x, 0.0001)
		assert_almost_eq(back.z, cell.z, 0.0001)


func test_depth_order_stability() -> void:
	var rng: SeededRng = _rng(1002)
	for i in range(CASES):
		var a := Vector3(float(rng.next_int(-8, 8)), float(rng.next_int(0, 3)), float(rng.next_int(-8, 8)))
		var b := Vector3(a.x, a.y, a.z)
		assert_false(Iso.sort_by_depth(a, b))
		assert_false(Iso.sort_by_depth(b, a))
		var nearer := Vector3(a.x, a.y, a.z - 1.0)
		assert_true(Iso.sort_by_depth(a, nearer))
		var nearer_x := Vector3(a.x + 1.0, a.y, a.z)
		assert_true(Iso.sort_by_depth(a, nearer_x))
		var higher_y := Vector3(a.x, a.y + 1.0, a.z)
		assert_true(Iso.sort_by_depth(a, higher_y))


func test_movement_never_leaves_bounds() -> void:
	var rng: SeededRng = _rng(1003)
	var bounds := AABB(Vector3.ZERO, Vector3(6.0, 4.0, 8.0))
	for i in range(CASES):
		var mover: GridMovement = Movement.new(Vector3i(
			rng.next_int(0, 5), rng.next_int(0, 3), rng.next_int(0, 7)))
		var action: int = rng.next_int(0, 6)
		mover.step(action, bounds)
		assert_true(mover.is_within(mover.position, bounds))


func test_resources_stay_bounded() -> void:
	var r: ShipResources = Resources.new(50, 4)
	var rng: SeededRng = _rng(1004)
	for i in range(CASES):
		if rng.next_int(0, 1) == 0:
			r.refuel(rng.next_int(0, 30))
		else:
			r.consume_fuel(rng.next_int(0, 30))
		if rng.next_int(0, 1) == 0:
			r.apply_damage(rng.next_int(0, 3))
		r.tick()
		assert_true(r.fuel >= 0 and r.fuel <= r.max_fuel)
		assert_true(r.shield >= 0 and r.shield <= r.max_shield)
		assert_true(r.invulnerable_ticks >= 0)


func test_projectile_lifetime() -> void:
	var rng: SeededRng = _rng(1005)
	for i in range(CASES):
		var shot: Projectile = Shot.new(
			Vector3.ZERO, Vector3(0, 0, 1), float(rng.next_int(1, 40)),
			1, float(rng.next_int(1, 5)))
		var steps: int = rng.next_int(1, 10)
		for j in range(steps):
			shot.advance(0.25)
		assert_true(shot.remaining_range() >= 0.0)
		if not shot.active:
			assert_true(shot.ttl <= 0.0)
		shot.deactivate()
		assert_false(shot.active)
		var next_speed: float = float(rng.next_int(1, 30))
		var next_ttl: float = float(rng.next_int(1, 4))
		shot.reset(Vector3(1.0, 2.0, 3.0), Vector3(0.0, 1.0, 0.0), next_speed, 2, next_ttl)
		assert_true(shot.active)
		assert_eq(shot.damage, 2)
		assert_almost_eq(shot.remaining_range(), next_speed * next_ttl, 0.0001)


func test_rng_is_repeatable() -> void:
	var first: SeededRng = _rng(1006)
	var second: SeededRng = _rng(1006)
	var a: Array[int] = []
	var b: Array[int] = []
	for i in range(CASES):
		a.append(first.next_int(0, 1000))
		b.append(second.next_int(0, 1000))
	assert_eq(a, b)
	second.set_seed(1007)
	assert_ne(second.next_int(0, 1000), a[0])


func test_wave_schedule_is_deterministic() -> void:
	var config: Dictionary = {
		"count": 20, "interval": 0.25, "types": ["scout", "gunner"],
		"lanes": [0, 1, 2, 3, 4], "altitudes": [0, 1, 2], "speed": 4.0,
	}
	var first: WaveDirector = Waves.new(_rng(1008))
	var second: WaveDirector = Waves.new(_rng(1008))
	first.start_wave(config)
	second.start_wave(config)
	var a: Array = []
	var b: Array = []
	for i in range(CASES):
		a.append_array(first.update(0.05))
		b.append_array(second.update(0.05))
	assert_eq(a, b)
	assert_eq(first.spawned, second.spawned)


func test_score_never_decreases() -> void:
	var score: ScoreKeeper = Keeper.new()
	var rng: SeededRng = _rng(1009)
	var previous: int = 0
	for i in range(CASES):
		if rng.next_int(0, 2) == 0:
			score.break_combo()
		else:
			score.register_kill(rng.next_int(0, 100))
		assert_true(score.score >= previous)
		assert_true(score.multiplier >= 1 and score.multiplier <= Keeper.MAX_MULTIPLIER)
		previous = score.score


func test_state_machine_rejects_illegal_events() -> void:
	var machine: GameStateMachine = Machine.new()
	var rng: SeededRng = _rng(1010)
	var valid: Array[int] = [
		Machine.State.BOOT, Machine.State.MENU, Machine.State.PLAYING,
		Machine.State.PAUSED, Machine.State.GAME_OVER, Machine.State.VICTORY,
	]
	for i in range(CASES):
		machine.transition(rng.next_int(0, 6))
		assert_true(valid.has(machine.state))


func test_level_grid_blocked_round_trip() -> void:
	var rng: SeededRng = _rng(1011)
	var level: LevelGrid = Grid.from_ascii([[".....", "....."], [".....", "....."]])
	for i in range(CASES):
		var cell := Vector3i(rng.next_int(0, 4), rng.next_int(0, 1), rng.next_int(0, 1))
		var blocked: bool = rng.next_int(0, 1) == 1
		level.set_blocked(cell, blocked)
		assert_eq(level.is_blocked(cell), blocked)
	var cells: Array[Vector3i] = level.wall_cells()
	for i in range(1, cells.size()):
		var previous: Vector3i = cells[i - 1]
		var current: Vector3i = cells[i]
		var ordered: bool = previous.z < current.z \
			or (previous.z == current.z and previous.y < current.y) \
			or (previous.z == current.z and previous.y == current.y and previous.x <= current.x)
		assert_true(ordered)


func test_session_replay_hash_is_stable() -> void:
	var level: LevelGrid = Grid.from_ascii([[".....", "....."], [".....", "....."]])
	var actions: Array[int] = []
	var rng: SeededRng = _rng(1012)
	for i in range(CASES):
		actions.append(rng.next_int(0, 6))
	var first: GameSession = SessionClass.new(level, _rng(1012))
	var second: GameSession = SessionClass.new(level, _rng(1012))
	first.begin_run()
	second.begin_run()
	for action in actions:
		first.tick(1.0 / 60.0, action)
		second.tick(1.0 / 60.0, action)
		var frac: float = first.visual_forward_fraction()
		assert_true(frac >= 0.0 and frac < 1.0)
	assert_eq(first.hash_state(), second.hash_state())


func test_combo_window_is_bounded_and_fuzzable() -> void:
	var rng: SeededRng = _rng(1014)
	for case in range(CASES):
		var score: ScoreKeeper = Keeper.new()
		for step in range(rng.next_int(1, 7)):
			score.register_kill(rng.next_int(1, 100))
			score.update_combo(float(rng.next_int(0, 600)) / 100.0)
			assert_true(score.combo >= 0, "case %d combo range" % case)
			assert_true(score.multiplier >= 1, "case %d multiplier range" % case)
			assert_true(score.multiplier <= Keeper.MAX_MULTIPLIER, "case %d multiplier cap" % case)
			assert_true(score.combo_timer <= Keeper.COMBO_WINDOW, "case %d timer cap" % case)
		score.update_combo(100.0)
		assert_eq(score.combo, 0, "case %d timeout" % case)
		assert_eq(score.multiplier, 1, "case %d timeout multiplier" % case)


func test_session_level_handoff_clears_transient_state() -> void:
	for case in range(CASES):
		var session: GameSession = SessionClass.new()
		session.begin_run()
		assert_true(session.load_level("level_01"), "case %d load" % case)
		var first_spawn: Vector3i = session.movement.position
		session.enemies.spawn({"type": "scout"})
		session.fire()
		session.drop_bomb()
		session.drop_mine()
		session.start_space_zone(10.0, 5.0, 0.1)
		assert_false(session.at_goal(), "case %d not at goal" % case)
		assert_true(session.advance_level(), "case %d advance" % case)
		assert_eq(session.enemies.alive_count(), 0, "case %d enemies" % case)
		assert_eq(session.projectiles.size(), 0, "case %d shots" % case)
		assert_eq(session.bombs.active_count(), 0, "case %d bombs" % case)
		assert_eq(session.mines.active_count(), 0, "case %d mines" % case)
		assert_false(session.space.active, "case %d space" % case)
		assert_ne(session.movement.position, first_spawn, "case %d spawn" % case)


func test_soundtrack_manifest_stays_unique() -> void:
	var director: SoundtrackDirector = Soundtracks.new()
	var rng: SeededRng = _rng(1013)
	var ids: Array[String] = director.level_ids()
	for i in range(CASES):
		assert_true(director.validate()["valid"])
		var level_id: String = ids[rng.next_int(0, director.score_count() - 1)]
		var score: Dictionary = director.score_for(level_id)
		assert_false(score.is_empty())
		assert_eq(score["score_id"], director.score_for(level_id)["score_id"])
		var label: String = director.track_label(level_id)
		assert_false(label.is_empty())
		var step: int = 1 if rng.next_int(0, 1) == 0 else -1
		var current: String = "" if rng.next_int(0, 4) == 0 else level_id
		var cursor: String = current
		for _turn in range(director.score_count() + 1):
			cursor = director.next_level_id(cursor, step)
		assert_eq(cursor, current)
	assert_eq(director.track_label(""), "AUTO (PER-LEVEL)")


func test_silo_missile_and_pool_invariants_fuzz() -> void:
	var rng: SeededRng = _rng(1015)
	var session: GameSession = SessionClass.new(null, _rng(1015))
	session.begin_run()
	assert_true(session.load_level("level_01"))
	session.spawn_wave({
		"count": 8, "interval": 1.0, "types": ["scout"],
		"lanes": [4, 6, 8], "altitudes": [1], "depth": 5,
		"speed": 2.0, "total_waves": 2,
	}, 0)
	session.resources.max_shield = 99
	session.resources.shield = 99
	var launches: int = 0
	for _i in range(CASES):
		var action: int = rng.next_int(0, 6)
		session.step_tick(action, rng.next_int(0, 2) == 0)
		assert_true(session.projectiles.size() <= SessionClass.MAX_PROJECTILES)
		assert_true(session.enemy_projectiles.size() <= SessionClass.MAX_ENEMY_PROJECTILES)
		for ev in session.drain_events():
			if str(ev.get("type", "")) == "silo_launch":
				launches += 1
	assert_true(launches > 0)
	assert_true(session.advance_level())
	assert_eq(session.projectiles.size(), 0)
	assert_eq(session.enemy_projectiles.size(), 0)
	assert_true(session.load_level("level_03"))
	session.spawn_wave({
		"count": 8, "interval": 1.0, "types": ["scout"],
		"lanes": [4, 6, 8], "altitudes": [1], "depth": 5,
		"speed": 2.0, "total_waves": 2,
	}, 0)
	var eruptions: int = 0
	for _j in range(CASES):
		session.step_tick(rng.next_int(0, 6), rng.next_int(0, 3) == 0)
		assert_true(session.enemy_projectiles.size() <= SessionClass.MAX_ENEMY_PROJECTILES)
		for ev in session.drain_events():
			if str(ev.get("type", "")) == "volcano_erupt":
				eruptions += 1
	assert_true(eruptions > 0)
