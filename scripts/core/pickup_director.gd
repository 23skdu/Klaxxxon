class_name PickupDirector
extends RefCounted
## Owns live pickups and their remaining time-to-live.
##
## Spawned records are `{kind, cell, ttl, active}` dictionaries.  Expired
## records are removed from the roster and handed back as deep copies by
## `update()`.  Seeded fuzz coverage: tests/fuzz/test_pickup_director_fuzz.gd.

var pickups: Array[Dictionary] = []


func spawn(kind: String, cell: Vector3i, blocked_cells: Array, ttl: float = 10.0) -> bool:
	## Add a pickup unless the kind is blank, the ttl is spent or the cell is blocked.
	if kind.is_empty() or ttl <= 0.0 or blocked_cells.has(cell):
		return false
	pickups.append({
		"kind": kind,
		"cell": cell,
		"ttl": ttl,
		"active": true,
	})
	return true


func update(delta: float) -> Array[Dictionary]:
	## Age pickups on positive deltas and return deep copies of the expired ones.
	var expired: Array[Dictionary] = []
	if delta <= 0.0 or pickups.is_empty():
		return expired
	var remaining: Array[Dictionary] = []
	for pickup in pickups:
		pickup["ttl"] = float(pickup["ttl"]) - delta
		if float(pickup["ttl"]) <= 0.0:
			expired.append(pickup.duplicate(true))
		else:
			remaining.append(pickup)
	pickups = remaining
	return expired


func collect(cell: Vector3i) -> Dictionary:
	## Remove the first pickup at `cell` and describe what was collected.
	for i in range(pickups.size()):
		if pickups[i]["cell"] != cell:
			continue
		var pickup: Dictionary = pickups[i]
		pickups.remove_at(i)
		return {
			"collected": true,
			"kind": str(pickup["kind"]),
			"cell": pickup["cell"],
		}
	return {
		"collected": false,
		"kind": "",
		"cell": Vector3i.ZERO,
	}


func active_count() -> int:
	return pickups.size()


func clear() -> void:
	pickups.clear()


func snapshot() -> Array[Dictionary]:
	## Deep copy of every live pickup, ordered by cell z, y, x then kind.
	var result: Array[Dictionary] = []
	for pickup in pickups:
		result.append(pickup.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _comes_before(a, b)
	)
	return result


func _comes_before(a: Dictionary, b: Dictionary) -> bool:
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
	var a_ttl: float = float(a.get("ttl", 0.0))
	var b_ttl: float = float(b.get("ttl", 0.0))
	if a_ttl != b_ttl:
		return a_ttl < b_ttl
	return not bool(a.get("active", false)) and bool(b.get("active", false))
