extends GutTest
## Unit tests for fuel, shield and invulnerability rules.

const Resources = preload("res://scripts/core/ship_resources.gd")


func test_consume_fuel() -> void:
	var ship: ShipResources = Resources.new(100, 3)
	assert_eq(ship.fuel, 100)
	assert_true(ship.consume_fuel(0))
	assert_eq(ship.fuel, 100)
	assert_true(ship.consume_fuel(-5))
	assert_eq(ship.fuel, 100)
	assert_true(ship.consume_fuel(10))
	assert_eq(ship.fuel, 90)
	assert_false(ship.consume_fuel(100))
	assert_eq(ship.fuel, 90)


func test_refuel() -> void:
	var ship: ShipResources = Resources.new(100, 3)
	ship.consume_fuel(10)
	ship.refuel(0)
	assert_eq(ship.fuel, 90)
	ship.refuel(-5)
	assert_eq(ship.fuel, 90)
	ship.refuel(20)
	assert_eq(ship.fuel, 100)
	ship.refuel(999)
	assert_eq(ship.fuel, 100)


func test_apply_damage() -> void:
	var ship: ShipResources = Resources.new(100, 3)
	assert_false(ship.apply_damage(0))
	assert_eq(ship.shield, 3)
	assert_eq(ship.invulnerable_ticks, 0)
	assert_true(ship.apply_damage(1))
	assert_eq(ship.shield, 2)
	assert_eq(ship.invulnerable_ticks, Resources.INVULNERABLE_TICKS)
	assert_false(ship.apply_damage(1))
	assert_eq(ship.shield, 2)
	for i in range(Resources.INVULNERABLE_TICKS):
		ship.tick()
	assert_true(ship.apply_damage(2))
	assert_eq(ship.shield, 0)


func test_tick() -> void:
	var ship: ShipResources = Resources.new()
	ship.tick()
	assert_eq(ship.invulnerable_ticks, 0)
	ship.apply_damage(1)
	assert_eq(ship.invulnerable_ticks, 3)
	ship.tick()
	assert_eq(ship.invulnerable_ticks, 2)
	ship.tick()
	ship.tick()
	assert_eq(ship.invulnerable_ticks, 0)
	ship.tick()
	assert_eq(ship.invulnerable_ticks, 0)


func test_is_invulnerable() -> void:
	var ship: ShipResources = Resources.new()
	assert_false(ship.is_invulnerable())
	ship.apply_damage(1)
	assert_true(ship.is_invulnerable())
	for i in range(Resources.INVULNERABLE_TICKS):
		ship.tick()
	assert_false(ship.is_invulnerable())


func test_is_destroyed() -> void:
	var ship: ShipResources = Resources.new(10, 2)
	assert_false(ship.is_destroyed())
	ship.apply_damage(2)
	assert_true(ship.is_destroyed())
	var empty: ShipResources = Resources.new(0, 0)
	assert_true(empty.is_destroyed())
