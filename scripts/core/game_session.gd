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
const FUEL_RECOVERY_PERIOD: int = 30
const FUEL_RECOVERY_AMOUNT: int = 1
const UPGRADE_FUEL_PER_LEVEL: int = 20
const UPGRADE_MAX_FUEL: int = 3
const UPGRADE_MAX_SHIELD: int = 2
const UPGRADE_MAX_WEAPON: int = 2
const UPGRADE_MAX_THRUSTER: int = 2
const AUTO_FORWARD_TICKS: int = 54
const MIN_AUTO_FORWARD_TICKS: int = 15
const MAX_AUTO_FORWARD_TICKS: int = 96
const FIRE_COOLDOWN_TICKS: int = 8
const RAPID_FIRE_COOLDOWN_TICKS: int = 3
const RAPID_FIRE_SECONDS: float = 8.0
const NO_DAMAGE_BONUS: int = 500
const ENEMY_SHOT_SPEED: float = 7.0
const ENEMY_SHOT_TTL: float = 4.0
const SILO_MISSILE_SPEED: float = 3.2
const SILO_MISSILE_TTL: float = 2.0
const LAVA_SPOUT_SPEED: float = 2.8
const LAVA_SPOUT_TTL: float = 2.3
const MAX_ENEMY_PROJECTILES: int = 24
const PICKUP_TTL: float = 18.0

const Intent = preload("res://scripts/core/input_intent.gd")
const ReplayHashLib = preload("res://scripts/core/replay_hash.gd")
const CollisionLib = preload("res://scripts/core/collision.gd")
const BombLib = preload("res://scripts/core/bomb.gd")
const MineLib = preload("res://scripts/core/aerial_mine.gd")
const BombDirectorLib = preload("res://scripts/core/bomb_director.gd")
const MineDirectorLib = preload("res://scripts/core/mine_director.gd")
const SpaceZoneLib = preload("res://scripts/core/space_zone.gd")
const PerkDirectorLib = preload("res://scripts/core/perk_director.gd")
const EnemyArchetypesLib = preload("res://scripts/core/enemy_archetypes.gd")
const LevelDirectorLib = preload("res://scripts/core/level_director.gd")
const SaveDataStoreLib = preload("res://scripts/core/save_data_store.gd")
const ScorePopupDirectorLib = preload("res://scripts/core/score_popup_director.gd")
const LevelParserLib = preload("res://scripts/core/level_parser.gd")
const HazardDirectorLib = preload("res://scripts/core/hazard_director.gd")
const PickupDirectorLib = preload("res://scripts/core/pickup_director.gd")
const DifficultyTunerLib = preload("res://scripts/core/difficulty_tuner.gd")

var grid: LevelGrid
var movement: GridMovement
var resources: ShipResources
var score: ScoreKeeper
var state: GameStateMachine
var waves: WaveDirector
var enemies: EnemyDirector
var events: GameplayEvents
var projectiles: Array[Projectile] = []
var enemy_projectiles: Array[Projectile] = []
var _projectile_pool: Array[Projectile] = []
var bombs: BombDirector = BombDirectorLib.new()
var mines: MineDirector = MineDirectorLib.new()
var space: SpaceZone = SpaceZoneLib.new()
var perks: PerkDirector = PerkDirectorLib.new()
var hazards: HazardDirector = HazardDirectorLib.new()
var pickups: PickupDirector = PickupDirectorLib.new()
var difficulty: DifficultyTuner = DifficultyTunerLib.new()
var level_director: LevelDirector = null
var high_score_store: SaveDataStore = SaveDataStoreLib.new("user://high_score.cfg", {"high_score": 0}, 1)
var speed_boost: int = 0
var shot_damage: int = 1
var fuel_recovery_amount: int = FUEL_RECOVERY_AMOUNT
var score_popups: ScorePopupDirector = ScorePopupDirectorLib.new()
var elapsed: float = 0.0
var wave_spawns: int = 0
var tick_counter: int = 0
var total_waves: int = 1
var wave_clear_bonus: int = 250
var wave_config: Dictionary = {}
var auto_forward_interval: int = AUTO_FORWARD_TICKS
var assist_speed_setting: float = 1.0
var fire_cooldown: int = 0
var rapid_fire_ticks: float = 0.0
var no_damage_bonus: int = NO_DAMAGE_BONUS
var level_damage_taken: bool = false
var level_parse: Dictionary = {}


