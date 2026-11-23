extends GutTest
## Deterministic fuzz coverage for InputIntent.
## Every invariant runs 240 cases from a fixed seed; no nodes are created.

const Intent = preload("res://scripts/core/input_intent.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240
const CHARS: String = "abcdefghijklmnopqrstuvwxyz_"


func _junk_action(rng: SeededRng) -> String:
	var value: String = ""
	var length: int = rng.next_int(0, 14)
	for i in range(length):
		value += CHARS[rng.next_int(0, CHARS.length() - 1)]
	return value


func test_action_map_keys_are_known_intents() -> void:
	var rng: SeededRng = Rng.new(101)
	var names: Array[String] = Intent.action_names()
	var seen: Dictionary = {}
	for i in range(CASE_COUNT):
		var key: String = String(rng.pick(names))
		var intent: int = Intent.from_action(key)
		assert_true(Intent.ACTION_MAP.has(key))
		assert_true(intent != Intent.Intent.NONE)
		assert_true(intent >= Intent.Intent.NONE and intent <= Intent.Intent.PAUSE)
		seen[key] = true
	assert_eq(seen.size(), names.size())


func test_from_action_returns_known_intents() -> void:
	var rng: SeededRng = Rng.new(202)
	var names: Array[String] = Intent.action_names()
	for i in range(CASE_COUNT):
		var action: String = ""
		if i % 2 == 0:
			action = String(rng.pick(names))
		else:
			action = _junk_action(rng)
		var intent: int = Intent.from_action(action)
		assert_true(intent >= Intent.Intent.NONE and intent <= Intent.Intent.PAUSE)
		if Intent.ACTION_MAP.has(action):
			assert_eq(intent, int(Intent.ACTION_MAP[action]))


func test_to_movement_action_returns_grid_action() -> void:
	var rng: SeededRng = Rng.new(303)
	for i in range(CASE_COUNT):
		var intent: int = rng.next_int(-16, 20)
		var action: int = Intent.to_movement_action(intent)
		assert_true(action >= Movement.Action.NONE and action <= Movement.Action.BACKWARD)
		if Intent.is_movement(intent):
			assert_true(action != Movement.Action.NONE)
		else:
			assert_eq(action, Movement.Action.NONE)


func test_is_movement_matches_movement_action() -> void:
	var rng: SeededRng = Rng.new(404)
	for i in range(CASE_COUNT):
		var intent: int = rng.next_int(-4, 12)
		assert_eq(
			Intent.is_movement(intent),
			Intent.to_movement_action(intent) != Movement.Action.NONE,
		)
