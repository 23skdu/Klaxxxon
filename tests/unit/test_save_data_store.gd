extends GutTest
## Unit tests for SaveDataStore.

const StoreLib = preload("res://scripts/core/save_data_store.gd")

const TEMP_PATH: String = "/tmp/opencode/klaxxxon_save_test.cfg"


func _cleanup() -> void:
	var s: SaveDataStore = StoreLib.new(TEMP_PATH)
	s.delete_save()


func test_load_data() -> void:
	_cleanup()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH, {"a": 0}, 1)
	s.save_data({"a": 3})
	assert_eq(int(s.load_data().get("a", 0)), 3)
	_cleanup()


func test_save_data() -> void:
	_cleanup()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH, {"a": 0}, 1)
	assert_true(s.save_data({"a": 5}))
	assert_eq(int(s.load_data().get("a", 0)), 5)
	_cleanup()


func test_store_path() -> void:
	var s: SaveDataStore = StoreLib.new(TEMP_PATH)
	assert_eq(s.store_path(), TEMP_PATH)


func test_has_save() -> void:
	_cleanup()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH)
	assert_false(s.has_save())
	s.save_data({"a": 1})
	assert_true(s.has_save())
	_cleanup()


func test_save_load_data() -> void:
	_cleanup()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH, {"a": 0}, 2)
	assert_true(s.save_data({"a": 9}))
	var loaded: Dictionary = s.load_data()
	assert_eq(int(loaded.get("a", 0)), 9)
	assert_eq(s.data_version(loaded), 2)
	_cleanup()


func test_load_data_missing() -> void:
	_cleanup()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH, {"a": 7}, 1)
	var loaded: Dictionary = s.load_data()
	assert_eq(int(loaded.get("a", 0)), 7)
	assert_eq(s.data_version(loaded), 1)


func test_reset_data() -> void:
	_cleanup()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH, {"a": 1}, 1)
	s.save_data({"a": 9})
	var reset: Dictionary = s.reset_data()
	assert_eq(int(reset.get("a", 0)), 1)
	assert_eq(int(s.load_data().get("a", 0)), 1)
	_cleanup()


func test_migrate() -> void:
	var s: SaveDataStore = StoreLib.new(TEMP_PATH)
	var data: Dictionary = s.migrate({"a": 5})
	assert_eq(int(data.get("a", 0)), 5)
	assert_true(data.has("_version"))
	var invalid: Dictionary = s.migrate({})
	assert_true(invalid.is_empty() or invalid.has("_version"))


func test_data_version() -> void:
	var s: SaveDataStore = StoreLib.new(TEMP_PATH)
	assert_eq(s.data_version({"_version": 3}), 3)
	assert_eq(s.data_version({}), 0)
	assert_eq(s.data_version(null), 0)


func test_validate() -> void:
	var s: SaveDataStore = StoreLib.new(TEMP_PATH)
	assert_true(s.validate({"_version": 1}))
	assert_false(s.validate({}))
	assert_false(s.validate(null))


func test_delete_save() -> void:
	_cleanup()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH)
	s.save_data({"a": 1})
	assert_true(s.has_save())
	assert_true(s.delete_save())
	assert_false(s.has_save())
	assert_true(s.delete_save())
	_cleanup()


func test_load_data_invalid_json() -> void:
	_cleanup()
	var f: FileAccess = FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	f.store_string("garbage")
	f.close()
	var s: SaveDataStore = StoreLib.new(TEMP_PATH, {"a": 1}, 1)
	var loaded: Dictionary = s.load_data()
	assert_eq(int(loaded.get("a", 0)), 1)
	_cleanup()