func _init(level: LevelGrid = null, source_rng: SeededRng = null) -> void:
	grid = level if level != null else LevelGrid.new()
	movement = GridMovement.new()
	resources = ShipResources.new()
	score = ScoreKeeper.new()
	state = GameStateMachine.new()
	var stored: Dictionary = high_score_store.load_data()
	score.high_score = int(stored.get("high_score", 0))
	waves = WaveDirector.new(source_rng)
	enemies = EnemyDirector.new()
	events = GameplayEvents.new()
	bombs = BombDirectorLib.new()
	mines = MineDirectorLib.new()
	space = SpaceZoneLib.new()
	perks = PerkDirectorLib.new()
	hazards = HazardDirectorLib.new()
	pickups = PickupDirectorLib.new()
	difficulty = DifficultyTunerLib.new()
	score_popups = ScorePopupDirectorLib.new()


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
		"hazard_hit": false,
		"pickup": "",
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
			movement.auto_progress = 0
			if after.z > before.z and before.z > 0:
				var fallback_cell: Vector3i = Vector3i(before.x, before.y, before.z - 1)
				if not grid.is_blocked(fallback_cell):
					movement.position = fallback_cell
			report["blocked"] = true
			events.emit("blocked", {"cell": after})
			_damage_ship("wall", {})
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
		if shot.active:
			var shot_cell: Vector3i = Vector3i(shot.position)
			var dmg: Dictionary = enemies.damage_at(shot_cell, shot.damage)
			var target_kind: String = str(dmg.get("kind", ""))
			if dmg["hit"]:
				shot.deactivate()
				events.emit("hit", {"cell": shot_cell, "killed": dmg["killed"]})
				if dmg["killed"]:
					_register_enemy_kill(
						target_kind, shot_cell, int(dmg.get("spawn_id", 0)))
		if shot.active and not wall_boxes.is_empty():
			var hit: Dictionary = CollisionLib.swept_hit(from, shot.position, wall_boxes)
			if hit["hit"]:
				shot.deactivate()
				events.emit("impact", {
					"cell": Vector3i(hit["point"]),
					"index": hit["index"],
				})
		if not shot.active:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		var done: Projectile = projectiles[expired[i]]
		projectiles.remove_at(expired[i])
		_release_projectile(done)

	# Hazards, pickups and incoming enemy fire share the same fixed tick.
	var hazard_events: Array[Dictionary] = hazards.update(delta)
	for hazard_event in hazard_events:
		events.emit("hazard", hazard_event)
		var hazard_kind: String = str(hazard_event.get("kind", ""))
		if hazard_kind == "silo":
			_spawn_silo_missile(hazard_event.get("cell", Vector3i.ZERO))
		elif hazard_kind == "volcano":
			_spawn_lava_spout(hazard_event.get("cell", Vector3i.ZERO))
	if hazards.active_at(movement.position):
		report["hazard_hit"] = true
		_damage_ship("hazard", {"cell": movement.position})
	var pickup_events: Array[Dictionary] = pickups.update(delta)
	for pickup_event in pickup_events:
		events.emit("pickup_expired", pickup_event)
	var collected: Dictionary = pickups.collect(movement.position)
	if bool(collected.get("collected", false)):
		var kind: String = str(collected.get("kind", ""))
		report["pickup"] = kind
		_apply_pickup(kind, collected)
		events.emit("pickup", collected)
	_update_enemy_projectiles(delta, report)
	if rapid_fire_ticks > 0.0:
		rapid_fire_ticks = maxf(0.0, rapid_fire_ticks - delta)

	# Bombs and mines.
	var enemy_cells: Array[Vector3i] = []
	for enemy in enemies.enemies:
		if enemy.alive:
			enemy_cells.append(enemy.cell)
	var bomb_events: Array[Dictionary] = bombs.update(delta)
	for bomb_event in bomb_events:
		events.emit(str(bomb_event.get("type", "bomb_explosion")), bomb_event)
		var bpos: Vector3 = bomb_event["position"]
		var brad: float = float(bomb_event["radius"])
		var bdmg: int = int(bomb_event["damage"])
		for enemy in enemies.enemies:
			if not enemy.alive:
				continue
			if Vector3(enemy.cell).distance_to(bpos) <= brad:
				if enemy.apply_damage(bdmg):
					_register_enemy_kill(enemy.kind, enemy.cell, enemy.spawn_id)
	var mine_events: Array[Dictionary] = mines.update(delta, enemy_cells)
	for mine_event in mine_events:
		events.emit(str(mine_event.get("type", "mine_detonation")), mine_event)
		var mpos: Vector3 = mine_event["position"]
		var mrad: float = float(mine_event["radius"])
		var mdmg: int = int(mine_event["damage"])
		for enemy in enemies.enemies:
			if not enemy.alive:
				continue
			if Vector3(enemy.cell).distance_to(mpos) <= mrad:
				if enemy.apply_damage(mdmg):
					_register_enemy_kill(enemy.kind, enemy.cell, enemy.spawn_id)
	# Space zone.
	if space.active or not space.completed:
		var space_events: Array[Dictionary] = space.update(delta)
		for space_event in space_events:
			events.emit(str(space_event.get("type", "space_event")), space_event)
			if str(space_event.get("type", "")) == "space_bird_spawn":
				var bird: Dictionary = space_event["bird"]
				var enemy: Enemy = enemies.spawn(bird)
				events.emit("spawn", {
					"type": enemy.kind,
					"cell": enemy.cell,
					"wave": 0,
					"spawn_id": enemy.spawn_id,
				})

	# Auto-trigger space zone on reaching the level goal.
	if not space.active and not space.completed and at_goal():
		start_space_zone(100.0, 10.0, 2.0)

	score_popups.update(delta)
	score.update_combo(delta)
	resources.tick()
	tick_counter += 1
	if tick_counter % FUEL_RECOVERY_PERIOD == 0:
		resources.refuel(fuel_recovery_amount)
	elapsed += delta
	return report


