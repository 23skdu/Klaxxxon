class_name SoundCueDirector
extends RefCounted
## Pure gameplay-event to sound-cue/caption mapping.
##
## Holds no nodes and touches no audio streams: callers use `resolve()` to turn
## gameplay events into `{type, cue, caption, volume}` descriptors and hand
## those to the presentation layer.  Seeded fuzz coverage lives in
## tests/fuzz/test_sound_cue_director_fuzz.gd.

const CUE_MAP: Dictionary = {
	"fire": "sfx_laser", "impact": "sfx_impact", "kill": "sfx_explosion",
	"enemy_fire": "sfx_enemy_shot", "wave_start": "sfx_wave_start",
	"wave_clear": "sfx_wave_clear", "blocked": "sfx_bump",
	"out_of_fuel": "sfx_warning", "ship_hit": "sfx_damage",
	"spawn": "sfx_spawn", "run_end": "sfx_run_end", "moved": "",
	"hit": "sfx_impact", "hazard": "sfx_warning", "pickup": "sfx_wave_clear",
	"pickup_expired": "sfx_warning", "bomb_drop": "sfx_explosion",
	"mine_drop": "sfx_spawn", "space_zone_start": "sfx_wave_start",
	"space_zone_complete": "sfx_wave_clear", "space_bird_spawn": "sfx_spawn",
	"level_load": "sfx_wave_start", "level_advance": "sfx_wave_start",
	"no_damage_bonus": "sfx_wave_clear", "spawn_rejected": "sfx_warning",
	"perk": "sfx_wave_clear", "silo_launch": "sfx_enemy_shot",
	"volcano_erupt": "sfx_explosion",
}

const CAPTION_MAP: Dictionary = {
	"fire": "Laser fired", "impact": "Shot hit a wall", "kill": "Enemy destroyed",
	"enemy_fire": "Enemy firing", "wave_start": "Wave incoming",
	"wave_clear": "Wave cleared", "blocked": "Path blocked",
	"out_of_fuel": "Fuel depleted", "ship_hit": "Shield hit",
	"spawn": "Enemy spawned", "run_end": "Run finished", "moved": "",
	"hit": "Target hit", "hazard": "Hazard active", "pickup": "Pickup collected",
	"pickup_expired": "Pickup expired", "bomb_drop": "Bomb dropped",
	"mine_drop": "Aerial mine deployed", "space_zone_start": "Entering space zone",
	"space_zone_complete": "Space zone cleared", "space_bird_spawn": "Space bird incoming",
	"level_load": "Level loaded", "level_advance": "Level advanced",
	"no_damage_bonus": "No-damage bonus", "spawn_rejected": "Spawn blocked",
	"perk": "Perk gained", "silo_launch": "Silo missile launched",
	"volcano_erupt": "Volcano lava spout",
}

const CHANNELS: Array[String] = ["master", "music", "sfx"]
const MAX_CAPTIONS: int = 32

var volumes: Dictionary = {"master": 0.8, "music": 0.7, "sfx": 0.9}
var captions_enabled: bool = true
var captions: Array[String] = []


static func cue_names() -> Array[String]:
	## Sorted, unique, non-empty cue ids from CUE_MAP.
	var names: Array[String] = []
	for key in CUE_MAP.keys():
		var cue: String = str(CUE_MAP[key])
		if not cue.is_empty() and not names.has(cue):
			names.append(cue)
	names.sort()
	return names


func cue_for(event_type: String) -> String:
	## Mapped cue id, or "" for an unknown event type.
	return str(CUE_MAP.get(event_type, ""))


func caption_for(event_type: String) -> String:
	## Mapped caption, or "" for an unknown event type.
	return str(CAPTION_MAP.get(event_type, ""))


func resolve(events: Array[Dictionary]) -> Array[Dictionary]:
	## Map events in input order; record non-empty captions, newest last.
	var resolved: Array[Dictionary] = []
	var sfx_volume: float = _clamp_unit(float(volumes.get("sfx", 0.0)))
	var master_volume: float = _clamp_unit(float(volumes.get("master", 0.0)))
	var volume: float = _clamp_unit(sfx_volume * master_volume)
	for event in events:
		var event_type: String = str(event.get("type", ""))
		var caption: String = ""
		if captions_enabled:
			caption = caption_for(event_type)
		if not caption.is_empty():
			captions.append(caption)
			if captions.size() > MAX_CAPTIONS:
				captions.remove_at(0)
		resolved.append({
			"type": event_type,
			"cue": cue_for(event_type),
			"caption": caption,
			"volume": volume,
		})
	return resolved


func set_volume(channel: String, value: float) -> bool:
	## Clamp a known channel's volume into [0, 1]; reject unknown channels.
	if not CHANNELS.has(channel):
		return false
	volumes[channel] = _clamp_unit(value)
	return true


func volume_for(channel: String) -> float:
	## Clamped volume of a known channel, 0.0 for an unknown one.
	if not CHANNELS.has(channel):
		return 0.0
	return _clamp_unit(float(volumes.get(channel, 0.0)))


func set_captions_enabled(value: bool) -> void:
	captions_enabled = value


func clear_captions() -> void:
	captions.clear()


func snapshot() -> Dictionary:
	## Deterministic deep copy of the mutable state.
	var caption_copy: Array[String] = []
	for caption in captions:
		caption_copy.append(caption)
	return {
		"volumes": volumes.duplicate(true),
		"captions_enabled": captions_enabled,
		"captions": caption_copy,
	}


func _clamp_unit(value: float) -> float:
	## Clamp to [0, 1], treating non-finite values as silence.
	if not is_finite(value):
		return 0.0
	return clampf(value, 0.0, 1.0)
