@tool
extends EditorPlugin
## Editor-facing validation for the authored ASCII levels.
##
## Adds a one-shot Tools menu action that runs LevelParser over every level in
## LevelDirector and reports glyph, spawn and goal mismatches in one dialog.

const MENU_NAME: String = "Validate Klaxxxon Levels"
const LevelDirectorLib = preload("res://scripts/core/level_director.gd")
const LevelParserLib = preload("res://scripts/core/level_parser.gd")

var _dialog: AcceptDialog = null


func _enter_tree() -> void:
	add_tool_menu_item(MENU_NAME, validate_levels)


func _exit_tree() -> void:
	remove_tool_menu_item(MENU_NAME)
	_release_dialog()


func _release_dialog() -> void:
	if _dialog != null and is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null


func validate_levels() -> void:
	## Parse every authored level and present one consolidated report.
	var director: LevelDirector = LevelDirectorLib.new()
	var lines: Array[String] = []
	var failures: int = 0
	for level_id in director.level_ids():
		if not director.load_level(level_id):
			failures += 1
			lines.append("FAIL %s: could not load authored level" % level_id)
			continue
		var level: Dictionary = director.current
		var parsed: Dictionary = LevelParserLib.parse(level.get("layers", []))
		var errors: Array[String] = parsed.get("errors", [])
		var expected_spawn: Vector3i = _as_cell(level.get("spawn"))
		var expected_goal: Vector3i = _as_cell(level.get("goal"))
		var parsed_spawn: Vector3i = parsed.get("spawn", Vector3i.ZERO)
		var parsed_goal: Vector3i = parsed.get("goal", Vector3i.ZERO)
		if errors.is_empty() and parsed_spawn == expected_spawn and parsed_goal == expected_goal:
			var dimensions: Vector3i = parsed.get("dimensions", Vector3i.ZERO)
			lines.append("PASS %s (%dx%dx%d)" % [
				level_id, dimensions.x, dimensions.y, dimensions.z,
			])
			continue
		failures += 1
		lines.append("FAIL %s" % level_id)
		for error in errors:
			lines.append("  - " + str(error))
		if parsed_spawn != expected_spawn:
			lines.append("  - spawn %s != authored %s" % [parsed_spawn, expected_spawn])
		if parsed_goal != expected_goal:
			lines.append("  - goal %s != authored %s" % [parsed_goal, expected_goal])

	var summary: String = "All authored levels are valid." if failures == 0 else (
		"%d level(s) need attention." % failures)
	var report: String = summary + "\n\n" + "\n".join(lines)
	print(report)
	_release_dialog()
	_dialog = AcceptDialog.new()
	_dialog.title = MENU_NAME
	_dialog.dialog_text = report
	_dialog.ok_button_text = "Close"
	_dialog.confirmed.connect(_release_dialog)
	_dialog.canceled.connect(_release_dialog)
	add_child(_dialog)
	_dialog.popup_centered()


func _as_cell(value: Variant) -> Vector3i:
	## Convert a `[x, y, z]` authored marker, or return an out-of-range sentinel.
	if not value is Array or value.size() != 3:
		return Vector3i(-1, -1, -1)
	return Vector3i(int(value[0]), int(value[1]), int(value[2]))