func configure_movement_assist(assist_speed: float, thruster_boost: int = 0) -> void:
	## Translate accessibility assist and thruster perks into a tick interval.
	assist_speed_setting = assist_speed if is_finite(assist_speed) else 1.0
	speed_boost = maxi(thruster_boost, 0)
	_recompute_auto_forward()


func _recompute_auto_forward() -> void:
	## Keep the cached interval consistent with assist speed and thruster perks.
	var safe_speed: float = clampf(assist_speed_setting, 0.5, 2.0)
	if not is_finite(safe_speed):
		safe_speed = 1.0
	var base: float = float(AUTO_FORWARD_TICKS) / safe_speed
	auto_forward_interval = clampi(
		int(round(base)) - maxi(speed_boost, 0) * 6,
		MIN_AUTO_FORWARD_TICKS, MAX_AUTO_FORWARD_TICKS)


func step_tick(action: int, fire_held: bool = false) -> Dictionary:
	## Advance one deterministic simulation tick with movement assist and cooldown.
	var movement_action: int = movement.advance_with_auto(action, auto_forward_interval)
	var report: Dictionary = tick(DEFAULT_DELTA, movement_action)
	var fired: bool = false
	if fire_held:
		fired = _fire_if_ready() != null
	if fire_cooldown > 0 and not fired:
		fire_cooldown -= 1
	report["fired"] = fired
	report["movement_action"] = movement_action
	var fire_events: Array[Dictionary] = update_wave(DEFAULT_DELTA)
	report["enemy_fire_events"] = fire_events.size()
	return report


func step_intent(intent: int, delta: float = DEFAULT_DELTA) -> Dictionary:
	## Convert an InputIntent into one movement/fire tick and return its report.
	var report: Dictionary = tick(delta, Intent.to_movement_action(intent))
	var fired: bool = false
	if intent == Intent.Intent.FIRE:
		fired = fire() != null
	report["fired"] = fired
	var dropped_bomb: bool = false
	if intent == Intent.Intent.BOMB:
		dropped_bomb = drop_bomb() != null
	report["dropped_bomb"] = dropped_bomb
	var dropped_mine: bool = false
	if intent == Intent.Intent.MINE:
		dropped_mine = drop_mine() != null
	report["dropped_mine"] = dropped_mine
	return report


