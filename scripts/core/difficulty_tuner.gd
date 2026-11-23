class_name DifficultyTuner
extends RefCounted
## Scales enemy pressure and resource drain by wave and level index.

var base_enemy_hp: int = 1
var hp_per_wave: int = 0
var base_fire_interval: float = 2.0
var fire_interval_decay: float = 0.05
var min_fire_interval: float = 0.5
var base_speed: float = 4.0
var speed_per_wave: float = 0.1
var max_speed: float = 8.0
var fuel_drain: float = 1.0
var fuel_drain_per_wave: float = 0.05
var max_fuel_drain: float = 2.0
var spawn_interval: float = 1.5
var spawn_interval_decay: float = 0.05
var min_spawn_interval: float = 0.5


func _init() -> void:
	pass


func clamp_wave(wave: int) -> int:
	if wave < 0:
		return 0
	return wave


func enemy_hp(wave: int) -> int:
	var w: int = clamp_wave(wave)
	var value: int = base_enemy_hp + hp_per_wave * w
	if value < 1:
		value = 1
	return value


func fire_interval(wave: int) -> float:
	var w: int = clamp_wave(wave)
	var value: float = base_fire_interval - fire_interval_decay * float(w)
	if value < min_fire_interval:
		value = min_fire_interval
	return value


func enemy_speed(wave: int) -> float:
	var w: int = clamp_wave(wave)
	var value: float = base_speed + speed_per_wave * float(w)
	if value > max_speed:
		value = max_speed
	if value < 0.1:
		value = 0.1
	return value


func fuel_drain_rate(wave: int) -> float:
	var w: int = clamp_wave(wave)
	var value: float = fuel_drain + fuel_drain_per_wave * float(w)
	if value > max_fuel_drain:
		value = max_fuel_drain
	if value < 0.1:
		value = 0.1
	return value


func spawn_cadence(wave: int) -> float:
	var w: int = clamp_wave(wave)
	var value: float = spawn_interval - spawn_interval_decay * float(w)
	if value < min_spawn_interval:
		value = min_spawn_interval
	return value


func scale_for(wave: int) -> Dictionary:
	return {
		"wave": clamp_wave(wave),
		"enemy_hp": enemy_hp(wave),
		"fire_interval": fire_interval(wave),
		"enemy_speed": enemy_speed(wave),
		"fuel_drain": fuel_drain_rate(wave),
		"spawn_cadence": spawn_cadence(wave),
	}


func reset() -> void:
	base_enemy_hp = 1
	hp_per_wave = 0
	base_fire_interval = 2.0
	fire_interval_decay = 0.05
	min_fire_interval = 0.5
	base_speed = 4.0
	speed_per_wave = 0.1
	max_speed = 8.0
	fuel_drain = 1.0
	fuel_drain_per_wave = 0.05
	max_fuel_drain = 2.0
	spawn_interval = 1.5
	spawn_interval_decay = 0.05
	min_spawn_interval = 0.5


func apply_overrides(overrides: Variant) -> void:
	if not overrides is Dictionary:
		return
	if overrides.has("base_enemy_hp"):
		base_enemy_hp = int(overrides["base_enemy_hp"])
	if overrides.has("hp_per_wave"):
		hp_per_wave = int(overrides["hp_per_wave"])
	if overrides.has("base_fire_interval"):
		base_fire_interval = float(overrides["base_fire_interval"])
	if overrides.has("fire_interval_decay"):
		fire_interval_decay = float(overrides["fire_interval_decay"])
	if overrides.has("min_fire_interval"):
		min_fire_interval = float(overrides["min_fire_interval"])
	if overrides.has("base_speed"):
		base_speed = float(overrides["base_speed"])
	if overrides.has("speed_per_wave"):
		speed_per_wave = float(overrides["speed_per_wave"])
	if overrides.has("max_speed"):
		max_speed = float(overrides["max_speed"])
	if overrides.has("fuel_drain"):
		fuel_drain = float(overrides["fuel_drain"])
	if overrides.has("fuel_drain_per_wave"):
		fuel_drain_per_wave = float(overrides["fuel_drain_per_wave"])
	if overrides.has("max_fuel_drain"):
		max_fuel_drain = float(overrides["max_fuel_drain"])
	if overrides.has("spawn_interval"):
		spawn_interval = float(overrides["spawn_interval"])
	if overrides.has("spawn_interval_decay"):
		spawn_interval_decay = float(overrides["spawn_interval_decay"])
	if overrides.has("min_spawn_interval"):
		min_spawn_interval = float(overrides["min_spawn_interval"])
