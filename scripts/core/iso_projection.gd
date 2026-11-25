class_name IsoProjection
extends RefCounted
## Pure axonometric projection helpers.
##
## World coordinates are integer/general grid values:
##   x = lateral (left/right), y = altitude, z = forward depth.
## The projection maps that 3D grid onto a 2D screen using a 2:1 axonometric
## basis oriented for Zaxxon-style travel: `+x` runs down-right, `+z` runs
## up-right.  As the camera follows `+z`, the trench and its scenery stream
## from the upper right toward the lower left.  Painter's ordering uses
## `depth_key` so callers can sort entities from far to near before drawing.

const TILE_HALF_WIDTH: float = 32.0
const TILE_HALF_HEIGHT: float = 16.0
const TILE_VERTICAL: float = 24.0
## Multiplier that keeps altitude from overtaking ground depth in the sort key.
const DEPTH_STRIDE: float = 1000.0


static func project(
		world: Vector3,
		half_width: float = TILE_HALF_WIDTH,
		half_height: float = TILE_HALF_HEIGHT,
		vertical: float = TILE_VERTICAL) -> Vector2:
	## Project a world position into screen-space pixels.
	return Vector2(
		(world.x + world.z) * half_width,
		(world.x - world.z) * half_height - world.y * vertical
	)


static func unproject_ground(
		screen: Vector2,
		half_width: float = TILE_HALF_WIDTH,
		half_height: float = TILE_HALF_HEIGHT) -> Vector3:
	## Invert `project` for the ground plane (y = 0).
	## Degenerate tile sizes return the origin instead of dividing by zero.
	if half_width <= 0.0 or half_height <= 0.0:
		return Vector3.ZERO
	var a: float = screen.x / half_width
	var b: float = screen.y / half_height
	return Vector3((a + b) * 0.5, 0.0, (a - b) * 0.5)


static func depth_key(world: Vector3) -> float:
	## Painter's algorithm key matching `project()`: `+x` moves down-right
	## (nearer) and `+z` moves up-right (farther).  Lower values paint first.
	return (world.x - world.z) * DEPTH_STRIDE + world.y


static func sort_by_depth(a: Vector3, b: Vector3) -> bool:
	## Comparator suitable for `Array.sort_custom`.
	return depth_key(a) < depth_key(b)
