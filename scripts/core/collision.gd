class_name Collision
extends RefCounted
## Axis-aligned collision helpers in world-grid space.
##
## Godot's `AABB` is used as the volume primitive; this layer stays headless so
## the rules can be tested without a scene tree or rendering server.

static func boxes_overlap(a: AABB, b: AABB) -> bool:
	## Strict overlap: touching faces do not count as a hit.
	var a_max: Vector3 = a.position + a.size
	var b_max: Vector3 = b.position + b.size
	return a.position.x < b_max.x and b.position.x < a_max.x \
		and a.position.y < b_max.y and b.position.y < a_max.y \
		and a.position.z < b_max.z and b.position.z < a_max.z


static func point_in_box(point: Vector3, box: AABB) -> bool:
	return box.has_point(point)


static func first_overlap(box: AABB, boxes: Array[AABB]) -> int:
	## Index of the first overlapping box, or -1 when there is no hit.
	for i in range(boxes.size()):
		if boxes_overlap(box, boxes[i]):
			return i
	return -1


static func collect_touched(box: AABB, items: Array) -> Array:
	## Return every AABB in `items` that overlaps `box`.  Non-AABB entries are
	## ignored so mixed item lists can be filtered by the caller.
	var result: Array = []
	for item in items:
		if item is AABB and boxes_overlap(box, item):
			result.append(item)
	return result


static func swept_hit(from: Vector3, to: Vector3, boxes: Array[AABB], steps: int = 8) -> Dictionary:
	## First box touched by a sampled segment, so fast projectiles cannot skip
	## over a small cell between two frames.
	var samples: int = maxi(steps, 1)
	for i in range(samples + 1):
		var t: float = float(i) / float(samples)
		var point: Vector3 = from.lerp(to, t)
		for j in range(boxes.size()):
			if point_in_box(point, boxes[j]):
				return {"hit": true, "index": j, "point": point, "t": t}
	return {"hit": false, "index": -1, "point": to, "t": 1.0}


static func first_blocked_step(from: Vector3i, to: Vector3i, is_blocked: Callable) -> Vector3i:
	## Step along x, then y, then z; return the last free cell before a wall.
	var cell: Vector3i = from
	if is_blocked.call(cell):
		return from
	for axis in range(3):
		var target: int = to[axis]
		var delta: int = signi(target - cell[axis])
		while cell[axis] != target:
			var next_cell: Vector3i = cell
			next_cell[axis] = cell[axis] + delta
			if is_blocked.call(next_cell):
				return cell
			cell = next_cell
	return to
