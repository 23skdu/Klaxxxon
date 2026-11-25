extends GutTest
## Seeded fuzz coverage for hazard timers, events and snapshot invariants.
## 240 cases per test from fixed seeds; no nodes are created.

const Lib = preload("res://scripts/core/hazard_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240
const STEP_COUNT: int = 5
const KINDS: Array[String] = ["mine", "gate", "wall"]
const DELTAS: Array[float] = [0.0, -0.25, 0.125, 0.25, 0.5, 1.0]


func _gate_active(period: float, phase: float, time: float) -> bool:
	return fmod(time + phase, period) < period * 0.5


func _comes_before_hazard(a: Dictionary, b: Dictionary) -> bool:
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
	if float(a["period"]) != float(b["period"]):
		return float(a["period"]) < float(b["period"])
	return float(a["phase"]) < float(b["phase"])


func _sorted(copy_from: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in copy_from:
		result.append(item.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _comes_before_hazard(a, b)
	)
	return result


func _descriptors(rng: SeededRng, case: int) -> Array[Dictionary]:
	var descriptors: Array[Dictionary] = []
	for i in range(rng.next_int(0, 10)):
		var kind: String = KINDS[rng.next_int(0, KINDS.size() - 1)]
		var period: float = float(rng.next_int(1, 20)) / 10.0
		if rng.next_int(0, 9) == 0:
			period = 0.0
		descriptors.append({
			"kind": kind,
			"cell": Vector3i(i % 4, (i >> 2) % 3, case),
			"period": period,
			"phase": float(rng.next_int(0, 20)) / 10.0,
		})
	for i in range(descriptors.size() - 1, 0, -1):
		var j: int = rng.next_int(0, i)
		var swap: Dictionary = descriptors[i]
		descriptors[i] = descriptors[j]
		descriptors[j] = swap
	return descriptors


func _normalized(descriptors: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for descriptor in descriptors:
		var kind: String = descriptor["kind"]
		if kind != "mine" and kind != "gate":
			continue
		result.append({
			"kind": kind,
			"cell": descriptor["cell"],
			"period": maxf(float(descriptor["period"]), Lib.MIN_PERIOD),
			"phase": float(descriptor["phase"]),
		})
	return result


func test_hazard_director_fuzz() -> void:
	var rng: SeededRng = Rng.new(910013)
	var failures: Array[String] = []
	for case in range(CASE_COUNT):
		var descriptors: Array[Dictionary] = _descriptors(rng, case)
		var expected: Array[Dictionary] = _normalized(descriptors)
		var expected_snapshot: Array[Dictionary] = _sorted(expected)
		var director: HazardDirector = Lib.new()
		var twin: HazardDirector = Lib.new()
		director.load_hazards(descriptors)
		twin.load_hazards(descriptors)

		if director.hazards != expected:
			failures.append("case %d: normalized hazard records differ" % case)
		if director.snapshot() != expected_snapshot:
			failures.append("case %d: initial snapshot differs" % case)
		if not is_equal_approx(director.elapsed, 0.0):
			failures.append("case %d: load did not rewind time" % case)

		# The gate states are seeded from active_at and then only ever advanced
		# by the events returned from update().
		var gate_state: Dictionary = {}
		var mine_pending: Dictionary = {}
		for hazard in expected:
			if hazard["kind"] == "gate":
				gate_state[hazard["cell"]] = director.active_at(hazard["cell"])
			else:
				mine_pending[hazard["cell"]] = true
				if not director.active_at(hazard["cell"]):
					failures.append("case %d: mine not active after load" % case)

		var deltas: Array[float] = []
		for _step in range(STEP_COUNT):
			deltas.append(DELTAS[rng.next_int(0, DELTAS.size() - 1)])

		var expected_elapsed: float = 0.0
		for step in range(STEP_COUNT):
			var delta: float = deltas[step]
			var expected_events: Array[Dictionary] = []
			if delta > 0.0:
				expected_elapsed += delta
				for hazard in expected:
					var cell: Vector3i = hazard["cell"]
					if hazard["kind"] == "mine":
						if bool(mine_pending[cell]):
							mine_pending[cell] = false
							expected_events.append({
								"kind": "mine",
								"cell": cell,
								"active": true,
							})
						continue
					var formula_active: bool = _gate_active(
						float(hazard["period"]), float(hazard["phase"]), expected_elapsed)
					if formula_active != bool(gate_state[cell]):
						gate_state[cell] = formula_active
						expected_events.append({
							"kind": "gate",
							"cell": cell,
							"active": formula_active,
						})

			var events: Array[Dictionary] = director.update(delta)
			var twin_events: Array[Dictionary] = twin.update(delta)
			if events != expected_events:
				failures.append("case %d step %d: event stream differs" % [case, step])
			if events != twin_events:
				failures.append("case %d step %d: event stream nondeterministic" % [case, step])
			if not is_equal_approx(director.elapsed, expected_elapsed):
				failures.append("case %d step %d: elapsed differs" % [case, step])

			for hazard in expected:
				var cell: Vector3i = hazard["cell"]
				var expected_active: bool = hazard["kind"] == "mine" or bool(gate_state[cell])
				if director.active_at(cell) != expected_active:
					failures.append("case %d step %d: active_at disagrees with events" % [case, step])

			var snapshot: Array[Dictionary] = director.snapshot()
			if snapshot != expected_snapshot or snapshot != twin.snapshot():
				failures.append("case %d step %d: snapshot changed unexpectedly" % [case, step])
			if snapshot.size() != director.hazards.size():
				failures.append("case %d step %d: snapshot size differs" % [case, step])
			for i in range(1, snapshot.size()):
				if not _comes_before_hazard(snapshot[i - 1], snapshot[i]):
					failures.append("case %d step %d: snapshot not sorted" % [case, step])
			if not snapshot.is_empty():
				snapshot[0]["cell"] = Vector3i(99, 99, 99)
				snapshot[0]["period"] = 99.0
				if director.snapshot() != expected_snapshot:
					failures.append("case %d step %d: snapshot leaked mutable state" % [case, step])

		director.clear()
		twin.clear()
		if not director.hazards.is_empty() or not twin.hazards.is_empty():
			failures.append("case %d: clear left hazards behind" % case)
		if not is_equal_approx(director.elapsed, 0.0) or not is_equal_approx(twin.elapsed, 0.0):
			failures.append("case %d: clear did not rewind time" % case)
		if not director.snapshot().is_empty() or not twin.snapshot().is_empty():
			failures.append("case %d: clear left snapshots behind" % case)
		for hazard in expected:
			if director.active_at(hazard["cell"]) or twin.active_at(hazard["cell"]):
				failures.append("case %d: active_at true after clear" % case)
		if not director.update(1.0).is_empty():
			failures.append("case %d: update emitted events after clear" % case)

	assert_eq(failures, [], "HazardDirector fuzz failures: %s" % str(failures))


func test_hazard_director_fuzz_reload() -> void:
	var rng: SeededRng = Rng.new(910014)
	var failures: Array[String] = []
	for case in range(CASE_COUNT):
		var descriptors: Array[Dictionary] = _descriptors(rng, case)
		var direct: HazardDirector = Lib.new()
		var reloaded: HazardDirector = Lib.new()
		direct.load_hazards(descriptors)
		reloaded.load_hazards([])
		reloaded.load_hazards(descriptors)
		if direct.snapshot() != reloaded.snapshot():
			failures.append("case %d: reload changed snapshot" % case)

		var events_direct: Array[Dictionary] = []
		var events_reloaded: Array[Dictionary] = []
		for _step in range(STEP_COUNT):
			var delta: float = DELTAS[rng.next_int(0, DELTAS.size() - 1)]
			events_direct.append_array(direct.update(delta))
			events_reloaded.append_array(reloaded.update(delta))
			if direct.snapshot() != reloaded.snapshot():
				failures.append("case %d: reload changed state after update" % case)
		if events_direct != events_reloaded:
			failures.append("case %d: reload changed event stream" % case)
		if not is_equal_approx(direct.elapsed, reloaded.elapsed):
			failures.append("case %d: reload changed elapsed" % case)

	assert_eq(failures, [], "HazardDirector reload fuzz failures: %s" % str(failures))