func visual_forward_fraction() -> float:
	## Read-only normalized auto-forward progress [0, 1) for continuous visual glide.
	## Returns 0.0 when blocked ahead, out of bounds, or out of fuel.
	if auto_forward_interval <= 0 or resources.fuel <= 0:
		return 0.0
	var next_cell: Vector3i = movement.position + Vector3i(0, 0, 1)
	var dims: Vector3i = grid.dimensions()
	if next_cell.z >= dims.z or grid.is_blocked(next_cell):
		return 0.0
	return clampf(float(movement.auto_progress) / float(auto_forward_interval), 0.0, 0.999)


func fire() -> Projectile:
	## Spawn a forward shot, or null when firing is unavailable.
	if not state.is_playing() or projectiles.size() >= MAX_PROJECTILES:
		return null
	var origin: Vector3 = Vector3(movement.position) + Vector3(0, 0, 1)
	var shot: Projectile = _acquire_projectile(
		origin, Vector3(0, 0, 1), SHOT_SPEED, shot_damage, SHOT_TTL)
	projectiles.append(shot)
	events.emit("fire", {"cell": Vector3i(origin)})
	return shot


func drop_bomb() -> Bomb:
	## Drop a bomb at the ship's current position.
	if not state.is_playing():
		return null
	var origin: Vector3 = Vector3(movement.position) + Vector3(0, 0.5, 0)
	var bomb: Bomb = BombLib.new(origin, Vector3(0, 0, 0), 2.0, 1.5, 2, 6.0)
	bombs.drop(bomb)
	events.emit("bomb_drop", {"cell": movement.position})
	return bomb


func drop_mine() -> AerialMine:
	## Leave an aerial mine at the ship's current position.
	if not state.is_playing():
		return null
	var origin: Vector3 = Vector3(movement.position)
	var mine: AerialMine = MineLib.new(origin, 8.0, 1.0, 1.0, 2)
	mines.drop(mine)
	events.emit("mine_drop", {"cell": movement.position})
	return mine


func start_space_zone(length: float = 100.0, speed: float = 10.0, interval: float = 2.0) -> void:
	## Begin the between-levels space area with the run's seeded RNG stream.
	space.start(length, speed, interval, waves.rng)
	events.emit("space_zone_start", {"length": length})


func at_goal() -> bool:
	## True when the player stands on the loaded level's goal cell.
	if level_director == null or level_director.current.is_empty():
		return false
	if bool(level_parse.get("valid", false)) and level_parse.has("goal"):
		return movement.position == level_parse["goal"]
	return level_director.is_goal(movement.position)


func load_level(level_id: String) -> bool:
	## Load an authored level, reset transient combat state and place the ship.
	if level_director == null:
		level_director = LevelDirectorLib.new()
	if not level_director.load_level(level_id):
		return false
	_apply_current_level("level_load")
	return true


func advance_level() -> bool:
	## Load the next level (if any) and reset the ship to its spawn.
	if level_director == null:
		return false
	if not level_director.advance():
		return false
	if not level_damage_taken:
		score.award_bonus(no_damage_bonus)
		events.emit("no_damage_bonus", {"bonus": no_damage_bonus})
	_apply_current_level("level_advance")
	return true


func _apply_current_level(event_type: String) -> void:
	## Apply a loaded LevelDirector level to the live simulation state.
	var ld: LevelDirector = level_director
	if ld == null or ld.current.is_empty():
		return
	level_parse = LevelParserLib.parse(ld.current["layers"])
	grid = _grid_from_parse(level_parse)
	var spawn: Vector3i = level_parse["spawn"]
	var fallback: Variant = ld.current.get("spawn", [1, 1, 0])
	if fallback is Array and fallback.size() == 3 and not bool(level_parse["valid"]):
		spawn = Vector3i(int(fallback[0]), int(fallback[1]), int(fallback[2]))
	movement.reset(spawn)
	movement.auto_progress = 0
	enemies.clear()
	_recycle_all_projectiles()
	bombs.clear()
	mines.clear()
	score_popups.clear()
	space.reset()
	fire_cooldown = 0
	rapid_fire_ticks = 0.0
	level_damage_taken = false
	_load_level_hazards(level_parse)
	_load_level_pickups(level_parse)
	events.emit(event_type, {"index": ld.level_index})


