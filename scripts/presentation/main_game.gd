extends Node2D
## Thin presentation adapter around the headless GameSession.
##
## Rules never call into nodes: input becomes an InputIntent, the fixed tick
## drives GameSession, and the views merely render the resulting state.

const FIXED_TICK: float = 1.0 / 60.0
const MAX_FRAME_DELTA: float = 0.25
const SHIP_SMOOTHING_RATE: float = 20.0
## Held steering repeats every N ticks (10 cells/s) instead of every frame
## (60 cells/s), which made the trench impossible to navigate precisely.
const MOVE_REPEAT_TICKS: int = 6
## Sub-frame taps captured in _unhandled_input so quick presses never drop.
const MAX_BUFFERED_MOVES: int = 3

const Session = preload("res://scripts/core/game_session.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const Intent = preload("res://scripts/core/input_intent.gd")
const InterpolationLib = preload("res://scripts/core/interpolation.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const HudModelLib = preload("res://scripts/core/hud_model.gd")
const SoundCueLib = preload("res://scripts/core/sound_cue_director.gd")
const AccessibilityLib = preload("res://scripts/core/accessibility_settings.gd")
const SettingsStoreLib = preload("res://scripts/core/settings_store.gd")
const SoundtrackLib = preload("res://scripts/core/soundtrack_director.gd")
const SpacePortLib = preload("res://scripts/core/space_port.gd")
const InputBindings = preload("res://scripts/presentation/input_bindings.gd")
const AudioUnlock = preload("res://scripts/presentation/audio_unlock.gd")
const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")

const SFX_PATHS: Dictionary = {
	"sfx_bump": "res://assets/audio/sfx/sfx_bump.wav",
	"sfx_damage": "res://assets/audio/sfx/sfx_damage.wav",
	"sfx_enemy_shot": "res://assets/audio/sfx/sfx_enemy_shot.wav",
	"sfx_explosion": "res://assets/audio/sfx/sfx_explosion.wav",
	"sfx_impact": "res://assets/audio/sfx/sfx_impact.wav",
	"sfx_laser": "res://assets/audio/sfx/sfx_laser.wav",
	"sfx_run_end": "res://assets/audio/sfx/sfx_run_end.wav",
	"sfx_spawn": "res://assets/audio/sfx/sfx_spawn.wav",
	"sfx_warning": "res://assets/audio/sfx/sfx_warning.wav",
	"sfx_wave_clear": "res://assets/audio/sfx/sfx_wave_clear.wav",
	"sfx_wave_start": "res://assets/audio/sfx/sfx_wave_start.wav",
}

const WAVE_CONFIG := {
	"count": 5,
	"interval": 1.4,
	"types": ["scout", "scout", "gunner", "escort"],
	"lanes": [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13],
	"altitudes": [0, 1, 2],
	"depth": 5,
	"speed": 1.2,
	"total_waves": 2,
	"clear_bonus": 250,
}

@onready var trench_view: Node2D = $TrenchView
@onready var ship_view: Node2D = $ShipView
@onready var battlefield_view: Node2D = $BattlefieldView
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
var space_port: SpacePort = null
var _accumulator: float = 0.0
var _sfx_cache: Dictionary = {}
var _previous_visual: Vector3 = Vector3.ZERO
var _current_visual: Vector3 = Vector3.ZERO
var _display_cell: Vector3 = Vector3.ZERO
var _tick_count: int = 0
var _move_repeat_countdown: int = 0
var _steer_index: int = 0
var _held_moves: Array[int] = []
var _buffered_moves: Array[int] = []
var _last_credit_award: int = 0
var _soundtrack: SoundtrackDirector = null
var _last_hud_snapshot: Dictionary = {}
var _last_caption_text: String = ""
var _last_radar_cells: Array[Vector3i] = []
var _last_radar_player: Vector3i = Vector3i(-999, -999, -999)
var _last_music_track: String = ""


func _ready() -> void:
	session = Session.new(null, Rng.new(20261122))
	session.begin_run()
	space_port = SpacePortLib.new()
	session.apply_upgrades(space_port.upgrade_values())
	var start_level: String = "level_01"
	if get_tree() != null and get_tree().root.has_meta("klaxxxon_start_level"):
		var requested: String = str(get_tree().root.get_meta("klaxxxon_start_level"))
		if not requested.is_empty():
			start_level = requested
	if not session.load_level(start_level):
		if not session.load_level("level_01"):
			push_error("Missing authored level_01; gameplay cannot start.")
			return
		start_level = "level_01"
	session.spawn_wave(_wave_config_for(session.grid), session.level_director.level_index)

	var level: LevelGrid = session.grid
	var start_visual: Vector3 = _session_visual_cell()
	_previous_visual = start_visual
	_current_visual = start_visual
	_display_cell = start_visual
	ship_view.set_visual_cell(_display_cell)
	ship_view.set_facing(session.movement.facing)
	trench_view.setup(level)
	trench_view.set_theme(session.level_director.current_theme())
	battlefield_view.set_level(level)
	battlefield_view.set_theme(session.level_director.current_theme())
	debug_overlay.update_info(0, session.movement.position, 0.0)

	# Load persisted accessibility preferences and apply them before the first frame.
	settings.load_dict(settings_store.load_settings())
	get_tree().root.content_scale_factor = settings.ui_scale
	InputBindings.apply_remappings(settings)
	session.configure_movement_assist(settings.assist_speed, session.speed_boost)
	sound_cues.set_captions_enabled(settings.captions)
	_apply_palette()
	game_camera.configure(0.0, float(level.dimensions().z) + 8.0, settings.camera_lookahead)
	game_camera.follow(start_visual, 1.0, settings.reduced_motion)
	trench_view.set_parallax(not settings.reduced_motion, start_visual.z)
	battlefield_view.set_reduced_motion(settings.reduced_motion)

	# Per-level or menu-selected score.
	_soundtrack = SoundtrackLib.new()
	_play_level_music(start_level)
	sfx_player.volume_db = linear_to_db(settings.sfx_volume * settings.master_volume)
	sound_cues.set_volume("master", settings.master_volume)
	sound_cues.set_volume("sfx", settings.sfx_volume)
	screen_overlay.show_for(session.state.state)
	_refresh_hud()


func _exit_tree() -> void:
	## Stop and detach streams and cached resources before scene teardown so no
	## AudioStreamPlayback or RefCounted references linger in ObjectDB.
	if music_player != null:
		music_player.stop()
		music_player.stream = null
	if sfx_player != null:
		sfx_player.stop()
		sfx_player.stream = null
	_sfx_cache.clear()
	_last_hud_snapshot.clear()
	_last_radar_cells.clear()
	_buffered_moves.clear()
	_held_moves.clear()
	session = null
	_soundtrack = null
	space_port = null


func _unhandled_input(event: InputEvent) -> void:
	# Browsers suspend WebAudio until the first gesture; unlock on any input.
	AudioUnlock.unlock(music_player)
	if event.is_action_pressed("screenshot"):
		var shot_result: Dictionary = ScreenshotCapture.capture(get_viewport())
		if bool(shot_result.get("ok", false)):
			sound_cues.captions.append("Screenshot saved: %s" % str(shot_result["filename"]))
			_last_caption_text = ""
			_refresh_hud()
		get_viewport().set_input_as_handled()
		return
	# Escape is also bound to `pause`, so cancel must win before the pause branch.
	if event.is_action_pressed("ui_cancel"):
		if session != null and session.state.transition(GameStateMachine.Event.QUIT_TO_MENU):
			get_viewport().set_input_as_handled()
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	if event.is_action_pressed("pause"):
		var event_type: int = GameStateMachine.Event.PAUSE if session.state.is_playing() \
			else GameStateMachine.Event.RESUME
		session.state.transition(event_type)
		screen_overlay.show_for(session.state.state)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart") or event.is_action_pressed("ui_accept"):
		if session.state.state == GameStateMachine.State.GAME_OVER \
				or session.state.state == GameStateMachine.State.VICTORY:
			get_tree().reload_current_scene()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_toggle"):
		debug_overlay.toggle()
		trench_view.set_grid_visible(debug_overlay.show_debug)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("bomb"):
		session.drop_bomb()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("mine"):
		session.drop_mine()
		get_viewport().set_input_as_handled()
	# Buffer discrete steering taps so presses shorter than a frame still move
	# the ship exactly one cell; held keys are sampled per tick with a repeat
	# cadence in _movement_action_for_tick().
	for action_name in Intent.action_names():
		var intent: int = Intent.from_action(action_name)
		if Intent.is_movement(intent) and event.is_action_pressed(action_name):
			if _buffered_moves.size() < MAX_BUFFERED_MOVES:
				_buffered_moves.append(Intent.to_movement_action(intent))


func _process(delta: float) -> void:
	if session == null:
		return
	_drain_events()
	battlefield_view.update_effects(delta)
	var visual: Vector3 = _display_cell
	if not session.state.is_playing():
		_buffered_moves.clear()
		screen_overlay.set_score(
			session.score.score, session.score.high_score, _last_credit_award)
	else:
		# Steering is sampled per tick with a deterministic repeat cadence and
		# sub-frame tap buffering; movement assist, auto-forward and firing
		# cooldown all live in GameSession.
		var fire_held: bool = Input.is_action_pressed("fire")
		_accumulator += minf(delta, MAX_FRAME_DELTA)
		while _accumulator >= FIXED_TICK:
			_accumulator -= FIXED_TICK
			_step_once(fire_held)
		var alpha: float = InterpolationLib.clamp_alpha(_accumulator / FIXED_TICK)
		var target_cell: Vector3 = _previous_visual.lerp(_current_visual, alpha)
		if settings.reduced_motion:
			_display_cell = target_cell
		else:
			var smooth_alpha: float = InterpolationLib.exponential_alpha(
				delta, SHIP_SMOOTHING_RATE)
			var clamped_smooth: float = InterpolationLib.clamp_alpha(smooth_alpha)
			_display_cell = Vector3(
				lerpf(_display_cell.x, target_cell.x, clamped_smooth),
				lerpf(_display_cell.y, target_cell.y, clamped_smooth),
				lerpf(_display_cell.z, target_cell.z, clampf(clamped_smooth * 1.4, 0.0, 1.0)),
			)
		visual = _display_cell
		ship_view.set_visual_cell(visual)
		ship_view.set_facing(session.movement.facing)
		game_camera.follow(visual, delta, settings.reduced_motion)
		trench_view.set_parallax(not settings.reduced_motion, visual.z)
		debug_overlay.update_info(_tick_count, session.movement.position, alpha)
		_refresh_hud()
	# ShipView owns the fighter silhouette at z_index = 3; BattlefieldView owns
	# the contact shadow, depth-sort split and foreground occluders.
	battlefield_view.render(session, visual)


func _session_visual_cell() -> Vector3:
	## Continuous sub-cell forward projection without altering integer logic.
	var cell: Vector3i = session.movement.position
	var sub_z: float = 0.0 if settings.reduced_motion else session.visual_forward_fraction()
	return Vector3(float(cell.x), float(cell.y), float(cell.z) + sub_z)


func _drain_events() -> void:
	## Resolve buffered gameplay events into cues, tracers and level handoff.
	var events: Array[Dictionary] = session.drain_events()
	if events.is_empty():
		return
	for event in events:
		var event_type: String = str(event.get("type", ""))
		if event_type == "space_zone_complete":
			_handoff_level()
		elif event_type == "run_end":
			_last_credit_award = space_port.award_run(session.score.score)
			# Natural death/victory must surface the results overlay; previously
			# only pause/handoff called show_for, leaving a frozen trench.
			screen_overlay.show_for(session.state.state)
		elif event_type == "enemy_fire":
			var payload: Dictionary = event.get("payload", {})
			var from_cell: Vector3i = payload.get("cell", Vector3i.ZERO)
			var target: Vector3 = Vector3(session.movement.position)
			var kind: String = str(payload.get("kind", payload.get("type", "")))
			if kind == "space_bird" or str(payload.get("pattern", "")) == "dive":
				battlefield_view.add_fireball(from_cell, target, int(payload.get("shots", 1)))
			else:
				battlefield_view.add_tracer(
					from_cell, target,
					str(payload.get("pattern", "single")),
					int(payload.get("shots", 1)))
	var resolved: Array[Dictionary] = sound_cues.resolve(events)
	var cue: Dictionary = {}
	for entry in resolved:
		var cue_name: String = str(entry.get("cue", ""))
		if not cue_name.is_empty() and SFX_PATHS.has(cue_name):
			cue = entry
	if not cue.is_empty():
		_play_sfx(str(cue.get("cue", "")), float(cue.get("volume", 0.0)))


func _play_sfx(cue: String, volume: float) -> void:
	## Play one cached effect at the volume resolved from saved settings.
	if cue.is_empty() or not SFX_PATHS.has(cue):
		return
	var stream: AudioStream = _sfx_cache.get(cue)
	if stream == null:
		stream = load(str(SFX_PATHS[cue])) as AudioStream
		_sfx_cache[cue] = stream
	if stream == null:
		return
	sfx_player.stop()
	sfx_player.stream = stream
	sfx_player.volume_db = -80.0 if volume <= 0.001 else linear_to_db(clampf(volume, 0.0, 1.0))
	sfx_player.play()


func _handoff_level() -> void:
	## Move to the next authored level when a space zone is crossed.
	if not session.advance_level():
		session.end_run(true)
		screen_overlay.show_for(session.state.state)
		return
	var level: LevelGrid = session.grid
	var start_visual: Vector3 = _session_visual_cell()
	_previous_visual = start_visual
	_current_visual = start_visual
	_display_cell = start_visual
	trench_view.setup(level)
	trench_view.set_theme(session.level_director.current_theme())
	battlefield_view.set_level(level)
	battlefield_view.set_theme(session.level_director.current_theme())
	session.configure_movement_assist(settings.assist_speed, session.speed_boost)
	game_camera.configure(0.0, float(level.dimensions().z) + 8.0, settings.camera_lookahead)
	var ids: Array[String] = session.level_director.level_ids()
	var level_id: String = ids[session.level_director.level_index] \
		if session.level_director.level_index < ids.size() else "level_01"
	_play_level_music(level_id)
	session.spawn_wave(_wave_config_for(level), session.level_director.level_index)
	screen_overlay.show_for(session.state.state)


func _play_level_music(level_id: String) -> void:
	## Switch music to the user-selected soundtrack or the level's authored score.
	if _soundtrack == null:
		return
	var chosen_id: String = level_id
	if not settings.selected_soundtrack.is_empty() \
			and _soundtrack.has_score(settings.selected_soundtrack):
		chosen_id = settings.selected_soundtrack
	var score_info: Dictionary = _soundtrack.score_for(chosen_id)
	if not score_info.has("track"):
		return
	var track_path: String = str(score_info["track"])
	if track_path == _last_music_track and music_player.playing:
		return
	var stream: AudioStream = load(track_path) as AudioStream
	if stream == null:
		return
	music_player.stop()
	music_player.stream = stream
	music_player.volume_db = _music_volume_db()
	music_player.play()
	_last_music_track = track_path


func _music_volume_db() -> float:
	var linear: float = settings.music_volume * settings.master_volume
	return -80.0 if linear <= 0.001 else linear_to_db(clampf(linear, 0.0, 1.0))


func _apply_palette() -> void:
	## Route the saved palette through the shared lookup for every world view.
	var palette: String = settings.colorblind_palette
	trench_view.set_palette(palette)
	battlefield_view.set_palette(palette)
	if ship_view.has_method("set_palette"):
		ship_view.set_palette(palette)


func _refresh_hud() -> void:
	## Dirty-flagged HUD and radar updates: skip redraws when values are unchanged.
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
	var snap: Dictionary = hud_model.snapshot()
	var caption_text: String = str(sound_cues.captions.back()) \
		if not sound_cues.captions.is_empty() else ""
	if snap != _last_hud_snapshot or caption_text != _last_caption_text:
		_last_hud_snapshot = snap
		_last_caption_text = caption_text
		hud_view.render({
			"score": hud_model.score,
			"score_text": hud_model.score_text(),
			"high_score": hud_model.high_score,
			"combo": hud_model.combo,
			"combo_text": hud_model.combo_text(),
			"multiplier": hud_model.multiplier,
			"shield_ratio": hud_model.shield_ratio(),
			"fuel_ratio": hud_model.fuel_ratio(),
			"wave": hud_model.wave,
			"wave_text": hud_model.wave_text(),
			"total_waves": hud_model.total_waves,
			"enemies_remaining": hud_model.enemies_remaining,
			"status_flags": hud_model.status_flags(),
			"captions": sound_cues.captions,
		})

	var enemy_cells: Array[Vector3i] = []
	for enemy in session.enemies.enemies:
		if enemy.alive:
			enemy_cells.append(enemy.cell)
	var player_cell: Vector3i = session.movement.position
	if enemy_cells != _last_radar_cells or player_cell != _last_radar_player:
		_last_radar_cells = enemy_cells
		_last_radar_player = player_cell
		radar_view.render(
			hud_model.radar_blips(session.enemies.snapshot()), player_cell)


func _wave_config_for(level: LevelGrid) -> Dictionary:
	## Scale the authored wave to the depth of the current trench.
	var config: Dictionary = WAVE_CONFIG.duplicate(true)
	config["depth"] = maxi(level.dimensions().z - 1, 0)
	return config


func _step_once(fire_held: bool) -> void:
	## Advance one deterministic core tick.  Auto-forward, firing cooldown and
	## wave/enemy stepping are all owned by GameSession.
	_previous_visual = _current_visual
	session.step_tick(_movement_action_for_tick(), fire_held)
	_current_visual = _session_visual_cell()
	_tick_count += 1


func _held_movement_actions() -> Array[int]:
	## Every steering action currently held, in stable action-name order.
	var held: Array[int] = []
	for action_name in Intent.action_names():
		var intent: int = Intent.from_action(action_name)
		if Intent.is_movement(intent) and Input.is_action_pressed(action_name):
			held.append(Intent.to_movement_action(intent))
	return held


func _movement_action_for_tick() -> int:
	## Resolve one steering action per tick: buffered taps first, then held keys
	## with an immediate first step and a MOVE_REPEAT_TICKS repeat cadence.
	## Holding two axes (e.g. right + climb) alternates them round-robin so the
	## ship steers diagonally instead of dropping one axis entirely.
	if not _buffered_moves.is_empty():
		_held_moves = _held_movement_actions()
		_move_repeat_countdown = MOVE_REPEAT_TICKS - 1
		_steer_index = 0
		return _buffered_moves.pop_front()
	var held: Array[int] = _held_movement_actions()
	if held.is_empty():
		_held_moves = held
		_move_repeat_countdown = 0
		return Movement.Action.NONE
	if held != _held_moves:
		_held_moves = held
		_move_repeat_countdown = MOVE_REPEAT_TICKS - 1
		_steer_index = 0
		return held[0]
	if _move_repeat_countdown > 0:
		_move_repeat_countdown -= 1
		return Movement.Action.NONE
	_move_repeat_countdown = MOVE_REPEAT_TICKS - 1
	_steer_index = (_steer_index + 1) % held.size()
	return held[_steer_index]
