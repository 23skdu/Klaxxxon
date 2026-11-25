extends GutTest
## Unit tests for the pure accessibility/audio settings model.

const SettingsLib = preload("res://scripts/core/accessibility_settings.gd")


func _settings() -> AccessibilitySettings:
	return SettingsLib.new()


func test_palette_names() -> void:
	var names: Array[String] = SettingsLib.palette_names()
	assert_eq(names, SettingsLib.PALETTES)
	assert_eq(names.size(), 4)
	names[0] = "modified"
	names.append("extra")
	assert_eq(SettingsLib.PALETTES[0], "default")
	assert_false(SettingsLib.PALETTES.has("extra"))
	assert_eq(SettingsLib.palette_names(), SettingsLib.PALETTES)
	assert_ne(SettingsLib.palette_names(), names)


func test_set_palette() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.set_palette("deuteranopia"))
	assert_eq(settings.colorblind_palette, "deuteranopia")
	assert_true(settings.set_palette("protanopia"))
	assert_eq(settings.colorblind_palette, "protanopia")
	assert_false(settings.set_palette("unknown"))
	assert_eq(settings.colorblind_palette, "protanopia")
	assert_false(settings.set_palette(""))
	assert_false(settings.set_palette("Default"))
	assert_eq(settings.colorblind_palette, "protanopia")


func test_set_soundtrack() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_eq(settings.selected_soundtrack, "")
	assert_true(settings.set_soundtrack("level_05"))
	assert_eq(settings.selected_soundtrack, "level_05")
	assert_true(settings.set_soundtrack("level_08"))
	assert_eq(settings.selected_soundtrack, "level_08")
	assert_false(settings.set_soundtrack("level_99"))
	assert_eq(settings.selected_soundtrack, "level_08")
	assert_true(settings.set_soundtrack(""))
	assert_eq(settings.selected_soundtrack, "")


func test_set_reduced_motion() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_false(settings.reduced_motion)
	settings.set_reduced_motion(true)
	assert_true(settings.reduced_motion)
	settings.set_reduced_motion(false)
	assert_false(settings.reduced_motion)


func test_set_captions() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.captions)
	settings.set_captions(false)
	assert_false(settings.captions)
	settings.set_captions(true)
	assert_true(settings.captions)


func test_set_assist_speed() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.set_assist_speed(1.25))
	assert_almost_eq(settings.assist_speed, 1.25, 0.0001)
	assert_true(settings.set_assist_speed(SettingsLib.MIN_ASSIST))
	assert_eq(settings.assist_speed, SettingsLib.MIN_ASSIST)
	assert_true(settings.set_assist_speed(SettingsLib.MAX_ASSIST))
	assert_eq(settings.assist_speed, SettingsLib.MAX_ASSIST)
	assert_false(settings.set_assist_speed(-1.0))
	assert_eq(settings.assist_speed, SettingsLib.MIN_ASSIST)
	assert_false(settings.set_assist_speed(5.0))
	assert_eq(settings.assist_speed, SettingsLib.MAX_ASSIST)


func test_set_camera_lookahead() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.set_camera_lookahead(6.5))
	assert_almost_eq(settings.camera_lookahead, 6.5, 0.0001)
	assert_true(settings.set_camera_lookahead(SettingsLib.MIN_LOOKAHEAD))
	assert_eq(settings.camera_lookahead, SettingsLib.MIN_LOOKAHEAD)
	assert_true(settings.set_camera_lookahead(SettingsLib.MAX_LOOKAHEAD))
	assert_eq(settings.camera_lookahead, SettingsLib.MAX_LOOKAHEAD)
	assert_false(settings.set_camera_lookahead(-2.0))
	assert_eq(settings.camera_lookahead, SettingsLib.MIN_LOOKAHEAD)
	assert_false(settings.set_camera_lookahead(40.0))
	assert_eq(settings.camera_lookahead, SettingsLib.MAX_LOOKAHEAD)
	assert_false(settings.set_camera_lookahead(NAN))
	assert_eq(settings.camera_lookahead, SettingsLib.MIN_LOOKAHEAD)


func test_set_ui_scale() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.set_ui_scale(1.25))
	assert_almost_eq(settings.ui_scale, 1.25, 0.0001)
	assert_true(settings.set_ui_scale(SettingsLib.MIN_SCALE))
	assert_eq(settings.ui_scale, SettingsLib.MIN_SCALE)
	assert_true(settings.set_ui_scale(SettingsLib.MAX_SCALE))
	assert_eq(settings.ui_scale, SettingsLib.MAX_SCALE)
	assert_false(settings.set_ui_scale(0.1))
	assert_eq(settings.ui_scale, SettingsLib.MIN_SCALE)
	assert_false(settings.set_ui_scale(9.0))
	assert_eq(settings.ui_scale, SettingsLib.MAX_SCALE)