func _grid_from_parse(parsed: Dictionary) -> LevelGrid:
	## Build a blocked-cell grid from LevelParser cells, not raw ASCII rows.
	var result: LevelGrid = LevelGrid.new()
	var dims: Vector3i = parsed.get("dimensions", Vector3i.ZERO)
	result.width = dims.x
	result.height = dims.y
	result.depth = dims.z
	for entry in parsed.get("cells", []):
		if not entry is Dictionary:
			continue
		var kind: String = str(entry.get("kind", ""))
		if kind == "solid" or kind == "low_wall" or kind == "high_wall":
			result.set_blocked(entry.get("cell", Vector3i.ZERO), true)
	return result


func _load_level_hazards(parsed: Dictionary) -> void:
	## Turn authored M/X glyphs into a timed HazardDirector timeline.
	var descriptors: Array[Dictionary] = []
	for entry in parsed.get("hazards", []):
		if not entry is Dictionary:
			continue
		var cell: Vector3i = entry.get("cell", Vector3i.ZERO)
		var period: float = 2.0 + float((cell.x + cell.y * 3 + cell.z * 5) % 3) * 0.5
		var phase: float = fmod(float(cell.x + cell.z) * 0.25, period)
		descriptors.append({
			"kind": str(entry.get("kind", "mine")),
			"cell": cell,
			"period": period,
			"phase": phase,
		})
	hazards.load_hazards(descriptors)


func _load_level_pickups(parsed: Dictionary) -> void:
	## Seed a deterministic pickup trail through cells the parser left open.
	pickups.clear()
	var dims: Vector3i = parsed.get("dimensions", Vector3i.ZERO)
	var spawn: Vector3i = parsed.get("spawn", Vector3i.ZERO)
	var blocked: Array = grid.wall_cells()
	var kinds: Array[String] = ["fuel", "shield", "rapid_fire", "score"]
	for i in range(kinds.size()):
		var cell: Vector3i = Vector3i(
			clampi(spawn.x + i * 2 - 1, 0, maxi(dims.x - 1, 0)),
			clampi(spawn.y, 0, maxi(dims.y - 1, 0)),
			clampi(spawn.z + 2 + i, 0, maxi(dims.z - 1, 0)))
		pickups.spawn(kinds[i], cell, blocked, PICKUP_TTL + float(i) * 2.0)


func active_projectiles() -> Array:
	## Snapshot of live shots (safe to iterate while the simulation ticks).
	return projectiles.duplicate()


func active_enemy_projectiles() -> Array:
	## Snapshot of live incoming shots for rendering and verification.
	return enemy_projectiles.duplicate()


func spawn_wave(config: Dictionary, index: int = 0) -> void:
	## Start a new seeded wave with DifficultyTuner scaling and emit its event.
	var scaled: Dictionary = difficulty.scale_for(index)
	var tuned: Dictionary = config.duplicate(true)
	tuned["interval"] = float(config.get("interval", scaled["spawn_cadence"])) \
		* scaled["spawn_cadence"] / 1.5
	tuned["speed"] = float(config.get("speed", scaled["enemy_speed"])) \
		* scaled["enemy_speed"] / 4.0
	tuned["hp"] = int(config.get("hp", scaled["enemy_hp"]))
	tuned["fire_interval"] = float(
		config.get("fire_interval", scaled["fire_interval"]))
	waves.set_spawn_mask(_blocked_spawn_cells())
	waves.start_wave(tuned, index)
	wave_config = config.duplicate(true)
	total_waves = maxi(int(config.get("total_waves", 1)), 1)
	wave_clear_bonus = maxi(int(config.get("clear_bonus", 250)), 0)
	events.emit("wave_start", {"wave": index, "difficulty": scaled})


func kill_enemy(cell: Vector3i) -> bool:
	## Destroy a live enemy at `cell`, awarding its score through ScoreKeeper.
	# Probe with zero damage so multi-cell footprints report the right archetype.
	var probe: Dictionary = enemies.damage_at(cell, 0)
	var killed_kind: String = str(probe.get("kind", ""))
	if not enemies.kill_at(cell):
		return false
	_register_enemy_kill(killed_kind, cell, int(probe.get("spawn_id", 0)))
	return true


