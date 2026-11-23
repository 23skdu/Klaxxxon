extends GutTest
## Seeded fuzz invariants for the pure sound cue director.
##
## 240 random event arrays per test from fixed seeds, drawn from CUE_MAP keys
## plus unknown strings.  Only RefCounted/Dictionary values are allocated, so
## both tests end with zero new orphans.

const DirectorLib = preload("res://scripts/core/sound_cue_director.gd")
const RngLib = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240
const UNKNOWN_TYPES: Array[String] = ["unknown", "other", "", "fire!", "moved_again"]
const CHANNEL_PROBES: Array[String] = ["master", "music", "sfx", "voice", ""]
const MAX_CAPTIONS: int = 32


func _event_pool() -> Array[String]:
	var pool: Array[String] = []
	for key in DirectorLib.CUE_MAP.keys():
		pool.append(str(key))
	pool.append_array(UNKNOWN_TYPES)
	return pool


func test_sound_cue_director_fuzz() -> void:
	var rng: SeededRng = RngLib.new(540017)
	var pool: Array[String] = _event_pool()
	var known_cues: Array[String] = DirectorLib.cue_names()
	var failures: Array[String] = []

	for case in range(CASE_COUNT):
		var director: SoundCueDirector = DirectorLib.new()
		var captions_on: bool = rng.next_int(0, 1) == 0
		director.set_captions_enabled(captions_on)
		for channel in CHANNEL_PROBES:
			var value: float = rng.next_float(-0.5, 1.5)
			var accepted: bool = director.set_volume(channel, value)
			if accepted != DirectorLib.CHANNELS.has(channel):
				failures.append("case %d: channel %s acceptance differs" % [case, channel])

		var events: Array[Dictionary] = []
		var expected_captions: Array[String] = []
		var event_count: int = rng.next_int(0, 60)
		for _i in range(event_count):
			var event_type: String = str(rng.pick(pool))
			events.append({"type": event_type})
			if captions_on:
				var caption: String = str(DirectorLib.CAPTION_MAP.get(event_type, ""))
				if not caption.is_empty():
					expected_captions.append(caption)
					if expected_captions.size() > MAX_CAPTIONS:
						expected_captions.remove_at(0)

		var resolved: Array[Dictionary] = director.resolve(events)
		if resolved.size() != events.size():
			failures.append("case %d: resolve changed event count" % case)
		var expected_volume: float = clampf(
			float(director.volumes.get("sfx", 0.0)) * float(director.volumes.get("master", 0.0)),
			0.0, 1.0
		)
		for i in range(mini(resolved.size(), events.size())):
			var record: Dictionary = resolved[i]
			var event_type: String = str(events[i]["type"])
			if str(record["type"]) != event_type:
				failures.append("case %d event %d: input order changed" % [case, i])
			var cue: String = str(record["cue"])
			if cue != str(DirectorLib.CUE_MAP.get(event_type, "")):
				failures.append("case %d event %d: cue mismatch" % [case, i])
			if not cue.is_empty() and not known_cues.has(cue):
				failures.append("case %d event %d: cue outside cue_names()" % [case, i])
			var expected_caption: String = ""
			if captions_on:
				expected_caption = str(DirectorLib.CAPTION_MAP.get(event_type, ""))
			if str(record["caption"]) != expected_caption:
				failures.append("case %d event %d: caption mismatch" % [case, i])
			var volume: float = float(record["volume"])
			if volume < 0.0 or volume > 1.0:
				failures.append("case %d event %d: volume out of range" % [case, i])
			if absf(volume - expected_volume) > 0.000001:
				failures.append("case %d event %d: volume mismatch" % [case, i])

		if director.captions != expected_captions:
			failures.append("case %d: caption history differs" % case)
		if director.captions.size() > MAX_CAPTIONS:
			failures.append("case %d: caption history exceeded cap" % case)

		for channel in DirectorLib.CHANNELS:
			var channel_volume: float = director.volume_for(channel)
			if channel_volume < 0.0 or channel_volume > 1.0:
				failures.append("case %d: %s volume out of range" % [case, channel])
		if director.volume_for("voice") != 0.0:
			failures.append("case %d: unknown channel has volume" % case)

		var snap: Dictionary = director.snapshot()
		if snap != director.snapshot():
			failures.append("case %d: snapshot is not deterministic" % case)
		if bool(snap["captions_enabled"]) != captions_on:
			failures.append("case %d: snapshot caption flag differs" % case)
		var snap_captions: Array[String] = snap["captions"]
		if snap_captions != director.captions or snap_captions.size() > MAX_CAPTIONS:
			failures.append("case %d: snapshot captions differ" % case)
		var snap_volumes: Dictionary = snap["volumes"]
		for channel in snap_volumes.keys():
			var stored: float = float(snap_volumes[channel])
			if stored < 0.0 or stored > 1.0:
				failures.append("case %d: snapshot %s volume out of range" % [case, channel])
		if not snap_volumes.is_empty():
			snap_volumes[DirectorLib.CHANNELS[0]] = -9.0
		if not snap_captions.is_empty():
			snap_captions[0] = "mutated"
			snap_captions.append("extra")
		if director.snapshot() != {
			"volumes": {
				"master": director.volume_for("master"),
				"music": director.volume_for("music"),
				"sfx": director.volume_for("sfx"),
			},
			"captions_enabled": captions_on,
			"captions": expected_captions,
		}:
			failures.append("case %d: snapshot leaked mutable state" % case)

	assert_eq(failures, [], "SoundCueDirector fuzz failures: %s" % str(failures))
	assert_no_new_orphans()


