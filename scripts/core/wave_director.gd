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
var _spawn_mask: Dictionary = {}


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


func set_spawn_mask(blocked_cells: Array) -> void:
	## Restrict spawn selection to authored cells that are not blocked/hazardous.
	_spawn_mask = {}
	for entry in blocked_cells:
		var cell: Variant = _as_cell(entry)
		if cell != null:
			_spawn_mask[cell] = true


func is_wave_complete() -> bool:
	return spawned >= int(_config.get("count", 0))


func reset() -> void:
	## Forget the active wave but keep the same RNG stream.
	start_wave({}, 0)


func _make_spawn() -> Dictionary:
	var types: Array = _config.get("types", ["scout"])
	var lanes: Array = _config.get("lanes", [0])
	var altitudes: Array = _config.get("altitudes", [2])
	var depth: int = int(_config.get("depth", _config.get("start_z", 0)))
	var pair: Dictionary = _pick_spawn_pair(lanes, altitudes, depth)
	var descriptor: Dictionary = {
		"type": rng.pick(types),
		"lane": pair["lane"],
		"altitude": pair["altitude"],
		"depth": depth,
		"speed": float(_config.get("speed", DEFAULT_SPEED)),
		"wave": wave_index,
	}
	# Only forward explicit tuning values.  A zero means "unset" downstream,
	# so emitting it would create dead enemies instead of using archetype data.
	if _config.has("hp"):
		descriptor["hp"] = int(_config["hp"])
	if _config.has("fire_interval"):
		descriptor["fire_interval"] = float(_config["fire_interval"])
	return descriptor


func _pick_spawn_pair(lanes: Array, altitudes: Array, depth: int) -> Dictionary:
	## Prefer a seeded valid cell; keep the original RNG order when no mask is set.
	if _spawn_mask.is_empty():
		return {"lane": rng.pick(lanes), "altitude": rng.pick(altitudes)}
	var candidates: Array[Dictionary] = []
	for lane in lanes:
		for altitude in altitudes:
			var cell: Vector3i = Vector3i(int(lane), int(altitude), depth)
			if not _spawn_mask.has(cell):
				candidates.append({"lane": int(lane), "altitude": int(altitude)})
	if candidates.is_empty():
		return {"lane": rng.pick(lanes), "altitude": rng.pick(altitudes)}
	return rng.pick(candidates)


func _as_cell(entry: Variant) -> Variant:
	## Accept Vector3i or [x, y, z] arrays in spawn masks.
	if entry is Vector3i:
		return entry
	if entry is Array and entry.size() == 3:
		var values: Array = entry
		return Vector3i(int(values[0]), int(values[1]), int(values[2]))
	return null