func test_set_volume() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.set_volume("master", 0.25))
	assert_almost_eq(settings.master_volume, 0.25, 0.0001)
	assert_true(settings.set_volume("music", 0.5))
	assert_almost_eq(settings.music_volume, 0.5, 0.0001)
	assert_true(settings.set_volume("sfx", 0.75))
	assert_almost_eq(settings.sfx_volume, 0.75, 0.0001)
	assert_true(settings.set_volume("master", -2.0))
	assert_eq(settings.master_volume, 0.0)
	assert_true(settings.set_volume("music", 4.0))
	assert_eq(settings.music_volume, 1.0)
	assert_true(settings.set_volume("sfx", 0.0))
	assert_eq(settings.sfx_volume, 0.0)
	assert_false(settings.set_volume("voice", 0.5))
	assert_false(settings.set_volume("", 0.5))
	assert_eq(settings.master_volume, 0.0)
	assert_eq(settings.music_volume, 1.0)
	assert_eq(settings.sfx_volume, 0.0)


func test_volume_for() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_almost_eq(settings.volume_for("master"), 0.8, 0.0001)
	assert_almost_eq(settings.volume_for("music"), 0.7, 0.0001)
	assert_almost_eq(settings.volume_for("sfx"), 0.9, 0.0001)
	assert_eq(settings.volume_for("voice"), 0.0)
	assert_eq(settings.volume_for(""), 0.0)
	assert_true(settings.set_volume("master", 0.33))
	assert_almost_eq(settings.volume_for("master"), 0.33, 0.0001)
	assert_almost_eq(settings.volume_for("music"), 0.7, 0.0001)


func test_bind_action() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.bind_action("fire", "Space"))
	assert_eq(settings.remappings["fire"], "Space")
	assert_true(settings.bind_action("pause", "Escape"))
	assert_eq(settings.remappings.size(), 2)
	assert_false(settings.bind_action("", "Space"))
	assert_false(settings.bind_action("fire", ""))
	assert_false(settings.bind_action("", ""))
	assert_eq(settings.remappings.size(), 2)
	assert_true(settings.bind_action("fire", "Mouse0"))
	assert_eq(settings.remappings["fire"], "Mouse0")
	assert_eq(settings.remappings.size(), 2)


func test_unbind_action() -> void:
	var settings: AccessibilitySettings = _settings()
	var bound: bool = settings.bind_action("fire", "Space")
	assert_true(bound)
	settings.bind_action("pause", "Escape")
	settings.unbind_action("fire")
	assert_false(settings.remappings.has("fire"))
	assert_eq(settings.remappings["pause"], "Escape")
	settings.unbind_action("missing")
	settings.unbind_action("")
	assert_eq(settings.remappings.size(), 1)


func test_to_dict() -> void:
	var settings: AccessibilitySettings = _settings()
	assert_true(settings.bind_action("fire", "Space"))
	assert_true(settings.set_palette("tritanopia"))
	assert_true(settings.set_assist_speed(1.5))
	assert_true(settings.set_camera_lookahead(7.0))
	assert_true(settings.set_soundtrack("level_06"))
	var data: Dictionary = settings.to_dict()
	assert_eq(data.size(), 11)
	assert_eq(data["colorblind_palette"], "tritanopia")
	assert_false(data["reduced_motion"])
	assert_true(data["captions"])
	assert_almost_eq(data["assist_speed"], 1.5, 0.0001)
	assert_almost_eq(data["camera_lookahead"], 7.0, 0.0001)
	assert_almost_eq(data["ui_scale"], 1.0, 0.0001)
	assert_almost_eq(data["master_volume"], 0.8, 0.0001)
	assert_almost_eq(data["music_volume"], 0.7, 0.0001)
	assert_almost_eq(data["sfx_volume"], 0.9, 0.0001)
	assert_eq(data["selected_soundtrack"], "level_06")
	assert_eq(data["remappings"], {"fire": "Space"})
	var nested: Dictionary = data["remappings"]
	nested["fire"] = "Enter"
	nested["extra"] = "X"
	data["master_volume"] = 0.0
	assert_eq(settings.remappings, {"fire": "Space"})
	assert_almost_eq(settings.master_volume, 0.8, 0.0001)
	var fresh: Dictionary = settings.to_dict()
	assert_eq(fresh["remappings"], {"fire": "Space"})
	assert_almost_eq(fresh["master_volume"], 0.8, 0.0001)


