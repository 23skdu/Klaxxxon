extends GutTest
## Unit tests for DifficultyTuner.

const TunerLib = preload("res://scripts/core/difficulty_tuner.gd")

func test_clamp_wave() -> void:
	var t: DifficultyTuner = TunerLib.new()
	assert_eq(t.clamp_wave(-5), 0)
	assert_eq(t.clamp_wave(0), 0)
	assert_eq(t.clamp_wave(3), 3)


func test_enemy_hp() -> void:
	var t: DifficultyTuner = TunerLib.new()
	assert_eq(t.enemy_hp(0), 1)
	t.hp_per_wave = 2
	assert_eq(t.enemy_hp(3), 7)
	assert_eq(t.enemy_hp(-1), 1)


func test_fire_interval() -> void:
	var t: DifficultyTuner = TunerLib.new()
	assert_almost_eq(t.fire_interval(0), 2.0, 0.0001)
	t.fire_interval_decay = 0.5
	assert_almost_eq(t.fire_interval(10), 0.5, 0.0001)


func test_enemy_speed() -> void:
	var t: DifficultyTuner = TunerLib.new()
	assert_almost_eq(t.enemy_speed(0), 4.0, 0.0001)
	t.speed_per_wave = 10.0
	assert_almost_eq(t.enemy_speed(5), 8.0, 0.0001)


func test_fuel_drain_rate() -> void:
	var t: DifficultyTuner = TunerLib.new()
	assert_almost_eq(t.fuel_drain_rate(0), 1.0, 0.0001)
	t.fuel_drain_per_wave = 10.0
	assert_almost_eq(t.fuel_drain_rate(5), 2.0, 0.0001)


func test_spawn_cadence() -> void:
	var t: DifficultyTuner = TunerLib.new()
	assert_almost_eq(t.spawn_cadence(0), 1.5, 0.0001)
	t.spawn_interval_decay = 10.0
	assert_almost_eq(t.spawn_cadence(5), 0.5, 0.0001)


func test_scale_for() -> void:
	var t: DifficultyTuner = TunerLib.new()
	var s: Dictionary = t.scale_for(2)
	assert_eq(s["wave"], 2)
	assert_true(s.has("enemy_hp"))
	assert_true(s.has("fire_interval"))
	assert_true(s.has("enemy_speed"))
	assert_true(s.has("fuel_drain"))
	assert_true(s.has("spawn_cadence"))


func test_reset() -> void:
	var t: DifficultyTuner = TunerLib.new()
	t.hp_per_wave = 5
	t.base_speed = 99.0
	t.reset()
	assert_eq(t.hp_per_wave, 0)
	assert_almost_eq(t.base_speed, 4.0, 0.0001)


func test_apply_overrides() -> void:
	var t: DifficultyTuner = TunerLib.new()
	t.apply_overrides({"base_enemy_hp": 3, "hp_per_wave": 1, "base_speed": 5.0, "min_spawn_interval": 0.2})
	assert_eq(t.base_enemy_hp, 3)
	assert_eq(t.hp_per_wave, 1)
	assert_almost_eq(t.base_speed, 5.0, 0.0001)
	assert_almost_eq(t.min_spawn_interval, 0.2, 0.0001)
	t.apply_overrides({})
	t.apply_overrides(null)