func _register_enemy_kill(kind: String, cell: Vector3i, spawn_id: int = 0) -> void:
	## Score one kill, surface its popup/perk and retire a space-zone bird.
	var arch: EnemyArchetypes = EnemyArchetypesLib.new()
	var points: int = arch.score_for(kind) if arch.has_archetype(kind) else 100
	score.register_kill(points)
	score_popups.spawn(points, cell)
	if kind == SpaceZoneLib.BIRD_TYPE:
		var perk: String = str(arch.get_archetype(kind).get("perk", "extra_fuel"))
		apply_perk(perk)
	if spawn_id > 0:
		space.remove_bird(spawn_id)
	events.emit("kill", {
		"cell": cell,
		"score": score.score,
		"kind": kind,
		"spawn_id": spawn_id,
	})


func update_wave(delta: float) -> Array[Dictionary]:
	## Advance spawn scheduling and live enemies; return enemy fire events.
	var descriptors: Array = waves.update(delta)
	wave_spawns += descriptors.size()
	for descriptor in descriptors:
		if not _spawn_is_valid(descriptor):
			events.emit("spawn_rejected", {"descriptor": descriptor})
			continue
		var enemy: Enemy = enemies.spawn(descriptor)
		events.emit("spawn", {
			"type": enemy.kind,
			"cell": enemy.cell,
			"wave": int(descriptor.get("wave", 0)),
		})
	var fire_events: Array[Dictionary] = enemies.update(delta, movement.position.z)
	for event in fire_events:
		events.emit("enemy_fire", event)
	_spawn_enemy_shots(fire_events)
	if state.is_playing() and waves.is_wave_complete() and enemies.alive_count() == 0 \
			and not space.active and not space.completed:
		score.award_bonus(wave_clear_bonus)
		events.emit("wave_clear", {"wave": waves.wave_index, "bonus": wave_clear_bonus})
		if waves.wave_index + 1 >= total_waves:
			end_run(true)
		else:
			# Advance to the next authored wave; without this the clear bonus
			# re-awarded every tick and the run never progressed (playtest find).
			spawn_wave(wave_config, waves.wave_index + 1)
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
		"shot_damage": shot_damage,
		"fuel_recovery_amount": fuel_recovery_amount,
		"score": score.score,
		"combo": score.combo,
		"multiplier": score.multiplier,
		"combo_timer": score.combo_timer,
		"state": state.state,
		"projectiles": projectiles.size(),
		"enemy_projectiles": enemy_projectiles.size(),
		"auto_forward_interval": auto_forward_interval,
		"assist_speed": assist_speed_setting,
		"fire_cooldown": fire_cooldown,
		"rapid_fire_ticks": rapid_fire_ticks,
		"level_damage_taken": level_damage_taken,
		"hazards": hazards.snapshot(),
		"pickups": pickups.snapshot(),
		"wave": waves.wave_index,
		"total_waves": total_waves,
		"level": level_director.snapshot() if level_director != null else {},
		"spawned": waves.spawned,
		"enemies": enemies.snapshot(),
		"bombs": bombs.active_count(),
		"mines": mines.active_count(),
		"space": space.snapshot(),
		"perks": perks.total(),
		"score_popups": score_popups.active_count(),
		"events": events.count(),
	}


func hash_state() -> int:
	## Stable hash of `snapshot()` for seeded replay comparisons.
	return ReplayHashLib.hash_state(snapshot())


func _blocked_spawn_cells() -> Array:
	## Union of blocked geometry and authored hazard cells for wave scheduling.
	var blocked: Array = grid.wall_cells()
	for hazard in hazards.hazards:
		blocked.append(hazard.get("cell", Vector3i(-1, -1, -1)))
	return blocked


func _spawn_is_valid(descriptor: Dictionary) -> bool:
	## Reject spawns outside the parsed level or inside blocked/hazard cells.
	var cell: Vector3i = Vector3i(
		int(descriptor.get("lane", 0)),
		int(descriptor.get("altitude", 0)),
		maxi(int(descriptor.get("depth", 0)), 0))
	var dims: Vector3i = grid.dimensions()
	if cell.x < 0 or cell.x >= dims.x or cell.y < 0 or cell.y >= dims.y \
			or cell.z < 0 or cell.z >= dims.z:
		return false
	if grid.is_blocked(cell):
		return false
	for hazard in hazards.hazards:
		if hazard.get("cell", Vector3i(-1, -1, -1)) == cell:
			return false
	return true


