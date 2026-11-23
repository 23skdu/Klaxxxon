extends GutTest
## Unit tests for SettingsStore persistence and merge behaviour.

const StoreLib = preload("res://scripts/core/settings_store.gd")

const TEMP_PATH: String = "/tmp/opencode/klaxxxon_test_settings.json"


func _cleanup() -> void:
	var store: SettingsStore = StoreLib.new(TEMP_PATH)
	store.delete_store()


func test_load_settings() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	assert_eq(int(store.load_settings().get("a", 0)), 1)
	_cleanup()


func test_save_settings() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	assert_true(store.save_settings({"a": 2}))
	assert_eq(int(store.load_settings().get("a", 0)), 2)
	_cleanup()


func test_save_settings_keeps_crash_safe_backup() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 0})
	assert_true(store.save_settings({"a": 1}))
	assert_true(store.save_settings({"a": 2}))
	assert_eq(int(store.load_settings().get("a", 0)), 2)
	assert_true(FileAccess.file_exists(store.backup_path))
	DirAccess.remove_absolute(TEMP_PATH)
	assert_eq(int(store.load_settings().get("a", 0)), 1, "fallback to backup")
	_cleanup()


func test_load_settings_uses_backup_for_corrupt_primary() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 0})
	assert_true(store.save_settings({"a": 7}))
	assert_true(store.save_settings({"a": 8}))
	var file: FileAccess = FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	file.store_string("{ broken")
	file.close()
	assert_eq(int(store.load_settings().get("a", 0)), 7)
	_cleanup()


func test_store_path() -> void:
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	assert_eq(store.store_path(), TEMP_PATH)


func test_exists() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH)
	assert_false(store.exists())
	store.save_settings({"a": 1})
	assert_true(store.exists())
	_cleanup()


func test_save_load_settings() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1, "b": 2})
	assert_true(store.save_settings({"a": 9, "b": 8}))
	var loaded: Dictionary = store.load_settings()
	assert_eq(int(loaded["a"]), 9)
	assert_eq(int(loaded["b"]), 8)
	_cleanup()


func test_load_settings_missing_file() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	var loaded: Dictionary = store.load_settings()
	assert_eq(int(loaded.get("a", 0)), 1)


func test_load_settings_invalid_json() -> void:
	_cleanup()
	var f: FileAccess = FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	f.store_string("not json {")
	f.close()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	var loaded: Dictionary = store.load_settings()
	assert_eq(int(loaded.get("a", 0)), 1)
	_cleanup()


func test_reset_settings() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	store.save_settings({"a": 9})
	var reset: Dictionary = store.reset_settings()
	assert_eq(reset, {"a": 1})
	assert_eq(int(store.load_settings().get("a", 0)), 1)
	_cleanup()


func test_merge_with_defaults() -> void:
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1, "b": 2})
	var merged: Dictionary = store.merge_with_defaults({"a": 9, "c": 3})
	assert_eq(merged["a"], 9)
	assert_eq(merged["b"], 2)
	assert_eq(merged["c"], 3)
	# non-dictionary input returns defaults copy
	var fallback: Dictionary = store.merge_with_defaults({})
	assert_eq(fallback, {"a": 1, "b": 2})


func test_get_value() -> void:
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	assert_eq(store.get_value({"a": 5}, "a"), 5)
	assert_eq(store.get_value({}, "a"), 1)
	assert_eq(store.get_value({}, "missing", 42), 42)
	assert_eq(store.get_value({}, "missing"), null)
	# non-dictionary settings
	assert_eq(store.get_value({}, "a"), 1)


func test_set_value() -> void:
	var store: SettingsStore = StoreLib.new(TEMP_PATH, {"a": 1})
	var original: Dictionary = {"a": 1}
	var updated: Dictionary = store.set_value(original, "a", 9)
	assert_eq(updated["a"], 9)
	assert_eq(original["a"], 1)
	var fresh: Dictionary = store.set_value({}, "b", [1, 2])
	assert_eq(fresh["b"], [1, 2])


func test_has_key() -> void:
	var store: SettingsStore = StoreLib.new(TEMP_PATH)
	assert_true(store.has_key({"a": 1}, "a"))
	assert_false(store.has_key({"a": 1}, "b"))
	assert_false(store.has_key({}, "a"))
	assert_false(store.has_key({}, ""))


func test_delete_store() -> void:
	_cleanup()
	var store: SettingsStore = StoreLib.new(TEMP_PATH)
	store.save_settings({"a": 1})
	store.save_settings({"a": 2})
	var temp_file: FileAccess = FileAccess.open(store.temp_path, FileAccess.WRITE)
	temp_file.store_string("{}")
	temp_file.close()
	assert_true(store.exists())
	assert_true(FileAccess.file_exists(store.backup_path))
	assert_true(FileAccess.file_exists(store.temp_path))
	assert_true(store.delete_store())
	assert_false(store.exists())
	assert_false(FileAccess.file_exists(store.backup_path))
	assert_false(FileAccess.file_exists(store.temp_path))
	assert_true(store.delete_store())
	_cleanup()
