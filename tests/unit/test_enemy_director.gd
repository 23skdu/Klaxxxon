extends GutTest
## Unit tests for the enemy roster and fire-event director.

const Director = preload("res://scripts/core/enemy_director.gd")


func test_spawn() -> void:
	var director: EnemyDirector = Director.new()
	var enemy: Enemy = director.spawn({
		"type": "gunner",
		"lane": 3,
		"altitude": 2,
		"speed": 5.0,
		"wave": 1,
		"hp": 2,
		"fire_interval": 1.5,
	})
	assert_eq(director.enemies.size(), 1)
	assert_eq(director.enemies[0], enemy)
	assert_eq(enemy.kind, "gunner")
	assert_eq(enemy.cell, Vector3i(3, 2, 0))
	assert_eq(enemy.hp, 2)
	assert_true(enemy.alive)
	assert_almost_eq(enemy.fire_timer, 1.5, 0.0001)
	assert_eq(enemy.pattern, "burst")
	assert_eq(enemy.shots, 2)

	var defaults: Enemy = director.spawn({})
	assert_eq(defaults.kind, "scout")
	assert_eq(defaults.cell, Vector3i.ZERO)
	assert_eq(defaults.hp, 1)
	assert_almost_eq(defaults.fire_timer, 2.0, 0.0001)
	assert_eq(defaults.pattern, "single")
	assert_eq(defaults.shots, 1)

	var custom: Enemy = director.spawn({
		"type": "escort", "pattern": "fan", "shots": 7,
	})
	assert_eq(custom.pattern, "fan")
	assert_eq(custom.shots, 7)
	assert_eq(custom.movement, "zigzag")
	var boss: Enemy = director.spawn({"type": "boss"})
	assert_eq(boss.movement, "sweep")
	assert_eq(boss.footprint, 2)
	assert_eq(boss.hp, 10)
	var bird: Enemy = director.spawn({
		"type": "space_bird", "spawn_id": 9, "lane": 4, "altitude": 1, "depth": 8,
	})
	assert_eq(bird.spawn_id, 9)
	assert_eq(bird.movement, "swoop")
	assert_eq(bird.pattern, "dive")
	assert_almost_eq(bird.speed, 5.0, 0.0001)

	var negative: Enemy = director.spawn({"hp": -2, "fire_interval": -1.0})
	assert_eq(negative.hp, -2)
	assert_false(negative.alive)
	assert_almost_eq(negative.fire_timer, 0.0, 0.0001)
	assert_eq(director.alive_count(), 5)


func test_spawn_advances_from_depth() -> void:
	var director: EnemyDirector = Director.new()
	var enemy: Enemy = director.spawn({
		"type": "scout", "lane": 2, "altitude": 1,
		"depth": 5, "speed": 4.0, "fire_interval": 10.0,
	})
	assert_eq(enemy.cell, Vector3i(2, 1, 5))
	assert_almost_eq(enemy.speed, 4.0, 0.0001)
	director.update(0.5)
	assert_eq(enemy.cell.z, 3)
	assert_eq(director.snapshot()[0]["cell"], Vector3i(2, 1, 3))
	director.update(2.0)
	assert_eq(enemy.cell.z, 0)


func test_update() -> void:
	var director: EnemyDirector = Director.new()
	var first: Enemy = director.spawn({"type": "scout", "lane": 1, "altitude": 2, "fire_interval": 1.0})
	var second: Enemy = director.spawn({"type": "gunner", "lane": 4, "altitude": 1, "fire_interval": 2.0})

	assert_eq(director.update(0.0).size(), 0)
	assert_eq(director.update(-1.0).size(), 0)

	assert_eq(director.update(0.5).size(), 0)
	var events: Array[Dictionary] = director.update(0.5)
	assert_eq(events.size(), 1)
	assert_eq(events[0]["cell"], Vector3i(1, 2, 0))
	assert_eq(events[0]["type"], "scout")
	assert_eq(events[0]["pattern"], "single")
	assert_eq(events[0]["shots"], 1)
	assert_eq(events[0]["enemy"], first)
	assert_almost_eq(first.fire_timer, 1.0, 0.0001)
	assert_almost_eq(second.fire_timer, 1.0, 0.0001)

	var later: Array[Dictionary] = director.update(5.0)
	assert_eq(later.size(), 2)
	assert_eq(later[0]["enemy"], first)
	assert_eq(later[1]["enemy"], second)
	assert_almost_eq(first.fire_timer, 1.0, 0.0001)
	assert_almost_eq(second.fire_timer, 2.0, 0.0001)

	first.alive = false
	var after_death: Array[Dictionary] = director.update(0.0)
	assert_eq(after_death.size(), 0)
	assert_eq(director.enemies.size(), 1)
	assert_eq(director.enemies[0], second)


func test_update_culls_enemies_behind_player() -> void:
	var director: EnemyDirector = Director.new()
	var ahead: Enemy = director.spawn({
		"type": "scout", "lane": 2, "altitude": 1,
		"depth": 5, "speed": 0.0, "fire_interval": 10.0,
	})
	var behind: Enemy = director.spawn({
		"type": "scout", "lane": 3, "altitude": 1,
		"depth": 1, "speed": 0.0, "fire_interval": 10.0,
	})
	assert_eq(director.update(0.1, 2).size(), 0)
	assert_true(ahead.alive)
	assert_false(behind.alive)
	assert_eq(director.alive_count(), 1)
	director.update(0.0)
	assert_eq(director.enemies.size(), 1)
	assert_eq(director.enemies[0], ahead)


