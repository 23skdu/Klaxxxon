extends GutTest
## Seeded fuzz coverage for pickup spawning, expiry and collection invariants.
## 240 cases per test from fixed seeds; no nodes are created.

const Lib = preload("res://scripts/core/pickup_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240
const STEP_COUNT: int = 8
const KINDS: Array[String] = ["coin", "gem", "key"]
const TTLS: Array[float] = [0.25, 0.5, 1.0, 2.0]
const DELTAS: Array[float] = [0.0, -0.25, 0.25, 0.5, 1.0]


func _cell(rng: SeededRng) -> Vector3i:
	return Vector3i(rng.next_int(0, 3), rng.next_int(0, 1), rng.next_int(0, 2))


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
	return float(a["ttl"]) < float(b["ttl"])


func _sorted(copy_from: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in copy_from:
		result.append(item.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _comes_before(a, b)
	)
	return result


func test_pickup_director_fuzz() -> void:
	var rng: SeededRng = Rng.new(820017)
	var failures: Array[String] = []
	for case in range(CASE_COUNT):
		var director: PickupDirector = Lib.new()
		var blocked: Array[Vector3i] = []
		var blocked_lookup: Dictionary = {}
		for _i in range(rng.next_int(0, 5)):
			var cell: Vector3i = _cell(rng)
			if not blocked_lookup.has(cell):
				blocked.append(cell)
				blocked_lookup[cell] = true

		var expected: Array[Dictionary] = []
		for step in range(STEP_COUNT):
			var roll: int = rng.next_int(0, 3)
			if roll == 0:
				var kind: String = KINDS[rng.next_int(0, KINDS.size() - 1)]
				if rng.next_int(0, 9) == 0:
					kind = ""
				var cell: Vector3i = _cell(rng)
				var ttl: float = TTLS[rng.next_int(0, TTLS.size() - 1)]
				if rng.next_int(0, 9) == 0:
					ttl = 0.0
				var should_spawn: bool = not kind.is_empty() and ttl > 0.0 and not blocked.has(cell)
				var accepted: bool = director.spawn(kind, cell, blocked, ttl)
				if accepted != should_spawn:
					failures.append("case %d step %d: spawn acceptance differs" % [case, step])
				if accepted:
					expected.append({
						"kind": kind,
						"cell": cell,
						"ttl": ttl,
						"active": true,
					})
			elif roll == 1:
				var delta: float = DELTAS[rng.next_int(0, DELTAS.size() - 1)]
				var expired_expected: Array[Dictionary] = []
				var remaining: Array[Dictionary] = []
				if delta > 0.0:
					for record in expected:
						record["ttl"] = float(record["ttl"]) - delta
						if float(record["ttl"]) <= 0.0:
							expired_expected.append(record.duplicate(true))
						else:
							remaining.append(record)
					expected = remaining
				var expired: Array[Dictionary] = director.update(delta)
				if expired != expired_expected:
					failures.append("case %d step %d: expired copies differ" % [case, step])
			elif roll == 2:
				var cell: Vector3i = _cell(rng)
				var index: int = -1
				for i in range(expected.size()):
					if expected[i]["cell"] == cell:
						index = i
						break
				var wanted: Dictionary = {
					"collected": index >= 0,
					"kind": expected[index]["kind"] if index >= 0 else "",
					"cell": expected[index]["cell"] if index >= 0 else Vector3i.ZERO,
				}
				var before: int = expected.size()
				var result: Dictionary = director.collect(cell)
				if index >= 0:
					expected.remove_at(index)
				if result != wanted:
					failures.append("case %d step %d: collect result differs" % [case, step])
				if expected.size() != before - (1 if index >= 0 else 0):
					failures.append("case %d step %d: collect removed wrong count" % [case, step])

			if director.pickups != expected:
				failures.append("case %d step %d: roster differs from model" % [case, step])
			if director.active_count() != expected.size():
				failures.append("case %d step %d: active_count differs" % [case, step])

			var snapshot: Array[Dictionary] = director.snapshot()
			if snapshot.size() != expected.size() or snapshot != _sorted(expected):
				failures.append("case %d step %d: snapshot differs from model" % [case, step])
			if snapshot != director.snapshot():
				failures.append("case %d step %d: snapshot is unstable" % [case, step])
			for i in range(1, snapshot.size()):
				if not _comes_before(snapshot[i - 1], snapshot[i]):
					failures.append("case %d step %d: snapshot not sorted" % [case, step])
			for record in snapshot:
				if blocked_lookup.has(record["cell"]):
					failures.append("case %d step %d: pickup on blocked cell" % [case, step])
			if not snapshot.is_empty():
				snapshot[0]["kind"] = "mutated"
				snapshot[0]["ttl"] = -999.0
				if director.snapshot() != _sorted(expected):
					failures.append("case %d step %d: snapshot leaked mutable state" % [case, step])

		director.clear()
		if director.active_count() != 0 or not director.snapshot().is_empty():
			failures.append("case %d: clear left pickups behind" % case)
		if director.collect(_cell(rng))["collected"]:
			failures.append("case %d: collect succeeded after clear" % case)
		if not director.update(10.0).is_empty():
			failures.append("case %d: update emitted events after clear" % case)

	assert_eq(failures, [], "PickupDirector fuzz failures: %s" % str(failures))


func test_pickup_director_fuzz_repeatability() -> void:
	var rng: SeededRng = Rng.new(820018)
	var failures: Array[String] = []
	for case in range(CASE_COUNT):
		var first: PickupDirector = Lib.new()
		var second: PickupDirector = Lib.new()
		var blocked: Array[Vector3i] = []
		var operations: Array[Dictionary] = []
		for _step in range(STEP_COUNT):
			var operation: Dictionary = {
				"roll": rng.next_int(0, 2),
				"kind": KINDS[rng.next_int(0, KINDS.size() - 1)],
				"cell": _cell(rng),
				"ttl": TTLS[rng.next_int(0, TTLS.size() - 1)],
				"delta": DELTAS[rng.next_int(0, DELTAS.size() - 1)],
			}
			operations.append(operation)

		for operation in operations:
			var roll: int = operation["roll"]
			if roll == 0:
				if first.spawn(operation["kind"], operation["cell"], blocked, operation["ttl"]) \
					!= second.spawn(operation["kind"], operation["cell"], blocked, operation["ttl"]):
					failures.append("case %d: spawn nondeterministic" % case)
			elif roll == 1:
				if first.update(operation["delta"]) != second.update(operation["delta"]):
					failures.append("case %d: update nondeterministic" % case)
			elif first.collect(operation["cell"]) != second.collect(operation["cell"]):
				failures.append("case %d: collect nondeterministic" % case)
			if first.snapshot() != second.snapshot():
				failures.append("case %d: snapshot nondeterministic" % case)

	assert_eq(failures, [], "PickupDirector repeatability fuzz failures: %s" % str(failures))
