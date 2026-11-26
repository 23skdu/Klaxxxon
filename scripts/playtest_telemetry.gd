extends SceneTree
## Seeded bot playtest telemetry for Phase 6 difficulty / fuel tuning.
## Run with `make playtest`.
##
## Drives a deterministic greedy survival bot through every authored level at
## a fixed seed ladder and reports per-run and aggregate telemetry: result,
## survival ticks, score, fuel floor/end, damage causes, fuel starvation and
## wave clears.  Pure core API only; no scene, audio or rendering is mounted,
## so runs are reproducible on any machine and safe to diff across tunings.

const Session = preload("res://scripts/core/game_session.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")

const SEEDS: Array[int] = [11, 23, 37, 41, 59, 67, 79, 83, 97, 101, 113, 127]
const MAX_TICKS: int = 60 * 150
## Seconds of shot travel the bot plans its dodge against.
const DODGE_LOOKAHEAD: float = 0.5
## Half-extent of the predicted hit test: the core's 0.7 player box plus margin.
const DODGE_HALF_EXTENT: float = 0.5
## Bot profiles: "rush" heads for the goal immediately; "combat" clears every
## wave first and spends fuel on thrust, exercising the fuel economy honestly.
const PROFILES: Array[String] = ["rush", "combat"]
const STEER_ACTIONS: Array[int] = [
	Movement.Action.RIGHT, Movement.Action.LEFT,
	Movement.Action.ASCEND, Movement.Action.DESCEND,
]
const STEER_DELTAS: Array[Vector3i] = [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
]
const WAVE_CONFIG: Dictionary = {
	"count": 5,
	"interval": 1.4,
	"types": ["scout", "scout", "gunner", "escort"],
	"lanes": [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13],
	"altitudes": [0, 1, 2],
	"depth": 5,
	"speed": 1.2,
	"total_waves": 2,
	"clear_bonus": 250,
}


func _initialize() -> void:
	var levels: Array[String] = ["level_01", "level_02", "level_03"]
	for level_id in levels:
		for profile in PROFILES:
			_run_level(level_id, profile)
	quit(0)


func _run_level(level_id: String, profile: String) -> void:
	var results: Array[Dictionary] = []
	for seed_value in SEEDS:
		results.append(_run_once(level_id, seed_value, profile))
	var victories: int = 0
	var fuel_ends: Array[int] = []
	var fuel_mins: Array[int] = []
	var tick_counts: Array[int] = []
	var causes: Dictionary = {}
	var starved: int = 0
	var clears: int = 0
	for run in results:
		if str(run["result"]) == "VICTORY":
			victories += 1
		fuel_ends.append(int(run["fuel_end"]))
		fuel_mins.append(int(run["fuel_min"]))
		tick_counts.append(int(run["ticks"]))
		starved += int(run["out_of_fuel"])
		clears += int(run["wave_clears"])
		for cause in run["hits"].keys():
			causes[cause] = int(causes.get(cause, 0)) + int(run["hits"][cause])
	fuel_ends.sort()
	fuel_mins.sort()
	tick_counts.sort()
	print("SUMMARY level=%s profile=%s runs=%d victories=%d median_fuel_end=%d median_fuel_min=%d median_ticks=%d starved=%d wave_clears=%d hits=%s" % [
		level_id, profile, results.size(), victories,
		fuel_ends[fuel_ends.size() / 2], fuel_mins[fuel_mins.size() / 2],
		tick_counts[tick_counts.size() / 2],
		starved, clears, _format_hits(causes),
	])


