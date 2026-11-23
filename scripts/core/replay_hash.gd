class_name ReplayHash
extends RefCounted
## Stable, seeds-independent content hashing for replay determinism checks.
##
## All arithmetic is masked to 32 bits so results cannot depend on host word
## size or on integer overflow behaviour.  Seeded fuzz coverage:
## tests/fuzz/test_replay_hash_fuzz.gd; cross-run replay coverage:
## tests/regression/test_determinism.gd.

const FNV_OFFSET: int = 0x811C9DC5
const FNV_PRIME: int = 0x01000193
const MASK32: int = 0xFFFFFFFF
const ARRAY_MARKER: int = 0x41525259
const DICT_MARKER: int = 0x44494354


static func mix(seed: int, value: int) -> int:
	## FNV-1a style mix over the low 32 bits of both arguments.
	var left: int = seed & MASK32
	var right: int = value & MASK32
	return ((left ^ right) * FNV_PRIME) & MASK32


static func hash_string(value: String) -> int:
	## Fold the UTF-8 bytes of `value` into a 32-bit hash.
	var result: int = FNV_OFFSET
	for byte in value.to_utf8_buffer():
		result = mix(result, int(byte))
	return result


static func hash_state(state: Dictionary) -> int:
	## Hash nested plain data with keys visited in sorted string order.
	return _hash_dict(FNV_OFFSET, state)


static func hash_cells(cells: Array) -> int:
	## Fold Vector3i entries as their stable string form.
	var result: int = FNV_OFFSET
	for cell in cells:
		if cell is Vector3i:
			result = mix(result, hash_string(str(cell)))
	return result


static func _hash_dict(seed: int, state: Dictionary) -> int:
	var result: int = mix(seed, DICT_MARKER)
	var keys: Array = state.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		var a_text: String = str(a)
		var b_text: String = str(b)
		if a_text != b_text:
			return a_text < b_text
		return str(typeof(a)) < str(typeof(b))
	)
	result = mix(result, keys.size() & MASK32)
	for key in keys:
		var key_hash: int = mix(hash_string(str(key)), typeof(key))
		result = mix(result, key_hash)
		result = mix(result, _hash_value(state[key]))
	return result


static func _hash_value(value: Variant) -> int:
	match typeof(value):
		TYPE_BOOL:
			return 1 if value else 0
		TYPE_INT:
			return int(value) & MASK32
		TYPE_FLOAT:
			var bytes: PackedByteArray = PackedByteArray()
			bytes.resize(8)
			bytes.encode_float(0, float(value))
			return int(bytes.decode_u64(0)) & MASK32
		TYPE_STRING:
			return hash_string(str(value))
		TYPE_VECTOR3I:
			var vector: Vector3i = value
			var result: int = mix(FNV_OFFSET, vector.x)
			result = mix(result, vector.y)
			return mix(result, vector.z)
		TYPE_ARRAY:
			var items: Array = value
			var result: int = mix(FNV_OFFSET, ARRAY_MARKER)
			result = mix(result, items.size() & MASK32)
			for item in items:
				result = mix(result, _hash_value(item))
			return result
		TYPE_DICTIONARY:
			return _hash_dict(FNV_OFFSET, value)
		_:
			return hash_string(str(value))
