class_name GridMovement
extends RefCounted
## Discrete movement on the axonometric grid.
##
## Movement is intentionally deterministic: one action produces exactly one
## grid step (or no step when blocked by the supplied bounds).  Presentation
## code may interpolate between two positions, but simulation stays on-grid.

enum Action { NONE, LEFT, RIGHT, ASCEND, DESCEND, FORWARD, BACKWARD }

var position: Vector3i = Vector3i.ZERO
## 1 faces +z (forward), -1 faces -z (backward).  Purely cosmetic for now.
var facing: int = 1
## Deterministic accumulator used by the core auto-forward assist.
var auto_progress: int = 0
## Queued lateral/altitude action preserved when an auto-forward tick fires.
var pending_steer: int = Action.NONE


func _init(start: Vector3i = Vector3i.ZERO) -> void:
	position = start


func advance_with_auto(action: int, interval: int) -> int:
	## Fold automatic forward travel into one intent per simulation tick.
	## A brake intent cancels the injected step; any other steering intent is
	## buffered into `pending_steer` so it executes smoothly on the next tick.
	if action != Action.NONE and pending_steer != Action.NONE:
		pending_steer = Action.NONE
	elif action == Action.NONE and pending_steer != Action.NONE:
		action = pending_steer
		pending_steer = Action.NONE
	if interval <= 0:
		return action
	auto_progress += 1
	if auto_progress < interval:
		return action
	auto_progress = 0
	if action == Action.BACKWARD:
		return Action.NONE
	if action != Action.NONE and action != Action.FORWARD:
		pending_steer = action
	return Action.FORWARD


func step(action: int, bounds = null) -> Vector3i:
	## Apply `action`, optionally clamping to an `AABB` of allowed cells.
	## Returns the resulting cell (equal to the old cell when the step is illegal).
	var delta: Vector3i = _delta_for(action)
	var candidate: Vector3i = position + delta
	if bounds != null and not is_within(candidate, bounds):
		return position
	position = candidate
	if action == Action.LEFT:
		facing = -1
	elif action == Action.RIGHT:
		facing = 1
	return position


func is_within(cell: Vector3i, bounds: AABB) -> bool:
	## Bounds are half-open: min <= cell < min + size.
	var minimum: Vector3 = bounds.position
	var maximum: Vector3 = bounds.position + bounds.size
	return cell.x >= int(minimum.x) and cell.x < int(maximum.x) \
		and cell.y >= int(minimum.y) and cell.y < int(maximum.y) \
		and cell.z >= int(minimum.z) and cell.z < int(maximum.z)


func distance_to(target: Vector3i) -> int:
	## Manhattan distance on the grid (cheap heuristic for AI and HUD markers).
	return absi(target.x - position.x) \
		+ absi(target.y - position.y) \
		+ absi(target.z - position.z)


func reset(start: Vector3i = Vector3i.ZERO) -> void:
	## Restore the initial cell and forward facing.
	position = start
	facing = 1
	auto_progress = 0
	pending_steer = Action.NONE


func _delta_for(action: int) -> Vector3i:
	match action:
		Action.LEFT:
			return Vector3i(-1, 0, 0)
		Action.RIGHT:
			return Vector3i(1, 0, 0)
		Action.ASCEND:
			return Vector3i(0, 1, 0)
		Action.DESCEND:
			return Vector3i(0, -1, 0)
		Action.FORWARD:
			return Vector3i(0, 0, 1)
		Action.BACKWARD:
			return Vector3i(0, 0, -1)
		_:
			return Vector3i.ZERO
