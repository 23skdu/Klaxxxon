class_name Enemy
extends RefCounted
## Minimal, node-free enemy record used by the deterministic simulation.
##
## The fire timer is owned by the enemy; `advance` reports the single frame on
## which it elapses and the caller is expected to reset it via
## `reset_fire_timer`.  Seeded fuzz coverage: tests/fuzz/test_enemy_fuzz.gd.

var kind: String = "scout"
var cell: Vector3i = Vector3i.ZERO
var hp: int = 1
var fire_timer: float = 0.0
var alive: bool = true

var _fired_since_reset: bool = false


func _init(kind_name: String = "scout", start_cell: Vector3i = Vector3i.ZERO, start_hp: int = 1) -> void:
	kind = kind_name
	cell = start_cell
	hp = start_hp
	alive = start_hp > 0


func advance(delta: float) -> bool:
	## Report at most one fire event per timer reset for a living enemy.
	if not alive or delta <= 0.0:
		return false
	fire_timer -= delta
	if fire_timer > 0.0 or _fired_since_reset:
		return false
	fire_timer = 0.0
	_fired_since_reset = true
	return true


func apply_damage(amount: int) -> bool:
	## Return true only when this particular hit is the killing blow.
	if not alive or amount <= 0:
		return false
	hp -= amount
	if hp > 0:
		return false
	hp = 0
	alive = false
	return true


func reset_fire_timer(interval: float) -> void:
	## Arm the timer again, clearing any pending fire report.
	fire_timer = maxf(interval, 0.0)
	_fired_since_reset = false


func to_dict() -> Dictionary:
	return {
		"kind": kind,
		"cell": cell,
		"hp": hp,
		"fire_timer": fire_timer,
		"alive": alive,
	}
