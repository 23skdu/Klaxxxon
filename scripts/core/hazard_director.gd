class_name HazardDirector
extends RefCounted
## Deterministic, time-driven hazard timeline.
##
## Descriptors are `{kind, cell, period, phase}` dictionaries.  Mines are always
## active and announce themselves once on the first advancing update.  Gates
## cycle with `fmod(elapsed + phase, period)` and only emit events when their
## active state changes.  Silos fire an upward missile once each `period` cycle.
## Seeded fuzz coverage: tests/fuzz/test_hazard_director_fuzz.gd.

const DEFAULT_PERIOD: float = 2.0
const MIN_PERIOD: float = 0.001

var hazards: Array[Dictionary] = []
var elapsed: float = 0.0

var _gate_active: Array[bool] = []
var _mine_reported: Array[bool] = []
var _silo_cycle: Array[int] = []


func load_hazards(descriptors: Array) -> void:
	## Deep-copy the valid descriptors and rewind the timeline and event flags.
	hazards.clear()
	_gate_active.clear()
	_mine_reported.clear()
	_silo_cycle.clear()
	elapsed = 0.0
	for entry in descriptors:
		if not entry is Dictionary:
			continue
		var descriptor: Dictionary = entry
		var kind: String = str(descriptor.get("kind", ""))
		if kind != "mine" and kind != "gate" and kind != "silo" and kind != "volcano":
			continue
		var period: float = float(descriptor.get("period", DEFAULT_PERIOD))
		if not is_finite(period) or period < MIN_PERIOD:
			period = MIN_PERIOD
		var phase: float = float(descriptor.get("phase", 0.0))
		if not is_finite(phase):
			phase = 0.0
		var hazard: Dictionary = {
			"kind": kind,
			"cell": descriptor.get("cell", Vector3i.ZERO),
			"period": period,
			"phase": phase,
		}
		hazards.append(hazard)
		_gate_active.append(kind == "gate" and _gate_is_active(hazard, elapsed))
		_mine_reported.append(false)
		_silo_cycle.append(_silo_index(hazard, elapsed))


func update(delta: float) -> Array[Dictionary]:
	## Advance time on positive deltas and report state changes in load order.
	var events: Array[Dictionary] = []
	if delta <= 0.0:
		return events
	elapsed += delta
	for i in range(hazards.size()):
		var hazard: Dictionary = hazards[i]
		if hazard["kind"] == "mine":
			if not _mine_reported[i]:
				_mine_reported[i] = true
				events.append({
					"kind": "mine",
					"cell": hazard["cell"],
					"active": true,
				})
			continue
		if hazard["kind"] == "silo" or hazard["kind"] == "volcano":
			var cycle: int = _silo_index(hazard, elapsed)
			if cycle != _silo_cycle[i]:
				_silo_cycle[i] = cycle
				events.append({
					"kind": hazard["kind"],
					"cell": hazard["cell"],
					"active": true,
				})
			continue
		var active: bool = _gate_is_active(hazard, elapsed)
		if active != _gate_active[i]:
			_gate_active[i] = active
			events.append({
				"kind": "gate",
				"cell": hazard["cell"],
				"active": active,
			})
	return events


func active_at(cell: Vector3i) -> bool:
	## True when any hazard at `cell` is currently active.
	for i in range(hazards.size()):
		if hazards[i]["cell"] != cell:
			continue
		var kind: String = str(hazards[i]["kind"])
		if kind == "mine" or kind == "silo" or kind == "volcano" \
				or (kind == "gate" and _gate_active[i]):
			return true
	return false


func clear() -> void:
	## Forget every hazard, rewind time and reset all event flags.
	hazards.clear()
	_gate_active.clear()
	_mine_reported.clear()
	_silo_cycle.clear()
	elapsed = 0.0


func snapshot() -> Array[Dictionary]:
	## Deep copy of the records, ordered by cell z, y, x then kind.
	var result: Array[Dictionary] = []
	for hazard in hazards:
		result.append(hazard.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _comes_before(a, b)
	)
	return result


func _gate_is_active(hazard: Dictionary, at_time: float) -> bool:
	var period: float = float(hazard["period"])
	return fmod(at_time + float(hazard["phase"]), period) < period * 0.5


func _silo_index(hazard: Dictionary, at_time: float) -> int:
	var period: float = maxf(float(hazard["period"]), MIN_PERIOD)
	return int(floor((at_time + float(hazard["phase"])) / period))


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
	var a_period: float = float(a.get("period", 0.0))
	var b_period: float = float(b.get("period", 0.0))
	if a_period != b_period:
		return a_period < b_period
	var a_phase: float = float(a.get("phase", 0.0))
	var b_phase: float = float(b.get("phase", 0.0))
	if a_phase != b_phase:
		return a_phase < b_phase
	return not bool(a.get("active", false)) and bool(b.get("active", false))