func _fire_if_ready() -> Projectile:
	## Fire only when the per-tick cooldown has expired.
	if fire_cooldown > 0:
		return null
	var shot: Projectile = fire()
	if shot != null:
		fire_cooldown = RAPID_FIRE_COOLDOWN_TICKS if rapid_fire_ticks > 0.0 \
			else FIRE_COOLDOWN_TICKS
	return shot


func _damage_ship(cause: String, payload: Dictionary) -> bool:
	## Apply one point of damage through the shared invulnerability rules.
	var damaged: bool = resources.apply_damage(1)
	if damaged:
		score.break_combo()
		level_damage_taken = true
	payload["damaged"] = damaged
	payload["cause"] = cause
	events.emit("ship_hit", payload)
	if damaged and resources.is_destroyed() and state.is_playing():
		end_run(false)
	return damaged


func _apply_pickup(kind: String, collected: Dictionary) -> void:
	## Convert a collected token into a deterministic resource effect.
	match kind:
		"fuel":
			resources.refuel(25)
		"shield":
			resources.shield = mini(resources.shield + 1, resources.max_shield)
		"rapid_fire":
			rapid_fire_ticks = RAPID_FIRE_SECONDS
		"score":
			score.award_bonus(250)
		_:
			return
	collected["effect"] = kind


func _acquire_projectile(
		origin: Vector3,
		direction: Vector3,
		speed: float,
		hit_damage: int,
		lifetime: float,
		shot_kind: String = "laser") -> Projectile:
	## Reuse a pooled Projectile when available to avoid steady-state GC churn.
	if not _projectile_pool.is_empty():
		var reused: Projectile = _projectile_pool.pop_back()
		reused.reset(origin, direction, speed, hit_damage, lifetime, shot_kind)
		return reused
	return Projectile.new(origin, direction, speed, hit_damage, lifetime, shot_kind)


func _release_projectile(shot: Projectile) -> void:
	if shot == null:
		return
	shot.deactivate()
	if _projectile_pool.size() < MAX_PROJECTILES + MAX_ENEMY_PROJECTILES:
		_projectile_pool.append(shot)


func _recycle_all_projectiles() -> void:
	for shot in projectiles:
		_release_projectile(shot)
	projectiles.clear()
	for shot in enemy_projectiles:
		_release_projectile(shot)
	enemy_projectiles.clear()


func _spawn_silo_missile(silo_cell: Vector3i) -> void:
	## Launch a vertical hazard missile straight up (+y) from a ground silo.
	if enemy_projectiles.size() >= MAX_ENEMY_PROJECTILES:
		return
	var origin: Vector3 = Vector3(float(silo_cell.x), float(silo_cell.y), float(silo_cell.z))
	var missile: Projectile = _acquire_projectile(
		origin, Vector3(0.0, 1.0, 0.0), SILO_MISSILE_SPEED, 1, SILO_MISSILE_TTL, "silo_missile")
	enemy_projectiles.append(missile)
	events.emit("silo_launch", {"cell": silo_cell})


func _spawn_lava_spout(volcano_cell: Vector3i) -> void:
	## Erupt an upward spout of molten lava (+y) from a ground volcano crater.
	if enemy_projectiles.size() >= MAX_ENEMY_PROJECTILES:
		return
	var origin: Vector3 = Vector3(
		float(volcano_cell.x), float(volcano_cell.y), float(volcano_cell.z))
	var spout: Projectile = _acquire_projectile(
		origin, Vector3(0.0, 1.0, 0.0), LAVA_SPOUT_SPEED, 1, LAVA_SPOUT_TTL, "lava_spout")
	enemy_projectiles.append(spout)
	events.emit("volcano_erupt", {"cell": volcano_cell})


