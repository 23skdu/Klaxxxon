class_name GameSession
extends RefCounted
## Headless orchestration of the core simulation for one run.
##
## This class owns the other pure-logic objects and exposes a single `tick`
## entry point.  The presentation layer feeds it input intents and renders the
## resulting state; no Node is created here.

const MAX_PROJECTILES: int = 8
const SHOT_SPEED: float = 24.0
const SHOT_TTL: float = 3.0
const DEFAULT_DELTA: float = 1.0 / 60.0
const FUEL_RECOVERY_PERIOD: int = 10
const FUEL_RECOVERY_AMOUNT: int = 1

const Intent = preload("res://scripts/core/input_intent.gd")
const ReplayHash = preload("res://scripts/core/replay_hash.gd")
const Collision = preload("res://scripts/core/collision.gd")

var grid: LevelGrid
var movement: GridMovement
var resources: ShipResources
var score: ScoreKeeper
var state: GameStateMachine
var waves: WaveDirector
var enemies: EnemyDirector
var events: GameplayEvents
var projectiles: Array[Projectile] = []
var elapsed: float = 0.0
var wave_spawns: int = 0
var tick_counter: int = 0
var total_waves: int = 1
var wave_clear_bonus: int = 250


func _init(level: LevelGrid = null, source_rng: SeededRng = null) -> void:
	grid = level if level != null else LevelGrid.new()
	movement = GridMovement.new()
	resources = ShipResources.new()
	score = ScoreKeeper.new()
	state = GameStateMachine.new()
	waves = WaveDirector.new(source_rng)
	enemies = EnemyDirector.new()
	events = GameplayEvents.new()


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
			resources.apply_damage(1)
			events.emit("blocked", {"cell": after})
			events.emit("ship_hit", {"cause": "wall"})
		elif after.z != before.z and not resources.consume_fuel(1):
			movement.position = before
			report["out_of_fuel"] = true
			events.emit("out_of_fuel", {})
		else:
			report["moved"] = true
			events.emit("moved", {"cell": movement.position})

	var wall_boxes: Array[AABB] = _wall_boxes()
	var expired: Array[int] = []
	for i in range(projectiles.size()):
		var shot: Projectile = projectiles[i]
		var from: Vector3 = shot.position
		shot.advance(delta)
		if shot.active and not wall_boxes.is_empty():
			var hit: Dictionary = Collision.swept_hit(from, shot.position, wall_boxes)
			if hit["hit"]:
				shot.deactivate()
				events.emit("impact", {
					"cell": Vector3i(hit["point"]),
					"index": hit["index"],
				})
		if not shot.active:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		projectiles.remove_at(expired[i])

	resources.tick()
	tick_counter += 1
	if tick_counter % FUEL_RECOVERY_PERIOD == 0:
		resources.refuel(FUEL_RECOVERY_AMOUNT)
	elapsed += delta
	return report


func step_intent(intent: int, delta: float = DEFAULT_DELTA) -> Dictionary:
	## Convert an InputIntent into one movement/fire tick and return its report.
	var report: Dictionary = tick(delta, Intent.to_movement_action(intent))
	var fired: bool = false
	if intent == Intent.Intent.FIRE:
		fired = fire() != null
	report["fired"] = fired
	return report


func fire() -> Projectile:
	## Spawn a forward shot, or null when firing is unavailable.
	if not state.is_playing() or projectiles.size() >= MAX_PROJECTILES:
		return null
	var origin: Vector3 = Vector3(movement.position) + Vector3(0, 0, 1)
	var shot: Projectile = Projectile.new(
		origin, Vector3(0, 0, 1), SHOT_SPEED, 1, SHOT_TTL)
	projectiles.append(shot)
	events.emit("fire", {"cell": Vector3i(origin)})
	return shot


func active_projectiles() -> Array:
	## Snapshot of live shots (safe to iterate while the simulation ticks).
	return projectiles.duplicate()


func spawn_wave(config: Dictionary, index: int = 0) -> void:
	## Start a new seeded wave and emit its start event.
	waves.start_wave(config, index)
	total_waves = maxi(int(config.get("total_waves", 1)), 1)
	wave_clear_bonus = maxi(int(config.get("clear_bonus", 250)), 0)
	events.emit("wave_start", {"wave": index})


func kill_enemy(cell: Vector3i) -> bool:
	## Destroy a live enemy at `cell`, awarding its score through ScoreKeeper.
	if not enemies.kill_at(cell):
		return false
	score.register_kill(100)
	events.emit("kill", {"cell": cell, "score": score.score})
	return true


func update_wave(delta: float) -> Array[Dictionary]:
	## Advance spawn scheduling and live enemies; return enemy fire events.
	var descriptors: Array = waves.update(delta)
	for descriptor in descriptors:
		var enemy: Enemy = enemies.spawn(descriptor)
		events.emit("spawn", {
			"type": enemy.kind,
			"cell": enemy.cell,
			"wave": int(descriptor.get("wave", 0)),
		})
	wave_spawns += descriptors.size()
	var fire_events: Array[Dictionary] = enemies.update(delta)
	for event in fire_events:
		events.emit("enemy_fire", event)
	if state.is_playing() and waves.is_wave_complete() and enemies.alive_count() == 0:
		score.award_bonus(wave_clear_bonus)
		events.emit("wave_clear", {"wave": waves.wave_index, "bonus": wave_clear_bonus})
		if waves.wave_index + 1 >= total_waves:
			end_run(true)
	return fire_events


func drain_events() -> Array[Dictionary]:
	## Hand buffered gameplay events to presentation and clear the buffer.
	return events.drain()


func snapshot() -> Dictionary:
	## Deterministic state representation used by replay and regression tests.
	return {
		"elapsed": elapsed,
		"tick": tick_counter,
		"cell": movement.position,
		"facing": movement.facing,
		"fuel": resources.fuel,
		"shield": resources.shield,
		"score": score.score,
		"state": state.state,
		"projectiles": projectiles.size(),
		"wave": waves.wave_index,
		"total_waves": total_waves,
		"spawned": waves.spawned,
		"enemies": enemies.snapshot(),
		"events": events.count(),
	}


func hash_state() -> int:
	## Stable hash of `snapshot()` for seeded replay comparisons.
	return ReplayHash.hash_state(snapshot())


func _wall_boxes() -> Array[AABB]:
	## Convert blocked cells to AABBs for swept projectile collision.
	var boxes: Array[AABB] = []
	for cell in grid.wall_cells():
		boxes.append(AABB(Vector3(cell), Vector3.ONE))
	return boxes


func end_run(victory: bool) -> bool:
	## Transition to GAME_OVER or VICTORY from PLAYING.
	var event: int = GameStateMachine.Event.WIN if victory else GameStateMachine.Event.DIE
	var changed: bool = state.transition(event)
	if changed:
		events.emit("run_end", {"victory": victory})
	return changed
