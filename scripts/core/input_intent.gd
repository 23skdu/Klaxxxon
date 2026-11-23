class_name InputIntent
extends RefCounted
## Translation layer between input-map actions and simulation intents.
##
## Unknown actions collapse to NONE.  The movement intents deliberately share
## their numeric values with GridMovement.Action, but conversion still goes
## through an explicit mapping so the two enums can evolve independently.

const Movement = preload("res://scripts/core/grid_movement.gd")

enum Intent { NONE, LEFT, RIGHT, ASCEND, DESCEND, FORWARD, BACKWARD, FIRE, PAUSE, BOMB, MINE }

const ACTION_MAP: Dictionary = {
	"move_left": Intent.LEFT,
	"move_right": Intent.RIGHT,
	"ascend": Intent.ASCEND,
	"descend": Intent.DESCEND,
	"thrust": Intent.FORWARD,
	"brake": Intent.BACKWARD,
	"fire": Intent.FIRE,
	"pause": Intent.PAUSE,
	"bomb": Intent.BOMB,
	"mine": Intent.MINE,
}


static func from_action(action: String) -> int:
	## Return the intent for a configured input action, or NONE if unknown.
	return int(ACTION_MAP.get(action, Intent.NONE))


static func is_movement(intent: int) -> bool:
	## Only the six discrete grid moves count as movement.
	match intent:
		Intent.LEFT, Intent.RIGHT, Intent.ASCEND, Intent.DESCEND, Intent.FORWARD, Intent.BACKWARD:
			return true
		_:
			return false


static func to_movement_action(intent: int) -> int:
	## Convert a movement intent to a GridMovement.Action; everything else is NONE.
	match intent:
		Intent.LEFT:
			return Movement.Action.LEFT
		Intent.RIGHT:
			return Movement.Action.RIGHT
		Intent.ASCEND:
			return Movement.Action.ASCEND
		Intent.DESCEND:
			return Movement.Action.DESCEND
		Intent.FORWARD:
			return Movement.Action.FORWARD
		Intent.BACKWARD:
			return Movement.Action.BACKWARD
		_:
			return Movement.Action.NONE


static func action_names() -> Array[String]:
	## Sorted list of input-map actions understood by from_action().
	var names: Array[String] = []
	for key in ACTION_MAP.keys():
		names.append(str(key))
	names.sort()
	return names
