class_name ScorePopupDirector
extends RefCounted
## Queues floating score popups for presentation.

const DEFAULT_TTL: float = 1.0

var popups: Array[Dictionary] = []


func spawn(amount: int, cell: Vector3i, ttl: float = DEFAULT_TTL) -> bool:
	## Add a popup unless amount is non-positive or ttl is spent.
	if amount <= 0 or ttl <= 0.0:
		return false
	popups.append({
		"amount": amount,
		"cell": cell,
		"ttl": ttl,
		"age": 0.0,
	})
	return true


func update(delta: float) -> Array[Dictionary]:
	## Age popups and return the ones that expired this tick.
	var expired: Array[Dictionary] = []
	if delta <= 0.0 or popups.is_empty():
		return expired
	var remaining: Array[Dictionary] = []
	for popup in popups:
		popup["age"] = float(popup["age"]) + delta
		if float(popup["age"]) >= float(popup["ttl"]):
			expired.append(popup.duplicate(true))
		else:
			remaining.append(popup)
	popups = remaining
	return expired


func active_count() -> int:
	return popups.size()


func clear() -> void:
	popups.clear()


func snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for popup in popups:
		result.append(popup.duplicate(true))
	return result
