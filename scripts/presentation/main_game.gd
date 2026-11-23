extends Node2D
## Thin presentation adapter around the headless GameSession.
##
## Rules never call into nodes: input becomes an InputIntent, the fixed tick
## drives GameSession, and the views merely render the resulting state.

const FIXED_TICK: float = 1.0 / 60.0
const MAX_FRAME_DELTA: float = 0.25

const Session = preload("res://scripts/core/game_session.gd")
const Intent = preload("res://scripts/core/input_intent.gd")
const Interpolation = preload("res://scripts/core/interpolation.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const Level = preload("res://scripts/core/level_grid.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const WAVE_CONFIG := {
	"count": 12,
	"interval": 1.5,
	"types": ["scout", "gunner"],
	"lanes": [0, 1, 2, 3, 4],
	"altitudes": [0, 1, 2],
	"speed": 4.0,
}

@onready var trench_view: Node2D = $TrenchView
@onready var ship_view: Node2D = $ShipView
@onready var game_camera: Camera2D = $GameCamera
@onready var debug_overlay: Node2D = $DebugOverlay

var session: GameSession
var _accumulator: float = 0.0
var _previous_cell: Vector3i = Vector3i.ZERO
var _tick_count: int = 0
var _spawn_count: int = 0


func _ready() -> void:
	var level: LevelGrid = _make_demo_level()
	session = Session.new(level, Rng.new(20261122))
	session.begin_run()
	session.waves.start_wave(WAVE_CONFIG, 0)

	trench_view.setup(level)
	game_camera.configure(0.0, float(level.dimensions().z) + 8.0, 4.0)
	debug_overlay.update_info(0, session.movement.position, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		var event_type: int = GameStateMachine.Event.PAUSE if session.state.is_playing() \
			else GameStateMachine.Event.RESUME
		session.state.transition(event_type)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_toggle"):
		debug_overlay.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("fire"):
		session.fire()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if session == null or not session.state.is_playing():
		return
	_accumulator += minf(delta, MAX_FRAME_DELTA)
	while _accumulator >= FIXED_TICK:
		_accumulator -= FIXED_TICK
		_step_once(_current_movement_action())
	var alpha: float = Interpolation.clamp_alpha(_accumulator / FIXED_TICK)
	var visual: Vector3 = Interpolation.cell_lerp(_previous_cell, session.movement.position, alpha)
	ship_view.set_visual_cell(visual)
	ship_view.set_facing(session.movement.facing)
	game_camera.follow(visual, 0.25)
	debug_overlay.update_info(_tick_count, session.movement.position, alpha)


func _step_once(action: int) -> void:
	_previous_cell = session.movement.position
	session.tick(FIXED_TICK, action)
	_spawn_count += session.waves.update(FIXED_TICK).size()
	_tick_count += 1


func _current_movement_action() -> int:
	var intent: int = Intent.Intent.NONE
	for action_name in Intent.action_names():
		if Input.is_action_pressed(action_name):
			intent = Intent.from_action(action_name)
			break
	return Intent.to_movement_action(intent)


func _make_demo_level() -> LevelGrid:
	## Small playable trench: five lanes, three altitudes, eight slices deep.
	var layers: Array = []
	for z in range(12):
		var rows: Array[String] = []
		for y in range(3):
			var row: String = "....."
			if y == 0 and z % 3 == 2:
				row = "..#.."
			rows.append(row)
		layers.append(rows)
	return Level.from_ascii(layers)
