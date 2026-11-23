extends Node2D
## Thin presentation adapter around the headless GameSession.
##
## Rules never call into nodes: input becomes an InputIntent, the fixed tick
## drives GameSession, and the views merely render the resulting state.

const FIXED_TICK: float = 1.0 / 60.0
const MAX_FRAME_DELTA: float = 0.25
const SHIP_SMOOTHING_RATE: float = 20.0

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
const Palette = preload("res://scripts/presentation/visual_palette.gd")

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
var _display_cell: Vector3 = Vector3.ZERO
var _tick_count: int = 0
var _pending_action: int = Movement.Action.NONE
var _last_credit_award: int = 0
var _soundtrack: SoundtrackDirector = null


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
	_display_cell = Vector3(session.movement.position)
	ship_view.set_visual_cell(_display_cell)
	ship_view.set_facing(session.movement.facing)
	trench_view.setup(level)
	debug_overlay.update_info(0, session.movement.position, 0.0)

	# Load persisted accessibility preferences and apply them before the first frame.
	settings.load_dict(settings_store.load_settings())
	get_tree().root.content_scale_factor = settings.ui_scale
	InputBindings.apply_remappings(settings)
	session.configure_movement_assist(settings.assist_speed, session.speed_boost)
	sound_cues.set_captions_enabled(settings.captions)
	_apply_palette()
	game_camera.configure(0.0, float(level.dimensions().z) + 8.0, settings.camera_lookahead)
	game_camera.follow(Vector3(session.movement.position), 1.0, settings.reduced_motion)
	trench_view.set_parallax(not settings.reduced_motion, float(session.movement.position.z))
	battlefield_view.set_reduced_motion(settings.reduced_motion)

	# Per-level score (the same manifest the menu uses, switched on handoff).
	_soundtrack = SoundtrackLib.new()
	_play_level_music("level_01")
	sfx_player.volume_db = linear_to_db(settings.sfx_volume * settings.master_volume)
	sound_cues.set_volume("master", settings.master_volume)
	sound_cues.set_volume("sfx", settings.sfx_volume)
	screen_overlay.show_for(session.state.state)
	_refresh_hud()


func _exit_tree() -> void:
	## Stop and detach streams before the players are freed at scene handoff.
	## Otherwise AudioStreamPlayback instances linger in ObjectDB as leaks.
	if music_player != null:
		music_player.stop()
		music_player.stream = null
	if sfx_player != null:
		sfx_player.stop()
		sfx_player.stream = null


func _unhandled_input(event: InputEvent) -> void:
	# Browsers suspend WebAudio until the first gesture; unlock on any input.
	AudioUnlock.unlock(music_player)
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


func _process(delta: float) -> void:
	if session == null:
		return
	_drain_events()
	battlefield_view.update_effects(delta)
	var visual: Vector3 = Vector3(session.movement.position)
	if not session.state.is_playing():
		screen_overlay.set_score(
			session.score.score, session.score.high_score, _last_credit_award)
	else:
		# Sample input once per frame so a stalled frame cannot move several cells.
		# Movement assist, auto-forward and firing cooldown all live in GameSession.
		_pending_action = _current_movement_action()
		var fire_held: bool = Input.is_action_pressed("fire")
		_accumulator += minf(delta, MAX_FRAME_DELTA)
		while _accumulator >= FIXED_TICK:
			_accumulator -= FIXED_TICK
			_step_once(_pending_action, fire_held)
			_pending_action = Movement.Action.NONE
		var alpha: float = InterpolationLib.clamp_alpha(_accumulator / FIXED_TICK)
		var target_cell: Vector3 = InterpolationLib.cell_lerp(
			_previous_cell, session.movement.position, alpha)
		if settings.reduced_motion:
			_display_cell = target_cell
		else:
			var smooth_alpha: float = InterpolationLib.exponential_alpha(
				delta, SHIP_SMOOTHING_RATE)
			_display_cell = _display_cell.lerp(
				target_cell, InterpolationLib.clamp_alpha(smooth_alpha))
		visual = _display_cell
		ship_view.set_visual_cell(visual)
		ship_view.set_facing(session.movement.facing)
		game_camera.follow(visual, delta, settings.reduced_motion)
		trench_view.set_parallax(not settings.reduced_motion, visual.z)
		debug_overlay.update_info(_tick_count, session.movement.position, alpha)
		_refresh_hud()
	# ShipView owns the fighter silhouette; the battlefield marker only supplies
	# the contact shadow and a depth-sort anchor, so pass the interpolated cell.
	battlefield_view.render(session, visual)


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
	_previous_cell = session.movement.position
	_display_cell = Vector3(session.movement.position)
	trench_view.setup(level)
	session.configure_movement_assist(settings.assist_speed, session.speed_boost)
	game_camera.configure(0.0, float(level.dimensions().z) + 8.0, settings.camera_lookahead)
	var ids: Array[String] = session.level_director.level_ids()
	var level_id: String = ids[session.level_director.level_index] \
		if session.level_director.level_index < ids.size() else "level_01"
	_play_level_music(level_id)
	session.spawn_wave(_wave_config_for(level), session.level_director.level_index)
	screen_overlay.show_for(session.state.state)


func _play_level_music(level_id: String) -> void:
	## Switch the music stream to the score authored for this level.
	if _soundtrack == null:
		return
	var score_info: Dictionary = _soundtrack.score_for(level_id)
	if not score_info.has("track"):
		return
	var stream: AudioStream = load(str(score_info["track"])) as AudioStream
	if stream == null:
		return
	music_player.stream = stream
	music_player.volume_db = _music_volume_db()
	if not music_player.playing:
		music_player.play()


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


func _step_once(action: int, fire_held: bool) -> void:
	## Advance one deterministic core tick.  Auto-forward, firing cooldown and
	## wave/enemy stepping are all owned by GameSession.
	_previous_cell = session.movement.position
	session.step_tick(action, fire_held)
	_tick_count += 1


func _current_movement_action() -> int:
	## Read one movement action per frame; fire/bomb/mine are handled separately.
	for action_name in Intent.action_names():
		var intent: int = Intent.from_action(action_name)
		if Intent.is_movement(intent) and Input.is_action_pressed(action_name):
			return Intent.to_movement_action(intent)
	return Movement.Action.NONE
