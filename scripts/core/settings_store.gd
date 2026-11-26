class_name SettingsStore
extends RefCounted
## Persists a settings dictionary to disk and merges saved values over defaults.

var path: String = "user://settings.cfg"
var backup_path: String = "user://settings.cfg.bak"
var temp_path: String = "user://settings.cfg.tmp"
var defaults: Dictionary = {}


func _init(store_path: String = "user://settings.cfg", default_values: Dictionary = {}) -> void:
	path = store_path
	backup_path = store_path + ".bak"
	temp_path = store_path + ".tmp"
	defaults = default_values.duplicate(true)


func store_path() -> String:
	return path


func exists() -> bool:
	return FileAccess.file_exists(path)


func load_settings() -> Dictionary:
	## Read the primary file, falling back to the last known-good backup.
	var loaded: Dictionary = _read_json(path)
	if loaded.is_empty():
		loaded = _read_json(backup_path)
	if loaded.is_empty():
		return defaults.duplicate(true)
	return merge_with_defaults(loaded)


func save_settings(settings: Dictionary) -> bool:
	## Write through a temp file so a crash cannot leave a half-written config.
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(settings))
	file.close()
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_path)
		DirAccess.rename_absolute(path, backup_path)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var err: Error = DirAccess.rename_absolute(temp_path, path)
	return err == OK


func reset_settings() -> Dictionary:
	var copy: Dictionary = defaults.duplicate(true)
	save_settings(copy)
	return copy


func merge_with_defaults(saved: Dictionary) -> Dictionary:
	var result: Dictionary = defaults.duplicate(true)
	if not saved is Dictionary:
		return result
	for key in saved.keys():
		result[key] = _clone(saved[key])
	return result


func get_value(settings: Dictionary, key: String, fallback: Variant = null) -> Variant:
	if not settings is Dictionary or not settings.has(key):
		if defaults.has(key):
			return _clone(defaults[key])
		return fallback
	return _clone(settings[key])


func set_value(settings: Dictionary, key: String, value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if settings is Dictionary:
		result = settings.duplicate(true)
	result[key] = _clone(value)
	return result


func has_key(settings: Dictionary, key: String) -> bool:
	if not settings is Dictionary:
		return false
	return settings.has(key)


func delete_store() -> bool:
	var success: bool = true
	for candidate in [path, backup_path, temp_path]:
		if not FileAccess.file_exists(candidate):
			continue
		if DirAccess.remove_absolute(candidate) != OK:
			success = false
	return success


func _read_json(source_path: String) -> Dictionary:
	if not FileAccess.file_exists(source_path):
		return {}
	var file: FileAccess = FileAccess.open(source_path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var stripped: String = text.strip_edges()
	if not (stripped.begins_with("{") or stripped.begins_with("[")):
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK:
		return {}
	var parsed: Variant = parser.get_data()
	if not parsed is Dictionary:
		return {}
	return parsed


func _clone(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value
