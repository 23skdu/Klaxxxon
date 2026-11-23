class_name GameSession
extends RefCounted
## Headless orchestration of the core simulation for one run.
##
## This class owns the other pure-logic objects and exposes a single `tick`
## entry point.  The presentation layer feeds it input actions and renders the
## resulting state; no Node is created here.

const MAX_PROJECTILES: int = 8
const SHOT_SPEED: float = 24.0
const SHOT_TTL: float = 3.0

var grid: LevelGrid
var movement: GridMovement
var resources: ShipResources
var score: ScoreKeeper
var state: GameStateMachine
var waves: WaveDirector
var projectiles: Array[Projectile] = []
var elapsed: float = 0.0


func _init(level: LevelGrid = null, source_rng: SeededRng = null) -> void:
	grid = level if level != null else LevelGrid.new()
	movement = GridMovement.new()
	resources = ShipResources.new()
	score = ScoreKeeper.new()
	state = GameStateMachine.new()
	waves = WaveDirector.new(source_rng)


func begin_run() -> bool:
	## Move BOOT -> MENU -> PLAYING in one call; also works from MENU.
	if state.state == GameStateMachine.State.BOOT:
		if not state.transition(GameStateMachine.Event.START):
			return false
	return state.transition(GameStateMachine.Event.START)


func tick(delta: float, action: int) -> Dictionary:
	## Advance one fixed simulation tick and report what happened.
	var report: Dictionary = {
		"moved": false,
		"blocked": false,
		"out_of_fuel": false,
	}
	if not state.is_playing() or delta <= 0.0:
		return report

	var bounds: AABB = AABB(
		Vector3.ZERO,
		Vector3(grid.dimensions().x, grid.dimensions().y, grid.dimensions().z))
	var before: Vector3i = movement.position
	var after: Vector3i = movement.step(action, bounds)
	if after != before:
		if grid.is_blocked(after):
			movement.position = before
			report["blocked"] = true
		elif after.z != before.z and not resources.consume_fuel(1):
			movement.position = before
			report["out_of_fuel"] = true
		else:
			report["moved"] = true

	var expired: Array[int] = []
	for i in range(projectiles.size()):
		projectiles[i].advance(delta)
		if not projectiles[i].active:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		projectiles.remove_at(expired[i])

	resources.tick()
	elapsed += delta
	return report


func fire() -> Projectile:
	## Spawn a forward shot, or null when firing is unavailable.
	if not state.is_playing() or projectiles.size() >= MAX_PROJECTILES:
		return null
	var origin: Vector3 = Vector3(movement.position) + Vector3(0, 0, 1)
	var shot: Projectile = Projectile.new(
		origin, Vector3(0, 0, 1), SHOT_SPEED, 1, SHOT_TTL)
	projectiles.append(shot)
	return shot


func active_projectiles() -> Array:
	## Snapshot of live shots (safe to iterate while the simulation ticks).
	return projectiles.duplicate()


func end_run(victory: bool) -> bool:
	## Transition to GAME_OVER or VICTORY from PLAYING.
	var event: int = GameStateMachine.Event.WIN if victory else GameStateMachine.Event.DIE
	return state.transition(event)
