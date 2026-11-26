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
## Isometric voxel depth weights matching the exact camera ray of `project()`.
## The view ray is `(TILE_VERTICAL, 2 * TILE_HALF_HEIGHT, -TILE_VERTICAL)`
## (up to scale), so with the default 32/16/24 tiles one altitude step counts
## as `2 * 16 / 24 = 4/3` lateral steps.  Using weight 1.0 for altitude tied
## airborne cells against adjacent ground/wall cells and mis-ordered high
## far-left walls behind the fighter; the exact ratio removes every tie.
const DEPTH_GROUND_WEIGHT: float = 1.0
const DEPTH_ALTITUDE_WEIGHT: float = (2.0 * TILE_HALF_HEIGHT) / TILE_VERTICAL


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
	## Exact 3D camera-ray painter's key matching `project()`: `+x` (down-right),
	## `-z` (down-left), and `+y` (higher altitude, weighted 4/3) all move toward
	## the camera.  Lower values paint first; distinct cells never tie.
	return (world.x - world.z) * DEPTH_GROUND_WEIGHT + world.y * DEPTH_ALTITUDE_WEIGHT


static func sort_by_depth(a: Vector3, b: Vector3) -> bool:
	## Comparator suitable for `Array.sort_custom`.
	return depth_key(a) < depth_key(b)
