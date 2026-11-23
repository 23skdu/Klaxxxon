class_name EnemyArchetypes
extends RefCounted
## Named enemy archetypes and their tuned parameters.

const ARCHETYPES: Dictionary = {
	"scout": {"hp": 1, "fire_interval": 2.0, "speed": 4.0, "score": 100, "movement": "straight", "pattern": "single", "shots": 1},
	"gunner": {"hp": 2, "fire_interval": 1.2, "speed": 3.0, "score": 200, "movement": "straight", "pattern": "burst", "shots": 2},
	"escort": {"hp": 3, "fire_interval": 2.5, "speed": 2.5, "score": 300, "movement": "zigzag", "pattern": "spread", "shots": 3},
	"boss": {"hp": 10, "fire_interval": 0.8, "speed": 2.0, "score": 2000, "movement": "sweep", "pattern": "sweep", "shots": 3, "footprint": 2},
	"space_bird": {"hp": 1, "fire_interval": 1.5, "speed": 5.0, "score": 250, "movement": "swoop", "perk": "extra_fuel", "pattern": "dive", "shots": 1},
}

const DEFAULT_KIND: String = "scout"
const DEFAULT_PATTERN: String = "single"
const MIN_HP: int = 1
const MIN_FIRE_INTERVAL: float = 0.1
const MIN_SPEED: float = 0.1
const MIN_SHOTS: int = 1


func kinds() -> Array[String]:
	var result: Array[String] = []
	for key in ARCHETYPES.keys():
		result.append(str(key))
	result.sort()
	return result


func has_archetype(kind: String) -> bool:
	return ARCHETYPES.has(kind)


func default_kind() -> String:
	return DEFAULT_KIND


func get_archetype(kind: String) -> Dictionary:
	if not ARCHETYPES.has(kind):
		kind = DEFAULT_KIND
	return (ARCHETYPES[kind] as Dictionary).duplicate(true)


func hp_for(kind: String) -> int:
	return int(get_archetype(kind).get("hp", 1))


func fire_interval_for(kind: String) -> float:
	return float(get_archetype(kind).get("fire_interval", 2.0))


func speed_for(kind: String) -> float:
	return float(get_archetype(kind).get("speed", 4.0))


func score_for(kind: String) -> int:
	return int(get_archetype(kind).get("score", 100))


func movement_for(kind: String) -> String:
	return str(get_archetype(kind).get("movement", "straight"))


func apply_archetype(kind: String, overrides: Dictionary = {}) -> Dictionary:
	if not has_archetype(kind):
		kind = DEFAULT_KIND
	var base: Dictionary = get_archetype(kind)
	if overrides is Dictionary:
		for key in overrides.keys():
			base[key] = _clone(overrides[key])
	if int(base.get("hp", 1)) < MIN_HP:
		base["hp"] = MIN_HP
	var fi: float = float(base.get("fire_interval", 2.0))
	if fi < MIN_FIRE_INTERVAL:
		base["fire_interval"] = MIN_FIRE_INTERVAL
	var sp: float = float(base.get("speed", 4.0))
	if sp < MIN_SPEED:
		base["speed"] = MIN_SPEED
	if not base.has("movement") or str(base["movement"]).is_empty():
		base["movement"] = "straight"
	if not base.has("pattern") or str(base["pattern"]).is_empty():
		base["pattern"] = DEFAULT_PATTERN
	if int(base.get("shots", MIN_SHOTS)) < MIN_SHOTS:
		base["shots"] = MIN_SHOTS
	if int(base.get("footprint", 1)) < 1:
		base["footprint"] = 1
	if not base.has("score"):
		base["score"] = 100
	if not base.has("type"):
		base["type"] = kind
	return base


func validate_descriptor(descriptor: Variant) -> Dictionary:
	if not descriptor is Dictionary:
		return {}
	var src: Dictionary = descriptor
	var kind: String = str(src.get("type", DEFAULT_KIND))
	if not has_archetype(kind):
		kind = DEFAULT_KIND
	var base: Dictionary = get_archetype(kind)
	var result: Dictionary = base.duplicate(true)
	result["type"] = kind
	result["lane"] = int(src.get("lane", 0))
	result["altitude"] = int(src.get("altitude", 0))
	if src.has("hp"):
		result["hp"] = int(src["hp"])
	if src.has("fire_interval"):
		result["fire_interval"] = float(src["fire_interval"])
	if src.has("speed"):
		result["speed"] = float(src["speed"])
	if src.has("score"):
		result["score"] = int(src["score"])
	result = apply_archetype(kind, result)
	result["type"] = kind
	return result


func archetype_names() -> Array[String]:
	return kinds()


func _clone(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value
