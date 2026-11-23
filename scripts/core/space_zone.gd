class_name SpaceZone
extends RefCounted
## Between-level space area with attacking space birds (Zaxxon-style).

var active: bool = false
var length: float = 100.0
var progress: float = 0.0
var speed: float = 10.0
var spawn_interval: float = 2.0
var spawn_timer: float = 0.0
var birds: Array[Dictionary] = []
var completed: bool = false
var bird_counter: int = 0


func start(zone_length: float = 100.0, travel_speed: float = 10.0, interval: float = 2.0) -> void:
	active = true
	completed = false
	length = maxf(zone_length, 1.0)
	progress = 0.0
	speed = maxf(travel_speed, 0.1)
	spawn_interval = maxf(interval, 0.1)
	spawn_timer = spawn_interval
	birds.clear()
	bird_counter = 0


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
		events.append({"type": "space_zone_complete", "progress": progress})
		return events
	spawn_timer -= delta
	while spawn_timer <= 0.0 and not completed:
		spawn_timer += spawn_interval
		bird_counter += 1
		var bird: Dictionary = {
			"id": bird_counter,
			"type": "space_bird",
			"lane": 0,
			"altitude": 1,
			"progress": progress,
		}
		birds.append(bird)
		events.append({"type": "space_bird_spawn", "bird": bird})
	return events


func remove_bird(bird_id: int) -> bool:
	for i in range(birds.size()):
		if int(birds[i].get("id", -1)) == bird_id:
			birds.remove_at(i)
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
	spawn_timer = 0.0


func snapshot() -> Dictionary:
	return {
		"active": active,
		"completed": completed,
		"progress": progress,
		"length": length,
		"birds": birds.size(),
	}
