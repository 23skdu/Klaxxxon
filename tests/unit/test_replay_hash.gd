extends GutTest
## Unit tests for stable replay hashing.

const Hash = preload("res://scripts/core/replay_hash.gd")


func test_mix() -> void:
	assert_eq(Hash.mix(Hash.FNV_OFFSET, 65), 0xC40BF6CC)
	assert_eq(Hash.mix(17, 42), Hash.mix(17, 42))
	assert_ne(
		Hash.mix(Hash.mix(Hash.FNV_OFFSET, 17), 42),
		Hash.mix(Hash.mix(Hash.FNV_OFFSET, 42), 17))
	assert_eq(Hash.mix(-1, -2), Hash.mix(Hash.MASK32, Hash.MASK32 - 1))
	var chained: int = Hash.mix(Hash.mix(Hash.FNV_OFFSET, 1), 2)
	assert_eq(chained, Hash.mix(Hash.mix(Hash.FNV_OFFSET, 1), 2))
	assert_true(chained >= 0 and chained <= Hash.MASK32)


func test_hash_string() -> void:
	assert_eq(Hash.hash_string(""), Hash.FNV_OFFSET)
	assert_eq(Hash.hash_string("scout"), Hash.hash_string("scout"))
	assert_ne(Hash.hash_string("scout"), Hash.hash_string("gunner"))
	assert_ne(Hash.hash_string("Scout"), Hash.hash_string("scout"))
	assert_eq(Hash.hash_string("héllo"), Hash.hash_string("héllo"))
	assert_ne(Hash.hash_string("héllo"), Hash.hash_string("hello"))


func test_hash_state() -> void:
	var first: Dictionary = {
		"alpha": 7,
		"beta": 1.25,
		"gamma": "scout",
		"delta": true,
		"epsilon": Vector3i(1, -2, 3),
		"zeta": [1, "two", Vector3i(4, 5, 6)],
		"eta": {"inner": false, "list": [2.5, 3]},
	}
	var reordered: Dictionary = {}
	reordered["eta"] = first["eta"]
	reordered["zeta"] = first["zeta"]
	reordered["epsilon"] = first["epsilon"]
	reordered["delta"] = first["delta"]
	reordered["gamma"] = first["gamma"]
	reordered["beta"] = first["beta"]
	reordered["alpha"] = first["alpha"]
	assert_eq(Hash.hash_state(first), Hash.hash_state(reordered))
	assert_eq(Hash.hash_state(first), Hash.hash_state(first.duplicate(true)))
	assert_eq(Hash.hash_state({}), Hash.hash_state({}))

	var changed_int: Dictionary = first.duplicate(true)
	changed_int["alpha"] = 8
	assert_ne(Hash.hash_state(first), Hash.hash_state(changed_int))
	var changed_float: Dictionary = first.duplicate(true)
	changed_float["beta"] = 1.5
	assert_ne(Hash.hash_state(first), Hash.hash_state(changed_float))
	var changed_bool: Dictionary = first.duplicate(true)
	changed_bool["delta"] = false
	assert_ne(Hash.hash_state(first), Hash.hash_state(changed_bool))
	var changed_vector: Dictionary = first.duplicate(true)
	changed_vector["epsilon"] = Vector3i(1, -2, 4)
	assert_ne(Hash.hash_state(first), Hash.hash_state(changed_vector))
	var changed_array: Dictionary = first.duplicate(true)
	changed_array["zeta"] = [1, "two", Vector3i(4, 5, 7)]
	assert_ne(Hash.hash_state(first), Hash.hash_state(changed_array))
	var changed_dict: Dictionary = first.duplicate(true)
	changed_dict["eta"] = {"inner": false, "list": [2.5, 4]}
	assert_ne(Hash.hash_state(first), Hash.hash_state(changed_dict))
	var extra_key: Dictionary = first.duplicate(true)
	extra_key["theta"] = null
	assert_ne(Hash.hash_state(first), Hash.hash_state(extra_key))

	var numeric_keys_a: Dictionary = {1: "one", 2: "two"}
	var numeric_keys_b: Dictionary = {2: "two", 1: "one"}
	assert_eq(Hash.hash_state(numeric_keys_a), Hash.hash_state(numeric_keys_b))


func test_hash_cells() -> void:
	var cells: Array = [Vector3i(1, 2, 3), Vector3i(-4, 0, 5), Vector3i(1, 2, 4)]
	assert_eq(Hash.hash_cells(cells), Hash.hash_cells(cells.duplicate()))
	assert_eq(Hash.hash_cells([]), Hash.FNV_OFFSET)
	assert_ne(Hash.hash_cells(cells), Hash.hash_cells(cells.slice(1)))
	var reordered: Array = [cells[2], cells[0], cells[1]]
	assert_ne(Hash.hash_cells(cells), Hash.hash_cells(reordered))
	var with_other_entries: Array = [cells[0], "not a cell", cells[1], cells[2]]
	assert_eq(Hash.hash_cells(cells), Hash.hash_cells(with_other_entries))
