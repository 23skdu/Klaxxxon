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
