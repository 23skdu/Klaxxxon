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
		"track": "res://assets/audio/score/level_01_score.wav",
		"tempo": 104,
		"waveform": "square",
		"mood": "launch",
	},
	"level_02": {
		"score_id": "score_trench_run",
		"track": "res://assets/audio/score/level_02_score.wav",
		"tempo": 120,
		"waveform": "triangle",
		"mood": "pursuit",
	},
	"level_03": {
		"score_id": "score_ember_wall",
		"track": "res://assets/audio/score/level_03_score.wav",
		"tempo": 136,
		"waveform": "saw",
		"mood": "danger",
	},
	"level_04": {
		"score_id": "score_last_stand",
		"track": "res://assets/audio/score/level_04_score.wav",
		"tempo": 152,
		"waveform": "sine",
		"mood": "finale",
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


func reset() -> void:
	## Restore the shipped per-level score manifest.
	_manifest = DEFAULT_MANIFEST.duplicate(true)