func _run_once(level_id: String, seed_value: int, profile: String) -> Dictionary:
	var session: GameSession = Session.new(null, Rng.new(seed_value))
	session.begin_run()
	if not session.load_level(level_id):
		push_error("playtest: missing level %s" % level_id)
		quit(1)
	var config: Dictionary = WAVE_CONFIG.duplicate(true)
	config["depth"] = maxi(session.grid.dimensions().z - 1, 0)
	session.spawn_wave(config, session.level_director.level_index)
	var hits: Dictionary = {}
	var starved: int = 0
	var clears: int = 0
	var kills: int = 0
	var fuel_min: int = session.resources.fuel
	var ticks: int = 0
	while session.state.is_playing() and ticks < MAX_TICKS:
		# Human-like steering cadence: one committed step per 6 ticks.
		session.step_tick(
			_bot_action(session, ticks % 6 == 0, profile), _bot_wants_fire(session))
		ticks += 1
		fuel_min = mini(fuel_min, session.resources.fuel)
		for event in session.drain_events():
			var event_type: String = str(event.get("type", ""))
			if event_type == "ship_hit":
				var cause: String = str(event.get("payload", {}).get("cause", "unknown"))
				hits[cause] = int(hits.get(cause, 0)) + 1
			elif event_type == "out_of_fuel":
				starved += 1
			elif event_type == "wave_clear":
				clears += 1
			elif event_type == "kill":
				kills += 1
	var result: String = "TIMEOUT"
	match session.state.state:
		GameStateMachine.State.VICTORY:
			result = "VICTORY"
		GameStateMachine.State.GAME_OVER:
			result = "GAME_OVER"
	var run: Dictionary = {
		"level": level_id,
		"seed": seed_value,
		"result": result,
		"ticks": ticks,
		"score": session.score.score,
		"kills": kills,
		"fuel_min": fuel_min,
		"fuel_end": session.resources.fuel,
		"out_of_fuel": starved,
		"wave_clears": clears,
		"hits": hits,
	}
	print("PLAYTEST level=%s seed=%d result=%s ticks=%d score=%d kills=%d fuel_min=%d fuel_end=%d starved=%d clears=%d hits=%s" % [
		level_id, seed_value, result, ticks, run["score"], kills,
		fuel_min, run["fuel_end"], starved, clears, _format_hits(hits),
	])
	return run


func _bot_action(session: GameSession, allow_steer: bool, profile: String) -> int:
	## Greedy survival steering: stay put when the current lane is safe, else
	## step to the safest adjacent cell (open now and open one step ahead).
	if not allow_steer:
		return Movement.Action.NONE
	var pos: Vector3i = session.movement.position
	# Human-like evasion: sidestep incoming aimed fire in our lane/altitude.
	var dodge: int = _dodge_action(session, pos)
	if dodge != Movement.Action.NONE:
		return dodge
	# Combat profile holds an engagement depth so waves actually fight instead
	# of spawning behind the rushing ship and being culled untouched.
	if profile == "combat" and not _waves_done(session) and pos.z >= 2:
		return Movement.Action.BACKWARD
	var dims: Vector3i = session.grid.dimensions()
	var ahead: Vector3i = pos + Vector3i(0, 0, 1)
	var ahead_open: bool = ahead.z < dims.z and not session.grid.is_blocked(ahead)
	# Spend fuel on thrust like an aggressive pilot: rush profile always closes
	# distance; combat profile closes on distant enemies.  Reserves floor at 50.
	if ahead_open and session.resources.fuel > 50 \
			and not session.hazards.active_at(ahead):
		if profile == "rush" or _waves_done(session):
			return Movement.Action.FORWARD
	var best: int = Movement.Action.NONE
	var best_score: int = _cell_score(session, pos, profile)
	for i in range(STEER_ACTIONS.size()):
		var candidate: Vector3i = pos + STEER_DELTAS[i]
		var score: int = _cell_score(session, candidate, profile)
		if score > best_score:
			best_score = score
			best = STEER_ACTIONS[i]
	return best


func _waves_done(session: GameSession) -> bool:
	return session.waves.is_wave_complete() and session.enemies.alive_count() == 0


func _dodge_action(session: GameSession, pos: Vector3i) -> int:
	## Predictive sidestep: when an incoming shot will cross our cell inside the
	## lookahead window, step to the first adjacent cell it will not cross.
	if not _shot_threatens(session, pos, DODGE_LOOKAHEAD):
		return Movement.Action.NONE
	var dims: Vector3i = session.grid.dimensions()
	for i in range(STEER_ACTIONS.size()):
		var candidate: Vector3i = pos + STEER_DELTAS[i]
		if candidate.x < 0 or candidate.x >= dims.x or candidate.y < 0 \
				or candidate.y >= dims.y or candidate.z < 0 or candidate.z >= dims.z:
			continue
		if session.grid.is_blocked(candidate):
			continue
		if not _shot_threatens(session, candidate, DODGE_LOOKAHEAD):
			return STEER_ACTIONS[i]
	return Movement.Action.NONE


