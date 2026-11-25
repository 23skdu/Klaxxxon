extends GutTest
## Seeded fuzz coverage for Enemy state coherence and fire timing.

const EnemyScript = preload("res://scripts/core/enemy.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 250


func test_enemy_fuzz() -> void:
	var rng: SeededRng = Rng.new(20261122)
	var failures: Array[String] = []
	for case in range(CASE_COUNT):
		var start_hp: int = rng.next_int(0, 6)
		var cell: Vector3i = Vector3i(
			rng.next_int(-6, 6), rng.next_int(-3, 3), rng.next_int(0, 2))
		var pattern_name: String = "pattern_%d" % rng.next_int(0, 3)
		var shot_count: int = rng.next_int(-2, 5)
		var speed: float = float(rng.next_int(0, 80)) / 10.0
		var enemy: Enemy = EnemyScript.new(
			"kind_%d" % rng.next_int(0, 4), cell, start_hp, pattern_name, shot_count, speed)
		if enemy.hp != start_hp or enemy.alive != (start_hp > 0):
			failures.append("case %d: bad initial hp/alive" % case)
		if enemy.pattern != pattern_name or enemy.shots != maxi(shot_count, 1):
			failures.append("case %d: bad fire pattern" % case)
		if not is_equal_approx(enemy.speed, speed):
			failures.append("case %d: bad speed" % case)

		var data: Dictionary = enemy.to_dict()
		if data.size() != 10 or data["cell"] != cell or data["hp"] != start_hp:
			failures.append("case %d: bad to_dict" % case)
		if data.has("movement") and data.has("footprint"):
			if int(data["footprint"]) < 1:
				failures.append("case %d: bad footprint" % case)
		if data["pattern"] != pattern_name or data["shots"] != maxi(shot_count, 1):
			failures.append("case %d: bad to_dict pattern" % case)

		var interval: float = float(rng.next_int(0, 250)) / 100.0
		enemy.reset_fire_timer(interval)
		if not is_equal_approx(enemy.fire_timer, maxf(interval, 0.0)):
			failures.append("case %d: bad timer reset" % case)

		var fired: int = 0
		for step in range(5):
			var delta: float = float(rng.next_int(0, 150)) / 100.0
			var previous_z: int = enemy.cell.z
			enemy.advance_movement(delta)
			var cell_before_vis: Vector3i = enemy.cell
			var vis: Vector3 = enemy.visual_position()
			if enemy.cell != cell_before_vis:
				failures.append("case %d step %d: visual_position mutated cell" % [case, step])
			if not is_equal_approx(vis.x, float(enemy.cell.x)) \
					or not is_equal_approx(vis.y, float(enemy.cell.y)) \
					or vis.z < -0.001 or vis.z > float(enemy.cell.z) + 0.001:
				failures.append("case %d step %d: bad visual_position" % [case, step])
			if enemy.cell.z > previous_z:
				failures.append("case %d step %d: enemy moved backward" % [case, step])
			if enemy.cell.z < 0:
				failures.append("case %d step %d: enemy below near plane" % [case, step])
			if enemy.advance(delta):
				fired += 1
				enemy.reset_fire_timer(interval)
			if enemy.fire_timer < 0.0:
				failures.append("case %d step %d: negative timer" % [case, step])
		if fired > 5:
			failures.append("case %d: too many fire events" % case)

		var was_alive: bool = enemy.alive
		var amount: int = rng.next_int(0, 4)
		var killed: bool = enemy.apply_damage(amount)
		if enemy.hp < 0 or enemy.alive != (enemy.hp > 0):
			failures.append("case %d: incoherent hp/alive after damage" % case)
		if killed and (not was_alive or enemy.alive):
			failures.append("case %d: invalid killing blow" % case)
		if not killed and was_alive and enemy.hp <= 0:
			failures.append("case %d: missed killing blow" % case)

		if enemy.advance(10.0) and not enemy.alive:
			failures.append("case %d: dead enemy fired" % case)
		if enemy.alive and enemy.apply_damage(enemy.hp) != true:
			failures.append("case %d: lethal damage did not kill" % case)

	assert_eq(failures, [], "Enemy fuzz failures: %s" % str(failures))
