extends GutTest
## Unit tests for input action -> intent translation.
## Fuzz companions: test_input_intent_fuzz, test_interpolation_fuzz.

const Intent = preload("res://scripts/core/input_intent.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")


func test_from_action() -> void:
	assert_eq(Intent.from_action("move_left"), Intent.Intent.LEFT)
	assert_eq(Intent.from_action("move_right"), Intent.Intent.RIGHT)
	assert_eq(Intent.from_action("ascend"), Intent.Intent.ASCEND)
	assert_eq(Intent.from_action("descend"), Intent.Intent.DESCEND)
	assert_eq(Intent.from_action("thrust"), Intent.Intent.FORWARD)
	assert_eq(Intent.from_action("brake"), Intent.Intent.BACKWARD)
	assert_eq(Intent.from_action("fire"), Intent.Intent.FIRE)
	assert_eq(Intent.from_action("pause"), Intent.Intent.PAUSE)
	assert_eq(Intent.from_action("climb"), Intent.Intent.NONE)
	assert_eq(Intent.from_action(""), Intent.Intent.NONE)
	assert_eq(Intent.from_action("MOVE_LEFT"), Intent.Intent.NONE)


func test_is_movement() -> void:
	assert_false(Intent.is_movement(Intent.Intent.NONE))
	assert_true(Intent.is_movement(Intent.Intent.LEFT))
	assert_true(Intent.is_movement(Intent.Intent.RIGHT))
	assert_true(Intent.is_movement(Intent.Intent.ASCEND))
	assert_true(Intent.is_movement(Intent.Intent.DESCEND))
	assert_true(Intent.is_movement(Intent.Intent.FORWARD))
	assert_true(Intent.is_movement(Intent.Intent.BACKWARD))
	assert_false(Intent.is_movement(Intent.Intent.FIRE))
	assert_false(Intent.is_movement(Intent.Intent.PAUSE))
	assert_false(Intent.is_movement(-1))
	assert_false(Intent.is_movement(99))


func test_to_movement_action() -> void:
	assert_eq(Intent.to_movement_action(Intent.Intent.NONE), Movement.Action.NONE)
	assert_eq(Intent.to_movement_action(Intent.Intent.LEFT), Movement.Action.LEFT)
	assert_eq(Intent.to_movement_action(Intent.Intent.RIGHT), Movement.Action.RIGHT)
	assert_eq(Intent.to_movement_action(Intent.Intent.ASCEND), Movement.Action.ASCEND)
	assert_eq(Intent.to_movement_action(Intent.Intent.DESCEND), Movement.Action.DESCEND)
	assert_eq(Intent.to_movement_action(Intent.Intent.FORWARD), Movement.Action.FORWARD)
	assert_eq(Intent.to_movement_action(Intent.Intent.BACKWARD), Movement.Action.BACKWARD)
	assert_eq(Intent.to_movement_action(Intent.Intent.FIRE), Movement.Action.NONE)
	assert_eq(Intent.to_movement_action(Intent.Intent.PAUSE), Movement.Action.NONE)
	assert_eq(Intent.to_movement_action(-5), Movement.Action.NONE)
	assert_eq(Intent.to_movement_action(42), Movement.Action.NONE)


func test_action_names() -> void:
	var names: Array[String] = Intent.action_names()
	var expected: Array[String] = [
		"ascend",
		"bomb",
		"brake",
		"descend",
		"fire",
		"mine",
		"move_left",
		"move_right",
		"pause",
		"thrust",
	]
	assert_eq(names, expected)
	assert_eq(names.size(), Intent.ACTION_MAP.size())
	for action_name in names:
		assert_true(Intent.ACTION_MAP.has(action_name))
		assert_true(Intent.from_action(action_name) != Intent.Intent.NONE)