func _shot_threatens(session: GameSession, cell: Vector3i, horizon: float) -> bool:
	## Straight-line prediction matching the core's hit test: an enemy shot
	## threatens `cell` when its path enters the 0.7 player box (plus a small
	## safety margin) at any time inside the lookahead window.
	for shot in session.enemy_projectiles:
		if not shot.active or shot.velocity.z >= 0.0:
			continue
		var entry: float = 0.0
		var exit: float = horizon
		var viable: bool = true
		for axis in range(3):
			var coord: float = float(cell[axis])
			var origin: float = shot.position[axis]
			var speed: float = shot.velocity[axis]
			var low: float = coord - DODGE_HALF_EXTENT
			var high: float = coord + DODGE_HALF_EXTENT
			if absf(speed) < 0.0001:
				if origin < low or origin > high:
					viable = false
					break
				continue
			var t0: float = (low - origin) / speed
			var t1: float = (high - origin) / speed
			entry = maxf(entry, minf(t0, t1))
			exit = minf(exit, maxf(t0, t1))
			if entry > exit:
				viable = false
				break
		if viable and exit >= 0.0:
			return true
	return false


func _cell_score(session: GameSession, cell: Vector3i, profile: String) -> int:
	var dims: Vector3i = session.grid.dimensions()
	if cell.x < 0 or cell.x >= dims.x or cell.y < 0 or cell.y >= dims.y \
			or cell.z < 0 or cell.z >= dims.z:
		return -1000
	if session.grid.is_blocked(cell):
		return -1000
	var score: int = 0
	var ahead: Vector3i = cell + Vector3i(0, 0, 1)
	var ahead_open: bool = ahead.z < dims.z and not session.grid.is_blocked(ahead)
	if not ahead_open:
		score -= 60
	if session.hazards.active_at(cell):
		score -= 80
	if session.hazards.active_at(ahead):
		score -= 30
	for pickup in session.pickups.pickups:
		if pickup.get("cell", Vector3i.ZERO) == cell:
			score += 25
	for enemy in session.enemies.enemies:
		if enemy.alive and enemy.cell == ahead:
			score -= 20
	# Never steer into a cell an incoming shot will cross.
	if _shot_threatens(session, cell, DODGE_LOOKAHEAD):
		score -= 150
	# Goal-seeking bias so telemetry covers full runs, not just survival.
	# Combat profile holds the trench until every wave is cleared.
	var waves_done: bool = session.waves.is_wave_complete() \
		and session.enemies.alive_count() == 0
	if profile == "combat" and not waves_done:
		return score
	var goal: Vector3i = Vector3i(-1, -1, -1)
	if bool(session.level_parse.get("valid", false)) and session.level_parse.has("goal"):
		goal = session.level_parse["goal"]
	if goal.x >= 0 and ahead_open:
		var pos: Vector3i = session.movement.position
		score += (absi(pos.x - goal.x) - absi(cell.x - goal.x)) * 3
		if cell == goal:
			score += 50
	return score


func _bot_wants_fire(session: GameSession) -> bool:
	var pos: Vector3i = session.movement.position
	for enemy in session.enemies.enemies:
		if enemy.alive and enemy.cell.x == pos.x and enemy.cell.y == pos.y \
				and enemy.cell.z > pos.z and enemy.cell.z - pos.z <= 8:
			return true
	return false


func _format_hits(hits: Dictionary) -> String:
	if hits.is_empty():
		return "none"
	var parts: PackedStringArray = PackedStringArray()
	var keys: Array = hits.keys()
	keys.sort()
	for cause in keys:
		parts.append("%s:%d" % [str(cause), int(hits[cause])])
	return ",".join(parts)