extends GutTest
## Unit tests for the gameplay state machine.

const Machine = preload("res://scripts/core/game_state_machine.gd")


func test_can_transition() -> void:
	var fsm: GameStateMachine = Machine.new()
	assert_true(fsm.can_transition(GameStateMachine.Event.START))
	assert_false(fsm.can_transition(GameStateMachine.Event.DIE))
	assert_false(fsm.can_transition(999))
	assert_true(fsm.transition(GameStateMachine.Event.START))
	assert_true(fsm.transition(GameStateMachine.Event.START))
	assert_true(fsm.can_transition(GameStateMachine.Event.PAUSE))
	assert_false(fsm.can_transition(GameStateMachine.Event.RESUME))


func test_transition() -> void:
	var fsm: GameStateMachine = Machine.new()
	for state in GameStateMachine.TRANSITIONS.keys():
		for event in GameStateMachine.Event.values():
			var options: Dictionary = GameStateMachine.TRANSITIONS[state]
			fsm.state = state
			var expected: bool = options.has(event)
			assert_eq(fsm.transition(event), expected)
			if expected:
				assert_eq(fsm.state, options[event])
			else:
				assert_eq(fsm.state, state)
	fsm.state = GameStateMachine.State.PLAYING
	assert_true(fsm.transition(GameStateMachine.Event.QUIT_TO_MENU))
	assert_eq(fsm.state, GameStateMachine.State.MENU)


func test_is_playing() -> void:
	var fsm: GameStateMachine = Machine.new()
	assert_false(fsm.is_playing())
	fsm.transition(GameStateMachine.Event.START)
	fsm.transition(GameStateMachine.Event.START)
	assert_true(fsm.is_playing())
	fsm.transition(GameStateMachine.Event.PAUSE)
	assert_false(fsm.is_playing())


func test_reset() -> void:
	var fsm: GameStateMachine = Machine.new()
	fsm.transition(GameStateMachine.Event.START)
	fsm.transition(GameStateMachine.Event.START)
	assert_eq(fsm.state, GameStateMachine.State.PLAYING)
	fsm.reset()
	assert_eq(fsm.state, GameStateMachine.State.BOOT)
