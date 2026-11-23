class_name SpacePort
extends RefCounted
## Pure, persistent upgrade shop for ship enhancements.
##
## Credits are earned from run scores and spent on repeatable, level-capped
## upgrades.  The module owns no nodes; presentation asks for `upgrade_values()`
## and applies those numbers to the active `GameSession`.

const SAVE_PATH: String = "user://spaceport.cfg"
const STARTING_CREDITS: int = 200
const SCORE_PER_CREDIT: int = 50

const CATALOG: Dictionary = {
	"fuel_cell": {
		"name": "FUEL CELL",
		"description": "+20 maximum fuel per level",
		"base_price": 150,
		"price_step": 100,
		"max_level": 3,
	},
	"shield_plating": {
		"name": "SHIELD PLATING",
		"description": "+1 maximum shield per level",
		"base_price": 250,
		"price_step": 200,
		"max_level": 2,
	},
	"laser_capacitor": {
		"name": "LASER CAPACITOR",
		"description": "+1 shot damage per level",
		"base_price": 300,
		"price_step": 250,
		"max_level": 2,
	},
	"thruster_array": {
		"name": "THRUSTER ARRAY",
		"description": "+1 fuel recovered every 10 ticks per level",
		"base_price": 200,
		"price_step": 150,
		"max_level": 2,
	},
}

const StoreLib = preload("res://scripts/core/save_data_store.gd")

var store: SaveDataStore
var credits: int = STARTING_CREDITS
var levels: Dictionary = {}


func _init(store_path: String = SAVE_PATH) -> void:
	store = StoreLib.new(
		store_path,
		{"credits": STARTING_CREDITS, "upgrades": {}},
		1)
	_load()


func catalog() -> Dictionary:
	## Deep copy of the upgrade catalogue so callers cannot mutate prices.
	return (CATALOG as Dictionary).duplicate(true)


func balance() -> int:
	## Currently available credits; never negative.
	return credits


func level_for(id: String) -> int:
	## Owned level for one upgrade id, or 0 for an unknown id.
	if not CATALOG.has(id):
		return 0
	return clampi(int(levels.get(id, 0)), 0, int((CATALOG[id] as Dictionary)["max_level"]))


func price_for(id: String) -> int:
	## Price of the next level, or -1 for unknown or fully upgraded ids.
	if not CATALOG.has(id):
		return -1
	var definition: Dictionary = CATALOG[id]
	var level: int = level_for(id)
	if level >= int(definition["max_level"]):
		return -1
	return int(definition["base_price"]) + level * int(definition["price_step"])


func can_purchase(id: String) -> bool:
	## True when the id is known, not maxed and affordable.
	var price: int = price_for(id)
	return price >= 0 and credits >= price


func purchase(id: String) -> bool:
	## Buy one level when allowed and persist the result.
	if not can_purchase(id):
		return false
	credits -= price_for(id)
	levels[id] = level_for(id) + 1
	_save()
	return true


func award_run(score: int) -> int:
	## Convert a finished run's score into credits and persist them.
	var earned: int = int(maxi(int(score), 0) / float(SCORE_PER_CREDIT))
	if earned <= 0:
		return 0
	credits += earned
	_save()
	return earned


func upgrade_values() -> Dictionary:
	## Numeric upgrade levels consumed by `GameSession.apply_upgrades()`.
	var values: Dictionary = {}
	for id in CATALOG:
		values[id] = level_for(str(id))
	return values


func upgrades() -> Dictionary:
	## Deep copy of all owned upgrade levels.
	var owned: Dictionary = {}
	for id in CATALOG:
		owned[str(id)] = level_for(str(id))
	return owned


func snapshot() -> Dictionary:
	## Deterministic representation used by tests and shop displays.
	return {
		"credits": credits,
		"upgrades": upgrades(),
		"values": upgrade_values(),
	}


func _load() -> void:
	var data: Dictionary = store.load_data()
	credits = maxi(int(data.get("credits", STARTING_CREDITS)), 0)
	levels = {}
	var saved: Variant = data.get("upgrades", {})
	if not saved is Dictionary:
		return
	for id in CATALOG:
		levels[str(id)] = int((saved as Dictionary).get(id, 0))


func _save() -> void:
	store.save_data({"credits": credits, "upgrades": upgrades()})
