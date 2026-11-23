extends GutTest
## Seeded fuzz coverage for ReplayHash stability and collision resistance.

const Hash = preload("res://scripts/core/replay_hash.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240


func test_replay_hash_fuzz() -> void:
	var rng: SeededRng = Rng.new(424200)
	var failures: Array[String] = []
	for case in range(CASE_COUNT):
		var order: Array[int] = [0, 1, 2, 3, 4, 5, 6]
		for i in range(order.size() - 1, 0, -1):
			var j: int = rng.next_int(0, i)
			var swap: int = order[i]
			order[i] = order[j]
			order[j] = swap

		var int_value: int = rng.next_int(-10000, 10000)
		var float_value: float = float(rng.next_int(-100000, 100000)) / 100.0
		var string_value: String = "k%d" % rng.next_int(0, 9999)
		var bool_value: bool = bool(rng.next_int(0, 1))
		var vector_value: Vector3i = Vector3i(
			rng.next_int(-9, 9), rng.next_int(-9, 9), rng.next_int(-9, 9))
		var array_value: Array = [rng.next_int(-5, 5), string_value, vector_value]
		var dict_value: Dictionary = {
			"inner": bool_value,
			"items": [float_value, int_value, vector_value],
		}

		var state: Dictionary = {}
		var reordered: Dictionary = {}
		for index in order:
			match index:
				0:
					state["alpha"] = int_value
				1:
					state["beta"] = float_value
				2:
					state["gamma"] = string_value
				3:
					state["delta"] = bool_value
				4:
					state["epsilon"] = vector_value
				5:
					state["zeta"] = array_value
				6:
					state["eta"] = dict_value

		for index in range(order.size() - 1, -1, -1):
			match order[index]:
				0:
					reordered["alpha"] = int_value
				1:
					reordered["beta"] = float_value
				2:
					reordered["gamma"] = string_value
				3:
					reordered["delta"] = bool_value
				4:
					reordered["epsilon"] = vector_value
				5:
					reordered["zeta"] = array_value
				6:
					reordered["eta"] = dict_value

		var baseline: int = Hash.hash_state(state)
		if baseline != Hash.hash_state(reordered):
			failures.append("case %d: insertion order changed hash" % case)
		if baseline != Hash.hash_state(state.duplicate(true)):
			failures.append("case %d: duplicate changed hash" % case)

		var changed_int: Dictionary = state.duplicate(true)
		changed_int["alpha"] = int_value + 1
		var changed_float: Dictionary = state.duplicate(true)
		changed_float["beta"] = float_value + 0.01
		var changed_string: Dictionary = state.duplicate(true)
		changed_string["gamma"] = "x" + string_value.substr(1)
		var changed_bool: Dictionary = state.duplicate(true)
		changed_bool["delta"] = not bool_value
		var changed_vector: Dictionary = state.duplicate(true)
		changed_vector["epsilon"] = vector_value + Vector3i(1, 0, 0)
		var changed_array: Dictionary = state.duplicate(true)
		changed_array["zeta"] = [rng.next_int(-5, 5) + 100, string_value, vector_value]
		var changed_dict: Dictionary = state.duplicate(true)
		changed_dict["eta"] = {"inner": bool_value, "items": [float_value, int_value + 1, vector_value]}
		for candidate in [changed_int, changed_float, changed_string, changed_bool,
				changed_vector, changed_array, changed_dict]:
			if Hash.hash_state(candidate) == baseline:
				failures.append("case %d: different state hashed equal" % case)

		var seed: int = rng.next_int(-5000, 5000)
		if Hash.mix(seed, int_value) != Hash.mix(seed, int_value):
			failures.append("case %d: mix nondeterministic" % case)
		if Hash.mix(Hash.mix(seed, 1), 2) != Hash.mix(Hash.mix(seed, 1), 2):
			failures.append("case %d: chained mix nondeterministic" % case)
		if Hash.hash_string(string_value) != Hash.hash_string(string_value):
			failures.append("case %d: hash_string nondeterministic" % case)

		var cells: Array = [vector_value, Vector3i(int_value, 0, 1), vector_value + Vector3i(0, 1, 0)]
		var cells_copy: Array = [cells[0], "ignored", cells[1], 42, cells[2]]
		if Hash.hash_cells(cells) != Hash.hash_cells(cells_copy):
			failures.append("case %d: hash_cells nondeterministic" % case)
		if Hash.hash_cells(cells) == Hash.hash_cells([cells[1], cells[0], cells[2]]):
			failures.append("case %d: hash_cells ignored cell order" % case)

	assert_eq(failures, [], "ReplayHash fuzz failures: %s" % str(failures))
