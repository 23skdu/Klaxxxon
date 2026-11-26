class_name LevelDirector
extends RefCounted
## Authored Phase 4 levels and deterministic level-to-level handoff.
##
## A level descriptor holds a name, layered ASCII rows (`layers[z][y][x]`),
## and the player spawn / goal cells as `[x, y, z]` arrays.  Loading always
## deep-copies the authored data so callers may mutate `current` without
## corrupting the shipped `LEVELS`.  Seeded fuzz coverage lives in
## tests/fuzz/test_level_director_fuzz.gd.

const LEVELS: Dictionary = {
	"level_01": {
		"name": "Ion Thrust",
		"theme": "trench",
		"layers": [
			[
				"####....##...###",
				"####P....X..####",
				"####........####",
			],
			[
				"####....#MS.####",
				"####.....#..####",
				"####.....M..####",
			],
			[
				"####..#..S..####",
				"####.X...#..####",
				"####.....#..####",
			],
			[
				"####..#.SM..####",
				"####.....#..####",
				"####..^..#..####",
			],
			[
				"####..#..^S.####",
				"####..X..#..####",
				"####..M..#..####",
			],
			[
				"####....S#..####",
				"####..#....G####",
				"####........####",
			],
		],
		"spawn": [4, 1, 0],
		"goal": [11, 1, 5],
	},
	"level_02": {
		"name": "Trench Run",
		"theme": "trench",
		"layers": [
			[
				"####........####",
				"####...#....####",
				"####P....X..####",
			],
			[
				"####..#..S..####",
				"####..#.....####",
				"####...M....####",
			],
			[
				"####..X..#S.####",
				"####....^...####",
				"####....#...####",
			],
			[
				"####.M...S..####",
				"####......X.####",
				"####........####",
			],
			[
				"####...S.^..####",
				"####..#.....####",
				"####.....M..####",
			],
			[
				"####...#.S..####",
				"####..M...#.####",
				"####...X....####",
			],
			[
				"####...S...G####",
				"####........####",
				"####........####",
			],
		],
		"spawn": [4, 2, 0],
		"goal": [11, 0, 6],
	},
	"level_03": {
		"name": "Magma Rift",
		"theme": "volcanic",
		"layers": [
			[
				"###.....V....###",
				"###.P....X...###",
				"###..........###",
			],
			[
				"###...#.V....###",
				"###.....#....###",
				"###......M...###",
			],
			[
				"###..V..#..V.###",
				"###..X..#....###",
				"###.....^....###",
			],
			[
				"###....V#....###",
				"###..M..#....###",
				"###..........###",
			],
			[
				"###..#..V..M.###",
				"###..#...X...###",
				"###..^.......###",
			],
			[
				"###...V.#.V..###",
				"###.....#....###",
				"###..........###",
			],
			[
				"###.....V....###",
				"###..#.....G.###",
				"###..........###",
			],
		],
		"spawn": [4, 1, 0],
		"goal": [11, 1, 6],
	},
}

var level_index: int = 0
var current: Dictionary = {}


func _init() -> void:
	reset()


func level_ids() -> Array[String]:
	## Sorted authored level identifiers.
	var ids: Array[String] = []
	for key in LEVELS.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func load_level(level_id: String) -> bool:
	## Deep-copy an authored level into `current`; unknown ids change nothing.
	var ids: Array[String] = level_ids()
	var index: int = ids.find(level_id)
	if index < 0:
		return false
	var authored: Dictionary = LEVELS[level_id]
	current = authored.duplicate(true)
	level_index = index
	return true


func is_goal(cell: Vector3i) -> bool:
	## True only for the loaded level's goal cell.
	if current.is_empty() or not current.has("goal"):
		return false
	return cell == _as_cell(current["goal"])


func advance() -> bool:
	## Move to the next level in sorted order; false at the last one.
	var ids: Array[String] = level_ids()
	if ids.is_empty():
		return false
	if current.is_empty():
		return load_level(ids[0])
	if level_index + 1 >= ids.size():
		return false
	return load_level(ids[level_index + 1])


func current_theme() -> String:
	## Visual theme name for the loaded level (defaults to "trench").
	return str(current.get("theme", "trench"))


func reset() -> void:
	## Return to the first authored level.
	var ids: Array[String] = level_ids()
	if ids.is_empty():
		current = {}
		level_index = 0
		return
	load_level(ids[0])


func snapshot() -> Dictionary:
	## Plain-data view of the active level handoff state.
	var ids: Array[String] = level_ids()
	var id: String = ""
	if not current.is_empty() and level_index >= 0 and level_index < ids.size():
		id = ids[level_index]
	var spawn: Vector3i = Vector3i(-1, -1, -1)
	var goal: Vector3i = Vector3i(-1, -1, -1)
	if not current.is_empty():
		if current.has("spawn"):
			spawn = _as_cell(current["spawn"])
		if current.has("goal"):
			goal = _as_cell(current["goal"])
	return {
		"index": level_index,
		"id": id,
		"spawn": spawn,
		"goal": goal,
	}


func _as_cell(value: Variant) -> Vector3i:
	## Convert a `[x, y, z]` array to a cell, or an out-of-range sentinel.
	if not value is Array or value.size() != 3:
		return Vector3i(-1, -1, -1)
	return Vector3i(int(value[0]), int(value[1]), int(value[2]))
