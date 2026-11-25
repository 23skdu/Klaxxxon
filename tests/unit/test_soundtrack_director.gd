extends GutTest
## Unit tests for per-level soundtrack selection and manifest validation.

const Director = preload("res://scripts/core/soundtrack_director.gd")


func test_level_ids() -> void:
	var director: SoundtrackDirector = Director.new()
	assert_eq(director.level_ids(), [
		"level_01", "level_02", "level_03", "level_04",
		"level_05", "level_06", "level_07", "level_08",
	])


func test_has_score() -> void:
	var director: SoundtrackDirector = Director.new()
	assert_true(director.has_score("level_01"))
	assert_true(director.has_score("level_08"))
	assert_false(director.has_score("level_09"))


func test_score_for() -> void:
	var director: SoundtrackDirector = Director.new()
	assert_eq(director.score_for("missing"), {})
	var score: Dictionary = director.score_for("level_01")
	assert_eq(score["score_id"], "score_ion_thrust")
	assert_eq(score["tempo"], 104)
	score["tempo"] = 999
	assert_eq(director.score_for("level_01")["tempo"], 104)


func test_validate() -> void:
	var director: SoundtrackDirector = Director.new()
	var result: Dictionary = director.validate()
	assert_true(result["valid"])
	assert_eq(result["duplicates"], [])
	assert_eq(result["missing_fields"], [])

	var duplicate_manifest: Dictionary = {
		"level_01": {"score_id": "same", "track": "res://a.wav", "tempo": 100, "waveform": "square"},
		"level_02": {"score_id": "same", "track": "res://b.wav", "tempo": 120, "waveform": "sine"},
		"level_03": {"score_id": "other", "track": "res://a.wav", "tempo": 140, "waveform": "saw"},
	}
	director.set_manifest(duplicate_manifest)
	result = director.validate()
	assert_false(result["valid"])
	assert_eq(result["duplicates"], ["same", "res://a.wav"])

	var incomplete: Dictionary = {
		"level_01": {"score_id": "", "track": "", "tempo": 100},
		"level_02": {"score_id": "only_id", "track": "res://only.wav"},
	}
	director.set_manifest(incomplete)
	result = director.validate()
	assert_false(result["valid"])
	assert_true(result["missing_fields"].has("level_01:waveform"))
	assert_true(result["missing_fields"].has("level_02:tempo"))
	assert_true(result["missing_fields"].has("level_02:waveform"))
	assert_eq(result["duplicates"], [])


func test_set_manifest() -> void:
	var director: SoundtrackDirector = Director.new()
	var manifest: Dictionary = {
		"custom": {"score_id": "custom_score", "track": "res://custom.wav", "tempo": 90, "waveform": "sine"},
	}
	director.set_manifest(manifest)
	assert_eq(director.level_ids(), ["custom"])
	var custom: SoundtrackDirector = Director.new(manifest)
	assert_eq(custom.score_count(), 1)
	assert_eq(custom.score_for("custom")["score_id"], "custom_score")
	manifest.clear()
	assert_eq(custom.score_count(), 1)
	assert_eq(director.score_for("custom")["score_id"], "custom_score")


func test_score_count() -> void:
	var director: SoundtrackDirector = Director.new()
	assert_eq(director.score_count(), 8)
	director.set_manifest({})
	assert_eq(director.score_count(), 0)


func test_next_level_id() -> void:
	var director: SoundtrackDirector = Director.new()
	assert_eq(director.next_level_id("", 1), "level_01")
	assert_eq(director.next_level_id("level_01", 1), "level_02")
	assert_eq(director.next_level_id("level_08", 1), "")
	assert_eq(director.next_level_id("", -1), "level_08")
	assert_eq(director.next_level_id("unknown", 1), "level_01")


func test_track_label() -> void:
	var director: SoundtrackDirector = Director.new()
	assert_eq(director.track_label(""), "AUTO (PER-LEVEL)")
	assert_eq(director.track_label("missing"), "AUTO (PER-LEVEL)")
	assert_eq(director.track_label("level_01"), "1/8 ION THRUST (104 BPM)")
	assert_eq(director.track_label("level_08"), "8/8 VOID HORIZON (96 BPM)")


func test_reset() -> void:
	var director: SoundtrackDirector = Director.new()
	director.set_manifest({})
	assert_eq(director.score_count(), 0)
	director.reset()
	assert_eq(director.score_count(), 8)
	assert_true(director.validate()["valid"])
