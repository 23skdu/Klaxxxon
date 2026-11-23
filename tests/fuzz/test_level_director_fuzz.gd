extends GutTest
## Seeded fuzz coverage for authored level data and handoff invariants.
## Two fixed seeds drive 450 mixed operations; every failure is reproducible.

const LevelDirectorLib = preload("res://scripts/core/level_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASES: int = 240
const HISTORY_CASES: int = 210


func _is_sorted(ids: Array[String]) -> bool:
	for i in range(1, ids.size()):
		if ids[i - 1] > ids[i]:
			return false
	return true


func _random_id(rng: SeededRng, ids: Array[String]) -> String:
	var choices: Array[String] = ["", "level_00", "level_03", "LEVEL_01", "bogus"]
	choices.append_array(ids)
	return choices[rng.next_int(0, choices.size() - 1)]


func _non_goal_probe(rng: SeededRng, goal: Vector3i) -> Vector3i:
	var dx: int = rng.next_int(-3, 3)
	var dy: int = rng.next_int(-3, 3)
	var dz: int = rng.next_int(-3, 3)
	if dx == 0:
		dx = 2
	if dy == 0 and dz == 0:
		dy = 1
	return goal + Vector3i(dx, dy, dz)


func test_level_director_seeded_operations() -> void:
	var rng: SeededRng = Rng.new(910001)
	var director: LevelDirector = LevelDirectorLib.new()
	var mirror: LevelDirector = LevelDirectorLib.new()
	var baseline: LevelDirector = LevelDirectorLib.new()
	var failures: Array[String] = []
	for case in range(CASES):
		var ids: Array[String] = director.level_ids()
		if ids.size() != 2 or not _is_sorted(ids):
			failures.append("case %d: level_ids not sorted or wrong size" % case)

		var action: int = rng.next_int(0, 3)
		match action:
			0, 1:
				var target: String = _random_id(rng, ids)
				var expected: bool = ids.has(target)
				var first_ok: bool = director.load_level(target)
				var second_ok: bool = mirror.load_level(target)
				if first_ok != expected or second_ok != expected:
					failures.append("case %d: bad load_level result for %s" % [case, target])
			2:
				var before: Dictionary = director.snapshot()
				var advanced: bool = director.advance()
				if advanced != mirror.advance():
					failures.append("case %d: advance mirrored result mismatch" % case)
				var after: Dictionary = director.snapshot()
				if advanced:
					if int(after["index"]) != int(before["index"]) + 1:
						failures.append("case %d: advance skipped an index" % case)
				elif after != before:
					failures.append("case %d: advance moved past the last level" % case)
			3:
				director.reset()
				mirror.reset()

		var snapshot_a: Dictionary = director.snapshot()
		var snapshot_b: Dictionary = mirror.snapshot()
		if snapshot_a != snapshot_b:
			failures.append("case %d: snapshot depends on operation history" % case)
		var current_id: String = str(snapshot_a["id"])
		if not ids.has(current_id):
			failures.append("case %d: snapshot id is not an authored level" % case)
		baseline.load_level(current_id)
		if baseline.snapshot() != snapshot_a:
			failures.append("case %d: snapshot is not deterministic" % case)
		if int(snapshot_a["index"]) < 0 or int(snapshot_a["index"]) >= ids.size():
			failures.append("case %d: level_index out of range" % case)

		var goal: Vector3i = snapshot_a["goal"]
		if not director.is_goal(goal):
			failures.append("case %d: goal cell rejected" % case)
		var probe: Vector3i = _non_goal_probe(rng, goal)
		if director.is_goal(probe):
			failures.append("case %d: non-goal cell accepted" % case)
	assert_eq(failures, [], "LevelDirector fuzz failures: %s" % str(failures))
	assert_no_new_orphans()


func test_level_director_snapshot_is_history_independent() -> void:
	var rng: SeededRng = Rng.new(910002)
	var director: LevelDirector = LevelDirectorLib.new()
	var reference: LevelDirector = LevelDirectorLib.new()
	var failures: Array[String] = []
	for case in range(HISTORY_CASES):
		var ids: Array[String] = director.level_ids()
		var target: String = ids[rng.next_int(0, ids.size() - 1)]
		if rng.next_int(0, 4) == 0:
			target = "level_%02d" % rng.next_int(3, 9)
		var expected: bool = ids.has(target)
		if director.load_level(target) != expected or reference.load_level(target) != expected:
			failures.append("case %d: load_level result mismatch" % case)

		var snapshot: Dictionary = director.snapshot()
		if snapshot != reference.snapshot():
			failures.append("case %d: mirrored snapshots diverged" % case)
		var authored_id: String = str(snapshot["id"])
		var spawn: Array = director.current["spawn"]
		var original_x: int = int(spawn[0])
		spawn[0] = original_x + 7
		if director.snapshot() == snapshot:
			failures.append("case %d: current is not a deep copy" % case)
		director.load_level(authored_id)
		if director.snapshot() != snapshot:
			failures.append("case %d: reload did not restore authored data" % case)
		if LevelDirectorLib.LEVELS[authored_id]["spawn"][0] != original_x:
			failures.append("case %d: mutate leaked into LEVELS" % case)

		var goal: Vector3i = snapshot["goal"]
		if not director.is_goal(goal):
			failures.append("case %d: loaded goal not recognised" % case)
		if director.is_goal(_non_goal_probe(rng, goal)):
			failures.append("case %d: altered goal probe accepted" % case)
		if str(snapshot["id"]) == ids[ids.size() - 1] and director.advance():
			failures.append("case %d: advanced past the final level" % case)
	assert_eq(failures, [], "LevelDirector history fuzz failures: %s" % str(failures))
	assert_no_new_orphans()
