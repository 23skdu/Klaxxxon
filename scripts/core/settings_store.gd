class_name SettingsStore
extends RefCounted
## Persists a settings dictionary to disk and merges saved values over defaults.

var path: String = "user://settings.cfg"
var defaults: Dictionary = {}


func _init(store_path: String = "user://settings.cfg", default_values: Dictionary = {}) -> void:
	path = store_path
	defaults = default_values.duplicate(true)


func store_path() -> String:
	return path


func exists() -> bool:
	return FileAccess.file_exists(path)


func load_settings() -> Dictionary:
	var merged: Dictionary = defaults.duplicate(true)
	if not FileAccess.file_exists(path):
		return merged
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return merged
	var text: String = file.get_as_text()
	file.close()
	if not (text.strip_edges().begins_with("{") or text.strip_edges().begins_with("[")):
		return merged
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return merged
	return merge_with_defaults(parsed)


func save_settings(settings: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(settings))
	file.close()
	return true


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
	if not FileAccess.file_exists(path):
		return true
	var err: Error = DirAccess.remove_absolute(path)
	return err == OK


func _clone(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value
