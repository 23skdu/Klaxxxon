extends GutTest
## Unit tests for the pure gameplay-event to sound-cue mapping.

const Director = preload("res://scripts/core/sound_cue_director.gd")


func test_cue_names() -> void:
	var names: Array[String] = SoundCueDirector.cue_names()
	assert_eq(names, [
		"sfx_bump", "sfx_damage", "sfx_enemy_shot", "sfx_explosion", "sfx_impact",
		"sfx_laser", "sfx_run_end", "sfx_spawn", "sfx_warning", "sfx_wave_clear",
		"sfx_wave_start",
	])
	assert_eq(names, SoundCueDirector.cue_names())
	assert_false(names.has(""))
	assert_eq(names.size(), 11)


func test_cue_for() -> void:
	var director: SoundCueDirector = Director.new()
	assert_eq(director.cue_for("fire"), "sfx_laser")
	assert_eq(director.cue_for("kill"), "sfx_explosion")
	assert_eq(director.cue_for("volcano_erupt"), "sfx_explosion")
	assert_eq(director.cue_for("moved"), "")
	assert_eq(director.cue_for("unknown_event"), "")
	assert_eq(director.cue_for(""), "")


func test_caption_for() -> void:
	var director: SoundCueDirector = Director.new()
	assert_eq(director.caption_for("fire"), "Laser fired")
	assert_eq(director.caption_for("ship_hit"), "Shield hit")
	assert_eq(director.caption_for("volcano_erupt"), "Volcano lava spout")
	assert_eq(director.caption_for("moved"), "")
	assert_eq(director.caption_for("unknown_event"), "")
	assert_eq(director.caption_for(""), "")


func test_resolve() -> void:
	var director: SoundCueDirector = Director.new()
	var events: Array[Dictionary] = [
		{"type": "fire"},
		{"type": "unknown_event"},
		{"type": "moved"},
		{"type": "wave_clear"},
	]
	var resolved: Array[Dictionary] = director.resolve(events)
	assert_eq(resolved.size(), 4)
	assert_eq(resolved[0], {
		"type": "fire", "cue": "sfx_laser", "caption": "Laser fired", "volume": 0.8 * 0.9,
	})
	assert_eq(resolved[1], {
		"type": "unknown_event", "cue": "", "caption": "", "volume": 0.8 * 0.9,
	})
	assert_eq(resolved[2], {
		"type": "moved", "cue": "", "caption": "", "volume": 0.8 * 0.9,
	})
	assert_eq(resolved[3], {
		"type": "wave_clear", "cue": "sfx_wave_clear", "caption": "Wave cleared", "volume": 0.8 * 0.9,
	})
	for i in range(events.size()):
		assert_eq(str(resolved[i]["type"]), str(events[i]["type"]), "order at %d" % i)
		assert_almost_eq(float(resolved[i]["volume"]), 0.72, 0.00001)
	assert_eq(director.captions, ["Laser fired", "Wave cleared"])
	assert_eq(director.resolve([]), [])

	var first: Dictionary = resolved[0]
	first["cue"] = "mutated"
	assert_eq(director.resolve([events[0]])[0]["cue"], "sfx_laser")


func test_resolve_captions_disabled() -> void:
	var director: SoundCueDirector = Director.new()
	assert_true(director.set_volume("sfx", 0.5))
	director.set_captions_enabled(false)
	var events: Array[Dictionary] = [{"type": "fire"}, {"type": "unknown_event"}]
	var resolved: Array[Dictionary] = director.resolve(events)
	assert_eq(resolved[0]["cue"], "sfx_laser")
	assert_eq(resolved[0]["caption"], "")
	assert_eq(resolved[1]["cue"], "")
	assert_eq(resolved[1]["caption"], "")
	assert_almost_eq(float(resolved[0]["volume"]), 0.4, 0.00001)
	assert_eq(director.captions, [])
	director.set_captions_enabled(true)
	assert_eq(director.resolve([events[0]])[0]["caption"], "Laser fired")
	assert_eq(director.captions, ["Laser fired"])


