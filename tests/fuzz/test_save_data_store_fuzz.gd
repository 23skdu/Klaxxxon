extends GutTest
## Seeded fuzz coverage for SaveDataStore.

const StoreLib = preload("res://scripts/core/save_data_store.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 120

func test_save_data_store_fuzz_round_trip() -> void:
	var rng: SeededRng = Rng.new(20261126)
	var path: String = "/tmp/opencode/fuzz_save.cfg"
	for case in range(CASE_COUNT):
		var store: SaveDataStore = StoreLib.new(path, {"n": 0}, 1)
		var value: int = rng.next_int(-100, 100)
		store.save_data({"n": value})
		var loaded: Dictionary = store.load_data()
		assert_eq(int(loaded.get("n", 0)), value, "case %d round trip" % case)
		assert_eq(StoreLib.new(path).data_version(loaded), 1, "case %d version" % case)
		store.delete_save()


func test_save_data_store_fuzz_validate_migrate() -> void:
	var rng: SeededRng = Rng.new(999002)
	var store: SaveDataStore = StoreLib.new("/tmp/opencode/fuzz_save2.cfg", {"n": 0}, 2)
	for case in range(CASE_COUNT):
		var v: int = rng.next_int(1, 5)
		var data: Dictionary = {"_version": v, "n": rng.next_int(0, 10)}
		var migrated: Dictionary = store.migrate(data)
		assert_true(store.validate(migrated), "case %d validate" % case)
		assert_eq(store.data_version(migrated), v, "case %d version preserved" % case)
	store.delete_save()
