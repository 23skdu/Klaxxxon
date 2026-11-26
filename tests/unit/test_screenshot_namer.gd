extends GutTest
## Unit tests for pure deterministic screenshot naming and validation.

const Namer = preload("res://scripts/core/screenshot_namer.gd")


func test_format_filename() -> void:
	var ts: Dictionary = {
		"year": 2026, "month": 11, "day": 25,
		"hour": 18, "minute": 5, "second": 9,
	}
	assert_eq(
		Namer.format_filename(ts, 0),
		"klaxxxon_20261125_180509_000.png"
	)
	assert_eq(
		Namer.format_filename(ts, 42, "Volcano Run!"),
		"volcanorun_20261125_180509_042.png"
	)
	assert_eq(
		Namer.format_filename({}, -5, "///"),
		"klaxxxon_20260101_000000_000.png"
	)
	var clamped: String = Namer.format_filename(
		{"year": 99999, "month": 99, "day": 99, "hour": 99, "minute": 99, "second": 99},
		5000
	)
	assert_eq(clamped, "klaxxxon_99991231_235959_999.png")
	assert_true(Namer.is_valid_filename(clamped))


func test_screenshot_path() -> void:
	assert_eq(
		Namer.screenshot_path("user://screenshots", "shot_01.png"),
		"user://screenshots/shot_01.png"
	)
	assert_eq(
		Namer.screenshot_path("user://screenshots/", "shot_01.png"),
		"user://screenshots/shot_01.png"
	)
	assert_eq(
		Namer.screenshot_path("", "shot_01.png"),
		"user://screenshots/shot_01.png"
	)
	assert_eq(
		Namer.screenshot_path("user://screenshots", "../evil.png"),
		"user://screenshots/evil.png"
	)
	var fallback: String = Namer.screenshot_path("user://screenshots", "bad name!.jpg")
	assert_true(fallback.begins_with("user://screenshots/klaxxxon_"))
	assert_true(fallback.ends_with(".png"))


func test_is_valid_filename() -> void:
	assert_true(Namer.is_valid_filename("klaxxxon_20261125_180509_000.png"))
	assert_true(Namer.is_valid_filename("a-1_B.png"))
	assert_false(Namer.is_valid_filename(""))
	assert_false(Namer.is_valid_filename(".png"))
	assert_false(Namer.is_valid_filename("shot.jpg"))
	assert_false(Namer.is_valid_filename("../shot.png"))
	assert_false(Namer.is_valid_filename("dir/shot.png"))
	assert_false(Namer.is_valid_filename("dir\\shot.png"))
	assert_false(Namer.is_valid_filename("bad space.png"))
