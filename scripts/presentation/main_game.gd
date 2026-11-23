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
const HudModelLib = preload("res://scripts/core/hud_model.gd")
const SoundCueLib = preload("res://scripts/core/sound_cue_director.gd")
const AccessibilityLib = preload("res://scripts/core/accessibility_settings.gd")
const SettingsStoreLib = preload("res://scripts/core/settings_store.gd")
const SoundtrackLib = preload("res://scripts/core/soundtrack_director.gd")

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
@onready var hud_view: Control = $HudLayer/HudView
@onready var radar_view: Control = $HudLayer/HudView/RadarView
@onready var screen_overlay: Control = $OverlayLayer/ScreenOverlay
@onready var music_player: AudioStreamPlayer = $AudioLayer/MusicPlayer
@onready var sfx_player: AudioStreamPlayer = $AudioLayer/SfxPlayer

var session: GameSession
var hud_model: HudModel = HudModelLib.new()
var sound_cues: SoundCueDirector = SoundCueLib.new()
var settings: AccessibilitySettings = AccessibilityLib.new()
var settings_store: SettingsStore = SettingsStoreLib.new()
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
	settings.load_dict(settings_store.load_settings())
	sound_cues.set_captions_enabled(settings.captions)
	# Per-level score.
	var soundtrack: SoundtrackDirector = SoundtrackLib.new()
	var score_info: Dictionary = soundtrack.score_for("level_01")
	if score_info.has("track"):
		var stream: AudioStream = load(str(score_info["track"])) as AudioStream
		if stream != null:
			music_player.stream = stream
			music_player.volume_db = linear_to_db(settings.music_volume * settings.master_volume)
			music_player.play()
	sfx_player.volume_db = linear_to_db(settings.sfx_volume * settings.master_volume)
	sound_cues.set_volume("master", settings.master_volume)
	sound_cues.set_volume("sfx", settings.sfx_volume)
	screen_overlay.show_for(session.state.state)
	_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		var event_type: int = GameStateMachine.Event.PAUSE if session.state.is_playing() \
			else GameStateMachine.Event.RESUME
		session.state.transition(event_type)
		screen_overlay.show_for(session.state.state)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
		if session.state.transition(GameStateMachine.Event.RESTART):
			screen_overlay.show_for(session.state.state)
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if session.state.transition(GameStateMachine.Event.QUIT_TO_MENU):
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_toggle"):
		debug_overlay.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("fire"):
		session.fire()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("bomb"):
		session.drop_bomb()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("mine"):
		session.drop_mine()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if session == null:
		return
	_drain_events()
	if not session.state.is_playing():
		screen_overlay.set_score(session.score.score, session.score.high_score)
		return
	_accumulator += minf(delta, MAX_FRAME_DELTA)
	while _accumulator >= FIXED_TICK:
		_accumulator -= FIXED_TICK
		_step_once(_current_movement_action())
	var alpha: float = Interpolation.clamp_alpha(_accumulator / FIXED_TICK)
	var visual: Vector3 = Interpolation.cell_lerp(_previous_cell, session.movement.position, alpha)
	ship_view.set_visual_cell(visual)
	ship_view.set_facing(session.movement.facing)
	var follow_alpha: float = 1.0 if settings.reduced_motion else 0.25
	game_camera.follow(visual, follow_alpha)
	debug_overlay.update_info(_tick_count, session.movement.position, alpha)
	_refresh_hud()


func _drain_events() -> void:
	## Resolve buffered gameplay events into cues and on-screen captions.
	var events: Array[Dictionary] = session.drain_events()
	if not events.is_empty():
		sound_cues.resolve(events)


func _refresh_hud() -> void:
	## Feed the HUD a read-only snapshot; views never mutate gameplay state.
	hud_model.update({
		"score": session.score.score,
		"high_score": session.score.high_score,
		"combo": session.score.combo,
		"multiplier": session.score.multiplier,
		"shield": session.resources.shield,
		"max_shield": session.resources.max_shield,
		"fuel": session.resources.fuel,
		"max_fuel": session.resources.max_fuel,
		"wave": session.waves.wave_index,
		"total_waves": session.total_waves,
		"enemies_remaining": session.enemies.alive_count(),
	})
	hud_view.render({
		"score": hud_model.score,
		"high_score": hud_model.high_score,
		"combo": hud_model.combo,
		"multiplier": hud_model.multiplier,
		"shield_ratio": hud_model.shield_ratio(),
		"fuel_ratio": hud_model.fuel_ratio(),
		"wave": hud_model.wave,
		"total_waves": hud_model.total_waves,
		"enemies_remaining": hud_model.enemies_remaining,
		"status_flags": hud_model.status_flags(),
		"captions": sound_cues.captions,
	})
	radar_view.render(hud_model.radar_blips(session.enemies.snapshot()))


func _step_once(action: int) -> void:
	_previous_cell = session.movement.position
	session.tick(FIXED_TICK, action)
	session.update_wave(FIXED_TICK)
	_spawn_count = session.enemies.alive_count()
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