func test_kill_at() -> void:
	var director: EnemyDirector = Director.new()
	var first: Enemy = director.spawn({"type": "a", "lane": 1, "altitude": 2})
	var second: Enemy = director.spawn({"type": "b", "lane": 1, "altitude": 2})
	assert_false(director.kill_at(Vector3i(9, 9, 9)))
	assert_true(director.kill_at(Vector3i(1, 2, 0)))
	assert_false(first.alive)
	assert_true(second.alive)
	assert_true(director.kill_at(Vector3i(1, 2, 0)))
	assert_false(second.alive)
	assert_false(director.kill_at(Vector3i(1, 2, 0)))
	assert_eq(director.alive_count(), 0)
	assert_eq(director.enemies.size(), 2)
	director.update(0.0)
	assert_eq(director.enemies.size(), 0)


func test_damage_at() -> void:
	var director: EnemyDirector = Director.new()
	director.spawn({
		"type": "scout", "lane": 1, "altitude": 2, "hp": 2, "spawn_id": 12,
	})
	var miss: Dictionary = director.damage_at(Vector3i(9, 9, 9), 1)
	assert_false(miss["hit"])
	assert_false(miss["killed"])
	assert_eq(miss["kind"], "")
	assert_eq(miss["spawn_id"], 0)
	var hit: Dictionary = director.damage_at(Vector3i(1, 2, 0), 1)
	assert_true(hit["hit"])
	assert_false(hit["killed"])
	assert_eq(hit["kind"], "scout")
	assert_eq(hit["spawn_id"], 12)
	var kill: Dictionary = director.damage_at(Vector3i(1, 2, 0), 1)
	assert_true(kill["hit"])
	assert_true(kill["killed"])
	var boss: Enemy = director.spawn({"type": "boss", "lane": 8, "altitude": 2})
	var adjacent: Dictionary = director.damage_at(
		Vector3i(boss.cell.x + 1, boss.cell.y, boss.cell.z), 1)
	assert_true(adjacent["hit"])
	assert_false(adjacent["killed"])
	assert_eq(adjacent["kind"], "boss")
	assert_true(director.kill_at(Vector3i(boss.cell.x, boss.cell.y + 1, boss.cell.z)))
	assert_false(boss.alive)


func test_alive_count() -> void:
	var director: EnemyDirector = Director.new()
	assert_eq(director.alive_count(), 0)
	director.spawn({"lane": 0, "altitude": 0})
	director.spawn({"lane": 1, "altitude": 1})
	director.spawn({"lane": 2, "altitude": 2})
	assert_eq(director.alive_count(), 3)
	assert_true(director.kill_at(Vector3i(1, 1, 0)))
	assert_eq(director.alive_count(), 2)
	director.update(0.0)
	assert_eq(director.alive_count(), 2)
	director.clear()
	assert_eq(director.alive_count(), 0)


func test_clear() -> void:
	var director: EnemyDirector = Director.new()
	director.spawn({"lane": 1, "altitude": 1, "fire_interval": 0.1})
	director.update(0.05)
	assert_eq(director.enemies.size(), 1)
	director.clear()
	assert_eq(director.enemies.size(), 0)
	assert_eq(director.alive_count(), 0)
	assert_eq(director.snapshot().size(), 0)
	assert_eq(director.update(1.0).size(), 0)
	var fresh: Enemy = director.spawn({"type": "scout", "lane": 7, "altitude": 3})
	assert_eq(fresh.cell, Vector3i(7, 3, 0))
	assert_eq(director.alive_count(), 1)


func test_snapshot() -> void:
	var director: EnemyDirector = Director.new()
	director.spawn({"type": "zebra", "lane": 5, "altitude": 3, "hp": 1})
	director.spawn({"type": "alpha", "lane": 2, "altitude": 1, "hp": 2})
	director.spawn({"type": "mike", "lane": 2, "altitude": 1, "hp": 1})
	director.spawn({"type": "bravo", "lane": 2, "altitude": 1})
	director.spawn({"type": "dead", "lane": 0, "altitude": 0})
	assert_true(director.kill_at(Vector3i(0, 0, 0)))

	var snapshot: Array[Dictionary] = director.snapshot()
	assert_eq(snapshot.size(), 4)
	assert_eq(snapshot[0]["kind"], "alpha")
	assert_eq(snapshot[1]["kind"], "bravo")
	assert_eq(snapshot[2]["kind"], "mike")
	assert_eq(snapshot[3]["kind"], "zebra")
	assert_eq(snapshot[0]["cell"], Vector3i(2, 1, 0))
	assert_eq(snapshot[0]["hp"], 2)
	assert_eq(snapshot[1]["hp"], 1)
	assert_eq(snapshot[3]["cell"], Vector3i(5, 3, 0))

	snapshot[0]["hp"] = 99
	assert_eq(director.snapshot()[0]["hp"], 2)
	director.clear()
	assert_eq(director.snapshot().size(), 0)
