extends Control
## Arcade-style main menu with interactive soundtrack selector.
##
## The high-resolution SVG logo doubles as a full-screen backdrop: it carries the
## chrome lettering, a stylized isometric trench and the Klaxxxon fighter.  The
## menu adds a pulsing launch prompt and a clickable / keyboard / gamepad
## soundtrack picker covering Auto plus all 8 generated scores.

const GAME_SCENE: String = "res://scenes/main.tscn"

const AccessibilityLib = preload("res://scripts/core/accessibility_settings.gd")
const SettingsStoreLib = preload("res://scripts/core/settings_store.gd")
const SoundtrackLib = preload("res://scripts/core/soundtrack_director.gd")
const LevelDirectorLib = preload("res://scripts/core/level_director.gd")
const InputBindings = preload("res://scripts/presentation/input_bindings.gd")
const AudioUnlock = preload("res://scripts/presentation/audio_unlock.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")
const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")

@onready var background: TextureRect = $Background
@onready var start_prompt: Label = $StartPrompt

var settings: AccessibilitySettings
var settings_store: SettingsStore
var soundtrack: SoundtrackDirector
var level_director: LevelDirector
var menu_music: AudioStreamPlayer

var _elapsed: float = 0.0
var _selected_level_id: String = "level_01"
var _version_label: Label
var _level_label: Label
var _track_label: Label
var _prev_button: Button
var _next_button: Button


func _ready() -> void:
	settings_store = SettingsStoreLib.new()
	settings = AccessibilityLib.new()
	settings.load_dict(settings_store.load_settings())
	soundtrack = SoundtrackLib.new()
	level_director = LevelDirectorLib.new()
	if get_tree() != null and get_tree().root.has_meta("klaxxxon_start_level"):
		var prev_level: String = str(get_tree().root.get_meta("klaxxxon_start_level"))
		if level_director.level_ids().has(prev_level):
			_selected_level_id = prev_level
	_apply_settings()

	# The raster backdrop contains the title and art in one texture, so the
	# lettering is present on the first frame the background is drawn.
	start_prompt.text = "ENTER  LAUNCH   |   F12  SCREENSHOT\nS  SETTINGS   |   U  SPACEPORT   |   L  SECTOR\nLEFT / RIGHT  SOUNDTRACK"

	_add_level_selector()
	_add_soundtrack_selector()

	_version_label = Label.new()
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_version_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_version_label.offset_top = -22.0
	_version_label.offset_bottom = 0.0
	_version_label.add_theme_font_size_override("font_size", 10)
	add_child(_version_label)
	_version_label.text = _build_info_text()
	_refresh_level_ui()
	_refresh_soundtrack_ui()


func _add_level_selector() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 100.0
	panel.offset_right = -100.0
	panel.offset_top = -98.0
	panel.offset_bottom = -68.0
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.03, 0.12, 0.86)
	style.border_color = Color(1.0, 0.52, 0.22, 0.85)
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)

	var prev_lvl: Button = Button.new()
	prev_lvl.text = "<"
	prev_lvl.custom_minimum_size = Vector2(32.0, 0.0)
	prev_lvl.focus_mode = Control.FOCUS_NONE
	prev_lvl.pressed.connect(cycle_level.bind(-1))
	row.add_child(prev_lvl)

	_level_label = Label.new()
	_level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 11)
	row.add_child(_level_label)

	var next_lvl: Button = Button.new()
	next_lvl.text = ">"
	next_lvl.custom_minimum_size = Vector2(32.0, 0.0)
	next_lvl.focus_mode = Control.FOCUS_NONE
	next_lvl.pressed.connect(cycle_level.bind(1))
	row.add_child(next_lvl)


func cycle_level(step: int = 1) -> void:
	## Step through authored sectors (including level_03 Magma Rift / Volcanoes).
	if level_director == null:
		return
	var ids: Array[String] = level_director.level_ids()
	if ids.is_empty():
		return
	var idx: int = ids.find(_selected_level_id)
	if idx < 0:
		idx = 0
	var next_idx: int = posmod(idx + step, ids.size())
	_selected_level_id = ids[next_idx]
	if get_tree() != null:
		get_tree().root.set_meta("klaxxxon_start_level", _selected_level_id)
	_refresh_level_ui()


func _refresh_level_ui() -> void:
	if _level_label == null or level_director == null:
		return
	var ids: Array[String] = level_director.level_ids()
	var idx: int = maxi(ids.find(_selected_level_id), 0)
	var info: Dictionary = LevelDirectorLib.LEVELS.get(_selected_level_id, {})
	var level_name: String = str(info.get("name", _selected_level_id)).to_upper()
	var tag: String = " [VOLCANO]" if str(info.get("theme", "trench")) == "volcanic" else ""
	_level_label.text = "SECTOR %d/%d: %s%s" % [idx + 1, ids.size(), level_name, tag]


