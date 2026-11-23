class_name WaveDirector
extends RefCounted
## Deterministic, time-based enemy spawn scheduler.
##
## A wave config is a Dictionary with keys:
##   count (int), interval (float seconds), types/lanes/altitudes (Arrays),
##   speed (float), depth/start_z (int).  Missing keys fall back to safe defaults.

const DEFAULT_INTERVAL: float = 1.0
const DEFAULT_SPEED: float = 4.0
const MIN_INTERVAL: float = 0.001

var rng: SeededRng
var wave_index: int = 0
var spawned: int = 0
var elapsed: float = 0.0
var _config: Dictionary = {}
var _accumulator: float = 0.0


func _init(source_rng: SeededRng = null) -> void:
	rng = source_rng if source_rng != null else SeededRng.new()


func start_wave(config: Dictionary, index: int = 0) -> void:
	## Begin a new wave.  The interval is clamped to avoid infinite spawn loops.
	_config = config.duplicate(true)
	_config["interval"] = maxf(float(_config.get("interval", DEFAULT_INTERVAL)), MIN_INTERVAL)
	wave_index = index
	spawned = 0
	elapsed = 0.0
	_accumulator = 0.0


func update(delta: float) -> Array:
	## Return zero or more spawn descriptors for this tick.
	var spawns: Array = []
	if delta <= 0.0 or is_wave_complete():
		return spawns
	elapsed += delta
	_accumulator += delta
	var interval: float = float(_config.get("interval", DEFAULT_INTERVAL))
	var count: int = int(_config.get("count", 0))
	while _accumulator >= interval and spawned < count:
		_accumulator -= interval
		spawns.append(_make_spawn())
		spawned += 1
	return spawns


func is_wave_complete() -> bool:
	return spawned >= int(_config.get("count", 0))


func reset() -> void:
	## Forget the active wave but keep the same RNG stream.
	start_wave({}, 0)


func _make_spawn() -> Dictionary:
	var types: Array = _config.get("types", ["scout"])
	var lanes: Array = _config.get("lanes", [0])
	var altitudes: Array = _config.get("altitudes", [2])
	return {
		"type": rng.pick(types),
		"lane": rng.pick(lanes),
		"altitude": rng.pick(altitudes),
		"depth": int(_config.get("depth", _config.get("start_z", 0))),
		"speed": float(_config.get("speed", DEFAULT_SPEED)),
		"wave": wave_index,
	}
