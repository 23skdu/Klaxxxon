extends Control
## Minimal settings screen backed by SettingsStore + AccessibilitySettings.

const MENU_SCENE: String = "res://scenes/main_menu.tscn"
const GAME_SCENE: String = "res://scenes/main.tscn"

const StoreLib = preload("res://scripts/core/settings_store.gd")
const AccLib = preload("res://scripts/core/accessibility_settings.gd")

var store: SettingsStore
var settings: AccessibilitySettings

var _status: Label


func _ready() -> void:
	store = StoreLib.new()
	settings = AccLib.new()
	settings.load_dict(store.load_settings())

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.08, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title: Label = Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.offset_top = 20.0
	title.offset_bottom = 60.0
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	add_child(title)

	_status = Label.new()
	_status.text = _describe()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.set_anchors_preset(Control.PRESET_FULL_RECT)
	_status.offset_top = 80.0
	_status.offset_bottom = -60.0
	add_child(_status)

	var hint: Label = Label.new()
	hint.text = "C: captions  R: reduced motion  P: next palette  +/-: volumes  Enter/Esc: back"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -40.0
	add_child(hint)


func _describe() -> String:
	return "Captions: %s\nReduced motion: %s\nPalette: %s\nMaster: %.2f  Music: %.2f  SFX: %.2f" % [
		str(settings.captions), str(settings.reduced_motion), settings.colorblind_palette,
		settings.master_volume, settings.music_volume, settings.sfx_volume]


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_C:
			settings.set_captions(not settings.captions)
		KEY_R:
			settings.set_reduced_motion(not settings.reduced_motion)
		KEY_P:
			var idx: int = AccLib.PALETTES.find(settings.colorblind_palette)
			idx = (idx + 1) % AccLib.PALETTES.size()
			settings.set_palette(AccLib.PALETTES[idx])
		KEY_EQUAL, KEY_KP_ADD:
			settings.set_volume("master", settings.master_volume + 0.1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			settings.set_volume("master", settings.master_volume - 0.1)
		KEY_BRACKETRIGHT:
			settings.set_volume("sfx", settings.sfx_volume + 0.1)
		KEY_BRACKETLEFT:
			settings.set_volume("sfx", settings.sfx_volume - 0.1)
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE:
			store.save_settings(settings.to_dict())
			get_tree().change_scene_to_file(MENU_SCENE)
			get_viewport().set_input_as_handled()
			return
		_:
			pass
	_status.text = _describe()
	get_viewport().set_input_as_handled()
