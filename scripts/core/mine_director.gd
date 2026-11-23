class_name MineDirector
extends RefCounted
## Owns aerial mines dropped by the fighter.

var mines: Array[AerialMine] = []
var detonations: Array[Dictionary] = []


func drop(mine: AerialMine) -> void:
	if mine == null:
		return
	mines.append(mine)


func update(delta: float, enemy_cells: Array[Vector3i] = []) -> Array[Dictionary]:
	## Advance mines and trigger any that overlap enemy cells.
	var events: Array[Dictionary] = []
	var keep: Array[AerialMine] = []
	for mine in mines:
		mine.advance(delta)
		var triggered: bool = false
		if mine.is_armed():
			for cell in enemy_cells:
				if mine.position.distance_to(Vector3(cell)) <= mine.blast_radius:
					if mine.trigger():
						triggered = true
						break
		if triggered:
			events.append({
				"type": "mine_detonation",
				"position": mine.position,
				"radius": mine.blast_radius,
				"damage": mine.damage,
			})
			detonations.append(events.back())
		elif mine.active:
			keep.append(mine)
	mines = keep
	return events


func active_count() -> int:
	return mines.size()


func clear() -> void:
	mines.clear()
	detonations.clear()


func snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mine in mines:
		result.append({
			"position": mine.position,
			"armed": mine.is_armed(),
			"ttl": mine.remaining_ttl(),
			"active": mine.active,
		})
	return result
