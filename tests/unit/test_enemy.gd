extends GutTest
## Unit tests for the node-free enemy record.

const EnemyScript = preload("res://scripts/core/enemy.gd")


func test_init_defaults() -> void:
	var enemy: Enemy = EnemyScript.new()
	assert_eq(enemy.kind, "scout")
	assert_eq(enemy.cell, Vector3i.ZERO)
	assert_eq(enemy.hp, 1)
	assert_true(enemy.alive)
	assert_almost_eq(enemy.fire_timer, 0.0, 0.0001)

	var custom: Enemy = EnemyScript.new("gunner", Vector3i(2, 3, 4), 5)
	assert_eq(custom.kind, "gunner")
	assert_eq(custom.cell, Vector3i(2, 3, 4))
	assert_eq(custom.hp, 5)
	assert_true(custom.alive)

	var dead_on_spawn: Enemy = EnemyScript.new("drone", Vector3i(1, 1, 0), 0)
	assert_false(dead_on_spawn.alive)


func test_advance() -> void:
	var enemy: Enemy = EnemyScript.new("scout", Vector3i(1, 2, 3), 2)
	assert_false(enemy.advance(0.0))
	assert_false(enemy.advance(-0.5))
	enemy.reset_fire_timer(1.0)
	assert_false(enemy.advance(0.4))
	assert_almost_eq(enemy.fire_timer, 0.6, 0.0001)
	assert_true(enemy.advance(0.6))
	assert_almost_eq(enemy.fire_timer, 0.0, 0.0001)
	assert_false(enemy.advance(0.1))

	enemy.reset_fire_timer(0.0)
	assert_true(enemy.advance(0.01))
	assert_false(enemy.advance(0.01))

	enemy.alive = false
	assert_false(enemy.advance(1.0))


func test_apply_damage() -> void:
	var enemy: Enemy = EnemyScript.new("gunner", Vector3i(2, 1, 4), 3)
	assert_false(enemy.apply_damage(0))
	assert_false(enemy.apply_damage(-2))
	assert_false(enemy.apply_damage(2))
	assert_eq(enemy.hp, 1)
	assert_true(enemy.alive)
	assert_true(enemy.apply_damage(1))
	assert_eq(enemy.hp, 0)
	assert_false(enemy.alive)
	assert_false(enemy.apply_damage(1))

	var dead_on_spawn: Enemy = EnemyScript.new("drone", Vector3i.ZERO, 0)
	assert_false(dead_on_spawn.apply_damage(1))
	assert_eq(dead_on_spawn.hp, 0)


func test_reset_fire_timer() -> void:
	var enemy: Enemy = EnemyScript.new()
	enemy.fire_timer = -5.0
	enemy.reset_fire_timer(2.5)
	assert_almost_eq(enemy.fire_timer, 2.5, 0.0001)
	enemy.reset_fire_timer(-3.0)
	assert_almost_eq(enemy.fire_timer, 0.0, 0.0001)

	enemy.reset_fire_timer(0.2)
	assert_true(enemy.advance(0.2))
	assert_false(enemy.advance(0.2))
	enemy.reset_fire_timer(0.2)
	assert_true(enemy.advance(0.2))


func test_to_dict() -> void:
	var enemy: Enemy = EnemyScript.new("escort", Vector3i(3, 4, 5), 2)
	enemy.reset_fire_timer(1.25)
	var data: Dictionary = enemy.to_dict()
	assert_eq(data.size(), 5)
	assert_eq(data["kind"], "escort")
	assert_eq(data["cell"], Vector3i(3, 4, 5))
	assert_eq(data["hp"], 2)
	assert_almost_eq(float(data["fire_timer"]), 1.25, 0.0001)
	assert_true(data["alive"])
	data["hp"] = 99
	assert_eq(enemy.hp, 2)
