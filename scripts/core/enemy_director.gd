class_name EnemyDirector
extends RefCounted
## Owns the live enemy roster and turns elapsed time into fire events.
##
## Enemies are plain `Enemy` records; the director keeps each spawn's fire
## interval alongside the roster so a fired enemy can be re-armed.  Seeded fuzz
## coverage: tests/fuzz/test_enemy_director_fuzz.gd.

const ArchetypesLib = preload("res://scripts/core/enemy_archetypes.gd")

var enemies: Array[Enemy] = []

var _intervals: Array[float] = []


func spawn(descriptor: Dictionary) -> Enemy:
	## Create an enemy from a WaveDirector descriptor and add it to the roster.
	var kind: String = str(descriptor.get("type", "scout"))
	var arch: EnemyArchetypes = ArchetypesLib.new()
	var pattern: Dictionary = arch.apply_archetype(kind)
	var base_hp: int = int(pattern.get("hp", 1))
	var base_interval: float = float(pattern.get("fire_interval", 2.0))
	var requested_hp: int = int(descriptor.get("hp", base_hp))
	var requested_interval: float = float(
		descriptor.get("fire_interval", base_interval))
	var enemy: Enemy = Enemy.new(
		kind,
		Vector3i(
			int(descriptor.get("lane", 0)),
			int(descriptor.get("altitude", 0)),
			maxi(int(descriptor.get("depth", 0)), 0)),
		requested_hp,
		str(descriptor.get("pattern", pattern.get("pattern", "single"))),
		int(descriptor.get("shots", pattern.get("shots", 1))),
		maxf(float(descriptor.get("speed", pattern.get("speed", 0.0))), 0.0),
		str(descriptor.get("movement", pattern.get("movement", "straight"))),
		int(descriptor.get("footprint", pattern.get("footprint", 1))),
		int(descriptor.get("spawn_id", descriptor.get("id", 0))))
	var interval: float = maxf(requested_interval, 0.0)
	enemy.reset_fire_timer(interval)
	enemies.append(enemy)
	_intervals.append(interval)
	return enemy


func update(delta: float, cull_depth: int = -1) -> Array[Dictionary]:
	## Advance every live enemy, re-arm firers and discard dead records.
	## Enemies behind `cull_depth` are retired so they cannot accumulate
	## off-screen; a negative depth disables culling for offline tests.
	var events: Array[Dictionary] = []
	var keep_enemies: Array[Enemy] = []
	var keep_intervals: Array[float] = []
	for i in range(enemies.size()):
		var enemy: Enemy = enemies[i]
		if not enemy.alive:
			continue
		enemy.advance_movement(delta)
		if cull_depth >= 0 and enemy.cell.z < cull_depth:
			enemy.alive = false
			continue
		if enemy.advance(delta):
			events.append({
				"enemy": enemy,
				"cell": enemy.cell,
				"type": enemy.kind,
				"kind": enemy.kind,
				"spawn_id": enemy.spawn_id,
				"pattern": enemy.pattern,
				"shots": enemy.shots,
			})
			enemy.reset_fire_timer(_intervals[i])
		keep_enemies.append(enemy)
		keep_intervals.append(_intervals[i])
	enemies = keep_enemies
	_intervals = keep_intervals
	return events


func kill_at(cell: Vector3i) -> bool:
	## Mark the first live enemy occupying `cell` dead; removal happens on update.
	for enemy in enemies:
		if enemy.alive and _occupies(enemy, cell):
			enemy.alive = false
			return true
	return false


func damage_at(cell: Vector3i, amount: int) -> Dictionary:
	## Damage the first live enemy at `cell`; return hit/killed flags.
	var result: Dictionary = {"hit": false, "killed": false, "kind": "", "spawn_id": 0}
	for enemy in enemies:
		if not enemy.alive or not _occupies(enemy, cell):
			continue
		result["hit"] = true
		result["kind"] = enemy.kind
		result["spawn_id"] = enemy.spawn_id
		if amount > 0:
			if enemy.apply_damage(amount):
				result["killed"] = true
		return result
	return result


func alive_count() -> int:
	var count: int = 0
	for enemy in enemies:
		if enemy.alive:
			count += 1
	return count


func clear() -> void:
	enemies.clear()
	_intervals.clear()


func snapshot() -> Array[Dictionary]:
	## Plain-data copy of live enemies, ordered by cell (z, y, x) then kind.
	var result: Array[Dictionary] = []
	for enemy in enemies:
		if enemy.alive:
			result.append(enemy.to_dict())
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_cell: Vector3i = a["cell"]
		var b_cell: Vector3i = b["cell"]
		if a_cell.z != b_cell.z:
			return a_cell.z < b_cell.z
		if a_cell.y != b_cell.y:
			return a_cell.y < b_cell.y
		if a_cell.x != b_cell.x:
			return a_cell.x < b_cell.x
		var a_kind: String = a["kind"]
		var b_kind: String = b["kind"]
		if a_kind != b_kind:
			return a_kind < b_kind
		if a["hp"] != b["hp"]:
			return a["hp"] < b["hp"]
		return float(a["fire_timer"]) < float(b["fire_timer"])
	)
	return result


func _occupies(enemy: Enemy, cell: Vector3i) -> bool:
	## Large archetypes occupy a square footprint centred on their grid cell.
	var reach: int = maxi(int(enemy.footprint) - 1, 0)
	return absi(enemy.cell.x - cell.x) <= reach \
		and absi(enemy.cell.y - cell.y) <= reach \
		and absi(enemy.cell.z - cell.z) <= reach
