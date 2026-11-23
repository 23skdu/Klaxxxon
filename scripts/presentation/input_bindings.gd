extends RefCounted
## Applies persisted accessibility remappings to the live InputMap.
##
## The settings model stores plain-string bindings; this adapter is the only
## place that turns those strings into Godot input events.  One-handed presets
## are expressed as complete binding dictionaries so they can be saved and
## restored with the existing SettingsStore path.

const ACTIONS: Array[String] = [
	"move_left", "move_right", "ascend", "descend", "thrust", "brake",
	"fire", "bomb", "mine", "pause", "restart", "debug_toggle",
]

const PRESET_NAMES: Array[String] = ["standard", "left_handed", "right_handed"]

const PRESETS: Dictionary = {
	"standard": {
		"move_left": "Left", "move_right": "Right", "ascend": "Up",
		"descend": "Down", "thrust": "E", "brake": "Q", "fire": "Space",
		"bomb": "K", "mine": "M", "pause": "P", "restart": "R",
		"debug_toggle": "F1",
	},
	"left_handed": {
		"move_left": "A", "move_right": "D", "ascend": "W", "descend": "S",
		"thrust": "E", "brake": "Q", "fire": "F", "bomb": "G", "mine": "V",
		"pause": "Tab", "restart": "T", "debug_toggle": "F1",
	},
	"right_handed": {
		"move_left": "J", "move_right": "L", "ascend": "I", "descend": "K",
		"thrust": "O", "brake": "U", "fire": "Space", "bomb": "N",
		"mine": "M", "pause": "P", "restart": "R", "debug_toggle": "F1",
	},
}

const FIRE_KEYS: Array[String] = ["Space", "J", "F", "Enter", "JoyA"]

const KEYCODES: Dictionary = {
	"LEFT": KEY_LEFT, "RIGHT": KEY_RIGHT, "UP": KEY_UP, "DOWN": KEY_DOWN,
	"SPACE": KEY_SPACE, "ENTER": KEY_ENTER, "KP_ENTER": KEY_KP_ENTER,
	"RETURN": KEY_ENTER, "ESC": KEY_ESCAPE, "ESCAPE": KEY_ESCAPE,
	"TAB": KEY_TAB, "SHIFT": KEY_SHIFT, "F1": KEY_F1, "F2": KEY_F2,
	"A": KEY_A, "D": KEY_D, "E": KEY_E, "F": KEY_F, "G": KEY_G,
	"I": KEY_I, "J": KEY_J, "K": KEY_K, "L": KEY_L, "M": KEY_M,
	"N": KEY_N, "O": KEY_O, "P": KEY_P, "Q": KEY_Q, "R": KEY_R,
	"S": KEY_S, "T": KEY_T, "U": KEY_U, "V": KEY_V, "W": KEY_W,
}

const JOY_BUTTONS: Dictionary = {
	"JOYA": JOY_BUTTON_A, "JOYB": JOY_BUTTON_B, "JOYX": JOY_BUTTON_X,
	"JOYY": JOY_BUTTON_Y, "JOYSTART": JOY_BUTTON_START,
}


static func preset_names() -> Array[String]:
	## Stable preset order used by the settings screen.
	var result: Array[String] = []
	for preset_name in PRESET_NAMES:
		result.append(preset_name)
	return result


static func is_preset(preset_name: String) -> bool:
	return PRESETS.has(preset_name)


static func apply_preset(settings: AccessibilitySettings, preset_name: String) -> bool:
	## Replace saved remappings with a complete one-handed or standard preset.
	if not PRESETS.has(preset_name):
		return false
	settings.remappings.clear()
	for action in PRESETS[preset_name].keys():
		settings.bind_action(str(action), str(PRESETS[preset_name][action]))
	apply_remappings(settings)
	return true


static func apply_remappings(settings: AccessibilitySettings) -> void:
	## Rebind every saved action; unknown actions and keys are ignored.
	if settings == null:
		return
	for action in settings.remappings.keys():
		var action_name: String = str(action)
		if not InputMap.has_action(action_name):
			continue
		var key: String = str(settings.remappings[action])
		var event: InputEvent = _event_for(key)
		if event == null:
			continue
		InputMap.action_erase_events(action_name)
		InputMap.action_add_event(action_name, event)


static func remap_action(settings: AccessibilitySettings, action: String, key: String) -> bool:
	## Store one new binding and apply it immediately.
	if settings == null or not InputMap.has_action(action) or _event_for(key) == null:
		return false
	settings.bind_action(action, key)
	apply_remappings(settings)
	return true


static func next_fire_key(settings: AccessibilitySettings) -> String:
	## Cycle the fire binding through keyboard and gamepad-friendly options.
	var current: String = str(settings.remappings.get("fire", "Space"))
	var index: int = FIRE_KEYS.find(current)
	return FIRE_KEYS[(index + 1) % FIRE_KEYS.size()]


static func _event_for(key: String) -> InputEvent:
	## Build the InputEvent template for a persisted key string.
	var token: String = key.strip_edges().to_upper().replace("KEY_", "")
	if JOY_BUTTONS.has(token):
		var button: InputEventJoypadButton = InputEventJoypadButton.new()
		button.button_index = int(JOY_BUTTONS[token])
		return button
	if KEYCODES.has(token):
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = int(KEYCODES[token])
		return event
	return null
