class_name Interpolation
extends RefCounted
## Pure presentation helpers for smoothing discrete simulation state.
##
## Nothing here mutates gameplay data: cells and camera focus are computed from
## their inputs so callers can feed the result straight to a renderer.

static func clamp_alpha(alpha: float) -> float:
	## Keep interpolation factors inside the unit interval; NaN becomes 0.0.
	if is_nan(alpha):
		return 0.0
	return clampf(alpha, 0.0, 1.0)


static func cell_lerp(previous: Vector3i, current: Vector3i, alpha: float) -> Vector3:
	## Interpolate between two grid cells, clamping the factor for safety.
	var weight: float = clamp_alpha(alpha)
	var start: Vector3 = Vector3(float(previous.x), float(previous.y), float(previous.z))
	var finish: Vector3 = Vector3(float(current.x), float(current.y), float(current.z))
	return start.lerp(finish, weight)


static func camera_focus(player: Vector3, lookahead: float, min_depth: float, max_depth: float) -> Vector3:
	## Keep x/y on the player and clamp the depth (z) into the requested range.
	var low: float = minf(min_depth, max_depth)
	var high: float = maxf(min_depth, max_depth)
	var depth: float = player.z + lookahead
	if is_nan(depth):
		depth = low
	return Vector3(player.x, player.y, clampf(depth, low, high))