func test_load_dict() -> void:
	var settings: AccessibilitySettings = _settings()
	var mixed: Dictionary = {
		"colorblind_palette": "protanopia",
		"reduced_motion": true,
		"captions": false,
		"assist_speed": 0.1,
		"camera_lookahead": -1.0,
		"ui_scale": 9.0,
		"master_volume": -0.4,
		"music_volume": 0.42,
		"sfx_volume": 2.0,
		"remappings": {"fire": "Space", "pause": "Escape"},
		"unknown_key": "ignored",
	}
	assert_false(settings.load_dict(mixed))
	assert_eq(settings.colorblind_palette, "protanopia")
	assert_true(settings.reduced_motion)
	assert_false(settings.captions)
	assert_eq(settings.assist_speed, SettingsLib.MIN_ASSIST)
	assert_eq(settings.camera_lookahead, SettingsLib.MIN_LOOKAHEAD)
	assert_eq(settings.ui_scale, SettingsLib.MAX_SCALE)
	assert_eq(settings.master_volume, 0.0)
	assert_almost_eq(settings.music_volume, 0.42, 0.0001)
	assert_eq(settings.sfx_volume, 1.0)
	assert_eq(settings.remappings, {"fire": "Space", "pause": "Escape"})

	var invalid: Dictionary = {
		"colorblind_palette": 7,
		"reduced_motion": "yes",
		"captions": 1,
		"assist_speed": "slow",
		"camera_lookahead": "far",
		"ui_scale": 1,
		"master_volume": "loud",
		"music_volume": 0.25,
		"sfx_volume": 0.5,
		"remappings": "not a dictionary",
	}
	assert_false(settings.load_dict(invalid))
	assert_eq(settings.colorblind_palette, "protanopia")
	assert_true(settings.reduced_motion)
	assert_false(settings.captions)
	assert_eq(settings.assist_speed, SettingsLib.MIN_ASSIST)
	assert_eq(settings.camera_lookahead, SettingsLib.MIN_LOOKAHEAD)
	assert_eq(settings.ui_scale, SettingsLib.MAX_SCALE)
	assert_eq(settings.master_volume, 0.0)
	assert_almost_eq(settings.music_volume, 0.25, 0.0001)
	assert_almost_eq(settings.sfx_volume, 0.5, 0.0001)
	assert_eq(settings.remappings, {"fire": "Space", "pause": "Escape"})

	assert_true(settings.load_dict({"unknown_key": 1}))
	var bad_bindings: Dictionary = {"remappings": {"fire": "", 12: "Space"}}
	assert_false(settings.load_dict(bad_bindings))
	assert_true(settings.remappings.is_empty())

	var valid: Dictionary = {
		"colorblind_palette": "tritanopia",
		"reduced_motion": false,
		"captions": true,
		"assist_speed": 1.25,
		"camera_lookahead": 6.0,
		"ui_scale": 0.75,
		"master_volume": 0.6,
		"music_volume": 0.3,
		"sfx_volume": 0.4,
		"selected_soundtrack": "level_07",
		"remappings": {"fire": "Mouse0", "pause": "P"},
	}
	var expected: Dictionary = valid.duplicate(true)
	assert_true(settings.load_dict(valid))
	assert_eq(settings.to_dict(), expected)
	valid["master_volume"] = 0.0
	valid["remappings"]["fire"] = "Changed"
	assert_eq(settings.to_dict(), expected)

	assert_false(settings.load_dict({"selected_soundtrack": 123}))
	assert_false(settings.load_dict({"selected_soundtrack": "level_99"}))
	assert_eq(settings.selected_soundtrack, "level_07")

	var bad_palette: Dictionary = {"colorblind_palette": "unknown", "music_volume": 0.11}
	assert_false(settings.load_dict(bad_palette))
	assert_eq(settings.colorblind_palette, "tritanopia")
	assert_almost_eq(settings.music_volume, 0.11, 0.0001)


func test_reset() -> void:
	var settings: AccessibilitySettings = _settings()
	var defaults: Dictionary = _settings().to_dict()
	settings.set_palette("tritanopia")
	settings.set_reduced_motion(true)
	settings.set_captions(false)
	settings.set_assist_speed(0.2)
	settings.set_ui_scale(2.0)
	settings.set_volume("master", 0.1)
	settings.set_volume("music", 0.2)
	settings.set_volume("sfx", 0.3)
	settings.bind_action("fire", "Space")
	settings.bind_action("pause", "Escape")
	settings.reset()
	assert_eq(settings.to_dict(), defaults)
	assert_true(settings.remappings.is_empty())
	settings.reset()
	assert_eq(settings.to_dict(), defaults)


func test_snapshot() -> void:
	var settings: AccessibilitySettings = _settings()
	settings.set_palette("deuteranopia")
	settings.set_reduced_motion(true)
	settings.bind_action("fire", "Space")
	var first: Dictionary = settings.snapshot()
	var second: Dictionary = settings.snapshot()
	assert_eq(first, second)
	assert_eq(first, settings.to_dict())
	var nested: Dictionary = first["remappings"]
	nested["fire"] = "Enter"
	first["captions"] = false
	first["colorblind_palette"] = "unknown"
	assert_eq(settings.snapshot(), second)
	assert_eq(second, settings.to_dict())
	assert_eq(settings.remappings, {"fire": "Space"})
	assert_true(settings.captions)
	assert_true(settings.reduced_motion)
	assert_eq(settings.colorblind_palette, "deuteranopia")
