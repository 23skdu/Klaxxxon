extends Control
## Accessible settings screen backed by SettingsStore + AccessibilitySettings.
##
## Every control is visible and clickable; the original keyboard shortcuts remain
## available.  Changes are saved immediately so the menu and next run see them.

const MENU_SCENE: String = "res://scenes/main_menu.tscn"

const StoreLib = preload("res://scripts/core/settings_store.gd")
const AccLib = preload("res://scripts/core/accessibility_settings.gd")
const LogoTexture = preload("res://assets/ui/klaxxxon_logo.png")
const InputBindings = preload("res://scripts/presentation/input_bindings.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")
const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")

var store: SettingsStore
var settings: AccessibilitySettings

var _background: TextureRect
var _rows_node: VBoxContainer
var _status: Label
var _captions_button: Button
var _motion_button: Button
var _palette_button: Button
var _preset_button: Button
var _reset_button: Button
var _back_button: Button
var _master_slider: HSlider
var _music_slider: HSlider
var _sfx_slider: HSlider
var _ui_slider: HSlider
var _assist_slider: HSlider
var _slider_values: Dictionary = {}


func _ready() -> void:
	store = StoreLib.new()
	settings = AccLib.new()
	settings.load_dict(store.load_settings())
	_add_background()
	_add_panel()
	_apply_visual_settings()
	_refresh()
	_captions_button.grab_focus()


func _exit_tree() -> void:
	_slider_values.clear()
	store = null
	settings = null


func _add_background() -> void:
	_background = TextureRect.new()
	_background.texture = LogoTexture
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_background)

	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.06, 0.76)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)


func _add_panel() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -280.0
	panel.offset_top = -212.0
	panel.offset_right = 280.0
	panel.offset_bottom = 212.0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.03, 0.06, 0.14, 0.94)
	panel_style.border_color = Color(0.20, 0.78, 0.92, 0.85)
	panel_style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	margin.add_child(rows)
	_rows_node = rows

	var title: Label = Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	rows.add_child(title)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_status)

	_captions_button = _add_action_button(_toggle_captions)
	_motion_button = _add_action_button(_toggle_motion)
	_palette_button = _add_action_button(_cycle_palette)
	_preset_button = _add_action_button(_cycle_preset)
	_master_slider = _add_slider("MASTER", 0.0, 1.0, 0.05, _on_master_volume)
	_music_slider = _add_slider("MUSIC", 0.0, 1.0, 0.05, _on_music_volume)
	_sfx_slider = _add_slider("SFX", 0.0, 1.0, 0.05, _on_sfx_volume)
	_ui_slider = _add_slider("UI SCALE", 0.75, 1.5, 0.05, _on_ui_scale)
	_assist_slider = _add_slider("ASSIST", 0.5, 2.0, 0.1, _on_assist_speed)
	_reset_button = _add_action_button(_reset_defaults)
	_back_button = _add_action_button(_back)

	var hint: Label = Label.new()
	hint.text = "Click a row or use C/R/P/H, +/-, [/], M/N, U/I.  Esc saves and returns."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	rows.add_child(hint)


func _add_action_button(callback: Callable) -> Button:
	var button: Button = Button.new()
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(callback)
	rows_add(button)
	return button


func rows_add(node: Control) -> void:
	_rows_node.add_child(node)


