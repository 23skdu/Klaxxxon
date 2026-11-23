class_name ShipResources
extends RefCounted
## Fuel, shield and post-hit invulnerability for the player ship.
##
## All mutations are synchronous and side-effect free apart from this object,
## which keeps resource rules trivially unit-testable and replayable.

const INVULNERABLE_TICKS: int = 3

var max_fuel: int = 100
var fuel: int = 100
var max_shield: int = 3
var shield: int = 3
var invulnerable_ticks: int = 0


func _init(fuel_capacity: int = 100, shield_capacity: int = 3) -> void:
	max_fuel = maxi(fuel_capacity, 0)
	max_shield = maxi(shield_capacity, 0)
	fuel = max_fuel
	shield = max_shield


func consume_fuel(amount: int) -> bool:
	## Returns false (and changes nothing) when there is not enough fuel.
	if amount <= 0:
		return true
	if fuel < amount:
		return false
	fuel -= amount
	return true


func refuel(amount: int) -> void:
	## Add fuel, clamped to capacity.  Non-positive amounts are ignored.
	if amount <= 0:
		return
	fuel = mini(fuel + amount, max_fuel)


func apply_damage(amount: int) -> bool:
	## Returns true only when damage actually landed.  A successful hit grants
	## a short invulnerability window so one collision cannot drain all shields.
	if invulnerable_ticks > 0 or amount <= 0:
		return false
	shield = maxi(shield - amount, 0)
	invulnerable_ticks = INVULNERABLE_TICKS
	return true


func tick() -> void:
	## Advance one simulation tick, expiring invulnerability.
	if invulnerable_ticks > 0:
		invulnerable_ticks -= 1


func is_invulnerable() -> bool:
	return invulnerable_ticks > 0


func is_destroyed() -> bool:
	return shield <= 0
