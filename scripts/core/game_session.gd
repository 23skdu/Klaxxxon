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
const UPGRADE_FUEL_PER_LEVEL: int = 20
const UPGRADE_MAX_FUEL: int = 3
const UPGRADE_MAX_SHIELD: int = 2
const UPGRADE_MAX_WEAPON: int = 2
const UPGRADE_MAX_THRUSTER: int = 2

const Intent = preload("res://scripts/core/input_intent.gd")
const ReplayHash = preload("res://scripts/core/replay_hash.gd")
const Collision = preload("res://scripts/core/collision.gd")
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

var grid: LevelGrid
var movement: GridMovement
var resources: ShipResources
var score: ScoreKeeper
var state: GameStateMachine
var waves: WaveDirector
var enemies: EnemyDirector
var events: GameplayEvents
var projectiles: Array[Projectile] = []
var bombs: BombDirector = BombDirectorLib.new()
var mines: MineDirector = MineDirectorLib.new()
var space: SpaceZone = SpaceZoneLib.new()
var perks: PerkDirector = PerkDirectorLib.new()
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
			var damage_landed: bool = resources.apply_damage(1)
			if damage_landed:
				score.break_combo()
			events.emit("blocked", {"cell": after})
			events.emit("ship_hit", {"cause": "wall", "damaged": damage_landed})
			if damage_landed and resources.is_destroyed() and state.is_playing():
				end_run(false)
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
			var target_kind: String = ""
			for enemy in enemies.enemies:
				if enemy.alive and enemy.cell == shot_cell:
					target_kind = enemy.kind
					break
			var dmg: Dictionary = enemies.damage_at(shot_cell, shot.damage)
			if dmg["hit"]:
				shot.deactivate()
				events.emit("hit", {"cell": shot_cell, "killed": dmg["killed"]})
				if dmg["killed"]:
					var arch: EnemyArchetypes = EnemyArchetypesLib.new()
					var points: int = arch.score_for(target_kind) if arch.has_archetype(target_kind) else 100
					score.register_kill(points)
					score_popups.spawn(points, shot_cell)
					if target_kind == "space_bird":
						var perk: String = str(arch.get_archetype(target_kind).get("perk", "extra_fuel"))
						apply_perk(perk)
					events.emit("kill", {"cell": shot_cell, "score": score.score})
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
				var ekind: String = enemy.kind
				if enemy.apply_damage(bdmg):
					var arch: EnemyArchetypes = EnemyArchetypesLib.new()
					var pts: int = arch.score_for(ekind) if arch.has_archetype(ekind) else 100
					score.register_kill(pts)
					score_popups.spawn(pts, enemy.cell)
					if ekind == "space_bird":
						var perk: String = str(arch.get_archetype(ekind).get("perk", "extra_fuel"))
						apply_perk(perk)
					events.emit("kill", {"cell": enemy.cell, "score": score.score})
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
				var ekind2: String = enemy.kind
				if enemy.apply_damage(mdmg):
					var arch2: EnemyArchetypes = EnemyArchetypesLib.new()
					var pts2: int = arch2.score_for(ekind2) if arch2.has_archetype(ekind2) else 100
					score.register_kill(pts2)
					score_popups.spawn(pts2, enemy.cell)
					if ekind2 == "space_bird":
						var perk2: String = str(arch2.get_archetype(ekind2).get("perk", "extra_fuel"))
						apply_perk(perk2)
					events.emit("kill", {"cell": enemy.cell, "score": score.score})
	# Space zone.
	if space.active or not space.completed:
		var space_events: Array[Dictionary] = space.update(delta)
		for space_event in space_events:
			events.emit(str(space_event.get("type", "space_event")), space_event)
			if str(space_event.get("type", "")) == "space_bird_spawn":
				var bird: Dictionary = space_event["bird"]
				var enemy: Enemy = enemies.spawn(bird)
				events.emit("spawn", {"type": enemy.kind, "cell": enemy.cell, "wave": 0})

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


func fire() -> Projectile:
	## Spawn a forward shot, or null when firing is unavailable.
	if not state.is_playing() or projectiles.size() >= MAX_PROJECTILES:
		return null
	var origin: Vector3 = Vector3(movement.position) + Vector3(0, 0, 1)
	var shot: Projectile = Projectile.new(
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
	## Begin the between-levels space area.
	space.start(length, speed, interval)
	events.emit("space_zone_start", {"length": length})


func at_goal() -> bool:
	## True when the player stands on the loaded level's goal cell.
	if level_director == null or level_director.current.is_empty():
		return false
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
	_apply_current_level("level_advance")
	return true


func _apply_current_level(event_type: String) -> void:
	## Apply a loaded LevelDirector level to the live simulation state.
	var ld: LevelDirector = level_director
	if ld == null or ld.current.is_empty():
		return
	grid = LevelGrid.from_ascii(ld.current["layers"])
	var spawn: Variant = ld.current.get("spawn", [1, 1, 0])
	movement.reset(Vector3i(int(spawn[0]), int(spawn[1]), int(spawn[2])))
	enemies.clear()
	projectiles.clear()
	bombs.clear()
	mines.clear()
	score_popups.clear()
	space.reset()
	events.emit(event_type, {"index": ld.level_index})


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
	# Find the enemy to determine archetype score and perks before removal.
	var killed_kind: String = ""
	for enemy in enemies.enemies:
		if enemy.alive and enemy.cell == cell:
			killed_kind = enemy.kind
			break
	if not enemies.kill_at(cell):
		return false
	var arch: EnemyArchetypes = EnemyArchetypesLib.new()
	var points: int = arch.score_for(killed_kind) if arch.has_archetype(killed_kind) else 100
	score.register_kill(points)
	score_popups.spawn(points, cell)
	if killed_kind == "space_bird":
		var perk: String = str(arch.get_archetype(killed_kind).get("perk", "extra_fuel"))
		apply_perk(perk)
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
	var fire_events: Array[Dictionary] = enemies.update(delta, movement.position.z)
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
		"shot_damage": shot_damage,
		"fuel_recovery_amount": fuel_recovery_amount,
		"score": score.score,
		"combo": score.combo,
		"multiplier": score.multiplier,
		"combo_timer": score.combo_timer,
		"state": state.state,
		"projectiles": projectiles.size(),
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
	return ReplayHash.hash_state(snapshot())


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