func test_sound_cue_director_fuzz_repeatability() -> void:
	var rng: SeededRng = RngLib.new(540018)
	var pool: Array[String] = _event_pool()
	var failures: Array[String] = []

	for case in range(CASE_COUNT):
		var operations: Array[Dictionary] = []
		for _step in range(rng.next_int(1, 12)):
			var roll: int = rng.next_int(0, 3)
			var operation: Dictionary = {"roll": roll}
			if roll == 0:
				operation["channel"] = CHANNEL_PROBES[rng.next_int(0, CHANNEL_PROBES.size() - 1)]
				operation["value"] = rng.next_float(-1.0, 2.0)
			elif roll == 1:
				operation["captions_on"] = rng.next_int(0, 1) == 0
			else:
				var batch: Array[Dictionary] = []
				for _i in range(rng.next_int(0, 16)):
					batch.append({"type": str(rng.pick(pool))})
				operation["events"] = batch
			operations.append(operation)

		var first: SoundCueDirector = DirectorLib.new()
		var second: SoundCueDirector = DirectorLib.new()
		for step in range(operations.size()):
			var operation: Dictionary = operations[step]
			var roll: int = int(operation["roll"])
			if roll == 0:
				var channel: String = str(operation["channel"])
				var value: float = float(operation["value"])
				if first.set_volume(channel, value) != second.set_volume(channel, value):
					failures.append("case %d step %d: set_volume diverged" % [case, step])
			elif roll == 1:
				first.set_captions_enabled(bool(operation["captions_on"]))
				second.set_captions_enabled(bool(operation["captions_on"]))
			else:
				var events: Array[Dictionary] = operation["events"]
				if first.resolve(events) != second.resolve(events):
					failures.append("case %d step %d: resolve diverged" % [case, step])
			if first.snapshot() != second.snapshot():
				failures.append("case %d step %d: snapshot diverged" % [case, step])
			if first.captions.size() > MAX_CAPTIONS or second.captions.size() > MAX_CAPTIONS:
				failures.append("case %d step %d: caption cap breached" % [case, step])

		first.clear_captions()
		second.clear_captions()
		if first.snapshot() != second.snapshot() or not first.captions.is_empty():
			failures.append("case %d: clear_captions diverged" % case)

	assert_eq(failures, [], "SoundCueDirector repeatability fuzz failures: %s" % str(failures))
	assert_no_new_orphans()