func _add_slider(
		label_text: String,
		minimum: float,
		maximum: float,
		step: float,
		callback: Callable) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(110.0, 0.0)
	var slider: HSlider = HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_ALL
	var value_label: Label = Label.new()
	value_label.custom_minimum_size = Vector2(38.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(callback)
	row.add_child(label)
	row.add_child(slider)
	row.add_child(value_label)
	rows_add(row)
	_slider_values[slider] = value_label
	return slider


func _refresh() -> void:
	_status.text = "Changes save immediately and apply to the menu and next run."
	_captions_button.text = "CAPTIONS: %s" % ("ON" if settings.captions else "OFF")
	_motion_button.text = "REDUCED MOTION: %s" % ("ON" if settings.reduced_motion else "OFF")
	_palette_button.text = "PALETTE: %s" % settings.colorblind_palette
	_preset_button.text = "CONTROLS: %s" % _current_preset_name()
	_reset_button.text = "RESET TO DEFAULTS"
	_back_button.text = "BACK / SAVE"
	_set_slider(_master_slider, settings.master_volume)
	_set_slider(_music_slider, settings.music_volume)
	_set_slider(_sfx_slider, settings.sfx_volume)
	_set_slider(_ui_slider, settings.ui_scale)
	_set_slider(_assist_slider, settings.assist_speed)


func _set_slider(slider: HSlider, value: float) -> void:
	slider.set_value_no_signal(value)
	var label: Label = _slider_values[slider]
	label.text = "%.2f" % value


func _persist() -> void:
	store.save_settings(settings.to_dict())
	_apply_visual_settings()
	_refresh()


func _apply_visual_settings() -> void:
	_background.modulate = Palette.tint(settings.colorblind_palette)
	InputBindings.apply_remappings(settings)
	if get_tree() != null:
		get_tree().root.content_scale_factor = settings.ui_scale


func _toggle_captions() -> void:
	settings.set_captions(not settings.captions)
	_persist()


func _toggle_motion() -> void:
	settings.set_reduced_motion(not settings.reduced_motion)
	_persist()


func _cycle_palette() -> void:
	var index: int = AccLib.PALETTES.find(settings.colorblind_palette)
	index = (index + 1) % AccLib.PALETTES.size()
	settings.set_palette(AccLib.PALETTES[index])
	_persist()


func _current_preset_name() -> String:
	## Return the preset whose bindings currently match the saved remappings.
	for preset_name in InputBindings.preset_names():
		var preset: Dictionary = InputBindings.PRESETS[preset_name]
		if settings.remappings.size() != preset.size():
			continue
		var matches: bool = true
		for action in preset.keys():
			if str(settings.remappings.get(action, "")) != str(preset[action]):
				matches = false
				break
		if matches:
			return preset_name
	return "custom"


func _cycle_preset() -> void:
	var names: Array[String] = InputBindings.preset_names()
	var index: int = names.find(_current_preset_name())
	InputBindings.apply_preset(settings, names[(index + 1) % names.size()])
	_persist()


func _reset_defaults() -> void:
	settings.reset()
	_persist()


func _on_master_volume(value: float) -> void:
	settings.set_volume("master", value)
	_persist()


func _on_music_volume(value: float) -> void:
	settings.set_volume("music", value)
	_persist()


func _on_sfx_volume(value: float) -> void:
	settings.set_volume("sfx", value)
	_persist()


func _on_ui_scale(value: float) -> void:
	settings.set_ui_scale(value)
	_persist()


func _on_assist_speed(value: float) -> void:
	settings.set_assist_speed(value)
	_persist()


func _back() -> void:
	store.save_settings(settings.to_dict())
	get_viewport().set_input_as_handled()
	get_tree().change_scene_to_file(MENU_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("screenshot"):
		var shot_result: Dictionary = ScreenshotCapture.capture(get_viewport())
		if _status != null and bool(shot_result.get("ok", false)):
			_status.text = "Screenshot saved: %s" % str(shot_result["filename"])
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.is_action_pressed("ui_cancel"):
		_back()
		return
	match event.keycode:
		KEY_C:
			_toggle_captions()
		KEY_R:
			_toggle_motion()
		KEY_P:
			_cycle_palette()
		KEY_H:
			_cycle_preset()
		KEY_EQUAL, KEY_KP_ADD:
			settings.set_volume("master", settings.master_volume + 0.1)
			_persist()
		KEY_MINUS, KEY_KP_SUBTRACT:
			settings.set_volume("master", settings.master_volume - 0.1)
			_persist()
		KEY_BRACKETRIGHT:
			settings.set_volume("sfx", settings.sfx_volume + 0.1)
			_persist()
		KEY_BRACKETLEFT:
			settings.set_volume("sfx", settings.sfx_volume - 0.1)
			_persist()
		KEY_M:
			settings.set_volume("music", settings.music_volume + 0.1)
			_persist()
		KEY_N:
			settings.set_volume("music", settings.music_volume - 0.1)
			_persist()
		KEY_U:
			settings.set_ui_scale(settings.ui_scale + 0.05)
			_persist()
		KEY_I:
			settings.set_ui_scale(settings.ui_scale - 0.05)
			_persist()
		_:
			return
	get_viewport().set_input_as_handled()