func test_resolve_caption_cap() -> void:
	var director: SoundCueDirector = Director.new()
	var types: Array[String] = ["fire", "moved", "kill", "unknown_event", "spawn"]
	var events: Array[Dictionary] = []
	var expected: Array[String] = []
	for i in range(60):
		var event_type: String = types[i % types.size()]
		events.append({"type": event_type})
		var caption: String = director.caption_for(event_type)
		if not caption.is_empty():
			expected.append(caption)
			if expected.size() > 32:
				expected.remove_at(0)
	var resolved: Array[Dictionary] = director.resolve(events)
	assert_eq(resolved.size(), 60)
	assert_eq(director.captions.size(), 32)
	assert_eq(director.captions, expected)
	assert_eq(director.captions[0], "Enemy destroyed")
	assert_eq(director.captions[31], "Enemy spawned")


func test_set_volume() -> void:
	var director: SoundCueDirector = Director.new()
	assert_true(director.set_volume("master", 0.25))
	assert_true(director.set_volume("music", 1.5))
	assert_true(director.set_volume("sfx", -2.0))
	assert_almost_eq(director.volume_for("master"), 0.25, 0.00001)
	assert_almost_eq(director.volume_for("music"), 1.0, 0.00001)
	assert_almost_eq(director.volume_for("sfx"), 0.0, 0.00001)
	assert_false(director.set_volume("voice", 0.5))
	assert_false(director.set_volume("", 0.5))
	assert_false(director.volumes.has("voice"))
	assert_true(director.set_volume("sfx", NAN))
	assert_almost_eq(director.volume_for("sfx"), 0.0, 0.00001)


func test_volume_for() -> void:
	var director: SoundCueDirector = Director.new()
	assert_almost_eq(director.volume_for("master"), 0.8, 0.00001)
	assert_almost_eq(director.volume_for("music"), 0.7, 0.00001)
	assert_almost_eq(director.volume_for("sfx"), 0.9, 0.00001)
	assert_eq(director.volume_for("voice"), 0.0)
	assert_eq(director.volume_for(""), 0.0)
	director.volumes["sfx"] = 7.0
	assert_eq(director.volume_for("sfx"), 1.0)
	director.volumes["sfx"] = -7.0
	assert_eq(director.volume_for("sfx"), 0.0)


func test_set_captions_enabled() -> void:
	var director: SoundCueDirector = Director.new()
	assert_true(director.captions_enabled)
	director.set_captions_enabled(false)
	assert_false(director.captions_enabled)
	assert_eq(director.resolve([{"type": "fire"}])[0]["caption"], "")
	assert_eq(director.captions, [])
	director.set_captions_enabled(true)
	assert_true(director.captions_enabled)
	assert_eq(director.resolve([{"type": "fire"}])[0]["caption"], "Laser fired")
	assert_eq(director.captions, ["Laser fired"])


func test_clear_captions() -> void:
	var director: SoundCueDirector = Director.new()
	director.resolve([{"type": "fire"}, {"type": "kill"}])
	assert_eq(director.captions.size(), 2)
	director.clear_captions()
	assert_eq(director.captions, [])
	assert_true(director.captions_enabled)
	assert_eq(director.resolve([{"type": "spawn"}])[0]["caption"], "Enemy spawned")
	assert_eq(director.captions, ["Enemy spawned"])
	director.clear_captions()
	director.clear_captions()
	assert_eq(director.captions, [])


func test_snapshot() -> void:
	var director: SoundCueDirector = Director.new()
	director.set_volume("sfx", 0.4)
	director.set_captions_enabled(false)
	director.resolve([{"type": "fire"}])
	director.set_captions_enabled(true)
	director.resolve([{"type": "kill"}])
	var snap: Dictionary = director.snapshot()
	assert_eq(snap.keys().size(), 3)
	assert_eq(snap["volumes"], director.volumes)
	assert_true(snap["captions_enabled"])
	assert_eq(snap["captions"], ["Enemy destroyed"])
	assert_eq(snap, director.snapshot())

	var copied_volumes: Dictionary = snap["volumes"]
	var copied_captions: Array[String] = snap["captions"]
	copied_volumes["sfx"] = 0.0
	copied_captions[0] = "mutated"
	copied_captions.append("extra")
	assert_almost_eq(director.volume_for("sfx"), 0.4, 0.00001)
	assert_eq(director.captions, ["Enemy destroyed"])
	assert_eq(director.snapshot(), {
		"volumes": {"master": 0.8, "music": 0.7, "sfx": 0.4},
		"captions_enabled": true,
		"captions": ["Enemy destroyed"],
	})
