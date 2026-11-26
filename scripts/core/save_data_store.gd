class_name SaveDataStore
extends RefCounted
## Versioned, crash-safe persistence for a save-data dictionary.

var path: String = "user://save.cfg"
var backup_path: String = "user://save.cfg.bak"
var temp_path: String = "user://save.cfg.tmp"
var version: int = 1
var defaults: Dictionary = {}


func _init(store_path: String = "user://save.cfg", default_values: Dictionary = {}, schema_version: int = 1) -> void:
	path = store_path
	backup_path = store_path + ".bak"
	temp_path = store_path + ".tmp"
	defaults = default_values.duplicate(true)
	version = schema_version


func store_path() -> String:
	return path


func has_save() -> bool:
	return FileAccess.file_exists(path)


func load_data() -> Dictionary:
	var merged: Dictionary = defaults.duplicate(true)
	merged["_version"] = version
	if not FileAccess.file_exists(path):
		return merged
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		# try backup
		if FileAccess.file_exists(backup_path):
			file = FileAccess.open(backup_path, FileAccess.READ)
		if file == null:
			return merged
	var text: String = file.get_as_text()
	file.close()
	if not (text.strip_edges().begins_with("{") or text.strip_edges().begins_with("[")):
		return merged
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return merged
	var data: Dictionary = parsed
	data = migrate(data)
	var result: Dictionary = defaults.duplicate(true)
	for key in data.keys():
		if key == "_version":
			continue
		result[key] = _clone(data[key])
	result["_version"] = version
	return result


func save_data(data: Dictionary) -> bool:
	if not data is Dictionary:
		return false
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var payload: Dictionary = data.duplicate(true)
	payload["_version"] = version
	# write temp
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload))
	file.close()
	# backup existing
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_path)
		var err: Error = DirAccess.rename_absolute(path, backup_path)
		if err != OK:
			DirAccess.remove_absolute(temp_path)
			return false
	# move temp -> path
	var err2: Error = DirAccess.rename_absolute(temp_path, path)
	if err2 != OK:
		# restore backup
		if FileAccess.file_exists(backup_path):
			DirAccess.rename_absolute(backup_path, path)
		DirAccess.remove_absolute(temp_path)
		return false
	return true


func reset_data() -> Dictionary:
	var copy: Dictionary = defaults.duplicate(true)
	copy["_version"] = version
	save_data(copy)
	return copy


func migrate(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var result: Dictionary = data.duplicate(true)
	var v: int = int(result.get("_version", 0))
	if v <= 0:
		v = 1
	# No migrations yet; just stamp version.
	result["_version"] = v
	return result


func data_version(data: Variant) -> int:
	if not data is Dictionary:
		return 0
	return int(data.get("_version", 0))


func validate(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if not data.has("_version"):
		return false
	return int(data.get("_version", 0)) >= 1


func delete_save() -> bool:
	var ok: bool = true
	if FileAccess.file_exists(path):
		if DirAccess.remove_absolute(path) != OK:
			ok = false
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(temp_path)
	return ok


func _clone(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value
