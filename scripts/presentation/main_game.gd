extends Node2D
## Thin presentation adapter around the headless GameSession.
##
## Rules never call into nodes: input becomes an InputIntent, the fixed tick
## drives GameSession, and the views merely render the resulting state.

const FIXED_TICK: float = 1.0 / 60.0
const MAX_FRAME_DELTA: float = 0.25
## One automatic `+z` cell every 45 ticks (~1.3 cells/second at 60 Hz).
const AUTO_FORWARD_TICKS: int = 45
const FIRE_COOLDOWN_TICKS: int = 8

const Session = preload("res://scripts/core/game_session.gd")
const Movement = preload("res://scripts/core/grid_movement.gd")
const Intent = preload("res://scripts/core/input_intent.gd")
const Interpolation = preload("res://scripts/core/interpolation.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")
const HudModelLib = preload("res://scripts/core/hud_model.gd")
const SoundCueLib = preload("res://scripts/core/sound_cue_director.gd")
const AccessibilityLib = preload("res://scripts/core/accessibility_settings.gd")
const SettingsStoreLib = preload("res://scripts/core/settings_store.gd")
const SoundtrackLib = preload("res://scripts/core/soundtrack_director.gd")
const SpacePortLib = preload("res://scripts/core/space_port.gd")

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
	"lanes": [3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
	"altitudes": [0, 1, 2],
	"depth": 5,
	"speed": 3.0,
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
var _previous_cell: Vector3i = Vector3i.ZERO
var _tick_count: int = 0
var _auto_forward_ticks: int = AUTO_FORWARD_TICKS
var _fire_cooldown: int = 0
var _pending_action: int = Movement.Action.NONE
var _last_credit_award: int = 0


func _ready() -> void:
	session = Session.new(null, Rng.new(20261122))
	session.begin_run()
	space_port = SpacePortLib.new()
	session.apply_upgrades(space_port.upgrade_values())
	if not session.load_level("level_01"):
		push_error("Missing authored level_01; gameplay cannot start.")
		return
	session.spawn_wave(_wave_config_for(session.grid), session.level_director.level_index)

	var level: LevelGrid = session.grid
	_previous_cell = session.movement.position
	_auto_forward_ticks = _auto_forward_interval()
	_fire_cooldown = 0
	ship_view.set_visual_cell(Vector3(session.movement.position))
	ship_view.set_facing(session.movement.facing)
	trench_view.setup(level)
	game_camera.configure(0.0, float(level.dimensions().z) + 8.0, 4.0)
	game_camera.follow(Vector3(session.movement.position), 1.0)
	debug_overlay.update_info(0, session.movement.position, 0.0)
	settings.load_dict(settings_store.load_settings())
	get_tree().root.content_scale_factor = settings.ui_scale
	_auto_forward_ticks = _auto_forward_interval()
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
	# Escape is also bound to `pause`, so cancel must win before the pause branch.
	if event.is_action_pressed("ui_cancel"):
		if session != null and session.state.transition(GameStateMachine.Event.QUIT_TO_MENU):
			get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		var event_type: int = GameStateMachine.Event.PAUSE if session.state.is_playing() \
			else GameStateMachine.Event.RESUME
		session.state.transition(event_type)
		screen_overlay.show_for(session.state.state)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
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


func _process(delta: float) -> void:
	if session == null:
		return
	_drain_events()
	battlefield_view.update_effects(delta)
	battlefield_view.render(session)
	if not session.state.is_playing():
		screen_overlay.set_score(
			session.score.score, session.score.high_score, _last_credit_award)
		return
	# Sample input once per frame so a stalled frame cannot move several cells.
	_pending_action = _current_movement_action()
	_accumulator += minf(delta, MAX_FRAME_DELTA)
	while _accumulator >= FIXED_TICK:
		_accumulator -= FIXED_TICK
		_step_once(_pending_action)
		_pending_action = Movement.Action.NONE
		if Input.is_action_pressed("fire") and _fire_cooldown <= 0:
			session.fire()
			_fire_cooldown = FIRE_COOLDOWN_TICKS
		elif _fire_cooldown > 0:
			_fire_cooldown -= 1
	var alpha: float = Interpolation.clamp_alpha(_accumulator / FIXED_TICK)
	var visual: Vector3 = Interpolation.cell_lerp(_previous_cell, session.movement.position, alpha)
	ship_view.set_visual_cell(visual)
	ship_view.set_facing(session.movement.facing)
	var follow_alpha: float = 1.0 if settings.reduced_motion else 0.25
	game_camera.follow(visual, follow_alpha)
	debug_overlay.update_info(_tick_count, session.movement.position, alpha)
	_refresh_hud()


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
		elif event_type == "enemy_fire":
			var payload: Dictionary = event.get("payload", {})
			var from_cell: Vector3i = payload.get("cell", Vector3i.ZERO)
			battlefield_view.add_tracer(
				from_cell,
				Vector3(session.movement.position),
				str(payload.get("pattern", "single")),
				int(payload.get("shots", 1)))
	var resolved: Array[Dictionary] = sound_cues.resolve(events)
	for cue in resolved:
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
	trench_view.setup(level)
	_auto_forward_ticks = _auto_forward_interval()
	game_camera.configure(0.0, float(level.dimensions().z) + 8.0, 4.0)
	session.spawn_wave(_wave_config_for(level), session.level_director.level_index)
	screen_overlay.show_for(session.state.state)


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
	radar_view.render(
		hud_model.radar_blips(session.enemies.snapshot()), session.movement.position)


func _wave_config_for(level: LevelGrid) -> Dictionary:
	## Scale the authored wave to the depth of the current trench.
	var config: Dictionary = WAVE_CONFIG.duplicate(true)
	config["depth"] = maxi(level.dimensions().z - 1, 0)
	return config


func _step_once(action: int) -> void:
	## Advance the simulation one tick; automatic travel keeps the ship on the map.
	_previous_cell = session.movement.position
	_auto_forward_ticks -= 1
	var movement_action: int = action
	if _auto_forward_ticks <= 0:
		_auto_forward_ticks = _auto_forward_interval()
		# Brake cancels one automatic step; strafing and altitude changes still advance.
		movement_action = Movement.Action.NONE if action == Movement.Action.BACKWARD \
			else Movement.Action.FORWARD
	session.tick(FIXED_TICK, movement_action)
	session.update_wave(FIXED_TICK)
	_tick_count += 1


func _auto_forward_interval() -> int:
	## Assist speed slows travel; thruster perks and SpacePort upgrades speed it up.
	var base: float = float(AUTO_FORWARD_TICKS) / maxf(settings.assist_speed, 0.5)
	return clampi(int(round(base)) - session.speed_boost * 6, 12, 90)


func _current_movement_action() -> int:
	## Read one movement action per frame; fire/bomb/mine are handled separately.
	for action_name in Intent.action_names():
		var intent: int = Intent.from_action(action_name)
		if Intent.is_movement(intent) and Input.is_action_pressed(action_name):
			return Intent.to_movement_action(intent)
	return Movement.Action.NONE
