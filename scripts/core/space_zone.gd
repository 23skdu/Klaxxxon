class_name SpaceZone
extends RefCounted
## Between-level space area with attacking phoenix-like space birds.
##
## Bird descriptors inherit their archetype tuning (score, perk, fire pattern,
## swoop movement) and get seeded lane/altitude/depth variation.  When the run
## supplies its wave RNG the same seed reproduces every encounter exactly.

const ArchetypesLib = preload("res://scripts/core/enemy_archetypes.gd")

const BIRD_TYPE: String = "space_bird"
const BIRD_LANES: Array = [2, 3, 4, 5, 6, 7, 8]
const BIRD_ALTITUDES: Array = [0, 1, 2]
const BIRD_DEPTH_MIN: int = 6
const BIRD_DEPTH_MAX: int = 10

var active: bool = false
var length: float = 100.0
var progress: float = 0.0
var speed: float = 10.0
var spawn_interval: float = 2.0
var spawn_timer: float = 0.0
var birds: Array[Dictionary] = []
var completed: bool = false
var bird_counter: int = 0
var birds_defeated: int = 0
var rng: SeededRng = SeededRng.new()


func start(
		zone_length: float = 100.0,
		travel_speed: float = 10.0,
		interval: float = 2.0,
		source_rng: SeededRng = null) -> void:
	active = true
	completed = false
	length = maxf(zone_length, 1.0)
	progress = 0.0
	speed = maxf(travel_speed, 0.1)
	spawn_interval = maxf(interval, 0.1)
	spawn_timer = spawn_interval
	birds.clear()
	bird_counter = 0
	birds_defeated = 0
	if source_rng != null:
		# The run's shared stream must not be rewound here: wave determinism
		# depends on consuming it in tick order.
		rng = source_rng
	else:
		rng = SeededRng.new()


func update(delta: float) -> Array[Dictionary]:
	## Advance travel and spawn birds; return events including completion.
	var events: Array[Dictionary] = []
	if not active or completed or delta <= 0.0:
		return events
	progress += speed * delta
	if progress >= length:
		progress = length
		completed = true
		active = false
		events.append({
			"type": "space_zone_complete",
			"progress": progress,
			"birds_defeated": birds_defeated,
		})
		return events
	spawn_timer -= delta
	while spawn_timer <= 0.0 and not completed:
		spawn_timer += spawn_interval
		bird_counter += 1
		var bird: Dictionary = _make_bird()
		birds.append(bird)
		events.append({"type": "space_bird_spawn", "bird": bird})
	return events


func remove_bird(bird_id: int) -> bool:
	## Retire a defeated bird and remember it for the zone completion report.
	for i in range(birds.size()):
		if int(birds[i].get("id", -1)) == bird_id:
			birds.remove_at(i)
			birds_defeated += 1
			return true
	return false


func bird_count() -> int:
	return birds.size()


func reset() -> void:
	active = false
	completed = false
	progress = 0.0
	birds.clear()
	bird_counter = 0
	birds_defeated = 0
	spawn_timer = 0.0


func snapshot() -> Dictionary:
	return {
		"active": active,
		"completed": completed,
		"progress": progress,
		"length": length,
		"birds": birds.size(),
		"birds_defeated": birds_defeated,
		"bird_counter": bird_counter,
	}


func _make_bird() -> Dictionary:
	## Build a complete EnemyDirector descriptor from archetype defaults + RNG.
	var arch: Dictionary = ArchetypesLib.new().apply_archetype(BIRD_TYPE)
	return {
		"id": bird_counter,
		"type": BIRD_TYPE,
		"spawn_id": bird_counter,
		"lane": int(rng.pick(BIRD_LANES)),
		"altitude": int(rng.pick(BIRD_ALTITUDES)),
		"depth": rng.next_int(BIRD_DEPTH_MIN, BIRD_DEPTH_MAX),
		"hp": int(arch.get("hp", 1)),
		"fire_interval": float(arch.get("fire_interval", 1.5)),
		"speed": float(arch.get("speed", 5.0)),
		"score": int(arch.get("score", 250)),
		"perk": str(arch.get("perk", "extra_fuel")),
		"pattern": str(arch.get("pattern", "dive")),
		"shots": int(arch.get("shots", 1)),
		"movement": str(arch.get("movement", "swoop")),
		"footprint": int(arch.get("footprint", 1)),
		"progress": progress,
		"wave": 0,
	}
