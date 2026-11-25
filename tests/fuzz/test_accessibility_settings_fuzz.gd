extends GutTest
## Deterministic property-based fuzz coverage for AccessibilitySettings.
## Every case uses a fixed seed and pure RefCounted objects, so the suite
## leaves zero orphans (also enforced by the GUT post-run orphan guard).

const SettingsLib = preload("res://scripts/core/accessibility_settings.gd")
const SoundtrackLib = preload("res://scripts/core/soundtrack_director.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240
const CHANNELS: Array[String] = ["master", "music", "sfx"]
const ACTIONS: Array[String] = ["fire", "pause", "move_left", "move_right", ""]
const KEYS: Array[String] = ["Space", "Escape", "W", "Mouse0", ""]
const TRACKS: Array[String] = ["", "level_01", "level_05", "level_08", "bogus"]


func _rng(seed_value: int) -> SeededRng:
	return Rng.new(seed_value)


func _assert_valid(settings: AccessibilitySettings) -> void:
	assert_true(SettingsLib.PALETTES.has(settings.colorblind_palette))
	assert_true(settings.selected_soundtrack.is_empty()
		or SoundtrackLib.DEFAULT_MANIFEST.has(settings.selected_soundtrack))
	assert_true(settings.assist_speed >= SettingsLib.MIN_ASSIST)
	assert_true(settings.assist_speed <= SettingsLib.MAX_ASSIST)
	assert_true(settings.ui_scale >= SettingsLib.MIN_SCALE)
	assert_true(settings.ui_scale <= SettingsLib.MAX_SCALE)
	assert_true(settings.master_volume >= 0.0 and settings.master_volume <= 1.0)
	assert_true(settings.music_volume >= 0.0 and settings.music_volume <= 1.0)
	assert_true(settings.sfx_volume >= 0.0 and settings.sfx_volume <= 1.0)
	for action in settings.remappings:
		assert_false(String(action).is_empty())
		assert_false(String(settings.remappings[action]).is_empty())


func _random_payload(rng: SeededRng) -> Dictionary:
	var payload: Dictionary = {}
	if rng.next_int(0, 4) > 0:
		if rng.next_int(0, 5) == 0:
			payload["colorblind_palette"] = "bogus"
		else:
			payload["colorblind_palette"] = String(rng.pick(SettingsLib.PALETTES))
	if rng.next_int(0, 1) == 0:
		payload["reduced_motion"] = rng.next_int(0, 1) == 1
	elif rng.next_int(0, 5) == 0:
		payload["reduced_motion"] = "not a bool"
	if rng.next_int(0, 1) == 0:
		payload["captions"] = rng.next_int(0, 1) == 1
	elif rng.next_int(0, 5) == 0:
		payload["captions"] = 7
	if rng.next_int(0, 2) > 0:
		payload["assist_speed"] = rng.next_float(-1.0, 3.0)
	elif rng.next_int(0, 4) == 0:
		payload["assist_speed"] = 2
	if rng.next_int(0, 2) > 0:
		payload["ui_scale"] = rng.next_float(0.0, 2.0)
	elif rng.next_int(0, 4) == 0:
		payload["ui_scale"] = 1
	for channel in CHANNELS:
		if rng.next_int(0, 2) == 0:
			payload["%s_volume" % channel] = rng.next_float(-0.5, 1.5)
		elif rng.next_int(0, 6) == 0:
			payload["%s_volume" % channel] = "loud"
	if rng.next_int(0, 2) > 0:
		var bindings: Dictionary = {}
		var count: int = rng.next_int(0, 3)
		for i in range(count):
			var action: String = String(rng.pick(ACTIONS))
			var key: String = String(rng.pick(KEYS))
			if rng.next_int(0, 6) == 0:
				bindings[12] = key
			else:
				bindings[action] = key
		payload["remappings"] = bindings.duplicate(true)
	elif rng.next_int(0, 5) == 0:
		payload["remappings"] = "not a dictionary"
	if rng.next_int(0, 3) == 0:
		payload["selected_soundtrack"] = String(rng.pick(TRACKS))
	elif rng.next_int(0, 8) == 0:
		payload["selected_soundtrack"] = 42
	if rng.next_int(0, 3) == 0:
		payload["unknown"] = rng.next_int(0, 100)
	return payload


func _expected_valid(payload: Dictionary) -> bool:
	var valid: bool = true
	if payload.has("colorblind_palette"):
		var palette: Variant = payload["colorblind_palette"]
		if not (palette is String) or not SettingsLib.PALETTES.has(palette):
			valid = false
	if payload.has("selected_soundtrack"):
		var track: Variant = payload["selected_soundtrack"]
		if not (track is String):
			valid = false
		else:
			var track_id: String = track
			if not track_id.is_empty() and not SoundtrackLib.DEFAULT_MANIFEST.has(track_id):
				valid = false
	if payload.has("reduced_motion") and not (payload["reduced_motion"] is bool):
		valid = false
	if payload.has("captions") and not (payload["captions"] is bool):
		valid = false
	if payload.has("assist_speed"):
		var assist: Variant = payload["assist_speed"]
		if not (assist is float) or assist < SettingsLib.MIN_ASSIST or assist > SettingsLib.MAX_ASSIST:
			valid = false
	if payload.has("ui_scale"):
		var scale: Variant = payload["ui_scale"]
		if not (scale is float) or scale < SettingsLib.MIN_SCALE or scale > SettingsLib.MAX_SCALE:
			valid = false
	for channel in CHANNELS:
		var key_name: String = "%s_volume" % channel
		if payload.has(key_name) and not (payload[key_name] is float):
			valid = false
	if payload.has("remappings"):
		var bindings: Variant = payload["remappings"]
		if not (bindings is Dictionary):
			valid = false
		else:
			var entries: Dictionary = bindings
			for action in entries:
				var key: Variant = entries[action]
				if not (action is String) or not (key is String):
					valid = false
				else:
					var action_name: String = action
					var key_name: String = key
					if action_name.is_empty() or key_name.is_empty():
						valid = false
	return valid


func _random_op(settings: AccessibilitySettings, rng: SeededRng) -> void:
	var accepted: bool = false
	var value: float = 0.0
	var channel: String = ""
	var action: String = ""
	var key: String = ""
	match rng.next_int(0, 10):
		0:
			channel = String(rng.pick(SettingsLib.PALETTES))
			if rng.next_int(0, 3) == 0:
				channel = "not_a_palette"
			accepted = settings.set_palette(channel)
			assert_eq(accepted, SettingsLib.PALETTES.has(channel))
		1:
			settings.set_reduced_motion(rng.next_int(0, 1) == 1)
		2:
			settings.set_captions(rng.next_int(0, 1) == 1)
		3:
			value = rng.next_float(-2.0, 3.0)
			accepted = settings.set_assist_speed(value)
			assert_eq(accepted, value >= SettingsLib.MIN_ASSIST and value <= SettingsLib.MAX_ASSIST)
		4:
			value = rng.next_float(0.0, 2.0)
			accepted = settings.set_ui_scale(value)
			assert_eq(accepted, value >= SettingsLib.MIN_SCALE and value <= SettingsLib.MAX_SCALE)
		5:
			channel = String(rng.pick(CHANNELS))
			if rng.next_int(0, 4) == 0:
				channel = "voice"
			value = rng.next_float(-1.0, 2.0)
			accepted = settings.set_volume(channel, value)
			assert_eq(accepted, CHANNELS.has(channel))
			assert_true(settings.volume_for(channel) >= 0.0)
			assert_true(settings.volume_for(channel) <= 1.0)
		6:
			action = String(rng.pick(ACTIONS))
			key = String(rng.pick(KEYS))
			accepted = settings.bind_action(action, key)
			assert_eq(accepted, not action.is_empty() and not key.is_empty())
		7:
			action = String(rng.pick(ACTIONS))
			settings.unbind_action(action)
		8:
			channel = String(rng.pick(CHANNELS))
			value = settings.volume_for(channel)
			assert_true(value >= 0.0 and value <= 1.0)
		9:
			var payload: Dictionary = _random_payload(rng)
			accepted = settings.load_dict(payload)
			assert_eq(accepted, _expected_valid(payload))
		10:
			var track_id: String = String(rng.pick(TRACKS))
			accepted = settings.set_soundtrack(track_id)
			assert_eq(accepted, track_id.is_empty()
				or SoundtrackLib.DEFAULT_MANIFEST.has(track_id))


func test_random_operations_preserve_invariants() -> void:
	var rng: SeededRng = _rng(1101)
	var settings: AccessibilitySettings = SettingsLib.new()
	for i in range(CASE_COUNT):
		_random_op(settings, rng)
		_assert_valid(settings)


func test_dict_exports_are_deep_copies() -> void:
	var rng: SeededRng = _rng(2202)
	var settings: AccessibilitySettings = SettingsLib.new()
	for i in range(CASE_COUNT):
		_random_op(settings, rng)
		var before: Dictionary = settings.to_dict()
		var copy_a: Dictionary = settings.to_dict()
		var copy_b: Dictionary = settings.snapshot()
		assert_eq(copy_a, before)
		assert_eq(copy_b, before)
		var nested_a: Dictionary = copy_a["remappings"]
		var nested_b: Dictionary = copy_b["remappings"]
		nested_a["injected"] = "Space"
		nested_b.clear()
		copy_a["master_volume"] = -1.0
		copy_b["colorblind_palette"] = "bogus"
		assert_eq(settings.to_dict(), before)
		assert_eq(settings.snapshot(), before)
		_assert_valid(settings)


func test_load_dict_is_deterministic() -> void:
	var rng: SeededRng = _rng(3303)
	for i in range(CASE_COUNT):
		var payload: Dictionary = _random_payload(rng)
		var first: AccessibilitySettings = SettingsLib.new()
		var second: AccessibilitySettings = SettingsLib.new()
		var first_result: bool = first.load_dict(payload)
		var second_result: bool = second.load_dict(payload)
		assert_eq(first_result, _expected_valid(payload))
		assert_eq(first_result, second_result)
		assert_eq(first.to_dict(), second.to_dict())
		var expected: Dictionary = first.to_dict()
		if payload.has("remappings") and payload["remappings"] is Dictionary:
			var injected: Dictionary = payload["remappings"]
			injected["injected"] = "Space"
		if payload.has("master_volume"):
			payload["master_volume"] = -1.0
		assert_eq(first.to_dict(), expected)
		_assert_valid(first)
		_assert_valid(second)


func test_reset_always_restores_defaults() -> void:
	var rng: SeededRng = _rng(4404)
	var settings: AccessibilitySettings = SettingsLib.new()
	var defaults: Dictionary = SettingsLib.new().to_dict()
	for i in range(CASE_COUNT):
		_random_op(settings, rng)
		_assert_valid(settings)
		if i % 40 == 39:
			settings.reset()
			assert_eq(settings.to_dict(), defaults)
	settings.bind_action("fire", "Space")
	settings.reset()
	assert_eq(settings.to_dict(), defaults)
	settings.reset()
	assert_eq(settings.to_dict(), defaults)
	_assert_valid(settings)