func _spawn_enemy_shots(fire_events: Array[Dictionary]) -> void:
	## Turn director fire reports into aimed single, burst and spread shots.
	for event in fire_events:
		var origin: Vector3 = Vector3(event.get("cell", Vector3i.ZERO))
		var target: Vector3 = Vector3(movement.position)
		var base: Vector3 = target - origin
		if base.length_squared() <= 0.0001:
			base = Vector3(0.0, 0.0, -1.0)
		base = base.normalized()
		var pattern: String = str(event.get("pattern", "single"))
		var offsets: Array[Vector3] = [Vector3.ZERO]
		match pattern:
			"burst":
				offsets = [Vector3(-0.12, 0.0, 0.0), Vector3(0.12, 0.0, 0.0)]
			"spread", "sweep":
				offsets = [
					Vector3(-0.35, 0.06, 0.0), Vector3.ZERO, Vector3(0.35, -0.06, 0.0),
				]
			"dive":
				offsets = [Vector3(0.0, -0.25, 0.0)]
		for offset in offsets:
			if enemy_projectiles.size() >= MAX_ENEMY_PROJECTILES:
				return
			var direction: Vector3 = (base + offset).normalized()
			var shot: Projectile = _acquire_projectile(
				origin, direction, ENEMY_SHOT_SPEED, 1, ENEMY_SHOT_TTL, "enemy_shot")
			enemy_projectiles.append(shot)


func _update_enemy_projectiles(delta: float, report: Dictionary) -> void:
	## Advance incoming shots and apply at most one hit per damage window.
	var player_box: AABB = AABB(
		Vector3(movement.position) - Vector3(0.35, 0.35, 0.35), Vector3.ONE * 0.7)
	var expired: Array[int] = []
	for i in range(enemy_projectiles.size()):
		var shot: Projectile = enemy_projectiles[i]
		var from: Vector3 = shot.position
		shot.advance(delta)
		if shot.active and CollisionLib.swept_hit(from, shot.position, [player_box])["hit"]:
			shot.deactivate()
			if _damage_ship("enemy_shot", {"cell": movement.position}):
				report["enemy_shot_hit"] = true
		if not shot.active:
			expired.append(i)
	for i in range(expired.size() - 1, -1, -1):
		var done: Projectile = enemy_projectiles[expired[i]]
		enemy_projectiles.remove_at(expired[i])
		_release_projectile(done)


func _wall_boxes() -> Array[AABB]:
	## Convert blocked cells to AABBs for swept projectile collision.
	var boxes: Array[AABB] = []
	for cell in grid.wall_cells():
		boxes.append(AABB(Vector3(cell), Vector3.ONE))
	return boxes


func apply_upgrades(values: Dictionary) -> void:
	## Apply purchased SpacePort levels to a fresh run's ship and weapon stats.
	var fuel_level: int = clampi(int(values.get("fuel_cell", 0)), 0, UPGRADE_MAX_FUEL)
	var shield_level: int = clampi(int(values.get("shield_plating", 0)), 0, UPGRADE_MAX_SHIELD)
	var weapon_level: int = clampi(int(values.get("laser_capacitor", 0)), 0, UPGRADE_MAX_WEAPON)
	var thruster_level: int = clampi(
		int(values.get("thruster_array", 0)), 0, UPGRADE_MAX_THRUSTER)
	resources.max_fuel = 100 + fuel_level * UPGRADE_FUEL_PER_LEVEL
	resources.fuel = resources.max_fuel
	resources.max_shield = 3 + shield_level
	resources.shield = resources.max_shield
	shot_damage = 1 + weapon_level
	fuel_recovery_amount = FUEL_RECOVERY_AMOUNT + thruster_level


func apply_perk(perk: String) -> void:
	## Record a perk and apply its effect to the run state.
	if perk.is_empty():
		return
	perks.award(perk)
	match perk:
		"extra_fuel":
			resources.refuel(25)
		"shield_boost":
			resources.shield = mini(resources.shield + 1, resources.max_shield)
		"score_multiplier":
			score.award_bonus(200)
		"speed_boost":
			speed_boost += 1
			_recompute_auto_forward()
	events.emit("perk", {"perk": perk})


func end_run(victory: bool) -> bool:
	## Transition to GAME_OVER or VICTORY from PLAYING.
	var event: int = GameStateMachine.Event.WIN if victory else GameStateMachine.Event.DIE
	var changed: bool = state.transition(event)
	if changed:
		events.emit("run_end", {"victory": victory})
		# Persist high score.
		var data: Dictionary = high_score_store.load_data()
		var stored: int = int(data.get("high_score", 0))
		if score.high_score > stored:
			high_score_store.save_data({"high_score": score.high_score})
	return changed
