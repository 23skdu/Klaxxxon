class_name BombDirector
extends RefCounted
## Owns live bombs and reports explosions.

var bombs: Array[Bomb] = []
var explosions: Array[Dictionary] = []


func drop(bomb: Bomb) -> void:
	## Add a bomb to the live roster.
	if bomb == null:
		return
	bombs.append(bomb)


func update(delta: float) -> Array[Dictionary]:
	## Advance bombs and return newly detonated explosions.
	var events: Array[Dictionary] = []
	var keep: Array[Bomb] = []
	for bomb in bombs:
		var was_active: bool = bomb.active
		bomb.advance(delta)
		if bomb.exploded:
			events.append({
				"type": "bomb_explosion",
				"position": bomb.position,
				"radius": bomb.blast_radius,
				"damage": bomb.damage,
			})
			explosions.append(events.back())
		elif bomb.active:
			keep.append(bomb)
	bombs = keep
	return events


func active_count() -> int:
	return bombs.size()


func clear() -> void:
	bombs.clear()
	explosions.clear()


func snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for bomb in bombs:
		result.append({
			"position": bomb.position,
			"fuse": bomb.remaining_fuse(),
			"active": bomb.active,
		})
	return result
