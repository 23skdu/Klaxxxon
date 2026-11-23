class_name SeededRng
extends RefCounted
## Thin deterministic wrapper around RandomNumberGenerator.
##
## Every gameplay system that needs randomness takes one of these, so a run can
## be reproduced exactly from its seed (essential for regression tests).

var seed_value: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(value: int = 1) -> void:
	seed_value = value
	reset()


func reset() -> void:
	## Rewind to the beginning of this seed's sequence.
	_rng.seed = seed_value


func next_int(min_value: int, max_value: int) -> int:
	return _rng.randi_range(min_value, max_value)


func next_float(min_value: float, max_value: float) -> float:
	return _rng.randf_range(min_value, max_value)


func pick(items: Array) -> Variant:
	## Pick uniformly from `items`, or null for an empty array.
	if items.is_empty():
		return null
	return items[next_int(0, items.size() - 1)]


func set_seed(value: int) -> void:
	## Change the seed and restart the sequence.
	seed_value = value
	reset()
