class_name SoundtrackDirector
extends RefCounted
## Per-level music score manifest and lookup.
##
## Each level gets exactly one score identity and one audio track.  `validate()`
## enforces that invariant so two levels can never silently share a score.
## The presentation layer only needs `score_for(level_id)` to pick an
## `AudioStream` and configure playback; no audio nodes live in the core.

const REQUIRED_FIELDS = ["score_id", "track", "tempo", "waveform"]

const DEFAULT_MANIFEST = {
	"level_01": {
		"score_id": "score_ion_thrust",
		"title": "Ion Thrust",
		"track": "res://assets/audio/score/level_01_score.wav",
		"tempo": 104,
		"waveform": "square",
		"mood": "launch",
	},
	"level_02": {
		"score_id": "score_trench_run",
		"title": "Trench Run",
		"track": "res://assets/audio/score/level_02_score.wav",
		"tempo": 120,
		"waveform": "triangle",
		"mood": "pursuit",
	},
	"level_03": {
		"score_id": "score_ember_wall",
		"title": "Ember Wall",
		"track": "res://assets/audio/score/level_03_score.wav",
		"tempo": 136,
		"waveform": "saw",
		"mood": "danger",
	},
	"level_04": {
		"score_id": "score_last_stand",
		"title": "Last Stand",
		"track": "res://assets/audio/score/level_04_score.wav",
		"tempo": 152,
		"waveform": "sine",
		"mood": "finale",
	},
	"level_05": {
		"score_id": "score_nebula_drift",
		"title": "Nebula Drift",
		"track": "res://assets/audio/score/level_05_score.wav",
		"tempo": 112,
		"waveform": "triangle",
		"mood": "drift",
	},
	"level_06": {
		"score_id": "score_hyper_trench",
		"title": "Hyper Trench",
		"track": "res://assets/audio/score/level_06_score.wav",
		"tempo": 144,
		"waveform": "square",
		"mood": "overdrive",
	},
	"level_07": {
		"score_id": "score_plasma_storm",
		"title": "Plasma Storm",
		"track": "res://assets/audio/score/level_07_score.wav",
		"tempo": 160,
		"waveform": "saw",
		"mood": "assault",
	},
	"level_08": {
		"score_id": "score_void_horizon",
		"title": "Void Horizon",
		"track": "res://assets/audio/score/level_08_score.wav",
		"tempo": 96,
		"waveform": "sine",
		"mood": "ambient",
	},
}

var _manifest: Dictionary = {}


func _init(manifest: Dictionary = {}) -> void:
	reset()
	if not manifest.is_empty():
		set_manifest(manifest)


func level_ids() -> Array[String]:
	## Sorted level identifiers in the active manifest.
	var ids: Array[String] = []
	for key in _manifest.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func has_score(level_id: String) -> bool:
	return _manifest.has(level_id)


func score_for(level_id: String) -> Dictionary:
	## Copy of the score descriptor for `level_id`, or an empty Dictionary.
	if not _manifest.has(level_id):
		return {}
	var score: Dictionary = _manifest[level_id]
	return score.duplicate(true)


func validate() -> Dictionary:
	## Report duplicates and missing fields in the active manifest.
	var seen_scores: Dictionary = {}
	var seen_tracks: Dictionary = {}
	var duplicates: Array[String] = []
	var missing_fields: Array[String] = []
	for level_id in level_ids():
		var score: Dictionary = _manifest[level_id]
		for field in REQUIRED_FIELDS:
			if not score.has(field):
				missing_fields.append("%s:%s" % [level_id, field])
		var score_id: String = str(score.get("score_id", ""))
		var track: String = str(score.get("track", ""))
		if score_id.is_empty() or seen_scores.has(score_id):
			if not score_id.is_empty():
				duplicates.append(score_id)
		else:
			seen_scores[score_id] = true
		if track.is_empty() or seen_tracks.has(track):
			if not track.is_empty():
				duplicates.append(track)
		else:
			seen_tracks[track] = true
	return {
		"valid": duplicates.is_empty() and missing_fields.is_empty(),
		"duplicates": duplicates,
		"missing_fields": missing_fields,
	}


func set_manifest(manifest: Dictionary) -> void:
	## Replace the manifest with a deep copy so callers cannot mutate it later.
	_manifest = manifest.duplicate(true)


func score_count() -> int:
	return _manifest.size()


func next_level_id(current_id: String, step: int = 1) -> String:
	## Cycle through "" (auto per-level) and every sorted soundtrack id.
	var choices: Array[String] = [""]
	choices.append_array(level_ids())
	var index: int = choices.find(current_id)
	if index < 0:
		index = 0
	var count: int = choices.size()
	var offset: int = step % count
	return choices[(index + offset + count) % count]


func track_label(level_id: String) -> String:
	## Human-readable soundtrack label for menu selection and HUD display.
	if level_id.is_empty() or not _manifest.has(level_id):
		return "AUTO (PER-LEVEL)"
	var ids: Array[String] = level_ids()
	var pos: int = ids.find(level_id) + 1
	var entry: Dictionary = _manifest[level_id]
	var title: String = str(entry.get("title", entry.get("score_id", level_id)))
	var tempo: int = int(entry.get("tempo", 0))
	return "%d/%d %s (%d BPM)" % [pos, ids.size(), title.to_upper(), tempo]


func reset() -> void:
	## Restore the shipped per-level score manifest.
	_manifest = DEFAULT_MANIFEST.duplicate(true)
