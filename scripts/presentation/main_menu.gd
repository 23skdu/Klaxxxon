extends Control
## Arcade-style main menu.
##
## The high-resolution SVG logo doubles as a full-screen backdrop: it carries the
## chrome lettering, a stylized isometric trench and the Klaxxxon fighter.  The
## menu only adds a pulsing prompt and hands off to the game scene on input.

const GAME_SCENE: String = "res://scenes/main.tscn"

const AccessibilityLib = preload("res://scripts/core/accessibility_settings.gd")
const SettingsStoreLib = preload("res://scripts/core/settings_store.gd")
const SoundtrackLib = preload("res://scripts/core/soundtrack_director.gd")
const InputBindings = preload("res://scripts/presentation/input_bindings.gd")
const AudioUnlock = preload("res://scripts/presentation/audio_unlock.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")

@onready var background: TextureRect = $Background
@onready var start_prompt: Label = $StartPrompt

var settings: AccessibilitySettings
var settings_store: SettingsStore
var menu_music: AudioStreamPlayer

var _elapsed: float = 0.0
var _version_label: Label


func _ready() -> void:
	settings_store = SettingsStoreLib.new()
	settings = AccessibilityLib.new()
	settings.load_dict(settings_store.load_settings())
	_apply_settings()

	# The raster backdrop contains the title and art in one texture, so the
	# lettering is present on the first frame the background is drawn.
	start_prompt.text = "ENTER  LAUNCH\nS  SETTINGS\nU  SPACEPORT"

	_version_label = Label.new()
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_version_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_version_label.offset_top = -24.0
	_version_label.offset_bottom = 0.0
	_version_label.add_theme_font_size_override("font_size", 10)
	add_child(_version_label)
	_version_label.text = _build_info_text()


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
		"font_size", int(round(16.0 * settings.ui_scale)))
	get_tree().root.content_scale_factor = settings.ui_scale
	InputBindings.apply_remappings(settings)
	if settings.colorblind_palette != "default":
		background.modulate = Palette.tint(settings.colorblind_palette)
	menu_music = AudioStreamPlayer.new()
	add_child(menu_music)
	var soundtrack: SoundtrackDirector = SoundtrackLib.new()
	var score_info: Dictionary = soundtrack.score_for("level_01")
	if score_info.has("track"):
		var stream: AudioStream = load(str(score_info["track"])) as AudioStream
		if stream != null:
			menu_music.stream = stream
			menu_music.volume_db = _volume_db(
				settings.music_volume * settings.master_volume)
			menu_music.play()


func _volume_db(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(clampf(linear, 0.0, 1.0))


func _exit_tree() -> void:
	## Release the menu score when leaving for Settings, SpacePort or the game.
	if menu_music != null and is_instance_valid(menu_music):
		menu_music.stop()
		menu_music.stream = null


func _process(delta: float) -> void:
	_elapsed += delta
	if settings.reduced_motion:
		start_prompt.modulate.a = 1.0
	else:
		start_prompt.modulate.a = 0.35 + 0.65 * (0.5 + 0.5 * sin(_elapsed * 4.0))


func _unhandled_input(event: InputEvent) -> void:
	AudioUnlock.unlock(menu_music)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_S:
			get_tree().change_scene_to_file("res://scenes/settings.tscn")
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_U:
			get_tree().change_scene_to_file("res://scenes/spaceport.tscn")
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("fire"):
		get_tree().change_scene_to_file(GAME_SCENE)
		get_viewport().set_input_as_handled()
