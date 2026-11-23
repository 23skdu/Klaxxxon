extends GutTest
## Seeded fuzz coverage for SettingsStore.

const StoreLib = preload("res://scripts/core/settings_store.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 120

func test_settings_store_fuzz_round_trip() -> void:
	var rng: SeededRng = Rng.new(20261123)
	var path: String = "/tmp/opencode/fuzz_settings.json"
	for case in range(CASE_COUNT):
		var store: SettingsStore = StoreLib.new(path, {"a": 0, "b": "x"})
		var value: int = rng.next_int(-100, 100)
		store.save_settings({"a": value, "b": "y"})
		var loaded: Dictionary = store.load_settings()
		assert_eq(loaded.get("a", null), value, "case %d round trip" % case)
		assert_eq(loaded.get("b", null), "y", "case %d round trip b" % case)
		store.delete_store()


func test_settings_store_fuzz_merge_and_get() -> void:
	var rng: SeededRng = Rng.new(999001)
	var store: SettingsStore = StoreLib.new("/tmp/opencode/fuzz_settings2.json", {"n": 0, "s": "d"})
	for case in range(CASE_COUNT):
		var saved: Dictionary = {"n": rng.next_int(-50, 50)}
		var merged: Dictionary = store.merge_with_defaults(saved)
		assert_eq(merged["n"], saved["n"], "case %d merge" % case)
		assert_eq(merged["s"], "d", "case %d default preserved" % case)
		assert_eq(store.get_value(merged, "n"), saved["n"], "case %d get" % case)
		assert_eq(store.get_value(merged, "missing", 7), 7, "case %d fallback" % case)
		var updated: Dictionary = store.set_value(merged, "n", 999)
		assert_eq(updated["n"], 999, "case %d set" % case)
		assert_eq(merged["n"], saved["n"], "case %d immutable" % case)
	store.delete_store()


func test_settings_store_fuzz_delete() -> void:
	var rng: SeededRng = Rng.new(777)
	var path: String = "/tmp/opencode/fuzz_settings3.json"
	var store: SettingsStore = StoreLib.new(path)
	for case in range(CASE_COUNT):
		store.save_settings({"v": case})
		assert_true(store.exists(), "case %d exists" % case)
		assert_true(store.delete_store(), "case %d delete" % case)
		assert_false(store.exists(), "case %d gone" % case)
