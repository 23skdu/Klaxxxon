extends Control
## Arcade-style main menu.
##
## The high-resolution SVG logo doubles as a full-screen backdrop: it carries the
## chrome lettering, a stylized isometric trench and the Klaxxxon fighter.  The
## menu only adds a pulsing prompt and hands off to the game scene on input.

const GAME_SCENE: String = "res://scenes/main.tscn"

@onready var background: TextureRect = $Background
@onready var start_prompt: Label = $StartPrompt

var _elapsed: float = 0.0
var _version_label: Label


func _ready() -> void:
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	start_prompt.text = "PRESS ENTER TO LAUNCH  |  S FOR SETTINGS"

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


func _process(delta: float) -> void:
	_elapsed += delta
	start_prompt.modulate.a = 0.35 + 0.65 * (0.5 + 0.5 * sin(_elapsed * 4.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_S:
			get_tree().change_scene_to_file("res://scenes/settings.tscn")
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("fire"):
		get_tree().change_scene_to_file(GAME_SCENE)
		get_viewport().set_input_as_handled()
