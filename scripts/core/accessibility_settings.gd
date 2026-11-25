class_name AccessibilitySettings
extends RefCounted
## Pure, Node-free settings model for accessibility and audio preferences.
## All mutators validate and clamp their input so callers can persist or replay
## settings without having to re-check bounds.

const SoundtrackLib = preload("res://scripts/core/soundtrack_director.gd")

const PALETTES: Array[String] = ["default", "deuteranopia", "protanopia", "tritanopia"]
const MIN_SCALE: float = 0.75
const MAX_SCALE: float = 1.5
const MIN_ASSIST: float = 0.5
const MAX_ASSIST: float = 2.0
const MIN_LOOKAHEAD: float = 0.0
const MAX_LOOKAHEAD: float = 12.0

var colorblind_palette: String = "default"
var reduced_motion: bool = false
var captions: bool = true
var assist_speed: float = 1.0
var camera_lookahead: float = 4.0
var ui_scale: float = 1.0
var master_volume: float = 0.8
var music_volume: float = 0.7
var sfx_volume: float = 0.9
var selected_soundtrack: String = ""
var remappings: Dictionary = {}


static func palette_names() -> Array[String]:
	## Return a deep copy of the supported palette list.
	var names: Array[String] = []
	for palette_name in PALETTES:
		names.append(palette_name)
	return names


func set_palette(palette_name: String) -> bool:
	## Apply a known palette; unknown names leave the current palette untouched.
	if not PALETTES.has(palette_name):
		return false
	colorblind_palette = palette_name
	return true


func set_soundtrack(track_id: String) -> bool:
	## Select "" (per-level auto) or any shipped soundtrack id.
	if not track_id.is_empty() and not SoundtrackLib.DEFAULT_MANIFEST.has(track_id):
		return false
	selected_soundtrack = track_id
	return true


func set_reduced_motion(value: bool) -> void:
	reduced_motion = value


func set_captions(value: bool) -> void:
	captions = value


func set_assist_speed(value: float) -> bool:
	## Clamp into range; return true only when the original value was in range.
	var in_range: bool = not is_nan(value) and value >= MIN_ASSIST and value <= MAX_ASSIST
	assist_speed = clampf(value, MIN_ASSIST, MAX_ASSIST)
	if is_nan(assist_speed):
		assist_speed = MIN_ASSIST
	return in_range


func set_camera_lookahead(value: float) -> bool:
	## Clamp the forward camera lookahead in world cells.
	var in_range: bool = not is_nan(value) \
		and value >= MIN_LOOKAHEAD and value <= MAX_LOOKAHEAD
	camera_lookahead = clampf(value, MIN_LOOKAHEAD, MAX_LOOKAHEAD)
	if is_nan(camera_lookahead):
		camera_lookahead = MIN_LOOKAHEAD
	return in_range


func set_ui_scale(value: float) -> bool:
	## Clamp into range; return true only when the original value was in range.
	var in_range: bool = not is_nan(value) and value >= MIN_SCALE and value <= MAX_SCALE
	ui_scale = clampf(value, MIN_SCALE, MAX_SCALE)
	if is_nan(ui_scale):
		ui_scale = MIN_SCALE
	return in_range


func set_volume(channel: String, value: float) -> bool:
	## Set one of the three audio channels.  Unknown channels are ignored.
	var clamped: float = clampf(value, 0.0, 1.0)
	if is_nan(clamped):
		clamped = 0.0
	match channel:
		"master":
			master_volume = clamped
		"music":
			music_volume = clamped
		"sfx":
			sfx_volume = clamped
		_:
			return false
	return true


func volume_for(channel: String) -> float:
	## Look up a channel's volume, or 0.0 for an unknown channel.
	match channel:
		"master":
			return master_volume
		"music":
			return music_volume
		"sfx":
			return sfx_volume
		_:
			return 0.0


func bind_action(action: String, key: String) -> bool:
	## Store a key binding; empty actions or keys are rejected.
	if action.is_empty() or key.is_empty():
		return false
	remappings[action] = key
	return true


func unbind_action(action: String) -> void:
	remappings.erase(action)


func to_dict() -> Dictionary:
	## Serializable copy of every setting, including a deep copy of remappings.
	return {
		"colorblind_palette": colorblind_palette,
		"reduced_motion": reduced_motion,
		"captions": captions,
		"assist_speed": assist_speed,
		"camera_lookahead": camera_lookahead,
		"ui_scale": ui_scale,
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"selected_soundtrack": selected_soundtrack,
		"remappings": remappings.duplicate(true),
	}


func load_dict(data: Dictionary) -> bool:
	## Apply every recognised key through its setter, ignoring unknown keys.
	## Returns false if any recognised key was invalid, but keeps valid changes.
	var all_valid: bool = true
	if data.has("colorblind_palette"):
		var palette: Variant = data["colorblind_palette"]
		if palette is String:
			all_valid = set_palette(palette) and all_valid
		else:
			all_valid = false
	if data.has("reduced_motion"):
		var reduced: Variant = data["reduced_motion"]
		if reduced is bool:
			set_reduced_motion(reduced)
		else:
			all_valid = false
	if data.has("captions"):
		var caption_value: Variant = data["captions"]
		if caption_value is bool:
			set_captions(caption_value)
		else:
			all_valid = false
	if data.has("assist_speed"):
		var assist: Variant = data["assist_speed"]
		if assist is float:
			all_valid = set_assist_speed(assist) and all_valid
		else:
			all_valid = false
	if data.has("camera_lookahead"):
		var lookahead: Variant = data["camera_lookahead"]
		if lookahead is float:
			all_valid = set_camera_lookahead(lookahead) and all_valid
		else:
			all_valid = false
	if data.has("ui_scale"):
		var scale: Variant = data["ui_scale"]
		if scale is float:
			all_valid = set_ui_scale(scale) and all_valid
		else:
			all_valid = false
	if data.has("master_volume"):
		var master: Variant = data["master_volume"]
		if master is float:
			all_valid = set_volume("master", master) and all_valid
		else:
			all_valid = false
	if data.has("music_volume"):
		var music: Variant = data["music_volume"]
		if music is float:
			all_valid = set_volume("music", music) and all_valid
		else:
			all_valid = false
	if data.has("sfx_volume"):
		var sfx: Variant = data["sfx_volume"]
		if sfx is float:
			all_valid = set_volume("sfx", sfx) and all_valid
		else:
			all_valid = false
	if data.has("selected_soundtrack"):
		var track: Variant = data["selected_soundtrack"]
		if track is String:
			all_valid = set_soundtrack(track) and all_valid
		else:
			all_valid = false
	if data.has("remappings"):
		var bindings: Variant = data["remappings"]
		if bindings is Dictionary:
			var entries: Dictionary = bindings
			remappings.clear()
			for action in entries:
				var key: Variant = entries[action]
				if action is String and key is String:
					var action_name: String = action
					var key_name: String = key
					all_valid = bind_action(action_name, key_name) and all_valid
				else:
					all_valid = false
		else:
			all_valid = false
	return all_valid


func reset() -> void:
	## Restore every default and drop all key bindings.
	colorblind_palette = "default"
	reduced_motion = false
	captions = true
	assist_speed = 1.0
	camera_lookahead = 4.0
	ui_scale = 1.0
	master_volume = 0.8
	music_volume = 0.7
	sfx_volume = 0.9
	selected_soundtrack = ""
	remappings = {}


func snapshot() -> Dictionary:
	## Deterministic copy of the current state; identical to to_dict().
	return to_dict()
