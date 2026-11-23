class_name GameStateMachine
extends RefCounted
## Explicit finite state machine for the application/game flow.
##
## Illegal transitions are rejected rather than silently ignored, so UI and
## simulation code can trust that `state` is always meaningful.

enum State { BOOT, MENU, PLAYING, PAUSED, GAME_OVER, VICTORY }
enum Event { START, PAUSE, RESUME, DIE, WIN, RESTART, QUIT_TO_MENU }

const TRANSITIONS: Dictionary = {
	State.BOOT: {Event.START: State.MENU},
	State.MENU: {Event.START: State.PLAYING},
	State.PLAYING: {
		Event.PAUSE: State.PAUSED,
		Event.DIE: State.GAME_OVER,
		Event.WIN: State.VICTORY,
		Event.QUIT_TO_MENU: State.MENU,
	},
	State.PAUSED: {
		Event.RESUME: State.PLAYING,
		Event.QUIT_TO_MENU: State.MENU,
	},
	State.GAME_OVER: {
		Event.RESTART: State.PLAYING,
		Event.QUIT_TO_MENU: State.MENU,
	},
	State.VICTORY: {
		Event.RESTART: State.PLAYING,
		Event.QUIT_TO_MENU: State.MENU,
	},
}

var state: int = State.BOOT


func can_transition(event: int) -> bool:
	var options: Dictionary = TRANSITIONS.get(state, {})
	return options.has(event)


func transition(event: int) -> bool:
	## Apply `event` when legal.  Returns whether the state changed.
	if not can_transition(event):
		return false
	state = TRANSITIONS[state][event]
	return true


func is_playing() -> bool:
	return state == State.PLAYING


func reset() -> void:
	## Return to the boot state (e.g. when the scene is reloaded).
	state = State.BOOT
