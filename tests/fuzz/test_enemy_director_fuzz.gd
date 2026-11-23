extends GutTest
## Seeded fuzz coverage for roster counts, kills, updates and snapshot order.

const Director = preload("res://scripts/core/enemy_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 220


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
	if a["hp"] != b["hp"]:
		return a["hp"] < b["hp"]
	return float(a["fire_timer"]) < float(b["fire_timer"])


func test_enemy_director_fuzz() -> void:
	var rng: SeededRng = Rng.new(770031)
	var failures: Array[String] = []
	for case in range(CASE_COUNT):
		var director_a: EnemyDirector = Director.new()
		var director_b: EnemyDirector = Director.new()
		var descriptors: Array[Dictionary] = []
		var expected_alive: int = 0
		var count: int = rng.next_int(0, 9)
		for i in range(count):
			var hp: int = rng.next_int(0, 4)
			var descriptor: Dictionary = {
				"type": "kind_%d" % rng.next_int(0, 4),
				"lane": i,
				"altitude": rng.next_int(-3, 3),
				"speed": float(rng.next_int(0, 100)) / 10.0,
				"depth": rng.next_int(0, 6),
				"wave": case,
				"hp": hp,
				"fire_interval": float(rng.next_int(0, 200)) / 100.0,
				"pattern": "pattern_%d" % rng.next_int(0, 3),
				"shots": rng.next_int(-2, 6),
			}
			descriptors.append(descriptor)
			director_a.spawn(descriptor)
			expected_alive += 1 if hp > 0 else 0

		for i in range(descriptors.size() - 1, -1, -1):
			director_b.spawn(descriptors[i])

		if director_a.alive_count() != expected_alive:
			failures.append("case %d: bad initial alive_count" % case)
		if director_b.alive_count() != expected_alive:
			failures.append("case %d: spawn order changed alive_count" % case)

		for _kill in range(rng.next_int(0, 5)):
			if descriptors.is_empty():
				break
			var pick: Dictionary = descriptors[rng.next_int(0, descriptors.size() - 1)]
			var target: Vector3i = Vector3i(
				int(pick["lane"]), int(pick["altitude"]), int(pick["depth"]))
			var killed_a: bool = director_a.kill_at(target)
			var killed_b: bool = director_b.kill_at(target)
			if killed_a != killed_b:
				failures.append("case %d: kill_at order dependence" % case)
			if killed_a:
				expected_alive -= 1

		for step in range(4):
			var delta: float = float(rng.next_int(0, 150)) / 100.0
			var events_a: Array[Dictionary] = director_a.update(delta)
			var events_b: Array[Dictionary] = director_b.update(delta)
			if events_a.size() != events_b.size():
				failures.append("case %d step %d: event count differs" % [case, step])
			for event in events_a:
				var expected_pattern: String = str(event["enemy"].pattern)
				var expected_shots: int = int(event["enemy"].shots)
				if str(event["pattern"]) != expected_pattern or int(event["shots"]) != expected_shots:
					failures.append("case %d step %d: event pattern mismatch" % [case, step])
			if director_a.alive_count() != expected_alive:
				failures.append("case %d step %d: alive_count mismatch" % [case, step])

			var snapshot_a: Array[Dictionary] = director_a.snapshot()
			var snapshot_b: Array[Dictionary] = director_b.snapshot()
			if snapshot_a.size() != director_a.alive_count():
				failures.append("case %d step %d: snapshot size mismatch" % [case, step])
			for enemy_data in snapshot_a:
				var cell: Vector3i = enemy_data["cell"]
				if cell.z < 0:
					failures.append("case %d step %d: enemy past near plane" % [case, step])
			if snapshot_a != snapshot_b:
				failures.append("case %d step %d: snapshot order nondeterministic" % [case, step])
			for i in range(1, snapshot_a.size()):
				if not _comes_before(snapshot_a[i - 1], snapshot_a[i]):
					failures.append("case %d step %d: snapshot not sorted" % [case, step])

		director_a.clear()
		director_b.clear()
		if director_a.alive_count() != 0 or director_a.snapshot().size() != 0:
			failures.append("case %d: clear left enemies behind" % case)

	assert_eq(failures, [], "EnemyDirector fuzz failures: %s" % str(failures))
