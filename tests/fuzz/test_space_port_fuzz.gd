extends GutTest
## Seeded fuzz coverage for SpacePort credits, prices and level caps.

const SpacePortLib = preload("res://scripts/core/space_port.gd")
const SaveDataStoreLib = preload("res://scripts/core/save_data_store.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 200
const TEMP_PATH: String = "/tmp/opencode/klaxxxon_space_port_fuzz.cfg"


func _cleanup() -> void:
	var s: SaveDataStore = SaveDataStoreLib.new(TEMP_PATH)
	s.delete_save()


func _definition(port: SpacePort, id: String) -> Dictionary:
	var catalog: Dictionary = port.catalog()
	return catalog[id]


func test_space_port_fuzz() -> void:
	_cleanup()
	var rng: SeededRng = Rng.new(20261123)
	var port: SpacePort = SpacePortLib.new(TEMP_PATH)
	var failures: Array[String] = []
	assert_eq(port.balance(), SpacePortLib.STARTING_CREDITS)
	var ids: Array = port.catalog().keys()

	for case in range(CASE_COUNT):
		port.award_run(rng.next_int(0, 20000))
		var before_credits: int = port.balance()
		var id: String = str(ids[rng.next_int(0, ids.size() - 1)])
		var max_level: int = int(_definition(port, id)["max_level"])
		var level_before: int = port.level_for(id)
		var price: int = port.price_for(id)
		var bought: bool = port.purchase(id)
		if bought:
			if port.level_for(id) != level_before + 1:
				failures.append("case %d: level did not increment" % case)
			if port.balance() != before_credits - price:
				failures.append("case %d: wrong debit" % case)
		elif not (level_before >= max_level or before_credits < price):
			failures.append("case %d: unexpected refusal" % case)
		if port.level_for(id) > max_level:
			failures.append("case %d: level cap exceeded" % case)
		if port.balance() < 0:
			failures.append("case %d: negative balance" % case)

	for value in port.upgrade_values().values():
		if int(value) < 0:
			failures.append("negative upgrade value")
	var reloaded: SpacePort = SpacePortLib.new(TEMP_PATH)
	if reloaded.balance() != port.balance() or reloaded.upgrades() != port.upgrades():
		failures.append("save round trip mismatch")
	assert_eq(failures, [])
	_cleanup()
