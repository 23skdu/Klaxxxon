class_name PerkDirector
extends RefCounted
## Tracks special perks earned (e.g. from space birds).

var perks: Array[String] = []
var counts: Dictionary = {}


func award(perk: String) -> void:
	if perk.is_empty():
		return
	perks.append(perk)
	counts[perk] = int(counts.get(perk, 0)) + 1


func has_perk(perk: String) -> bool:
	return perks.has(perk)


func count_of(perk: String) -> int:
	return int(counts.get(perk, 0))


func total() -> int:
	return perks.size()


func clear() -> void:
	perks.clear()
	counts.clear()


func snapshot() -> Dictionary:
	return {
		"perks": perks.duplicate(),
		"counts": counts.duplicate(true),
		"total": perks.size(),
	}
