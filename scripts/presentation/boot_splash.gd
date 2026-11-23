extends Control
## Short boot splash that hands off to the main menu.

const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const DURATION: float = 1.5

var _elapsed: float = 0.0


func _ready() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.08, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title: Label = Label.new()
	title.text = "KLAXXXON"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.add_theme_font_size_override("font_size", 48)
	add_child(title)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION:
		get_tree().change_scene_to_file(MENU_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed():
		get_tree().change_scene_to_file(MENU_SCENE)
		get_viewport().set_input_as_handled()
