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
var pattern: String = "single"
var shots: int = 1
var speed: float = 0.0
var movement: String = "straight"
var footprint: int = 1
## Identifier of the SpaceZone spawn, used to retire defeated space birds.
var spawn_id: int = 0

var _fired_since_reset: bool = false
var _travel: float = 0.0
var _origin: Vector3i = Vector3i.ZERO
var _step_index: int = 0


func _init(
		kind_name: String = "scout",
		start_cell: Vector3i = Vector3i.ZERO,
		start_hp: int = 1,
		start_pattern: String = "single",
		start_shots: int = 1,
		start_speed: float = 0.0,
		start_movement: String = "straight",
		start_footprint: int = 1,
		start_spawn_id: int = 0) -> void:
	kind = kind_name
	cell = start_cell
	_origin = start_cell
	hp = start_hp
	alive = start_hp > 0
	pattern = start_pattern if not start_pattern.is_empty() else "single"
	shots = maxi(start_shots, 1)
	speed = maxf(start_speed, 0.0)
	movement = start_movement if not start_movement.is_empty() else "straight"
	footprint = maxi(start_footprint, 1)
	spawn_id = maxi(start_spawn_id, 0)
	_travel = 0.0
	_step_index = 0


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


func advance_movement(delta: float) -> void:
	## Move toward the near plane at `speed` cells per second, never past z=0.
	if not alive or delta <= 0.0 or speed <= 0.0:
		return
	_travel += delta * speed
	var steps: int = int(floor(_travel))
	if steps <= 0:
		return
	_travel -= float(steps)
	for step in range(steps):
		cell.z = maxi(0, cell.z - 1)
		_step_index += 1
		_apply_movement_mode()


func _apply_movement_mode() -> void:
	## Apply archetype-specific lateral or altitude motion on one grid step.
	match movement:
		"zigzag":
			cell.x = _origin.x + (1 if _step_index % 4 < 2 else -1)
		"sweep":
			cell.x = _origin.x + (2 if _step_index % 4 < 2 else -2)
		"swoop":
			cell.y = maxi(0, _origin.y - (1 if _step_index % 4 != 3 else 0))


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


func visual_position() -> Vector3:
	## Read-only sub-cell visual position for smooth rendering along `-z`.
	var sub_z: float = clampf(_travel, 0.0, 0.999) if speed > 0.0 and cell.z > 0 else 0.0
	return Vector3(float(cell.x), float(cell.y), maxf(0.0, float(cell.z) - sub_z))


func to_dict() -> Dictionary:
	return {
		"kind": kind,
		"cell": cell,
		"hp": hp,
		"fire_timer": fire_timer,
		"alive": alive,
		"pattern": pattern,
		"shots": shots,
		"movement": movement,
		"footprint": footprint,
		"spawn_id": spawn_id,
	}
