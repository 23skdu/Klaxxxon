extends Control
## SpacePort upgrade shop reached from the main menu.
##
## The shop is a thin view over the pure SpacePort model.  Purchases are saved
## immediately and become active on the next run.

const MENU_SCENE: String = "res://scenes/main_menu.tscn"

const SpacePortLib = preload("res://scripts/core/space_port.gd")
const AccLib = preload("res://scripts/core/accessibility_settings.gd")
const StoreLib = preload("res://scripts/core/settings_store.gd")
const Palette = preload("res://scripts/presentation/visual_palette.gd")
const LogoTexture = preload("res://assets/ui/klaxxxon_logo.png")
const ScreenshotCapture = preload("res://scripts/presentation/screenshot_capture.gd")

var port: SpacePort
var settings: AccessibilitySettings

var _background: TextureRect
var _credits_label: Label
var _message_label: Label
var _buttons: Array[Button] = []
var _button_ids: Array[String] = []


func _ready() -> void:
	port = SpacePortLib.new()
	settings = AccLib.new()
	settings.load_dict(StoreLib.new().load_settings())
	_add_background()
	_add_panel()
	_apply_visual_settings()
	_refresh()
	if not _buttons.is_empty():
		_buttons[0].grab_focus()


func _exit_tree() -> void:
	_buttons.clear()
	_button_ids.clear()
	port = null
	settings = null


func _add_background() -> void:
	_background = TextureRect.new()
	_background.texture = LogoTexture
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_background)

	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.06, 0.80)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)


func _add_panel() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -290.0
	panel.offset_top = -220.0
	panel.offset_right = 290.0
	panel.offset_bottom = 220.0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.03, 0.06, 0.14, 0.95)
	panel_style.border_color = Color(0.30, 0.90, 0.80, 0.9)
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
	rows.add_theme_constant_override("separation", 5)
	margin.add_child(rows)

	var title: Label = Label.new()
	title.text = "SPACEPORT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	rows.add_child(title)

	_credits_label = Label.new()
	_credits_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_credits_label)

	for id in port.catalog().keys():
		var upgrade_id: String = str(id)
		var definition: Dictionary = port.catalog()[upgrade_id]
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_ALL
		button.custom_minimum_size = Vector2(0.0, 48.0)
		button.pressed.connect(_on_buy.bind(upgrade_id))
		rows.add_child(button)
		_buttons.append(button)
		_button_ids.append(upgrade_id)
		button.set_meta("name", str(definition["name"]))
		button.set_meta("description", str(definition["description"]))

	_message_label = Label.new()
	_message_label.text = "Buy with credits earned from run scores. Upgrades apply next run."
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.add_theme_font_size_override("font_size", 11)
	rows.add_child(_message_label)

	var back: Button = Button.new()
	back.text = "BACK TO MENU"
	back.focus_mode = Control.FOCUS_ALL
	back.pressed.connect(_back)
	rows.add_child(back)
	_buttons.append(back)
	_button_ids.append("")


func _refresh() -> void:
	_credits_label.text = "CREDITS %d    %d SCORE = 1 CREDIT" % [
		port.balance(), SpacePortLib.SCORE_PER_CREDIT]
	for i in range(_buttons.size()):
		var id: String = _button_ids[i]
		var button: Button = _buttons[i]
		if id.is_empty():
			continue
		var definition_max: int = int(port.catalog()[id]["max_level"])
		var level: int = port.level_for(id)
		var price: int = port.price_for(id)
		var price_text: String = "MAXED" if price < 0 else "%d CR" % price
		button.text = "%s   Lv %d/%d   %s\n%s" % [
			button.get_meta("name"), level, definition_max, price_text,
			button.get_meta("description")]
		button.modulate = Color(1.0, 1.0, 1.0) if port.can_purchase(id) \
			else Color(0.52, 0.58, 0.62)


func _on_buy(id: String) -> void:
	if not port.purchase(id):
		_message_label.text = "Not enough credits or already maxed."
		_refresh()
		return
	_message_label.text = "INSTALLED: %s" % str(port.catalog()[id]["name"])
	_refresh()


func _apply_visual_settings() -> void:
	_background.modulate = Palette.tint(settings.colorblind_palette)
	if get_tree() != null:
		get_tree().root.content_scale_factor = settings.ui_scale


func _back() -> void:
	get_viewport().set_input_as_handled()
	get_tree().change_scene_to_file(MENU_SCENE)


func _move_focus(delta: int) -> void:
	if _buttons.is_empty():
		return
	var focused: Control = get_viewport().gui_get_focus_owner()
	var index: int = _buttons.find(focused as Button)
	index = (index + delta + _buttons.size()) % _buttons.size()
	_buttons[index].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("screenshot"):
		var shot_result: Dictionary = ScreenshotCapture.capture(get_viewport())
		if _message_label != null and bool(shot_result.get("ok", false)):
			_message_label.text = "Screenshot saved: %s" % str(shot_result["filename"])
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.is_action_pressed("ui_cancel"):
		_back()
		return
	match event.keycode:
		KEY_UP:
			_move_focus(-1)
		KEY_DOWN:
			_move_focus(1)
		_:
			return
	get_viewport().set_input_as_handled()
