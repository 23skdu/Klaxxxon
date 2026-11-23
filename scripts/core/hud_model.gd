class_name HudModel
extends RefCounted
## Pure headless HUD view-model.
##
## Holds the numeric state needed by a HUD and derives all display strings,
## ratios, alert flags and radar blips without any Node or UI dependency.

const RADAR_RANGE: int = 8

var score: int = 0
var high_score: int = 0
var combo: int = 0
var multiplier: int = 1
var shield: int = 0
var max_shield: int = 0
var fuel: int = 0
var max_fuel: int = 0
var wave: int = 0
var total_waves: int = 0
var enemies_remaining: int = 0


func update(data: Dictionary) -> void:
	## Replace all values from `data`, defaulting missing keys to 0 and clamping.
	score = maxi(_read_int(data, "score"), 0)
	high_score = maxi(_read_int(data, "high_score"), 0)
	combo = maxi(_read_int(data, "combo"), 0)
	multiplier = maxi(_read_int(data, "multiplier"), 1)
	max_shield = maxi(_read_int(data, "max_shield"), 0)
	shield = maxi(_read_int(data, "shield"), 0)
	max_fuel = maxi(_read_int(data, "max_fuel"), 0)
	fuel = maxi(_read_int(data, "fuel"), 0)
	wave = maxi(_read_int(data, "wave"), 0)
	total_waves = maxi(_read_int(data, "total_waves"), 0)
	enemies_remaining = maxi(_read_int(data, "enemies_remaining"), 0)
	if max_shield > 0:
		shield = mini(shield, max_shield)
	if max_fuel > 0:
		fuel = mini(fuel, max_fuel)


func score_text() -> String:
	return "SCORE %06d" % score


func combo_text() -> String:
	if combo < 2:
		return ""
	return "COMBO %d x%d" % [combo, multiplier]


func shield_ratio() -> float:
	if max_shield <= 0:
		return 0.0
	return clampf(float(shield) / float(max_shield), 0.0, 1.0)


func fuel_ratio() -> float:
	if max_fuel <= 0:
		return 0.0
	return clampf(float(fuel) / float(max_fuel), 0.0, 1.0)


func wave_text() -> String:
	return "WAVE %d/%d" % [wave, maxi(total_waves, 1)]


func status_flags() -> Array[String]:
	var flags: Array[String] = []
	if fuel_ratio() < 0.2:
		flags.append("LOW FUEL")
	if shield_ratio() < 0.25:
		flags.append("SHIELD CRITICAL")
	return flags


func radar_blips(enemies: Array[Dictionary]) -> Array[Dictionary]:
	var blips: Array[Dictionary] = []
	for enemy in enemies:
		if not enemy.has("cell"):
			continue
		var cell: Variant = enemy["cell"]
		if not (cell is Vector3i):
			continue
		var position: Vector3i = cell
		if absi(position.z) > RADAR_RANGE or absi(position.x) > RADAR_RANGE:
			continue
		blips.append({
			"cell": position,
			"lane": position.x,
			"altitude": position.y,
			"distance": absi(position.x) + absi(position.z),
		})
	blips.sort_custom(_compare_blips)
	return blips


func snapshot() -> Dictionary:
	return {
		"score": score,
		"high_score": high_score,
		"combo": combo,
		"multiplier": multiplier,
		"shield": shield,
		"max_shield": max_shield,
		"fuel": fuel,
		"max_fuel": max_fuel,
		"wave": wave,
		"total_waves": total_waves,
		"enemies_remaining": enemies_remaining,
	}


func reset() -> void:
	score = 0
	high_score = 0
	combo = 0
	multiplier = 1
	shield = 0
	max_shield = 0
	fuel = 0
	max_fuel = 0
	wave = 0
	total_waves = 0
	enemies_remaining = 0


static func _compare_blips(left: Dictionary, right: Dictionary) -> bool:
	var first: Vector3i = left["cell"]
	var second: Vector3i = right["cell"]
	var first_distance: int = int(left["distance"])
	var second_distance: int = int(right["distance"])
	if first_distance != second_distance:
		return first_distance < second_distance
	if first.z != second.z:
		return first.z < second.z
	if first.y != second.y:
		return first.y < second.y
	return first.x < second.x


static func _read_int(data: Dictionary, key: String) -> int:
	var value: Variant = data.get(key, 0)
	if value is int or value is float or value is bool:
		return int(value)
	if value is String:
		var text: String = value
		return text.to_int() if text.is_valid_int() else 0
	return 0
