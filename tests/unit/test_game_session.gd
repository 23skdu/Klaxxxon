extends GutTest
## Unit tests for the headless core-loop orchestration.

const Session = preload("res://scripts/core/game_session.gd")
const Grid = preload("res://scripts/core/level_grid.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")


func _level() -> LevelGrid:
	var rows: Array[String] = [".....", "....."]
	return Grid.from_ascii([rows, rows, rows])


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
	var idle: GameSession = Session.new(_level(), Rng.new(1))
	assert_null(idle.fire())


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
