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
	assert_eq(enemy.pattern, "single")
	assert_eq(enemy.shots, 1)
	assert_eq(enemy.spawn_id, 0)

	var custom: Enemy = EnemyScript.new("gunner", Vector3i(2, 3, 4), 5, "burst", 3)
	assert_eq(custom.kind, "gunner")
	assert_eq(custom.cell, Vector3i(2, 3, 4))
	assert_eq(custom.hp, 5)
	assert_true(custom.alive)
	assert_eq(custom.pattern, "burst")
	assert_eq(custom.shots, 3)

	var clamped: Enemy = EnemyScript.new("scout", Vector3i.ZERO, 1, "", 0)
	assert_eq(clamped.pattern, "single")
	assert_eq(clamped.shots, 1)

	var tracked: Enemy = EnemyScript.new(
		"space_bird", Vector3i(1, 2, 6), 1, "dive", 1, 5.0, "swoop", 1, 7)
	assert_eq(tracked.spawn_id, 7)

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


func test_advance_movement() -> void:
	var enemy: Enemy = EnemyScript.new("scout", Vector3i(2, 1, 5), 1, "single", 1, 4.0)
	assert_almost_eq(enemy.speed, 4.0, 0.0001)
	enemy.advance_movement(0.0)
	enemy.advance_movement(-1.0)
	assert_eq(enemy.cell.z, 5)
	enemy.advance_movement(0.4)
	assert_eq(enemy.cell.z, 4)
	enemy.advance_movement(0.2)
	assert_eq(enemy.cell.z, 3)
	enemy.advance_movement(1.0)
	assert_eq(enemy.cell.z, 0)
	enemy.advance_movement(1.0)
	assert_eq(enemy.cell.z, 0)

	var stationary: Enemy = EnemyScript.new("scout", Vector3i(1, 1, 4), 1)
	stationary.advance_movement(2.0)
	assert_eq(stationary.cell.z, 4)
	stationary.alive = false
	stationary.speed = 8.0
	stationary.advance_movement(2.0)
	assert_eq(stationary.cell.z, 4)

	var zigzag: Enemy = EnemyScript.new(
		"escort", Vector3i(4, 1, 6), 1, "spread", 3, 4.0, "zigzag")
	zigzag.advance_movement(0.25)
	assert_eq(zigzag.cell, Vector3i(5, 1, 5))
	zigzag.advance_movement(0.25)
	assert_eq(zigzag.cell, Vector3i(3, 1, 4))
	var sweep: Enemy = EnemyScript.new(
		"boss", Vector3i(5, 1, 4), 10, "sweep", 3, 4.0, "sweep", 2)
	sweep.advance_movement(0.25)
	assert_eq(sweep.cell.x, 7)
	assert_eq(sweep.footprint, 2)
	sweep.advance_movement(0.25)
	assert_eq(sweep.cell.x, 3)
	var bird: Enemy = EnemyScript.new(
		"space_bird", Vector3i(2, 2, 4), 1, "dive", 1, 4.0, "swoop")
	bird.advance_movement(0.25)
	assert_eq(bird.cell.y, 1)
	bird.advance_movement(0.5)
	assert_eq(bird.cell.y, 2)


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


func test_visual_position() -> void:
	var enemy: Enemy = EnemyScript.new("scout", Vector3i(3, 1, 5), 1, "single", 1, 2.0)
	assert_eq(enemy.visual_position(), Vector3(3.0, 1.0, 5.0))
	enemy.advance_movement(0.25)
	var mid: Vector3 = enemy.visual_position()
	assert_almost_eq(mid.x, 3.0, 0.0001)
	assert_almost_eq(mid.y, 1.0, 0.0001)
	assert_almost_eq(mid.z, 4.5, 0.0001)
	enemy.advance_movement(3.0)
	assert_eq(enemy.visual_position(), Vector3(3.0, 1.0, 0.0))
	var stationary: Enemy = EnemyScript.new("gunner", Vector3i(2, 2, 4), 2, "single", 1, 0.0)
	assert_eq(stationary.visual_position(), Vector3(2.0, 2.0, 4.0))


func test_to_dict() -> void:
	var enemy: Enemy = EnemyScript.new("escort", Vector3i(3, 4, 5), 2)
	enemy.reset_fire_timer(1.25)
	var data: Dictionary = enemy.to_dict()
	assert_eq(data.size(), 10)
	assert_eq(data["kind"], "escort")
	assert_eq(data["cell"], Vector3i(3, 4, 5))
	assert_eq(data["hp"], 2)
	assert_almost_eq(float(data["fire_timer"]), 1.25, 0.0001)
	assert_true(data["alive"])
	assert_eq(data["pattern"], "single")
	assert_eq(data["shots"], 1)
	assert_eq(data["movement"], "straight")
	assert_eq(data["footprint"], 1)
	assert_eq(data["spawn_id"], 0)
	data["hp"] = 99
	assert_eq(enemy.hp, 2)