func _add_soundtrack_selector() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 100.0
	panel.offset_right = -100.0
	panel.offset_top = -64.0
	panel.offset_bottom = -30.0
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.05, 0.14, 0.86)
	style.border_color = Color(0.25, 0.82, 0.96, 0.85)
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)

	_prev_button = Button.new()
	_prev_button.text = "<"
	_prev_button.custom_minimum_size = Vector2(32.0, 0.0)
	_prev_button.focus_mode = Control.FOCUS_NONE
	_prev_button.pressed.connect(cycle_soundtrack.bind(-1))
	row.add_child(_prev_button)

	_track_label = Label.new()
	_track_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_track_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_track_label.add_theme_font_size_override("font_size", 12)
	row.add_child(_track_label)

	_next_button = Button.new()
	_next_button.text = ">"
	_next_button.custom_minimum_size = Vector2(32.0, 0.0)
	_next_button.focus_mode = Control.FOCUS_NONE
	_next_button.pressed.connect(cycle_soundtrack.bind(1))
	row.add_child(_next_button)


func cycle_soundtrack(step: int = 1) -> void:
	## Step through Auto + all 8 scores, persist the choice and preview it live.
	if soundtrack == null or settings == null:
		return
	var next_id: String = soundtrack.next_level_id(settings.selected_soundtrack, step)
	settings.set_soundtrack(next_id)
	if settings_store != null:
		settings_store.save_settings(settings.to_dict())
	_play_selected_music()
	_refresh_soundtrack_ui()


func _refresh_soundtrack_ui() -> void:
	if _track_label == null or soundtrack == null or settings == null:
		return
	var label_text: String = soundtrack.track_label(settings.selected_soundtrack)
	_track_label.text = "MUSIC: %s  (%d TRACKS)" % [label_text, soundtrack.score_count()]


func _build_info_text() -> String:
	var info: Dictionary = _load_build_info()
	var version: String = str(info.get("version", "dev"))
	var sha: String = str(info.get("commit_sha", ""))
	if sha.length() > 7:
		sha = sha.substr(0, 7)
	if sha.is_empty():
		return "v%s" % version
	return "v%s  (%s)" % [version, sha]


func _load_build_info() -> Dictionary:
	var path: String = "res://build_info.json"
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}


func _apply_settings() -> void:
	## Apply persisted accessibility and audio preferences before menu input.
	start_prompt.add_theme_font_size_override(
		"font_size", int(round(14.0 * settings.ui_scale)))
	get_tree().root.content_scale_factor = settings.ui_scale
	InputBindings.apply_remappings(settings)
	if settings.colorblind_palette != "default":
		background.modulate = Palette.tint(settings.colorblind_palette)
	menu_music = AudioStreamPlayer.new()
	add_child(menu_music)
	_play_selected_music()


func _play_selected_music() -> void:
	if menu_music == null or not is_instance_valid(menu_music) or soundtrack == null:
		return
	var target_id: String = settings.selected_soundtrack
	if target_id.is_empty() or not soundtrack.has_score(target_id):
		target_id = "level_01"
	var score_info: Dictionary = soundtrack.score_for(target_id)
	if not score_info.has("track"):
		return
	var stream: AudioStream = load(str(score_info["track"])) as AudioStream
	if stream == null:
		return
	menu_music.stop()
	menu_music.stream = stream
	menu_music.volume_db = _volume_db(settings.music_volume * settings.master_volume)
	menu_music.play()


func _volume_db(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(clampf(linear, 0.0, 1.0))


func _exit_tree() -> void:
	## Release the menu score and references when leaving for another scene.
	if menu_music != null and is_instance_valid(menu_music):
		menu_music.stop()
		menu_music.stream = null
		remove_child(menu_music)
		menu_music.queue_free()
	menu_music = null
	settings = null
	settings_store = null
	soundtrack = null
	level_director = null


func _process(delta: float) -> void:
	_elapsed += delta
	if settings == null or settings.reduced_motion:
		start_prompt.modulate.a = 1.0
	else:
		start_prompt.modulate.a = 0.35 + 0.65 * (0.5 + 0.5 * sin(_elapsed * 4.0))


func _unhandled_input(event: InputEvent) -> void:
	AudioUnlock.unlock(menu_music)
	if event.is_action_pressed("screenshot"):
		var shot_result: Dictionary = ScreenshotCapture.capture(get_viewport())
		if _version_label != null and bool(shot_result.get("ok", false)):
			_version_label.text = "SAVED: %s" % str(shot_result["path"])
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("move_left") or event.is_action_pressed("brake"):
		cycle_soundtrack(-1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("move_right") or event.is_action_pressed("thrust"):
		cycle_soundtrack(1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_L:
			cycle_level(1)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_S:
			get_viewport().set_input_as_handled()
			get_tree().change_scene_to_file("res://scenes/settings.tscn")
			return
		if event.keycode == KEY_U:
			get_viewport().set_input_as_handled()
			get_tree().change_scene_to_file("res://scenes/spaceport.tscn")
			return
		if event.keycode == KEY_BRACKETLEFT:
			cycle_soundtrack(-1)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_BRACKETRIGHT or event.keycode == KEY_M:
			cycle_soundtrack(1)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("menu_settings"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://scenes/settings.tscn")
		return
	if event.is_action_pressed("menu_spaceport"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://scenes/spaceport.tscn")
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("fire"):
		if get_tree() != null:
			get_tree().root.set_meta("klaxxxon_start_level", _selected_level_id)
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file(GAME_SCENE)
