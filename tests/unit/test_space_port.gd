extends GutTest
## Unit tests for the persistent SpacePort upgrade shop.

const SpacePortLib = preload("res://scripts/core/space_port.gd")
const SaveDataStoreLib = preload("res://scripts/core/save_data_store.gd")

const TEMP_PATH: String = "/tmp/opencode/klaxxxon_space_port_test.cfg"


func _port() -> SpacePort:
	var s: SaveDataStore = SaveDataStoreLib.new(TEMP_PATH)
	s.delete_save()
	return SpacePortLib.new(TEMP_PATH)


func _cleanup() -> void:
	var s: SaveDataStore = SaveDataStoreLib.new(TEMP_PATH)
	s.delete_save()


func test_catalog() -> void:
	var port: SpacePort = _port()
	var catalog: Dictionary = port.catalog()
	assert_true(catalog.has("fuel_cell"))
	assert_true(catalog.has("shield_plating"))
	assert_true(catalog.has("laser_capacitor"))
	assert_true(catalog.has("thruster_array"))
	catalog.clear()
	assert_true(port.catalog().has("fuel_cell"))
	_cleanup()


func test_balance() -> void:
	var port: SpacePort = _port()
	assert_eq(port.balance(), SpacePortLib.STARTING_CREDITS)
	_cleanup()


func test_level_for() -> void:
	var port: SpacePort = _port()
	assert_eq(port.level_for("fuel_cell"), 0)
	assert_eq(port.level_for("unknown"), 0)
	assert_true(port.purchase("fuel_cell"))
	assert_eq(port.level_for("fuel_cell"), 1)
	_cleanup()


func test_price_for() -> void:
	var port: SpacePort = _port()
	assert_eq(port.price_for("fuel_cell"), 150)
	assert_eq(port.price_for("unknown"), -1)
	assert_true(port.purchase("fuel_cell"))
	assert_eq(port.price_for("fuel_cell"), 250)
	port.award_run(100000)
	for i in range(2):
		assert_true(port.purchase("fuel_cell"))
	assert_eq(port.price_for("fuel_cell"), -1)
	_cleanup()


func test_can_purchase() -> void:
	var port: SpacePort = _port()
	assert_true(port.can_purchase("fuel_cell"))
	assert_false(port.can_purchase("unknown"))
	assert_true(port.purchase("fuel_cell"))
	assert_false(port.can_purchase("fuel_cell"))
	port.award_run(20000)
	assert_true(port.can_purchase("fuel_cell"))
	_cleanup()


func test_purchase() -> void:
	var port: SpacePort = _port()
	var starting: int = port.balance()
	assert_false(port.purchase("missing"))
	assert_eq(port.balance(), starting)
	assert_true(port.purchase("fuel_cell"))
	assert_eq(port.balance(), starting - 150)
	assert_eq(port.level_for("fuel_cell"), 1)
	port.award_run(20000)
	assert_true(port.purchase("shield_plating"))
	assert_false(port.purchase("shield_plating"))
	var reloaded: SpacePort = SpacePortLib.new(TEMP_PATH)
	assert_eq(reloaded.balance(), port.balance())
	assert_eq(reloaded.level_for("fuel_cell"), 1)
	assert_eq(reloaded.level_for("shield_plating"), 1)
	_cleanup()


func test_award_run() -> void:
	var port: SpacePort = _port()
	var starting: int = port.balance()
	assert_eq(port.award_run(49), 0)
	assert_eq(port.award_run(-100), 0)
	assert_eq(port.balance(), starting)
	assert_eq(port.award_run(150), 3)
	assert_eq(port.balance(), starting + 3)
	var reloaded: SpacePort = SpacePortLib.new(TEMP_PATH)
	assert_eq(reloaded.balance(), starting + 3)
	_cleanup()


func test_upgrade_values() -> void:
	var port: SpacePort = _port()
	var values: Dictionary = port.upgrade_values()
	assert_eq(values.size(), 4)
	for value in values.values():
		assert_eq(value, 0)
	port.award_run(100000)
	for id in port.catalog():
		assert_true(port.purchase(str(id)))
	values = port.upgrade_values()
	assert_eq(values["fuel_cell"], 1)
	assert_eq(values["shield_plating"], 1)
	assert_eq(values["laser_capacitor"], 1)
	assert_eq(values["thruster_array"], 1)
	_cleanup()


func test_upgrades() -> void:
	var port: SpacePort = _port()
	assert_true(port.upgrade_values().has("fuel_cell"))
	assert_true(port.purchase("fuel_cell"))
	var owned: Dictionary = port.upgrades()
	assert_eq(owned["fuel_cell"], 1)
	owned.clear()
	assert_eq(port.upgrades()["fuel_cell"], 1)
	_cleanup()


func test_snapshot() -> void:
	var port: SpacePort = _port()
	var data: Dictionary = port.snapshot()
	assert_eq(data["credits"], SpacePortLib.STARTING_CREDITS)
	assert_true(data.has("upgrades"))
	assert_true(data.has("values"))
	_cleanup()
