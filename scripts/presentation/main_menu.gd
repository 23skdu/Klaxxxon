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


func _ready() -> void:
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	start_prompt.text = "PRESS ENTER TO LAUNCH  |  S FOR SETTINGS"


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
